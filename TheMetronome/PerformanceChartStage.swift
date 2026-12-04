import SwiftUI

struct LiveChartKey: PreferenceKey {
    static let defaultValue: String? = nil
    static func reduce(value: inout String?, nextValue: () -> String?) { value = nextValue() ?? value }
}

struct PerformanceChartStage: View {
    @ObservedObject var model: MetronomeModel
    private let sourceChart: SongChart
    private var chart: SongChart { display.resolved(sourceChart) }
    let palette: InstrumentPalette

    private var display = ChartDisplayPreferences()
    @State private var timeline = ChartPlayback(SongChart(), beatsPerBar: 4)
    @State private var paperWidth: CGFloat = 0
    @State private var repeatedSources: [UUID: String] = [:]
    @State private var paperLines: [PaperLine] = []
    @State private var lineByCell: [Int: Int] = [:]
    @State private var sectionLines: [Int] = []
    @State private var sectionToReveal: Int?
    @State private var showingSections = false
    @State private var viewingEmptyChart = false
    @State private var browsing = false
    @State private var selectedBar: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    let notes: String
    @AppStorage("performance.toolsExpanded") private var toolsExpanded = true
    @State private var notesVisible = false
    @GestureState private var layoutDrag: CGFloat?
    @Environment(\.controlSkin) private var skin
    let editChart: () -> Void

    init(model: MetronomeModel, chart: SongChart, palette: InstrumentPalette, notes: String, editChart: @escaping () -> Void) {
        self.notes = notes
        self.editChart = editChart
        self.model = model
        self.sourceChart = chart
        display = ChartDisplayPreferences(songID: model.selectedSongID)
        self.palette = palette
    }

    var body: some View {
        ZStack {
            if chart.sections.allSatisfy({ $0.chords.isEmpty }) {
                fallbackStage(showChart: viewingEmptyChart)
                    .preference(key: LiveChartKey.self, value: chart.songKey.map(keyLabel))
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !model.playing || showingSections)) { _ in
                    if let frame = currentFrame() {
                        let entry = timeline.entries[frame.position.index]
                        Group {
                            if case .manual = frame.position, model.liveChartLayout == .large, !browsing {
                                fallbackStage(showChart: false, section: timeline.rows[entry.row].section)
                            } else {
                                stage(frame)
                            }
                        }.preference(key: LiveChartKey.self, value: entry.key.map(keyLabel))
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onGeometryChange(for: CGFloat.self) { max(1, $0.size.width - 28) } action: { width in
            paperWidth = width
            layoutPaper(timeline, width: width)
        }
        .onAppear(perform: rebuild)
        .onChange(of: display.sizeStep) { layoutPaper(timeline, width: paperWidth) }
        .onChange(of: display.barsPerLine) { layoutPaper(timeline, width: paperWidth) }
        .onChange(of: chart) { _, _ in
            if viewingEmptyChart && chart.sections.contains(where: { !$0.chords.isEmpty }) {
                model.liveChartLayout = .full
                viewingEmptyChart = false
            }
            rebuild()
        }
        .onChange(of: model.chartBaseRhythm.beats) { _, _ in rebuild() }
        .onChange(of: model.chartPlaybackRun) { _, _ in
            browsing = false
            selectedBar = nil
        }

    }

    private struct Frame {
        var position: ChartPlayback.Position
        var score: Double
        var clock: Double
        var followingClock: Bool
        var rhythm: Rhythm
    }

    private struct PaperLine {
        var row: Int
        var bars: [[Int]]
        var widths: [CGFloat]
        var scales: [CGFloat]
        var endsRow: Bool
        var showsRepeat: Bool
    }

    private func rebuild() {
        let chartTimeline = ChartPlayback(chart, beatsPerBar: model.chartBaseRhythm.beats)
        repeatedSources = chart.repeatedSections(beats: model.chartBaseRhythm.beats, keys: chart.keyMap)
        timeline = chartTimeline
        layoutPaper(chartTimeline, width: paperWidth)
        sectionToReveal = nil
        showingSections = false
        selectedBar = nil
        browsing = false
    }

    private func layoutPaper(_ chartTimeline: ChartPlayback, width: CGFloat) {
        guard width > 0 else { return }
        var symbolWidths: [String: CGFloat] = [:]
        var lines: [PaperLine] = []
        var lineIndexes: [Int: Int] = [:]
        var sectionIndexes: [Int] = []
        for (rowIndex, row) in chartTimeline.rows.enumerated() {
            let startsSection = rowIndex == 0 || chartTimeline.rows[rowIndex - 1].sectionID != row.sectionID
            if startsSection { sectionIndexes.append(lines.count) }
            let available = max(1, width - (row.passes > 1 ? 32 : 0))
            let columnWidth = max(44, (available - 12) / 4)
            let displayLines = row.displayLines
            for (lineIndex, bars) in displayLines.enumerated() {
                let widths = bars.map { bar -> CGFloat in
                    var cellWidth = columnWidth
                    for index in bar {
                        let entry = chartTimeline.entries[index]
                        let symbol = entry.continuation ? "—" : entry.symbol
                        let width = symbolWidths[symbol] ?? SongChordInk.nominalWidth(symbol, at: 27 * display.chordScale * 1.1)
                        symbolWidths[symbol] = width
                        cellWidth = max(cellWidth, width + 6)
                    }
                    return CGFloat(bar.count) * cellWidth + 2 * CGFloat(bar.count - 1)
                }
                for range in chartLineRanges(widths, available: available, spacing: 4, limit: display.columnCount) {
                    let displayBars = Array(bars[range])
                    let fittedWidths = widths[range].map { min(available, $0) }
                    let scales = zip(fittedWidths, widths[range]).map { $0 / $1 }
                    let endsRow = lineIndex == displayLines.count - 1 && range.upperBound == bars.count
                    for index in displayBars.joined() { lineIndexes[index] = lines.count }
                    lines.append(PaperLine(row: rowIndex, bars: displayBars, widths: fittedWidths, scales: scales,
                                           endsRow: endsRow,
                                           showsRepeat: endsRow && row.passes > 1))
                }
            }
        }
        paperLines = lines
        lineByCell = lineIndexes
        sectionLines = sectionIndexes
    }

    private func liveClock() -> Double? {
        guard model.playing, let event = model.event, !event.countIn else { return nil }
        return event.chartUnits(at: ProcessInfo.processInfo.systemUptime, rhythm: model.rhythm)
    }

    private func currentFrame() -> Frame? {
        if chart.hasSectionTiming, (model.playing || model.chartSession.armedStart == nil),
           let event = model.sectionEvent, let context = event.section,
           timeline.entries.indices.contains(context.anchor) {
            let running = model.playing && !event.countIn
            let clock = running ? event.chartUnits(at: ProcessInfo.processInfo.systemUptime, rhythm: context.rhythm) : model.heldChartClock ?? 0
            // A buffer can publish a beat ahead of display time. Only the render clock
            // changes sections, even when the visual extrapolation reaches a boundary.
            let elapsed = min(clock, max(0, context.limit - 1e-7))
            let position = context.ended ? .end(context.anchor) : timeline.position(elapsed: elapsed, from: context.anchor)
            guard let position else { return nil }
            return Frame(position: position, score: timeline.entries[context.anchor].start + elapsed,
                         clock: clock, followingClock: running, rhythm: context.rhythm)
        }
        let live = liveClock()
        let clock: Double
        let location: (index: Int, elapsed: Double)
        if !model.playing, let armed = model.chartSession.armedStart {
            clock = 0
            location = (armed, 0)
        } else {
            clock = live ?? model.heldChartClock ?? 0
            location = model.chartSession.location(at: clock)
        }
        guard let position = timeline.position(elapsed: location.elapsed, from: location.index) else { return nil }
        return Frame(position: position, score: timeline.entries[location.index].start + location.elapsed,
                     clock: clock, followingClock: live != nil, rhythm: model.performanceRhythm)
    }

    private var ink: Color { SongPaper.ink(palette.dark) }
    private var paper: Color { SongPaper.background(palette.dark) }

    @ViewBuilder private var notePreview: some View {
        if notesVisible && !notes.isEmpty {
            ViewThatFits(in: .vertical) {
                noteText.fixedSize(horizontal: false, vertical: true)
                ScrollView { noteText }.accessibilityIdentifier("performance-notes-content")
            }
            .frame(maxHeight: 90, alignment: .topLeading)
            .fixedSize(horizontal: false, vertical: true)

        }
    }

    private var noteText: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: "note.text").font(.caption).accessibilityHidden(true)
            Text(verbatim: notes).font(.subheadline).frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("inline-song-note")
        }
    }

    private func fallbackStage(showChart: Bool, section: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            toolRail(selected: showChart ? .full : .large)
                .padding(.horizontal, 8)
            notePreview.foregroundStyle(palette.ink).padding(.horizontal, 14)
            if let section {
                Text(section).font(InstrumentType.value(17)).lineLimit(1).padding(.horizontal, 14)
            }
            if showChart {
                Spacer()
                Button(action: editChart) {
                    Label("Add chord chart", systemImage: "plus").padding(12)
                }.buttonStyle(HardwareButtonStyle(p: palette)).accessibilityIdentifier("live-add-chart")
                    .frame(maxWidth: .infinity)
                Spacer()
            } else {
                PerformanceBeatCue(model: model, p: palette)
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                if skin == .flat {
                    displaySurface(palette.well.opacity(0.48), collapsedEdge: palette.edge.opacity(0.22))
                } else {
                    displaySurface(palette.well.shadow(.inner(
                        color: .black.opacity(palette.dark ? 0.8 : 0.36), radius: 4, x: 2, y: 4)),
                        collapsedEdge: palette.light.opacity(0.7))
                }
            }
    }

    private func stage(_ frame: Frame) -> some View {
        let index = frame.position.index
        let row = timeline.entries[index].row
        let manuallyReading = frame.position == .manual(index)
        let large = model.liveChartLayout == .large && !browsing && !manuallyReading
        return VStack(alignment: .leading, spacing: 8) {
            toolRail(selected: large ? .large : .full).padding(.horizontal, 2)
            notePreview.padding(.horizontal, 8)
            if large || showingSections {
              HStack {
                if large {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(timeline.rows[row].section).font(InstrumentType.value(17))
                            .foregroundStyle(Color(hex: 0xF2DEC0)).lineLimit(1)
                        passLabel(index, row: row)
                    }
                } else if showingSections {
                    Button { showingSections = false } label: {
                        Image(systemName: "chevron.backward").frame(width: 44, height: 44)
                    }.buttonStyle(.plain).accessibilityLabel("Back")
                }
                Spacer()
              }.padding(.horizontal, 8)
            }
            if large {
                largeChord(frame).padding(.horizontal, 8)
            } else {
                ZStack {
                    fullChart(frame)
                        .opacity(showingSections ? 0 : 1)
                        .allowsHitTesting(!showingSections)
                        .accessibilityHidden(showingSections)
                    if showingSections { sectionPicker }
                }.padding(.horizontal, 8)
            }
            if !showingSections {
                if browsing {
                    browseActions.padding(.horizontal, 8)
                } else if status(frame) != nil || (large && timeline.nextChord(after: index) != nil) {
                    footer(frame, large: large).padding(.horizontal, 8)
                }
            }
        }
        .padding(.horizontal, 6).padding(.bottom, 14).frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(large ? Color(hex: 0xF5E8CE) : ink)
        .background {
            displaySurface(large ? Color(hex: 0x252522) : paper,
                           collapsedEdge: palette.edge.opacity(palette.dark ? 0.65 : 0.44))
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("live-chart-stage")
    }

    @ViewBuilder
    private func displaySurface(_ fill: some ShapeStyle, collapsedEdge: Color) -> some View {
        let display = LiveDisplayOutline(expanded: toolsExpanded)
        if toolsExpanded {
            let rim = RoundedRectangle(cornerRadius: 18)
            let upperEdge = palette.edge.opacity(palette.dark ? 0.52 : 0.34)
            let lowerEdge = palette.light.opacity(0.44)
            ZStack {
                rim.fill(palette.body.shadow(.inner(
                    color: .black.opacity(skin == .flat ? 0 : palette.dark ? 0.18 : 0.12),
                    radius: 2.4, x: 0, y: 1.8)))
                    .padding(.top, -LiveDisplayOutline.toolbarRise - 3)
                display.fill(fill)
                rim.strokeBorder(LinearGradient(colors: [upperEdge, lowerEdge],
                                                 startPoint: .top, endPoint: .bottom), lineWidth: 0.8)
                    .padding(.top, -LiveDisplayOutline.toolbarRise - 3)
            }
            .allowsHitTesting(false)
        } else {
            display.fill(fill)
                .overlay { display.stroke(collapsedEdge, lineWidth: 1) }
                .allowsHitTesting(false)
        }
    }

    @ViewBuilder private func passLabel(_ index: Int, row: Int) -> some View {
        if !browsing && timeline.rows[row].passes > 1 {
            Text(L10n.format("Pass %d of %d", timeline.entries[index].pass, timeline.rows[row].passes))
                .monospacedDigit().font(.caption2).lineLimit(1)
                .accessibilityIdentifier("live-chart-pass")
        }
    }

    private var sectionPicker: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(sectionLines, id: \.self) { line in
                    Button {
                        showingSections = false
                        browsing = true
                        selectedBar = nil
                        sectionToReveal = line
                    } label: {
                        HStack {
                            Text(timeline.rows[paperLines[line].row].section)
                                .font(InstrumentType.value(17)).multilineTextAlignment(.leading)
                            Spacer(minLength: 8)
                            Image(systemName: "chevron.right").font(.caption.weight(.medium))
                        }.padding(.horizontal, 10).frame(minHeight: 44).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityIdentifier("live-chart-section-\(line)")
                    Divider().padding(.horizontal, 10)
                }
            }
        }.scrollBounceBehavior(.basedOnSize)
            .background(palette.well.opacity(0.35), in: RoundedRectangle(cornerRadius: 7))
            .accessibilityIdentifier("live-chart-section-list")
    }

    private func toolRail(selected: LiveChartLayout) -> some View {
        let outline = LiveDisplayOutline(expanded: toolsExpanded)
        // Both Live layouts already leave at least six points below the tool rail.
        let touchOverflow: CGFloat = 6
        let touchHeight: CGFloat = toolsExpanded ? 38 : 22
        let bottomClearance = touchHeight - touchOverflow - outline.depth
        return VStack(spacing: 0) {
            if toolsExpanded {
                GeometryReader { geometry in
                    HStack(spacing: 0) {
                        layoutSlider(selected: selected)
                            .frame(width: geometry.size.width * 0.38)
                        railDivider
                        Button {
                            var transaction = Transaction(animation: nil)
                            transaction.disablesAnimations = true
                            withTransaction(transaction) { notesVisible.toggle() }
                        } label: {
                            railLabel("Notes", icon: "note.text")
                        }
                        .buttonStyle(LiveRailKeyStyle(palette: palette, selected: notesVisible, radius: 8, animatesPress: false))
                        .frame(width: geometry.size.width * 0.24)
                        .disabled(notes.isEmpty).opacity(notes.isEmpty ? 0.45 : 1)
                        .accessibilityAddTraits(notesVisible && !notes.isEmpty ? .isSelected : [])
                        .accessibilityIdentifier("view-song-notes")
                        railDivider
                        Button(action: editChart) {
                            let needsChart = sourceChart.sections.isEmpty
                            railLabel(needsChart ? "Add chart" : "Edit chart", icon: needsChart ? "plus" : "pencil")
                        }
                        .buttonStyle(LiveRailKeyStyle(palette: palette, selected: false, radius: 8, pressDepth: 2))
                        .accessibilityIdentifier("live-rail-edit-chart")
                    }
                    .frame(maxHeight: .infinity)
                }
                .padding(.horizontal, 10)
                .frame(height: LiveDisplayOutline.controlsHeight)
            }
            Button {
                toggleTools()
            } label: {
                Color.clear
                    .frame(width: LiveDisplayOutline.gripWidth + (toolsExpanded ? 32 : 24),
                           height: touchHeight)
                    .contentShape(Rectangle())
            }.buttonStyle(.plain)
                .highPriorityGesture(DragGesture(minimumDistance: 10).onEnded { drag in
                    let movement = drag.translation
                    let towardToggle = toolsExpanded ? -movement.height : movement.height
                    guard towardToggle >= 10, towardToggle > abs(movement.width) * 1.15 else { return }
                    toggleTools()
                })
                .accessibilityLabel(L10n.text(toolsExpanded ? "Hide tools" : "Show tools"))
                .accessibilityIdentifier("live-tools-toggle")
                .frame(height: touchHeight - touchOverflow, alignment: .top)
        }
        .frame(maxWidth: .infinity)
        .foregroundStyle(palette.ink)
        .overlay {
            Canvas { context, size in
                let inset = outline.depth / 2
                let center = CGPoint(x: size.width / 2, y: size.height - inset)
                let tip: CGFloat = toolsExpanded ? -2 : 2
                var chevron = Path()
                chevron.move(to: CGPoint(x: center.x - 4.5, y: center.y - tip))
                chevron.addLine(to: CGPoint(x: center.x, y: center.y + tip))
                chevron.addLine(to: CGPoint(x: center.x + 4.5, y: center.y - tip))
                if toolsExpanded || contrast == .increased || skin == .flat {
                    context.stroke(chevron, with: .color(palette.ink),
                                   style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                } else {
                    let relief = chevron.strokedPath(StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                    let bounds = relief.boundingRect
                    context.drawLayer { layer in
                        layer.addFilter(.shadow(color: .black.opacity(palette.dark ? 0.66 : 0.38),
                                                radius: 0.55, x: 0.25, y: 0.7))
                        layer.fill(relief, with: .linearGradient(
                            Gradient(colors: [palette.top.opacity(0.96), palette.body]),
                            startPoint: CGPoint(x: center.x, y: bounds.minY),
                            endPoint: CGPoint(x: center.x, y: bounds.maxY)))
                    }
                    context.translateBy(x: -0.12, y: -0.45)
                    context.stroke(chevron, with: .color(.white.opacity(palette.dark ? 0.17 : 0.48)),
                                   style: StrokeStyle(lineWidth: 0.65, lineCap: .round, lineJoin: .round))
                }
            }
            .padding(.bottom, bottomClearance)
            .allowsHitTesting(false).accessibilityHidden(true)
        }
        .id(toolsExpanded)
        .transition(.identity)
        .padding(.top, toolsExpanded ? -LiveDisplayOutline.toolbarRise : 0)
    }

    private func layoutSlider(selected: LiveChartLayout) -> some View {
        GeometryReader { geometry in
            let inset: CGFloat = 3
            let segment = (geometry.size.width - 2 * inset) / 2
            let restingOffset = selected == .large ? 0 : segment
            let offset = min(segment, max(0, restingOffset + (layoutDrag ?? 0)))
            let track = RoundedRectangle(cornerRadius: 11, style: .continuous)
            HStack(spacing: 0) {
                ForEach([LiveChartLayout.large, .full], id: \.self) { mode in
                    Button {
                        selectLayout(mode)
                    } label: {
                        railLabel(mode == .large ? "Follow" : "Chart")
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L10n.text(mode.title))
                    .accessibilityAddTraits(selected == mode ? .isSelected : [])
                    .accessibilityIdentifier("live-chart-layout-\(mode.rawValue)")
                }
            }
            .padding(.horizontal, inset)
            .background {
                track.fill(palette.body.shadow(.inner(color: .black.opacity(skin == .flat ? 0 : 0.23),
                                                      radius: 1.8, x: 0, y: 1.5)))
                    .overlay {
                        track.strokeBorder(LinearGradient(colors: [palette.edge.opacity(0.35), palette.light],
                                                          startPoint: .top, endPoint: .bottom), lineWidth: 0.8)
                    }
                    .frame(height: 34)
                    .allowsHitTesting(false)
            }
            .overlay {
                let thumb = RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .frame(width: segment, height: 28)
                    .offset(x: inset + offset)
                ZStack(alignment: .leading) {
                    LiveRailSelectedFace(palette: palette, radius: 9)
                        .frame(width: segment, height: 28)
                        .offset(x: inset + offset)
                    HStack(spacing: 0) {
                        railLabel("Follow")
                        railLabel("Chart")
                    }
                    .padding(.horizontal, inset)
                    .foregroundStyle(Color(hex: 0xF5F0E6))
                    .mask(alignment: .leading) { thumb }
                }
                .animation(reduceMotion || layoutDrag != nil ? nil : .easeOut(duration: 0.12), value: offset)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
            .highPriorityGesture(DragGesture(minimumDistance: 10)
                .updating($layoutDrag) { drag, value, _ in
                    let movement = drag.translation
                    if abs(movement.width) > abs(movement.height) * 1.15 { value = movement.width }
                }
                .onEnded { drag in
                    let movement = drag.translation
                    guard abs(movement.width) >= 10, abs(movement.width) > abs(movement.height) * 1.15 else { return }
                    let mode: LiveChartLayout = movement.width > 0 ? .full : .large
                    if mode != selected { selectLayout(mode) }
                })
        }
        .frame(height: 44)
    }

    private func toggleTools() {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) { toolsExpanded.toggle() }
    }

    private func selectLayout(_ mode: LiveChartLayout) {
        if timeline.entries.isEmpty {
            viewingEmptyChart = mode == .full
        } else {
            model.liveChartLayout = mode
        }
        showingSections = false
        if mode == .large {
            browsing = false
            selectedBar = nil
        }
    }

    private var railDivider: some View {
        Rectangle().fill(palette.dark ? palette.muted.opacity(0.32) : palette.edge.opacity(0.50))
            .frame(width: 0.7, height: 22)
            .padding(.horizontal, 6)
    }

    private func railLabel(_ title: String, icon: String? = nil) -> some View {
        HStack(spacing: 4) {
            if let icon { Image(systemName: icon).font(.system(size: 12.5, weight: .medium)) }
            Text(verbatim: L10n.text(title)).lineLimit(1).minimumScaleFactor(0.7)
        }
        .font(.system(size: 13, weight: .medium))
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, minHeight: 44)
        .contentShape(Rectangle())
    }

    private func footer(_ frame: Frame, large: Bool) -> some View {
        HStack(spacing: 8) {
            if let status = status(frame) {
                Text(L10n.text(status)).font(.footnote.weight(.medium))
                    .accessibilityValue(Text(verbatim: timeline.rows[timeline.entries[frame.position.index].row].section))
                    .accessibilityIdentifier("live-chart-status")
                Spacer(minLength: 0)
                if status == "Chart ended", model.playing {
                    Button {
                        model.cueChart(to: 0, at: liveClock() ?? frame.clock, beatsPerBar: timeline.beatsPerBar)
                    } label: {
                        Text("Restart chart").font(.footnote.weight(.semibold))
                            .multilineTextAlignment(.center).padding(.horizontal, 10).frame(minHeight: 44)
                    }.buttonStyle(HardwareButtonStyle(p: large ? InstrumentPalette(dark: true) : palette, radius: 7))
                        .accessibilityIdentifier("live-chart-restart")
                } else if case .manual(let index) = frame.position,
                          status == "Manual chart", model.playing,
                          let next = timeline.entries[index].nextTimed {
                    Button {
                        model.cueChart(to: next, at: liveClock() ?? frame.clock, beatsPerBar: timeline.beatsPerBar)
                    } label: {
                        Text("Resume following").font(.footnote.weight(.semibold))
                            .multilineTextAlignment(.center).padding(.horizontal, 10).frame(minHeight: 44)
                    }.buttonStyle(HardwareButtonStyle(p: palette, charcoal: true, radius: 7))
                        .accessibilityHint(Text(verbatim: timeline.rows[timeline.entries[next].row].section))
                        .accessibilityIdentifier("live-chart-resume-timed")
                }
            } else if large, let next = timeline.nextChord(after: frame.position.index) {
                Spacer(minLength: 6)
                Text("Next chord").font(.footnote).foregroundStyle(.secondary)
                SongChordInk(symbol: next, size: 30)
                    .accessibilityIdentifier("live-chart-next-chord")
            }
        }.frame(minHeight: large ? 48 : 28)
    }

    private func status(_ frame: Frame) -> String? {
        if model.interrupted { return "Audio interrupted" }
        if model.needsManualResume { return "Ready to resume" }
        if model.event?.countIn == true { return "Count-in" }
        if pendingBar(frame) != nil { return "Starts next bar" }
        if !model.playing && model.chartSession.armedStart != nil { return "Start here on play" }
        if frame.position == .end(frame.position.index) { return "Chart ended" }
        if frame.position == .manual(frame.position.index) { return "Manual chart" }
        return nil
    }

    private func pendingBar(_ frame: Frame) -> Int? {
        if let next = model.sectionalCueIndex { return next }
        guard let pending = model.chartSession.pending, !frame.followingClock || frame.clock < pending.downbeat else { return nil }
        return pending.index
    }

    private func fullChart(_ frame: Frame) -> some View {
        let active = timeline.entries[frame.position.index]
        let focus = pendingBar(frame) ?? active.paperIndex
        let focusedLine = lineByCell[focus] ?? 0
        func reveal(_ line: Int, with proxy: ScrollViewProxy) {
            guard paperLines.indices.contains(line) else { return }
            if sectionLines.contains(line) {
                proxy.scrollTo(timeline.rows[paperLines[line].row].sectionID, anchor: .top)
            } else {
                proxy.scrollTo(line, anchor: .center)
            }
        }
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8, pinnedViews: [.sectionHeaders]) {
                    ForEach(sectionLines.indices, id: \.self) { group in
                        let first = sectionLines[group]
                        let end = group + 1 < sectionLines.count ? sectionLines[group + 1] : paperLines.count
                        let row = timeline.rows[paperLines[first].row]
                        let source = repeatedSources[row.sectionID]
                        Section {
                            ForEach(first..<end, id: \.self) { index in
                                let line = paperLines[index]
                                chartLine(line, active: active, frame: frame)
                                    .padding(.bottom, line.endsRow ? 6 : 0)
                                    .id(index)
                            }
                        } header: {
                            VStack(alignment: .leading, spacing: 2) {
                                if sectionLines.count > 1 {
                                    Button { showingSections = true } label: {
                                        HStack {
                                            Text(row.section)
                                            if let source { Text(verbatim: L10n.format("Repeats %@", source)).foregroundStyle(.secondary) }
                                        }.frame(minHeight: 44, alignment: .leading)
                                    }.buttonStyle(.plain)
                                        .accessibilityHint("Sections")
                                        .accessibilityIdentifier("live-chart-sections")
                                } else {
                                    Text(row.section)
                                }
                                if row.sectionID == timeline.rows[active.row].sectionID {
                                    passLabel(frame.position.index, row: active.row)
                                }
                            }
                            .font(InstrumentType.value(15)).foregroundStyle(SongPaper.sectionInk(palette.dark))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .background(paper)
                            .id(row.sectionID)
                        }
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .modifier(ChartScrollIntent(enabled: !browsing) { browsing = true })
            .onAppear {
                let target = selectedBar.flatMap { lineByCell[$0] }
                reveal(target ?? focusedLine, with: proxy)
            }
            .onChange(of: focusedLine) { _, line in
                if !browsing { reveal(line, with: proxy) }
            }
            .onChange(of: browsing) { _, browsing in
                if !browsing { reveal(focusedLine, with: proxy) }
            }
            .onChange(of: sectionToReveal) { _, line in
                if let line {
                    reveal(line, with: proxy)
                    sectionToReveal = nil
                }
            }
            .accessibilityIdentifier("live-chart-paper")
        }
    }

    private func chartLine(_ line: PaperLine, active: ChartPlayback.Entry, frame: Frame) -> some View {
        let hasKeyChanges = line.bars.joined().contains { keyChange(at: $0) != nil }
        return lineBars(line, active: active, frame: frame, hasKeyChanges: hasKeyChanges)
    }
    private func lineBars(_ line: PaperLine, active: ChartPlayback.Entry, frame: Frame, hasKeyChanges: Bool) -> some View {
        HStack(spacing: 4) {
            ForEach(line.bars.indices, id: \.self) { index in
                let bar = line.bars[index]
                if let start = bar.first {
                    let scale = line.scales[index]
                    let isSelected = selectedBar == start || pendingBar(frame) == start
                    Button {
                        browsing = true
                        selectedBar = selectedBar == start ? nil : start
                    } label: {
                        HStack(spacing: 2 * scale) {
                            ForEach(bar, id: \.self) { entry in
                                let chord = timeline.entries[entry]
                                VStack(spacing: 1) {
                                    if hasKeyChanges {
                                        Text(keyChange(at: entry) ?? " ")
                                            .font(.caption2).lineLimit(1).minimumScaleFactor(0.75)
                                            .foregroundStyle(SongPaper.sectionInk(palette.dark))
                                    }
                                    SongChordInk(symbol: chord.continuation ? "—" : chord.symbol, size: 27 * display.chordScale * scale)
                                        .frame(maxWidth: .infinity)
                                }
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background {
                                    if entry == active.paperIndex {
                                        if let duration = chord.duration, duration > 0 {
                                            sweep(frame, from: active.start, length: duration, large: false)
                                                .background(InstrumentPalette.amber.opacity(0.06))
                                                .clipShape(RoundedRectangle(cornerRadius: 6))
                                        } else {
                                            RoundedRectangle(cornerRadius: 6).fill(InstrumentPalette.amber.opacity(0.27))
                                        }
                                    }
                                }
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .overlay(alignment: .bottom) {
                            if bar.count > 1 {
                                Capsule().fill(ink.opacity(0.58)).frame(height: 1)
                                    .padding(.horizontal, 3).allowsHitTesting(false)
                            }
                        }
                        .overlay(alignment: .trailing) {
                            if display.barlines, index + 1 < line.bars.count, timeline.entries[start].duration != nil {
                                Rectangle().fill(ink.opacity(0.3)).frame(width: 1, height: 27 * display.chordScale).offset(x: 2).allowsHitTesting(false)
                            }
                        }
                        .background(isSelected ? palette.well.opacity(0.5) : .clear, in: RoundedRectangle(cornerRadius: 6))
                        .overlay {
                            if isSelected {
                                RoundedRectangle(cornerRadius: 6).strokeBorder(ink.opacity(0.72), lineWidth: 1.5)
                                    .allowsHitTesting(false)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .frame(width: line.widths[index])
                    .accessibilityLabel(bar.map { entry in
                        [keyChange(at: entry), timeline.entries[entry].symbol].compactMap { $0 }.joined(separator: " ")
                    }.joined(separator: " · "))
                    .accessibilityIdentifier("live-chart-bar-\(start)")
                    .accessibilityAddTraits(isSelected ? [.isSelected] : [])
                }
            }
            if line.showsRepeat {
                Text("×2").font(InstrumentType.value(15)).frame(width: 28)
                    .accessibilityIdentifier("live-chart-row-repeat")
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func keyLabel(_ key: SongChart.KeyChange) -> String {
        let tonality = L10n.text("Key") + " " + SongChart.pitchLabel(key.tonic)
            + (key.mode.map { " " + L10n.text($0.rawValue) } ?? "")
        if chart.prefersChordNames == true, chart.capoFret > 0, chart.prefersCapoShapes != false {
            return tonality + " · " + L10n.text("Capo") + " \(chart.capoFret)"
        }
        return tonality
    }

    private func keyChange(at index: Int) -> String? {
        guard index > 0, let key = timeline.entries[index].key else { return nil }
        let previous = timeline.entries[index - 1].key
        guard key != previous else { return nil }
        if key.tonic == previous?.tonic, let mode = key.mode { return "→ " + L10n.text(mode.rawValue) }
        return "→ " + SongChart.pitchLabel(key.tonic)
    }

    private var browseActions: some View {
        HStack(spacing: 8) {
            Button {
                browsing = false
                selectedBar = nil
            } label: {
                ActionIconLabel(title: "Back to live", symbol: "scope")
            }.buttonStyle(HardwareButtonStyle(p: palette, radius: 7))
                .accessibilityIdentifier("live-chart-return")
            if let selectedBar {
                Button {
                    model.cueChart(to: selectedBar, at: model.playing ? liveClock() ?? -1 : nil,
                                 beatsPerBar: timeline.beatsPerBar)
                    self.selectedBar = nil
                    browsing = false
                } label: {
                    Text(L10n.text(model.playing ? "Continue here" : "Start here"))
                        .font(.footnote.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 44)
                }.buttonStyle(HardwareButtonStyle(p: palette, charcoal: true, radius: 7))
                    .disabled(timeline.entries[selectedBar].duration == nil || model.interrupted || model.needsManualResume)
                    .accessibilityIdentifier("live-chart-continue")
            }
        }.lineLimit(2).multilineTextAlignment(.center)
    }

    private func pulseIndex(at clock: Double, unitsPerPulse: Double) -> Int {
        Int(floor(clock / unitsPerPulse + 1e-7))
    }

    private func sweep(_ frame: Frame, from start: Double, length: Double, large: Bool) -> some View {
        let finished = frame.position == .end(frame.position.index)
        let elapsed = frame.score - start
        let unitsPerPulse = Double(frame.rhythm.beats) / Double(frame.rhythm.pulseCount)
        let pulseClock = Double(pulseIndex(at: frame.clock, unitsPerPulse: unitsPerPulse)) * unitsPerPulse
        let phase = min(1, max(0, (frame.clock - pulseClock) / unitsPerPulse))
        let pulseOffset = elapsed + pulseClock - frame.clock
        let filled = reduceMotion ? pulseOffset : elapsed
        let progress = finished ? 1 : min(1, max(0, filled / length))
        let lower = max(0, pulseOffset)
        let upper = min(length, pulseOffset + unitsPerPulse)
        let attack = (1 - phase) * (1 - phase)

        return GeometryReader { geometry in
            let pointsPerUnit = geometry.size.width / length
            ZStack(alignment: .leading) {
                Rectangle().fill(large ? Color(hex: 0x755535) : InstrumentPalette.amber.opacity(0.24))
                    .frame(width: geometry.size.width * progress)
                if frame.followingClock, !finished, upper > lower {
                    let opacity = large ? (reduceMotion ? 0.49 : 0.42 + 0.27 * attack)
                        : (reduceMotion ? 0.30 : 0.26 + 0.16 * attack)
                    Rectangle().fill(Color(hex: large ? 0xAB7848 : 0xD89B48).opacity(opacity))
                        .frame(width: (upper - lower) * pointsPerUnit)
                        .offset(x: lower * pointsPerUnit)
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }.accessibilityHidden(true)
    }

    private func largeChord(_ frame: Frame) -> some View {
        let index = frame.position.index
        let chord = timeline.entries[index]
        let start = timeline.entries[chord.chordStart].start
        let length = (timeline.chordEnd(index) ?? start) - start
        let offset = frame.score - start
        let chordClock = frame.clock - offset
        let endClock = chordClock + length
        let pulseCount = frame.rhythm.pulseCount
        let unitsPerPulse = Double(frame.rhythm.beats) / Double(pulseCount)
        let pulseNow = pulseIndex(at: frame.clock, unitsPerPulse: unitsPerPulse)
        let beat = (pulseNow % pulseCount + pulseCount) % pulseCount + 1
        let firstPulse = pulseIndex(at: chordClock, unitsPerPulse: unitsPerPulse)
        let lastPulse = max(firstPulse, Int(ceil(endClock / unitsPerPulse - 1e-7)) - 1)
        let markers = lastPulse - firstPulse < 12 ? Array(firstPulse...lastPulse) : []

        return GeometryReader { geometry in
            let dark = Color(hex: 0x212220)
            ZStack(alignment: .leading) {
                Rectangle().fill(dark)
                if length > 0 {
                    sweep(frame, from: start, length: length, large: true)
                }
                if length > 0, !markers.isEmpty {
                    HStack(spacing: 0) {
                        ForEach(markers, id: \.self) { pulse in
                            let lower = max(chordClock, Double(pulse) * unitsPerPulse)
                            let upper = min(endClock, Double(pulse + 1) * unitsPerPulse)
                            let width = geometry.size.width * max(0, upper - lower) / length
                            Color.clear.frame(width: width)
                                .overlay(alignment: .trailing) {
                                    if pulse < lastPulse {
                                        Rectangle().fill(Color(hex: 0xC5B69C).opacity(0.16)).frame(width: 1)
                                    }
                                }
                        }
                    }.accessibilityHidden(true)
                }
                let symbolWidth = SongChordInk.nominalWidth(chord.symbol, at: 20)
                let fit = geometry.size.width * 18 / max(20, symbolWidth)
                let fontSize = min(122, geometry.size.height * 0.79, fit)
                SongChordInk(symbol: chord.symbol, size: fontSize)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .foregroundStyle(Color(hex: 0xFFF0D3))
                    .accessibilityLabel(chord.symbol)
                    .accessibilityValue(String(beat))
                    .accessibilityIdentifier("live-chart-current-chord")
            }.clipShape(RoundedRectangle(cornerRadius: 10))
        }.frame(minHeight: 85)
    }
}

/// Observe the scroll view's pan without adding a competing gesture on iOS 18 and later.
private struct ChartScrollIntent: ViewModifier {
    let enabled: Bool
    let onScroll: () -> Void

    func body(content: Content) -> some View {
        if #available(iOS 18, *) {
            content.onScrollPhaseChange { _, phase in
                if enabled, phase == .interacting { onScroll() }
            }
        } else {
            content.simultaneousGesture(DragGesture(minimumDistance: 12).onChanged { value in
                if abs(value.translation.height) > abs(value.translation.width) { onScroll() }
            }, including: enabled ? .all : .none)
        }
    }
}

private struct LiveRailKeyStyle: ButtonStyle {
    let palette: InstrumentPalette
    let selected: Bool
    let radius: CGFloat
    var animatesPress = true
    var pressDepth: CGFloat = 1

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        return configuration.label
            .foregroundStyle(selected ? Color(hex: 0xF5F0E6) : palette.ink)
            .background {
                if selected {
                    LiveRailSelectedFace(palette: palette, radius: radius, pressed: pressed)
                        .frame(height: 28)
                } else {
                    HardwareKeySurface(p: palette, radius: radius, pressed: pressed, shallow: true)
                        .overlay {
                            RoundedRectangle(cornerRadius: radius, style: .continuous)
                                .fill(.black.opacity(pressed && pressDepth > 1 ? 0.12 : 0))
                                .allowsHitTesting(false)
                        }
                        .frame(height: 28)
                }
            }
            .offset(y: pressed ? pressDepth : 0)
            .animation(animatesPress ? .easeOut(duration: 0.06) : nil, value: pressed)
    }
}

private struct LiveRailSelectedFace: View {
    @Environment(\.controlSkin) private var skin
    let palette: InstrumentPalette
    let radius: CGFloat
    var pressed = false

    var body: some View {
        let cap = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let face = palette.dark
            ? [Color(hex: 0x292A27), Color(hex: 0x171815)]
            : [Color(hex: 0x4A4944), Color(hex: 0x302F2C)]
        cap.fill(LinearGradient(colors: face, startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay {
                cap.strokeBorder(LinearGradient(colors: [.white.opacity(0.29), .black.opacity(0.38)],
                                                startPoint: .top, endPoint: .bottom), lineWidth: 0.8)
            }
            .shadow(color: .black.opacity(skin == .flat ? 0 : pressed ? 0.08 : 0.21), radius: 1.1, y: pressed ? 0 : 1.3)
    }
}

/// The body shows through above this edge, forming the toolbar and its central grip.
private struct LiveDisplayOutline: Shape {
    static let gripWidth: CGFloat = 96
    static let controlsHeight: CGFloat = 52
    static let toolbarRise: CGFloat = 10
    let expanded: Bool
    var depth: CGFloat { expanded ? 22 : 16 }

    func path(in rect: CGRect) -> Path {
        let x = rect.midX
        let halfGrip = Self.gripWidth / 2
        let top = rect.minY + (expanded ? Self.controlsHeight - Self.toolbarRise : 0)
        let tip = top + depth
        let upperRadius: CGFloat = expanded ? 3 : 18
        let lowerRadius: CGFloat = 18

        var path = Path()
        path.move(to: CGPoint(x: rect.minX + upperRadius, y: top))
        path.addLine(to: CGPoint(x: x - halfGrip, y: top))
        path.addCurve(to: CGPoint(x: x, y: tip),
                      control1: CGPoint(x: x - halfGrip * 0.58, y: top),
                      control2: CGPoint(x: x - halfGrip * 0.47, y: tip))
        path.addCurve(to: CGPoint(x: x + halfGrip, y: top),
                      control1: CGPoint(x: x + halfGrip * 0.47, y: tip),
                      control2: CGPoint(x: x + halfGrip * 0.58, y: top))
        path.addLine(to: CGPoint(x: rect.maxX - upperRadius, y: top))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: top + upperRadius),
                          control: CGPoint(x: rect.maxX, y: top))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - lowerRadius))
        path.addQuadCurve(to: CGPoint(x: rect.maxX - lowerRadius, y: rect.maxY),
                          control: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX + lowerRadius, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY - lowerRadius),
                          control: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: top + upperRadius))
        path.addQuadCurve(to: CGPoint(x: rect.minX + upperRadius, y: top),
                          control: CGPoint(x: rect.minX, y: top))
        path.closeSubpath()
        return path
    }
}
