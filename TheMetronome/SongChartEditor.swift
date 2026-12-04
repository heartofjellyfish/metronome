import SwiftUI

private struct SectionTimingControls: View {
    let palette: InstrumentPalette
    let cancel: () -> Void
    let save: (SongChart.Meter?, Int?) -> Void
    let originalMeter: SongChart.Meter?
    let originalTempo: Int?
    @State private var discardChanges = false
    @State private var useMeter: Bool
    @State private var beats: Int
    @State private var denominator: Int
    @State private var grouping: [Int]?
    @State private var compound: Bool
    @State private var useTempo: Bool
    @State private var bpm: String

    init(section: SongChart.Section, bpm: Int, beats: Int, denominator: Int,
         palette: InstrumentPalette, cancel: @escaping () -> Void, save: @escaping (SongChart.Meter?, Int?) -> Void) {
        self.palette = palette
        self.cancel = cancel
        self.save = save
        originalMeter = section.meter
        originalTempo = section.bpm
        let meter = section.meter
        let numerator = section.beatsPerBar(inheriting: beats)
        let unit = meter?.denominator ?? denominator
        _grouping = State(initialValue: meter?.grouping)
        _useMeter = State(initialValue: meter != nil)
        _beats = State(initialValue: numerator)
        _denominator = State(initialValue: unit)
        _compound = State(initialValue: meter?.compound ?? ([6, 9, 12].contains(numerator) && unit == 8))
        _useTempo = State(initialValue: section.bpm != nil)
        _bpm = State(initialValue: String(section.bpm ?? bpm))
    }

    var body: some View {
        let tempo = Int(bpm)
        let validTempo = !useTempo || tempo.map { (20...300).contains($0) } == true
        let meter = useMeter ? SongChart.Meter(beats: beats, denominator: denominator, compound: compound, grouping: compound ? nil : grouping) : nil
        let changed = meter != originalMeter || (useTempo ? tempo : nil) != originalTempo || !validTempo
        let exit = { if changed { discardChanges = true } else { cancel() } }
        VStack(spacing: 14) {
            SheetActionHeader(title: L10n.text("Tempo and meter"), titleID: "chart-timing-title") {
                Button(action: exit) { ActionIconLabel.cancel }
                    .buttonStyle(HardwareButtonStyle(p: palette))
                    .accessibilityIdentifier("chart-timing-cancel")
            } trailing: {
                Button {
                    save(meter, useTempo ? tempo : nil)
                } label: { ActionIconLabel.done }
                .buttonStyle(HardwareButtonStyle(p: palette, charcoal: true))
                .disabled(!validTempo || !changed).opacity(validTempo && changed ? 1 : 0.45)
                .accessibilityIdentifier("chart-section-timing-done")
            }.editorHeaderSwipe(exit)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Toggle("Section BPM", isOn: $useTempo)
                        .accessibilityIdentifier("chart-section-bpm-override")
                    if useTempo {
                        TextField("BPM", text: $bpm)
                            .keyboardType(.numberPad).padding(12)
                            .insetPanel(palette, radius: 8)
                            .accessibilityLabel("BPM").accessibilityIdentifier("chart-section-bpm")
                    }
                    Toggle("Section meter", isOn: $useMeter)
                        .accessibilityIdentifier("chart-section-meter-override")
                    if useMeter {
                        HStack {
                            Picker("BEATS", selection: $beats) {
                                ForEach(1...12, id: \.self) { Text(String($0)).tag($0) }
                            }.accessibilityIdentifier("chart-section-numerator")
                            Text("/")
                            Picker("Beat unit", selection: $denominator) {
                                ForEach([2, 4, 8, 16], id: \.self) { Text(String($0)).tag($0) }
                            }.accessibilityIdentifier("chart-section-denominator")
                        }.pickerStyle(.menu)
                            .onChange(of: beats) { _, _ in updateCompoundDefault() }
                            .onChange(of: denominator) { _, _ in updateCompoundDefault() }
                        if [6, 9, 12].contains(beats), [4, 8, 16].contains(denominator) {
                            Toggle("BIG BEAT", isOn: $compound)
                        }
                        if !compound && !Rhythm.groupingOptions(beats).isEmpty {
                            Picker("GROUPING", selection: Binding(
                                get: { grouping ?? Rhythm.groupingOptions(beats).first ?? [] },
                                set: { grouping = $0 }
                            )) {
                                ForEach(Rhythm.groupingOptions(beats), id: \.self) { group in
                                    Text(verbatim: group.map(String.init).joined(separator: "+")).tag(group)
                                }
                            }.pickerStyle(.segmented).accessibilityIdentifier("chart-section-grouping")
                        }
                    }
                }
                .toggleStyle(.switch)
                .padding(14)
                .insetPanel(palette, radius: 12)
                .padding(2)
            }.scrollBounceBehavior(.basedOnSize)
        }.padding(22).discardAlert($discardChanges, discard: cancel).protectDraftSheet(changed, discard: cancel)
    }

    private func updateCompoundDefault() {
        grouping = nil
        compound = [6, 9, 12].contains(beats) && denominator == 8
    }
}

/// The paper and editing controls share one draft. Opening the chart never touches transport.
struct SongChartEditor: View {
    let title: String
    let bpm: Int
    let beats: Int
    let denominator: Int
    let p: InstrumentPalette
    let cancel: () -> Void
    let save: (SongChart) -> Void
    @State private var session: SongChartDraft
    @State private var baseline: SongChart
    @State private var editing: Bool
    @State private var draftSection: String?
    @State private var pickingSection = false
    @State private var letters = false
    @State private var readingKey: SongChart.KeyChange?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var displayOpen = false
    @State private var notchCenter: CGFloat = 100
    private var display = ChartDisplayPreferences()
    @State private var wantsLetters = false
    @State private var keyLocation = SongChart.KeyLocation.song
    @State private var pendingTonic: Int?
    @State private var pendingMode: SongChart.Mode?
    @State private var pendingCapo = 0
    @State private var transposeChords = false
    @State private var showsShapes = false
    @State private var pane: Pane?
    @State private var entry = ""
    @State private var paneInitialText = ""
    @State private var paneDiscard = false
    @State private var invalidChord = false
    @State private var discardConfirmation = false
    @AppStorage("chart.firstDurationBars") private var firstDurationBars = 0.5
    @AppStorage("chart.secondDurationBars") private var secondDurationBars = 1.0
    @State private var deleteConfirmation = false
    @State private var lastEnteredSymbol: String?
    @State private var variantDrawer: VariantDrawer?
    @State private var hoveredVariant: Int?
    @State private var degreeRowFrame: CGRect = .zero
    @State private var chordRoot = "1"
    @State private var chordAccidental = ""
    @State private var chordQuality = ""
    @State private var chordBass = ""
    @State private var expandedChordOptions = false
    private static let compactChordDetent = PresentationDetent.height(460)
    @State private var chordDetent = SongChartEditor.compactChordDetent
    @Environment(\.controlSkin) private var skin
    @FocusState private var textFocused: Bool
    private enum Pane: Equatable, Identifiable {
        case custom, sectionMenu, sectionTiming, moreSections, rename, lyrics, key, chord, duration
        case shortcut(Int)
        var id: String { title }
        var title: String {
            switch self {
            case .custom: "Section name"
            case .sectionMenu: "Section"
            case .sectionTiming: "Tempo and meter"
            case .moreSections: "Sections"
            case .rename: "Rename"
            case .lyrics: "Lyrics"
            case .key: "Key"
            case .chord: "Chord"
            case .duration: "Duration"
            case .shortcut: "Set shortcut"
            }
        }
    }
    private let songEditorNames: Bool?
    private let directEdit: Bool

    init(songID: UUID, title: String, bpm: Int, beats: Int, denominator: Int, p: InstrumentPalette, cancel: @escaping () -> Void, save: @escaping (SongChart) -> Void, chart: SongChart, directEdit: Bool = false, songEditorNames: Bool? = nil) {
        self.songEditorNames = songEditorNames
        display = ChartDisplayPreferences(songID: songID)
        self.directEdit = directEdit
        self.title = title; self.bpm = bpm; self.beats = beats; self.denominator = denominator
        self.p = p; self.cancel = cancel; self.save = save
        _session = State(initialValue: SongChartDraft(chart: chart, defaultDuration: Double(chart.sections.last?.beatsPerBar(inheriting: beats) ?? beats)))
        _baseline = State(initialValue: chart)
        _letters = State(initialValue: songEditorNames ?? (display.resolved(chart).prefersChordNames == true))
        _showsShapes = State(initialValue: chart.capoFret > 0 && chart.prefersCapoShapes != false)
        _editing = State(initialValue: directEdit || chart.sections.isEmpty)
    }
    private var ink: Color { SongPaper.ink(p.dark) }
    private var paper: Color { SongPaper.background(p.dark) }
    private var section: SongChart.Section? { session.index.map { session.chart.sections[$0] } }
    private var displayedChart: SongChart {
        if !editing, let readingKey { return session.chart.usingKey(readingKey) }
        return session.chart
    }
    private var timingSection: SongChart.Section? {
        draftSection.map { SongChart.Section(name: $0) } ?? section
    }
    private var activeChart: SongChart {
        let chart = displayedChart
        let key: SongChart.KeyChange?
        if draftSection != nil, let sectionID = session.sectionID {
            key = chart.keyMap.following[sectionID]
        } else {
            key = chart.key(at: session.keyLocation)
        }
        return chart.usingKey(key, shapes: showsShapes)
    }
    private var activeBeats: Int { draftSection == nil ? section?.beatsPerBar(inheriting: beats) ?? beats : beats }
    private var durations: [Double] { Array(Set([1, 2, 3, Double(activeBeats)])).sorted().filter { $0 <= Double(activeBeats) } }
    @State private var completedChart: SongChart?
    @State private var completedDraftName: String?

    private var dirty: Bool {
        // Keyboard suggestions are derived from editing activity, not changes to the score.
        var editedScore = session.chart
        editedScore.automaticKeys = baseline.automaticKeys
        editedScore.recentChordVariants = baseline.recentChordVariants
        return draftSection != nil || editedScore != baseline || letters != (songEditorNames ?? (display.resolved(baseline).prefersChordNames == true))
            || (session.chart.capoFret > 0 && showsShapes != (baseline.prefersCapoShapes != false))
    }

    private func exitChart() {
        if editing && dirty { discardConfirmation = true }
        else if editing && !directEdit { editing = false }
        else { cancel() }
    }

    var body: some View {
        let active = activeChart
        let keys = active.songKeyboardChords
        let eligible = editing && !pickingSection && !displayOpen && pane == nil && session.selectedChord == nil
        let prior = session.chart.sections.prefix((session.index ?? 0) + (draftSection == nil || session.index == nil ? 0 : 1))
        let prediction = eligible ? active.prediction(after: draftSection == nil ? session.prefix : [], keys: keys,
                                                      priorSections: prior, sectionName: draftSection ?? section?.name ?? "") : .init()
        let reuse = eligible ? session.sectionCompletion(draftName: draftSection, beats: beats, barsPerLine: display.columnCount) : nil
        let single = reuse == nil && draftSection == nil ? prediction.inline : nil
        return VStack(spacing: 0) {
            navigation.padding(.horizontal, 18).padding(.bottom, 8)
            SongChartSheet(title: title, bpm: bpm, beats: beats, denominator: denominator,
                           chart: displayedChart, letters: letters, showsShapes: showsShapes, editing: editing,
                           sectionID: session.sectionID, selectedChord: session.selectedChord,
                           selectSection: selectSection, selectChord: selectChord,
                           setKey: { openKey(.song) },
                           setLocalKey: openKey,
                           setShapes: { value in showsShapes = value; letters = true },
                           addSection: toggleSectionPicker,
                           repeatRow: { id, row in editing = true; session.sectionID = id; session.toggleRowRepeat(row, beatsPerBar: beats) },
                           metadataPositionChanged: { notchCenter = $0 },
                           sectionPicker: draftSection.map { AnyView(draftSectionView($0, reuse: reuse)) },
                           sectionOptionsExpanded: pickingSection,
                           ghostChord: single.map { active.display($0, letters: letters) },
                           acceptGhost: { if let single { completedDraftName = nil; insert(single); completedChart = session.chart } },
                           sectionGhost: draftSection == nil ? reuse.map { AnyView(sectionSuggestion($0)) } : nil,
                           dark: p.dark, display: display)
                .chartPaperSurface(p, skin: skin)
                .contentShape(Rectangle())
                .simultaneousGesture(TapGesture().onEnded { displayOpen = false })
                .overlay {
                    if displayOpen {
                        GeometryReader { bounds in
                            let notchTop = max(0, notchCenter - 22)
                            let topBleed = min(10, notchTop)
                            let width = (bounds.size.width + 2 * Self.paperInset) * 2 / 3
                            ViewThatFits(in: .vertical) {
                                displayPanel(topBleed: topBleed).fixedSize(horizontal: false, vertical: true)
                                ScrollView { displayPanel(topBleed: topBleed) }.scrollBounceBehavior(.basedOnSize)
                            }
                            .frame(width: width + 7)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .background {
                                let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
                                if reduceTransparency {
                                    shape.fill(Color(hex: 0x353733))
                                } else {
                                    shape.fill(.ultraThinMaterial).opacity(0.58)
                                    shape.fill(LinearGradient(colors: [Color(hex: 0x242621).opacity(0.69),
                                                                       Color(hex: 0x191B18).opacity(0.75)],
                                                              startPoint: .topLeading, endPoint: .bottomTrailing))
                                }
                                shape.strokeBorder(.white.opacity(0.12), lineWidth: 0.75)
                            }
                            .shadow(color: .black.opacity(0.20), radius: 4, y: 2)
                            .padding(.top, notchTop - topBleed).padding(.bottom, 4)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                        }
                    }
                }
                .overlay(alignment: .topTrailing) {
                    displayButton.padding(.top, max(0, notchCenter - 22))
                }
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .padding(.horizontal, Self.paperInset).padding(.bottom, 8)
            if editing && !displayOpen {
                keyboard(keys: keys, lights: prediction.lights)
                Group {
                    if let completedChart, completedChart == session.chart, draftSection == nil {
                        Button {
                            session.undo(); draftSection = completedDraftName; self.completedChart = nil
                        } label: {
                            Label("Undo completion", systemImage: "arrow.uturn.backward")
                                .padding(.horizontal, 14).contentShape(Rectangle())
                        }.accessibilityIdentifier("chart-undo-completion")
                    }
                }.font(.caption).foregroundStyle(.secondary).frame(minHeight: 24)

            }
        }
        .overlay(alignment: .topLeading) {
            if let drawer = variantDrawer, editing && !displayOpen {
                Color.clear.contentShape(Rectangle()).onTapGesture { closeVariants() }
                variantTray(drawer)
            }
        }
        .coordinateSpace(name: "chart-editor")
        .onChange(of: pane) { _, _ in closeVariants() }
        .foregroundStyle(ink).background { InstrumentBody(p: p).ignoresSafeArea() }
        .buttonStyle(.plain)
        .onChange(of: session.chart) { _, chart in
            if let completedChart, chart != completedChart { self.completedChart = nil }
        }
        .interactiveDismissDisabled(editing && dirty)
        .onChange(of: displayOpen) { _, open in
            if !open { confirmAll = false; editsAllSongs = false }
        }
        .sheet(item: $pane, onDismiss: { textFocused = false; invalidChord = false; wantsLetters = false }) { selectedPane in
            Group {
                if selectedPane == .chord {
                    panel(selectedPane)
                        .presentationDetents([Self.compactChordDetent, .large], selection: $chordDetent)
                } else {
                    Group {
                        if selectedPane == .sectionTiming, let section = timingSection {
                            SectionTimingControls(section: section, bpm: bpm, beats: beats, denominator: denominator,
                                                  palette: p, cancel: { pane = nil }) { meter, tempo in
                                confirmSectionDraft()
                                session.setSectionTiming(meter: meter, bpm: tempo, inheritedBeats: beats)
                                pane = nil
                            }.foregroundStyle(ink)
                        } else { panel(selectedPane) }
                    }.presentationDetents(selectedPane == .key ? [.height(400), .large] : [.medium, .large])
                }
            }
                .presentationContentInteraction(selectedPane == .moreSections ? .scrolls : .automatic)
                .presentationDragIndicator(.visible)
                .presentationBackground(paper)
        }
        .alert("Discard changes?", isPresented: $discardConfirmation) {
            Button("Keep editing", role: .cancel) { }
            Button("Discard", role: .destructive) {
                dismissSectionDraft()
                if directEdit { cancel(); return }
                session = SongChartDraft(chart: baseline, defaultDuration: Double(baseline.sections.last?.beatsPerBar(inheriting: beats) ?? beats)); editing = false
                letters = display.resolved(baseline).prefersChordNames == true
                showsShapes = baseline.capoFret > 0 && baseline.prefersCapoShapes != false
            }
        } message: { Text("Your changes to this chart will not be saved.") }
        .alert("Delete section?", isPresented: $deleteConfirmation) {
            Button("Cancel", role: .cancel) { }
            Button("Delete section", role: .destructive) { session.deleteSection() }
        } message: { Text("The section's chords and lyrics will be deleted.") }
    }
    private var navigation: some View {
        SheetActionHeader(title: L10n.text(editing ? "Edit chord chart" : "Chord chart")) {
            Button(action: exitChart) {
                ActionIconLabel(title: editing ? "Cancel" : "Close", symbol: "xmark")
            }
            .buttonStyle(ChartHeaderKey(p: p))
            .accessibilityIdentifier("chart-cancel")
        } trailing: {
            Button {
                if editing {
                    confirmSectionDraft()
                    session.chart.prefersChordNames = letters ? true : nil
                    session.chart.prefersCapoShapes = session.chart.capoFret > 0 && !showsShapes ? false : nil
                    if songEditorNames == nil { display.setNames(letters) }
                    save(session.chart); baseline = session.chart; editing = false; session.selectedChord = nil; session.splitNextChord = nil
                } else {
                    if readingKey != nil { readingKey = nil; letters = display.resolved(session.chart).prefersChordNames == true }
                    editing = true
                }
            } label: {
                ActionIconLabel(title: editing ? "Save" : "Edit", symbol: editing ? "checkmark" : "pencil")
            }
            .buttonStyle(ChartHeaderKey(p: p, charcoal: editing && dirty))
            .disabled(editing && !dirty)
            .opacity(editing && !dirty ? 0.45 : 1)
            .accessibilityIdentifier(editing ? "save-chart" : "edit-chart")
            .frame(width: 44, height: 44)
        }
        .frame(minHeight: 48).editorHeaderSwipe(exitChart)
    }

    private var displayButton: some View {
        Button { displayOpen.toggle() } label: {
            if displayOpen {
                Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold))
            } else {
                Canvas { context, size in
                    for (x, step): (CGFloat, CGFloat) in [(2, -3), (8, 3)] {
                        var rail = Path()
                        rail.move(to: CGPoint(x: x, y: 1))
                        rail.addLine(to: CGPoint(x: x, y: 15))
                        context.stroke(rail, with: .foreground, style: StrokeStyle(lineWidth: 1, lineCap: .round))
                        let thumb = CGRect(x: x - 1.85, y: 7 + step, width: 3.7, height: 2)
                        context.fill(Path(roundedRect: thumb, cornerRadius: 1), with: .foreground)
                    }
                }.frame(width: 10, height: 16)
            }
        }
        .buttonStyle(ChartNotchPressStyle(dark: p.dark, open: displayOpen))
        .accessibilityLabel("Chart display")
        .accessibilityValue(letters ? Text("Chord names") : Text("Nashville numbers"))
        .accessibilityAddTraits(displayOpen ? .isSelected : [])
        .accessibilityIdentifier("chart-notation")
    }

    private static let paperInset: CGFloat = 14
    private let panelPalette = InstrumentPalette(dark: true)
    @State private var confirmAll = false
    @State private var editsAllSongs = false
    private var scopedDisplay: ChartDisplayPreferences { display.scopedToAllSongs(editsAllSongs) }

    private func displayPanel(topBleed: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Chart display for").font(.caption).foregroundStyle(panelPalette.ink.opacity(0.8))
                Text(editsAllSongs ? L10n.text("All songs") : title)
                    .font(.title3.weight(.semibold)).lineLimit(2)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .padding(.trailing, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 21).padding(.trailing, 14)
            .padding(.top, 14 + topBleed).padding(.bottom, 10)
            .background {
                LinearGradient(colors: [Color(hex: 0x30322D), Color(hex: 0x393B35)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            }
            .overlay(alignment: .bottom) { Rectangle().fill(.white.opacity(0.12)).frame(height: 0.7) }
            displayOptions
                .padding(.leading, 21).padding(.trailing, 14).padding(.bottom, 21)
        }
        .font(.subheadline)
        .foregroundStyle(panelPalette.ink)
    }

    private var displayOptions: some View {
        VStack(alignment: .leading, spacing: 10) {
            displayGroup("Chord notation") {
                notationChoice(names: false)
                notationChoice(names: true)
            }
            if !letters, activeChart.minorNumberingApplies, let tonic = activeChart.tonic {
                displayGroup("Minor numbers") {
                    ForEach([true, false], id: \.self) { six in
                        displayChoice(SongChart.pitchLabel(tonic) + (six ? "m = 6m" : "m = 1m"),
                                      selected: activeChart.usesMinorSix == six, isDefault: six,
                                      id: six ? "chart-minor-six" : "chart-minor-one") {
                            editing = true
                            session.chart.sixBasedMinor = six
                            if songEditorNames == nil { UserDefaults.standard.set(six, forKey: ChartDisplayPreferences.minorNumbersDefault) }
                        }
                    }
                }
            }
            displayGroup("Chord size") {
                ForEach(ChartDisplayPreferences.Size.allCases, id: \.self) { size in
                    displayChoice(size.stepLabel, selected: display.chordSize == size, isDefault: size == .m,
                                  id: "chart-size-\(size.label)") { scopedDisplay.chordSize = size }
                }
            }
            displayGroup("Bars per line") {
                ForEach([0, 2, 4], id: \.self) { count in
                    displayChoice(count == 0 ? L10n.text("Fit width") : String(count),
                                  selected: display.barsPerLine == count, isDefault: count == 0,
                                  id: "chart-bars-\(count)") { scopedDisplay.barsPerLine = count }
                }
            }
            displayGroup("Barlines") {
                ForEach([false, true], id: \.self) { visible in
                    displayChoice(L10n.text(visible ? "On" : "Off"), selected: display.barlines == visible,
                                  isDefault: !visible, id: visible ? "chart-barlines-on" : "chart-barlines-off") {
                        scopedDisplay.barlines = visible
                    }
                }
            }
            panelRule
            displayGroup("Scope") {
                displayChoice(L10n.text("This song"), selected: !editsAllSongs, isDefault: true, id: "chart-scope-song") {
                    editsAllSongs = false
                    confirmAll = false
                }
                displayChoice(L10n.text("All songs"), selected: editsAllSongs, id: "chart-scope-all") {
                    if !editsAllSongs { confirmAll = true }
                }
            }
            if confirmAll {
                Text("Apply these settings to all songs?").font(.footnote.weight(.medium))
                HStack {
                    Button { confirmAll = false } label: {
                        Text("Cancel").frame(maxWidth: .infinity, minHeight: 38)
                    }.buttonStyle(ChartKeyStyle(p: InstrumentPalette(dark: false)))
                        .accessibilityIdentifier("chart-display-cancel-all")
                    Button {
                        display.applyToAll(names: letters)
                        editsAllSongs = true
                        confirmAll = false
                    } label: { Text("Apply").frame(maxWidth: .infinity, minHeight: 38) }
                    .buttonStyle(ChartKeyStyle(p: InstrumentPalette(dark: false), sectionKey: true))
                }
            }
        }
    }

    private func displayGroup<Options: View>(_ label: LocalizedStringKey,
                                              @ViewBuilder options: () -> Options) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.subheadline.weight(.medium))
            HStack(spacing: 3) { options() }
                .padding(3).background { HardwareKeySurface(p: p, radius: 12, pressed: true) }
        }
    }

    private func displayChoice(_ label: String, selected: Bool, isDefault: Bool = false, id: String,
                               action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(verbatim: label).lineLimit(1).minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity, minHeight: 32)
        }
        .buttonStyle(InstrumentSelectionButtonStyle(p: p, selected: selected))
        .accessibilityLabel(isDefault ? Text(verbatim: label) + Text(", ") + Text("Default") : Text(verbatim: label))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(id)
    }

    private var panelRule: some View {
        Rectangle().fill(.white.opacity(0.19)).frame(height: 0.7)
    }

    private func rememberNotation(_ names: Bool) {
        if songEditorNames == nil || editsAllSongs { scopedDisplay.setNames(names) }
    }

    private func notationChoice(names: Bool) -> some View {
        var example = editing ? activeChart : displayedChart.usingKey(displayedChart.songKey, shapes: showsShapes)
        let needsKey = example.tonic == nil
        if needsKey { example.tonic = 0 }
        let phrase = example.minorNumberingApplies ? ["1m", "b6", "b3", "5"] : ["1", "6m", "4", "5"]
        let progression = phrase.map { example.display($0, letters: names) }.joined(separator: "  ")
        return Button {
            if names && needsKey {
                wantsLetters = true
                openKey(.song)
            } else {
                letters = names
                rememberNotation(names)
            }
        } label: {
            Text(verbatim: progression)
                .font(.subheadline.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: 32)
        }
        .buttonStyle(InstrumentSelectionButtonStyle(p: p, selected: letters == names))
        .accessibilityLabel(Text("\(L10n.text(names ? "Chord names" : "Nashville numbers")) \(progression)") + (names ? Text("") : Text(", ") + Text("Default")))
        .accessibilityAddTraits(letters == names ? .isSelected : [])
        .accessibilityIdentifier(names ? "chart-notation-names" : "chart-notation-numbers")
    }

    private func keyboard(keys: [String], lights: [String]) -> some View {
        GeometryReader { bounds in
            let gap: CGFloat = 10
            let rim: CGFloat = 2
            let inset = min(14, max(5, (bounds.size.width - 8 * 44 - gap) / 2))
            let keyWidth = (bounds.size.width - 2 * inset - gap) / 8
            let deckWidth = 7 * keyWidth
            let sectionKeyWidth = 1.85 * keyWidth
            let durationSlotWidth = 5 * keyWidth - sectionKeyWidth - 2 * gap
            VStack(spacing: 8) {
                HStack(spacing: gap) {
                    HStack(spacing: 0) { degreeKeys(keys, recommendations: lights) }.frame(width: deckWidth)
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("chart-editor")) } action: {
                            degreeRowFrame = $0
                        }
                    Button {
                        if draftSection != nil { dismissSectionDraft() } else { session.remove() }
                    } label: {
                        Image(systemName: "delete.left").frame(width: keyWidth, height: 44)
                    }
                    .buttonStyle(ChartKeyStyle(p: p, darkKey: true))
                    .accessibilityLabel(draftSection != nil || section?.isTitleOnly == true ? Text("Delete section") : Text("Delete chord"))
                    .contextMenu {
                        if draftSection != nil {
                            Button("Cancel", action: dismissSectionDraft)
                        } else {
                            Button("Delete section", role: .destructive) { deleteConfirmation = true }
                        }
                    }
                    .disabled(draftSection == nil && section?.chords.isEmpty != false && section?.isTitleOnly != true)
                    .accessibilityIdentifier("chart-backspace")
                }
                HStack(spacing: gap) {
                    ChartAddSectionButton(p: p, keyWidth: sectionKeyWidth, action: toggleSectionPicker)
                        .accessibilityIdentifier("chart-add-section")
                        .contextMenu {
                            Button("Sections") {
                                clearSelection()
                                pane = .moreSections
                            }
                        }
                    HStack(spacing: 0) {
                        if [firstDurationBars, secondDurationBars].contains(where: { session.duration == $0 * Double(activeBeats) }) {
                            durationKey(bars: firstDurationBars, id: "half")
                        } else {
                            extraDurationKey
                        }
                        durationKey(bars: secondDurationBars, id: "full")
                    }
                    .background { Color.clear.insetPanel(p, radius: 10).frame(height: 40) }
                    .frame(width: durationSlotWidth)
                    Button {
                        let selected = section?.chords.first { $0.id == session.selectedChord }?.symbol
                        let last = selected ?? lastEnteredSymbol ?? section?.chords.last?.symbol ?? keys[0]
                        openVariants(String(last.prefix { $0 != "/" }))
                    } label: {
                        Text(L10n.text("Chord")).font(InstrumentType.value(14))
                            .frame(maxWidth: .infinity, minHeight: 48).contentShape(Rectangle())
                    }
                    .buttonStyle(ChordSegmentPressStyle(p: p)).frame(width: 2 * keyWidth)
                    .accessibilityLabel(Text(L10n.text("More chords")))
                    .accessibilityIdentifier("chart-other")
                    .contextMenu {
                        Menu("Set shortcut") {
                            let keys = activeChart.songKeyboardChords
                            ForEach(keys.indices, id: \.self) { slot in
                                Button(chordName(keys[slot])) { pane = .shortcut(slot + 1) }
                            }
                        }
                    }
                    Button {
                        confirmSectionDraft()
                        session.pressReturn(beatsPerBar: beats)
                    } label: {
                        Image(systemName: session.selectedChord == nil ? "return" : "arrow.right").frame(width: keyWidth, height: 44)
                    }
                    .buttonStyle(ChartKeyStyle(p: p, darkKey: true))
                    .accessibilityLabel(Text(session.selectedChord == nil ? "New line" : "Next chord")).accessibilityIdentifier("chart-newline")
                    .contextMenu {
                        if session.selectedChord != nil {
                            Button("New line") { session.newLine(beatsPerBar: beats) }
                        }
                        if timingSection != nil {
                            Button("Tempo and meter", action: openSectionTiming)
                        }
                        Button("Sections") { clearSelection(); pane = .moreSections }
                    }
                }
            }
            .background(alignment: .leading) {
                let outline = ChordKeyboardDeck(footWidth: 2 * keyWidth + 2 * rim, shoulder: 48 + 2 * rim)
                outline
                    .fill(skin == .sculpted ? p.top : p.well)
                    .overlay { outline.stroke(p.edge.opacity(skin == .sculpted ? 0.36 : 0), lineWidth: 0.6) }
                    .shadow(color: .black.opacity(skin == .sculpted ? 0.14 : 0), radius: 1.5, y: 1)
                    .padding(-rim)
                    .frame(width: deckWidth)
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
            .padding(.horizontal, inset)
            .padding(.vertical, 6)
        }.frame(height: 48 + 8 + 48 + 12)
    }

    private func durationKey(bars: Double, id: String) -> some View {
        let value = bars * Double(activeBeats)
        let selected = session.duration == value
        return Button { chooseDuration(value) } label: {
            Text(barLabel(bars)).font(InstrumentType.value(14))
                .lineLimit(1).minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(InstrumentSelectionButtonStyle(p: p, selected: selected, capHeight: 36))
        .accessibilityLabel(bars == 0.5 ? Text("Half bar") : bars == 1 ? Text("Full bar") : Text(barLabel(bars)))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("chart-duration-" + id)
        .contextMenu { durationMenu(first: id == "half") }
        .accessibilityAction(named: Text(L10n.text("Other duration"))) { pane = .duration }
    }

    private var extraDurationKey: some View {
        Button { pane = .duration } label: {
            Text(durationLabel).font(InstrumentType.value(14))
                .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(InstrumentSelectionButtonStyle(p: p, selected: true, capHeight: 36))
        .accessibilityLabel("Other duration")
        .accessibilityValue(durationLabel)
        .accessibilityIdentifier("chart-duration-custom")
        .contextMenu { durationMenu(first: true) }
    }
    private func barLabel(_ bars: Double) -> String {
        switch bars {
        case 0.25: L10n.text("¼ bar")
        case 0.5: L10n.text("½ bar")
        case 1: L10n.text("1 bar")
        default: L10n.text("2 bars")
        }
    }
    @ViewBuilder private func durationMenu(first: Bool) -> some View {
        Button(L10n.text("Other duration")) { pane = .duration }
            .accessibilityIdentifier("chart-duration-options")
        Menu("Set shortcut") {
            ForEach([0.25, 0.5, 1.0, 2.0], id: \.self) { bars in
                Button(barLabel(bars)) {
                    if first {
                        if secondDurationBars == bars { secondDurationBars = firstDurationBars }
                        firstDurationBars = bars
                    } else {
                        if firstDurationBars == bars { firstDurationBars = secondDurationBars }
                        secondDurationBars = bars
                    }
                    chooseDuration(Double(activeBeats) * bars)
                }
            }
        }
    }
    private var durationLabel: String {
        if session.duration == Double(activeBeats) { return L10n.text("1 bar") }
        if session.duration == Double(activeBeats) / 2 { return L10n.text("½ bar") }
        if session.duration == Double(activeBeats) * 2 { return L10n.text("2 bars") }
        return session.duration.map { L10n.format("%@ beats", $0.formatted()) } ?? L10n.text("Untimed")
    }
    private func chooseDuration(_ value: Double?) {
        confirmSectionDraft()
        if let value, let selected = section?.chords.first(where: { $0.id == session.selectedChord }),
           selected.beats == value * 2, value == Double(activeBeats) / 2 {
            session.splitSelected()
        } else {
            session.setDuration(value)
        }
    }
    private func clearSelection() {
        session.selectedChord = nil
        session.splitNextChord = nil
    }
    private var suggestedSections: [String] {
        session.chart.sectionRecommendations(after: session.sectionID) { L10n.text($0) }
    }
    private func toggleSectionPicker() {
        editing = true
        clearSelection()
        if draftSection != nil { pickingSection.toggle() }
        else {
            if activeBeats != beats { session.duration = Double(beats) }
            draftSection = L10n.text(suggestedSections.first ?? "Verse")
        }
    }
    private func dismissSectionDraft() {
        draftSection = nil
        pickingSection = false
    }
    private func confirmSectionDraft() {
        guard let draftSection else { return }
        session.addSection(draftSection)
        dismissSectionDraft()
    }
    private func chooseSection(_ name: String) {
        draftSection = name
        pickingSection = false
    }
    private func draftSectionView(_ name: String, reuse: SongChartDraft.SectionCompletion?) -> some View {
        let preview = session.availableSectionName(name)
        return VStack(alignment: .leading, spacing: 4) {
            Button { pickingSection.toggle() } label: {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(preview).font(InstrumentType.value(23)).fixedSize(horizontal: false, vertical: true)
                    Image(systemName: pickingSection ? "chevron.up" : "chevron.down")
                        .font(.system(size: 12, weight: .medium))
                }
                .padding(.bottom, 4)
                .overlay(alignment: .bottom) {
                    GeometryReader { geometry in
                        Path { path in
                            path.move(to: .zero)
                            path.addLine(to: CGPoint(x: geometry.size.width, y: 0))
                        }.stroke(style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                    }.frame(height: 1)
                }
                .frame(minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }.accessibilityLabel(preview).accessibilityIdentifier("chart-draft-section")
            if pickingSection {
                let choices = Array(suggestedSections.filter { L10n.text($0) != name }.prefix(2))
                ChartFlowLayout(spacing: 6) {
                    ForEach(Array(choices.enumerated()), id: \.element) { rank, choice in
                        Button { chooseSection(L10n.text(choice)) } label: {
                            Text(L10n.text(choice)).font(InstrumentType.value(16))
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.horizontal, 12).frame(minWidth: 44, minHeight: 36)
                                .background { sectionChip }
                                .overlay { ChartRecommendationCorners(rank: rank, p: p) }
                                .frame(minHeight: 44).contentShape(Rectangle())
                        }.accessibilityValue(L10n.format("Suggestion %d", rank + 1))
                            .accessibilityIdentifier("chart-section-add-\(choice)")
                    }
                    Button { pane = .moreSections } label: {
                        Image(systemName: "plus").font(.system(size: 14, weight: .semibold))
                            .frame(width: 36, height: 36).background { sectionChip }
                            .frame(width: 44, height: 44).contentShape(Rectangle())
                    }.accessibilityLabel("More").accessibilityIdentifier("chart-section-more")
                }
                menuAction("Tempo and meter", action: openSectionTiming).accessibilityIdentifier("chart-draft-section-timing")
            } else if let reuse {
                sectionSuggestion(reuse)
            } else {
                Rectangle().fill(ink).frame(width: 2, height: 25).frame(height: 44)
                    .accessibilityHidden(true)
            }
        }.foregroundStyle(SongPaper.sectionInk(p.dark))
    }
    private func sectionSuggestion(_ reuse: SongChartDraft.SectionCompletion) -> some View {
        let count = L10n.bars(reuse.barCount).localizedLowercase
        let label = reuse.offset == 0 ? L10n.format("Fill %@ · %@", reuse.source.name, count) : L10n.format("Fill remaining %@", count)
        func accept(oneRow: Bool) {
            completedDraftName = draftSection
            session.acceptSection(reuse, draftName: draftSection, beats: beats, oneRow: oneRow)
            dismissSectionDraft()
            completedChart = session.chart
        }
        return Button { accept(oneRow: false) } label: {
                VStack(alignment: .leading, spacing: 3) {
                    let symbols = reuse.preview.prefix(min(display.columnCount, 4)).map { activeChart.display($0, letters: letters) }
                    ViewThatFits(in: .horizontal) {
                        ForEach((1...max(1, symbols.count)).reversed(), id: \.self) { count in
                            HStack(spacing: 12) {
                                ForEach(symbols.prefix(count).indices, id: \.self) { i in
                                    let size = 31 * display.chordScale
                                    SongChordInk(symbol: symbols[i], size: size)
                                        .frame(width: count == 1 ? nil : max(58, SongChordInk.nominalWidth(symbols[i], at: size * 1.1) + 8),
                                               height: 44, alignment: .leading)
                                }
                            }.fixedSize(horizontal: true, vertical: false)
                        }
                    }
                }.foregroundStyle(ink.opacity(p.dark ? 0.58 : 0.53))
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel(label).accessibilityIdentifier("chart-fill-section")
            .contextMenu {
                if reuse.firstRowEnd < reuse.source.chords.count {
                    Button("Insert one line") { accept(oneRow: true) }.accessibilityIdentifier("chart-fill-line")
                }
                if draftSection == nil, let sectionID = session.sectionID {
                    Button("Key from here") { openKey(.end(sectionID)) }
                }
            }
    }

    private var sectionChip: some View {
        let accent = SongPaper.sectionInk(p.dark)
        return RoundedRectangle(cornerRadius: 7)
            .fill(accent.opacity(p.dark ? 0.16 : 0.10))
            .overlay {
                RoundedRectangle(cornerRadius: 7).strokeBorder(accent.opacity(p.dark ? 0.32 : 0.21), lineWidth: 1)
            }
    }
    @State private var recommendationStart = Date.now

    private func degreeKeys(_ keys: [String], recommendations: [String]) -> some View {
        let active = activeChart
        let slots = !letters && active.usesMinorSix ? [2,3,4,5,6,0,1] : Array(keys.indices)
        return ForEach(slots, id: \.self) { index in
            let symbol = keys[index]
            RecommendedChordKey(title: active.display(symbol, letters: letters),
                                rank: session.selectedChord == nil ? recommendations.firstIndex(of: symbol) : nil,
                                p: p, recommendationStart: recommendationStart, canAnimate: pane == nil, reduceMotion: reduceMotion) { insert(symbol, keepingShortcut: symbol) }
                .accessibilityIdentifier("chart-key-\(symbol)")
                .highPriorityGesture(variantSwipe(for: symbol))
                .accessibilityHint("Tap a chord or slide up for variations.")
                .accessibilityAction(named: Text("Chord variations")) { openVariants(symbol) }
                .contextMenu {
                    if let degree = SongChart.rootDegree(symbol) {
                        let variants = active.variants(for: degree, shortcut: symbol)
                        ForEach(variants, id: \.self) { variant in
                            Button(chordName(variant)) { insert(variant) }
                                .accessibilityIdentifier("chart-variant-\(variant)")
                        }
                        Button("Other chord") { prepareChord(symbol) }
                        Button("Set shortcut") { pane = .shortcut(degree) }
                            .accessibilityIdentifier("chart-set-shortcut-\(degree)")
                    }
                }
        }
        .onAppear { recommendationStart = .now }
        .onChange(of: recommendations) { recommendationStart = .now }
        .onChange(of: pane) { if pane == nil { recommendationStart = .now } }
        .onChange(of: session.selectedChord) { if session.selectedChord == nil { recommendationStart = .now } }
    }
    private struct VariantDrawer {
        let seed: String
        let degree: Int
        let screenSlot: Int
        let options: [String?] // nil opens the full builder
    }

    private func openVariants(_ seed: String) {
        guard let degree = SongChart.rootDegree(seed), degreeRowFrame.width > 0 else { return }
        var choices = activeChart.drawerVariants(for: seed).map(Optional.some)
        choices.append(nil)
        // Keep the most useful variation directly above the finger, including
        // near the ends of the keyboard where the palette must grow inward.
        let total = CGFloat(choices.count)
        let width = min(degreeRowFrame.width / total, 69)
        let screenSlot = !letters && activeChart.usesMinorSix ? (degree + 4) % 7 : degree - 1
        let center = degreeRowFrame.width * (CGFloat(screenSlot) + 0.5) / 7
        let left = min(max(0, center - width * total / 2), degreeRowFrame.width - width * total)
        let anchor = min(choices.count - 1, max(0, Int((center - left) / width)))
        let positions = choices.indices.sorted { abs($0 - anchor) == abs($1 - anchor) ? $0 < $1 : abs($0 - anchor) < abs($1 - anchor) }
        var ordered = choices
        for (option, index) in zip(choices, positions) { ordered[index] = option }
        variantDrawer = VariantDrawer(seed: seed, degree: degree, screenSlot: screenSlot, options: ordered)
        hoveredVariant = nil
    }

    private func trayFrame(_ drawer: VariantDrawer) -> CGRect {
        let width = min(degreeRowFrame.width, CGFloat(drawer.options.count) * 69)
        let center = degreeRowFrame.minX + degreeRowFrame.width * (CGFloat(drawer.screenSlot) + 0.5) / 7
        return CGRect(x: min(max(degreeRowFrame.minX, center - width / 2), degreeRowFrame.maxX - width),
                      y: degreeRowFrame.minY - 54, width: width, height: 50)
    }

    private func closeVariants() { variantDrawer = nil; hoveredVariant = nil }

    private func chooseVariant(_ drawer: VariantDrawer, index: Int) {
        closeVariants()
        if let symbol = drawer.options[index] {
            insert(symbol, keepingShortcut: activeChart.songKeyboardChords[drawer.degree - 1])
        } else { prepareChord(drawer.seed) }
    }

    private func variantSwipe(for symbol: String) -> some Gesture {
        DragGesture(minimumDistance: 12, coordinateSpace: .named("chart-editor"))
            .onChanged { value in
                if variantDrawer == nil {
                    guard value.translation.height < -10, -value.translation.height > abs(value.translation.width) else { return }
                    openVariants(symbol)
                }
                guard let drawer = variantDrawer else { return }
                let frame = trayFrame(drawer)
                hoveredVariant = frame.contains(value.location) ? min(drawer.options.count - 1, Int((value.location.x - frame.minX) / frame.width * CGFloat(drawer.options.count))) : nil
            }
            .onEnded { value in
                guard let drawer = variantDrawer else { return }
                let frame = trayFrame(drawer)
                if frame.contains(value.location) {
                    let index = min(drawer.options.count - 1, Int((value.location.x - frame.minX) / frame.width * CGFloat(drawer.options.count)))
                    chooseVariant(drawer, index: index)
                } else if value.location.y < frame.minY || !(degreeRowFrame.minX...degreeRowFrame.maxX).contains(value.location.x) || value.translation.height > -10 {
                    closeVariants()
                } else { hoveredVariant = nil }
            }
    }

    private func variantTray(_ drawer: VariantDrawer) -> some View {
        let frame = trayFrame(drawer)
        return HStack(spacing: 0) {
            ForEach(drawer.options.indices, id: \.self) { index in
                let symbol = drawer.options[index]
                Button { chooseVariant(drawer, index: index) } label: {
                    Group {
                        if let symbol {
                            SongChordInk(symbol: activeChart.display(symbol, letters: letters), size: 18)
                                .minimumScaleFactor(0.65)
                        } else { Image(systemName: "ellipsis") }
                    }.lineLimit(1).frame(maxWidth: .infinity, minHeight: 44)
                }.buttonStyle(ChartKeyStyle(p: p, darkKey: hoveredVariant == index))
                    .padding(.horizontal, 2)
                    .accessibilityLabel(symbol.map(chordName) ?? L10n.text("Other chord"))
                    .accessibilityIdentifier(symbol.map { "chart-drawer-" + $0 } ?? "chart-drawer-builder")
            }
        }.padding(.vertical, 3).frame(width: frame.width, height: frame.height)
            .background { RoundedRectangle(cornerRadius: 10).fill(p.top).shadow(color: .black.opacity(0.18), radius: 3, y: 2) }
            .position(x: frame.midX, y: frame.midY)
    }

    private func chordName(_ symbol: String) -> String {
        activeChart.display(symbol, letters: letters)
            .replacingOccurrences(of: "b", with: "♭")
            .replacingOccurrences(of: "#", with: "♯")
    }
    private func insert(_ symbol: String, keepingShortcut: String? = nil) {
        confirmSectionDraft()
        session.insert(symbol, defaultSection: L10n.text("Verse"), keepingShortcut: keepingShortcut)
        lastEnteredSymbol = symbol
        recommendationStart = .now
    }
    private func selectSection(_ id: UUID) {
        let previousBeats = activeBeats
        dismissSectionDraft(); editing = true; session.sectionID = id; session.selectedChord = nil; session.splitNextChord = nil
        if previousBeats != activeBeats { session.duration = Double(activeBeats) }
        pane = .sectionMenu
    }
    private func selectChord(_ section: UUID, _ chord: UUID) {
        if session.selectedChord == chord { clearSelection(); return }
        dismissSectionDraft(); editing = true; session.sectionID = section; session.selectedChord = chord; session.splitNextChord = nil
        if let index = session.index, let value = session.chart.sections[index].chords.first(where: { $0.id == chord }) { session.duration = value.beats }
    }
    private func prepareChord(_ symbol: String? = nil) {
        let selected = section?.chords.first { $0.id == session.selectedChord }?.symbol
        let seed = symbol ?? selected ?? "1"
        loadComposer(seed)
        entry = activeChart.display(seed, letters: letters)
        paneInitialText = entry
        invalidChord = false
        expandedChordOptions = false
        textFocused = false
        chordDetent = Self.compactChordDetent
        pane = .chord
    }

    private func loadComposer(_ symbol: String) {
        let written = letters ? symbol : activeChart.display(symbol, letters: false)
        let parts = written.split(separator: "/", maxSplits: 1).map(String.init)
        var head = parts.first ?? "1"
        chordAccidental = ["b", "#"].contains(String(head.prefix(1))) ? String(head.removeFirst()) : ""
        chordRoot = head.isEmpty ? "1" : String(head.removeFirst())
        chordQuality = head
        chordBass = parts.count > 1 ? parts[1] : ""
    }
    private func parseComposer(_ text: String) -> String? {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let symbol = activeChart.parse(clean, letters: false) { return symbol }
        let notes = clean.split(separator: "/", omittingEmptySubsequences: false).map { part in
            part.prefix(1).uppercased() + part.dropFirst()
        }
        return activeChart.parse(notes.joined(separator: "/"), letters: true)
    }

    private var typedChord: Binding<String> {
        Binding(get: { entry }, set: { text in
            entry = text
            invalidChord = false
            if let symbol = parseComposer(text) { loadComposer(symbol) }
        })
    }

    private func composerLabel(_ assembled: String) -> String {
        letters ? activeChart.display(assembled, letters: true) : assembled
    }

    private func updateComposer() {
        let symbol = chordAccidental + chordRoot + chordQuality + (chordBass.isEmpty ? "" : "/" + chordBass)
        entry = composerLabel(symbol); invalidChord = false
    }
    private func textPanel(_ destination: Pane, value: String) { paneInitialText = value; entry = value; textFocused = false; pane = destination }
    @ViewBuilder private func panel(_ selectedPane: Pane) -> some View {
        let changed: Bool = switch selectedPane {
        case .key: pendingKey != session.chart.key(at: keyLocation) || pendingCapo != session.chart.capoFret
        case .lyrics, .chord: entry != paneInitialText
        case .custom, .rename: entry.trimmingCharacters(in: .whitespacesAndNewlines) != paneInitialText
        default: false
        }
        let exit = { if changed { paneDiscard = true } else { pane = nil } }
        VStack(alignment: .leading, spacing: 12) {
            if selectedPane == .key {
                SheetActionHeader(title: L10n.text(keyLocation == .song ? "Key" : "Key from here"),
                                  titleID: "chart-key-title") {
                    Button(action: exit) { ActionIconLabel.cancel }
                        .buttonStyle(HardwareButtonStyle(p: p))
                        .accessibilityIdentifier("chart-key-cancel")
                } trailing: {
                    Button { commitKey(pendingKey) } label: { ActionIconLabel.done }
                        .buttonStyle(HardwareButtonStyle(p: p, charcoal: true))
                        .disabled(pendingKey == nil).opacity(pendingKey == nil ? 0.45 : 1)
                        .accessibilityIdentifier("chart-key-done")
                }.editorHeaderSwipe(exit)
            } else {
                SheetActionHeader(title: selectedPane == .sectionMenu ? section?.name ?? "" : L10n.text(selectedPane.title)) {
                    Button(action: exit) { ActionIconLabel(title: "Close", symbol: "xmark") }
                        .buttonStyle(HardwareButtonStyle(p: p))
                } trailing: {
                    switch selectedPane {
                    case .custom, .rename:
                        Button { finishName(selectedPane) } label: { ActionIconLabel.done }
                            .buttonStyle(HardwareButtonStyle(p: p, charcoal: true))
                            .disabled(!changed || entry.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            .accessibilityIdentifier("chart-section-name-done")
                    case .lyrics:
                        Button { session.setLyrics(entry); pane = nil } label: { ActionIconLabel.done }
                            .disabled(!changed).opacity(changed ? 1 : 0.45)
                            .buttonStyle(HardwareButtonStyle(p: p, charcoal: true))
                    case .chord:
                        Button(action: applyChord) { ActionIconLabel.done }
                            .buttonStyle(HardwareButtonStyle(p: p, charcoal: true))
                            .accessibilityIdentifier("chart-apply-chord")
                    default: EmptyView()
                    }
                }.editorHeaderSwipe(exit)
            }
            ScrollView {
                panelContent(selectedPane)
            }.scrollBounceBehavior(.basedOnSize).scrollDismissesKeyboard(.interactively)
                .accessibilityIdentifier(selectedPane == .moreSections ? "chart-section-options" : "chart-panel-scroll")
            if selectedPane == .moreSections {
                Button {
                    textPanel(.custom, value: "")
                } label: {
                    Label("Custom name", systemImage: "plus").font(InstrumentType.value(18))
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .contentShape(Rectangle())
                }
                .buttonStyle(ChartKeyStyle(p: p, sectionKey: true))
                .accessibilityIdentifier("chart-section-custom")

            }
        }.padding(22).foregroundStyle(ink).discardAlert($paneDiscard) { pane = nil }
            .protectDraftSheet(changed) { pane = nil }
            .task(id: selectedPane) {
                if [.custom, .rename, .lyrics].contains(selectedPane) { textFocused = true }
            }
    }
    @ViewBuilder private func panelContent(_ selectedPane: Pane) -> some View {
        switch selectedPane {
        case .moreSections:
            VStack(alignment: .leading, spacing: 0) {
                ForEach(SongChart.sectionNames, id: \.self) { name in
                    let label = L10n.text(name)
                    Button {
                        chooseSection(label)
                        pane = nil
                    } label: {
                        HStack {
                            Text(label).font(InstrumentType.value(19))
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer()
                            if label == draftSection {
                                Image(systemName: "checkmark").font(.system(size: 15, weight: .semibold))
                            }
                        }
                        .padding(.vertical, 6).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("chart-section-list-\(name)")
                    .accessibilityAddTraits(label == draftSection ? .isSelected : [])
                    Divider()
                }
            }.foregroundStyle(SongPaper.sectionInk(p.dark))
        case .sectionMenu:
            VStack(alignment: .leading, spacing: 5) {
                menuAction("Tempo and meter", action: openSectionTiming)
                    .accessibilityIdentifier("chart-section-timing")
                menuAction("Key") {
                    guard let section else { return }
                    if section.tonic != nil { openKey(.section(section.id)) }
                    else if let first = section.chords.first { openKey(.chord(section.id, first.id)) }
                    else { openKey(.end(section.id)) }
                }
                menuAction("Lyrics") { textPanel(.lyrics, value: section?.lyrics ?? "") }
                menuAction("Rename") { textPanel(.rename, value: section?.name ?? "") }
                menuAction("Duplicate section") { session.duplicateSection(); pane = nil }
                if let index = session.index, index > 0 { menuAction("Move up") { session.moveSection(by: -1); pane = nil } }
                if let index = session.index, index < session.chart.sections.count - 1 { menuAction("Move down") { session.moveSection(by: 1); pane = nil } }
                Button("Delete section", role: .destructive) { pane = nil; deleteConfirmation = true }
                    .frame(minHeight: 44).foregroundStyle(.red)
            }
        case .sectionTiming:
            EmptyView() // Owns its draft and header in the presenting sheet.
        case .key:
            keyPanel
        case .shortcut(let degree):
            let current = activeChart.songKeyboardChords[degree - 1]
            let pinnable = (activeChart.rememberedKeys?[String(degree)] == nil ? [current] : [])
                + activeChart.variants(for: degree, shortcut: current)
            VStack(spacing: 6) {
                ForEach(pinnable, id: \.self) { variant in
                    Button {
                        session.pinShortcut(variant)
                        pane = nil
                    } label: {
                        SongChordInk(symbol: activeChart.display(variant, letters: letters), size: 24)
                            .frame(maxWidth: .infinity, minHeight: 48)
                    }
                    .buttonStyle(HardwareButtonStyle(p: p, radius: 8))
                    .accessibilityLabel(chordName(variant))
                    .accessibilityIdentifier("chart-pin-\(variant)")
                }
                if session.chart.rememberedKeys?[String(degree)] != nil {
                    menuAction("Reset shortcut") {
                        session.resetShortcut(degree)
                        pane = nil
                    }
                }
            }
        case .duration:
            Text("Applies to the selected chord, or the next chords you enter.").font(.subheadline).foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(Array(Set(durations + [Double(activeBeats) / 2, Double(activeBeats) * 2])).sorted(), id: \.self) { value in
                    Button { chooseDuration(value); pane = nil } label: {
                        Text(L10n.format("%@ beats", value.formatted())).frame(maxWidth: .infinity, minHeight: 48)
                    }.buttonStyle(HardwareButtonStyle(p: p))
                        .accessibilityIdentifier("chart-duration-\(value.formatted())")
                }
            }
            menuAction("Untimed") { chooseDuration(nil); pane = nil }.accessibilityIdentifier("chart-duration-untimed")
            if session.selectedChord != nil {
                menuAction("Split in half") { session.splitSelected(); pane = nil }
                    .disabled(!session.canSplit).accessibilityIdentifier("chart-split")
            }
            if let row = session.selectedRow(beatsPerBar: beats), session.canRepeatRow(row, beatsPerBar: beats) {
                menuAction(section?.rowRepeats?[String(row)] == 2 ? "Remove ×2" : "Row ×2") {
                    session.toggleRowRepeat(row, beatsPerBar: beats)
                    pane = nil
                }.accessibilityIdentifier("chart-repeat-row")
            }
        case .lyrics:
            TextEditor(text: $entry).font(.body).scrollContentBackground(.hidden).frame(minHeight: 180)
                .focused($textFocused).accessibilityLabel("Lyrics").accessibilityIdentifier("chart-lyrics")
        case .custom, .rename:
            TextField(L10n.text("Section name"), text: $entry).font(.title2).focused($textFocused)
                .padding(12).insetPanel(p, radius: 8)
                .submitLabel(.done).onSubmit { finishName(selectedPane) }.accessibilityIdentifier("chart-section-name")
        case .chord:
            VStack(alignment: .leading, spacing: 12) {
                ChartChordInput(text: typedChord, showsNames: letters, palette: p, submit: applyChord) {
                    chordDetent = .large
                }
                if invalidChord {
                    let needsKey = activeChart.tonic == nil && entry.trimmingCharacters(in: .whitespaces).first?.isLetter == true
                    Text(L10n.text(needsKey ? "Set a key to enter chord names." : "Check the chord symbol."))
                        .font(.footnote).foregroundStyle(.red)
                }
                chipRow((1...7).map(String.init), id: "root", selected: chordRoot, render: { composerLabel($0) }) {
                    chordRoot = $0; updateComposer()
                }
                chipRow(["", "m", "7", "m7"], id: "quality", columns: 4, selected: chordQuality,
                        render: { composerLabel(chordAccidental + chordRoot + $0) }) {
                    chordQuality = $0; updateComposer()
                }
                Button {
                    expandedChordOptions.toggle()
                } label: {
                    HStack {
                        Text("Bass & extensions")
                        Spacer()
                        Image(systemName: expandedChordOptions ? "chevron.up" : "chevron.down")
                    }.frame(minHeight: 44).contentShape(Rectangle())
                }.accessibilityIdentifier("chart-builder-options")
                if expandedChordOptions {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Root").frame(maxWidth: .infinity, alignment: .leading)
                            accidentalPicker(chordAccidental, id: "root-accidental") { chordAccidental = $0; updateComposer() }
                        }
                        HStack {
                            Text("Quality").frame(maxWidth: .infinity, alignment: .leading)
                            Menu(composerLabel(chordAccidental + chordRoot + chordQuality)) {
                                ForEach(["", "m", "7", "m7", "maj7", "m7b5", "dim", "aug", "sus2", "sus4", "7sus4", "6", "9", "add9", "m9", "7b9", "13", "m(maj7)"], id: \.self) { quality in
                                    Button(composerLabel(chordAccidental + chordRoot + quality)) { chordQuality = quality; updateComposer() }
                                }
                            }.accessibilityLabel("Quality")
                        }
                        Text("Bass note").font(.subheadline)
                        chipRow((1...7).map(String.init), id: "bass", selected: String(chordBass.suffix(1)), render: { composerLabel($0) }) {
                            chordBass = String(chordBass.suffix(1)) == $0 ? "" : $0; updateComposer()
                        }
                        if let bass = chordBass.last {
                            accidentalPicker(String(chordBass.dropLast()), id: "bass-accidental") { chordBass = $0 + String(bass); updateComposer() }
                        }
                    }.padding(.vertical, 8)
                }
            }
            let keys = Set(activeChart.songKeyboardChords)
            let remaining = activeChart.songChordSymbols.filter { !keys.contains($0) }
            if !remaining.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Chords in this song").font(.subheadline)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 74))], spacing: 8) {
                        ForEach(remaining, id: \.self) { symbol in
                            Button {
                                insert(symbol)
                                pane = nil
                            } label: {
                                SongChordInk(symbol: chordName(symbol), size: 20)
                                    .lineLimit(1).minimumScaleFactor(0.65)
                                    .frame(maxWidth: .infinity, minHeight: 44)
                            }
                            .buttonStyle(HardwareButtonStyle(p: p, radius: 8))
                            .accessibilityLabel(chordName(symbol))
                            .accessibilityIdentifier("chart-song-chord-\(symbol)")
                        }
                    }
                }
            }
        }
    }
    private func openKey(_ location: SongChart.KeyLocation) {
        let current = session.chart.key(at: location)
        keyLocation = location
        pendingTonic = current?.tonic
        pendingMode = current?.mode
        pendingCapo = session.chart.capoFret
        transposeChords = false
        pane = .key
    }

    private var supportsMode: Bool {
        if case .section = keyLocation { return false }
        return true
    }

    private var pendingKey: SongChart.KeyChange? {
        pendingTonic.map { .init(tonic: $0, mode: pendingMode) }
    }

    private var keyPreview: [(String, String)] {
        guard let pendingKey, pendingKey.tonic != session.chart.key(at: keyLocation)?.tonic else { return [] }
        var preview = session
        preview.setKey(pendingKey, at: keyLocation, transpose: true)
        let before = session.chart.keyMap.chords
        let after = preview.chart.keyMap.chords
        return Array(session.chart.sections.lazy.flatMap(\.chords).compactMap { chord -> (String, String)? in
            guard let old = before[chord.id], let new = after[chord.id], old.tonic != new.tonic else { return nil }
            return (session.chart.usingKey(old, shapes: showsShapes).display(chord.symbol, letters: true),
                    preview.chart.usingKey(new, shapes: showsShapes).display(chord.symbol, letters: true))
        }.prefix(3))
    }

    private var keyPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 8) {
                ForEach(SongChart.pitches.indices, id: \.self) { pitch in
                    Button { pendingTonic = pitch } label: {
                        Text(SongChart.pitchLabel(pitch)).font(.title2).frame(maxWidth: .infinity, minHeight: 48)
                    }
                    .buttonStyle(HardwareButtonStyle(p: p, charcoal: pendingTonic == pitch, radius: 8))
                    .accessibilityIdentifier("chart-tonic-\(pitch)")
                    .accessibilityAddTraits(pendingTonic == pitch ? .isSelected : [])
                }
            }
            if editing && supportsMode {
                Menu {
                    Button("Unspecified") { pendingMode = nil }
                    ForEach(SongChart.Mode.allCases, id: \.self) { mode in
                        Button(L10n.text(mode.rawValue)) { pendingMode = mode }
                            .accessibilityIdentifier("chart-mode-\(mode.rawValue)")
                    }
                } label: {
                    keySetting("Mode", value: L10n.text(pendingMode?.rawValue ?? "Unspecified"))
                }.accessibilityIdentifier("chart-mode")
            }
            if editing && keyLocation == .song {
                Menu {
                    ForEach(0...12, id: \.self) { fret in
                        Button(fret == 0 ? L10n.text("Off") : String(fret)) { pendingCapo = fret }
                            .accessibilityIdentifier("chart-capo-\(fret)")
                    }
                } label: {
                    keySetting("Capo", value: pendingCapo == 0 ? L10n.text("Off") : String(pendingCapo))
                }.accessibilityIdentifier("chart-capo-picker")
            }
            let preview = keyPreview
            if editing && !preview.isEmpty {
                Toggle("Transpose chords too", isOn: $transposeChords)
                    .accessibilityIdentifier("chart-transpose")
                if transposeChords {
                    Text(preview.map { $0.0 }.joined(separator: "  ") + "  →  " + preview.map { $0.1 }.joined(separator: "  "))
                        .font(InstrumentType.value(17)).accessibilityIdentifier("chart-transpose-preview")
                } else {
                    Text("Keep pitches and recalculate numbers.").font(.footnote).foregroundStyle(.secondary)
                }
            }
            if keyLocation != .song, session.chart.keyChange(at: keyLocation) != nil {
                menuAction("Remove key mark") { commitKey(nil) }
                    .foregroundStyle(SongPaper.sectionInk(p.dark))
            }
        }
    }

    private func openSectionTiming() {
        guard timingSection != nil else { return }
        pane = .sectionTiming
    }

    private func keySetting(_ title: String, value: String) -> some View {
        HStack {
            Text(L10n.text(title))
            Spacer()
            Text(value).foregroundStyle(.secondary)
            Image(systemName: "chevron.up.chevron.down").font(.caption)
        }.padding(.horizontal, 12).frame(minHeight: 44)
            .insetPanel(p, radius: 8)
    }

    private func commitKey(_ change: SongChart.KeyChange?) {
        if !editing {
            readingKey = change
            if wantsLetters { rememberNotation(true) }
            letters = true
            pane = nil
            return
        }
        let addsUnchangedMarker = session.chart.keyChange(at: keyLocation) == nil &&
            change == session.chart.key(at: keyLocation)
        if !addsUnchangedMarker {
            session.setKey(change, at: keyLocation, transpose: transposeChords && change != nil)
        }
        if keyLocation == .song, session.chart.capoFret != pendingCapo {
            let hadCapo = session.chart.capoFret > 0
            session.chart.capo = pendingCapo > 0 ? pendingCapo : nil
            if pendingCapo == 0 { showsShapes = false }
            if pendingCapo > 0, !hadCapo { showsShapes = true; letters = true }
        }
        if wantsLetters { letters = true; rememberNotation(true) }
        pane = nil
    }

    private func applyChord() {
        guard let parsed = parseComposer(entry) else {
            invalidChord = true
            return
        }
        insert(parsed)
        pane = nil
    }
    private func finishName(_ destination: Pane) {
        guard !entry.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        if destination == .rename { session.renameSection(entry) } else { chooseSection(entry.trimmingCharacters(in: .whitespacesAndNewlines)) }
        pane = nil
    }
    private func menuAction(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(L10n.text(title)).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading) }
    }
    private func accidentalPicker(_ selected: String, id: String, change: @escaping (String) -> Void) -> some View {
        chipRow(["b", "", "#"], id: id, columns: 3, selected: selected, render: {
            $0 == "b" ? "♭" : $0 == "#" ? "♯" : "♮"
        }, action: change)
    }
    private func chipRow(_ values: [String], id: String, columns: Int = 7, selected: String, render: @escaping (String) -> String, action: @escaping (String) -> Void) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: columns), spacing: 5) {
            ForEach(values, id: \.self) { value in
                Button { action(value) } label: { Text(render(value)).font(.system(size: 16)).lineLimit(1).minimumScaleFactor(0.65).frame(maxWidth: .infinity, minHeight: 44) }
                    .buttonStyle(HardwareButtonStyle(p: p, charcoal: value == selected, radius: 6))
                    .accessibilityAddTraits(value == selected ? .isSelected : [])
                    .accessibilityIdentifier("chart-builder-\(id)-\(value)")
            }
        }
    }
}

private struct ChartChordInput: View {
    @Binding var text: String
    let showsNames: Bool
    let palette: InstrumentPalette
    let submit: () -> Void
    let beginTyping: () -> Void
    @FocusState private var focused: Bool

    var body: some View {
        TextField(showsNames ? "C/E, Am7" : "1/3, 6m7", text: $text)
            .font(SongPaper.font(35))
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .focused($focused)
            .onChange(of: focused) { _, focused in
                // Keep the controls in place when the keyboard changes layout or hides.
                if focused { beginTyping() }
            }
            .submitLabel(.done)
            .onSubmit(submit)
            .frame(minHeight: 48)
            .overlay(alignment: .trailing) {
                if !focused {
                    Image(systemName: "keyboard").foregroundStyle(.secondary)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 12)
            .insetPanel(palette, radius: 8)
            .accessibilityLabel("Type a chord")
            .accessibilityIdentifier("chart-chord-entry")
    }
}

struct RecommendedChordKey: View {
    @Environment(\.controlSkin) private var skin
    let title: String
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor
    let rank: Int?
    let p: InstrumentPalette
    let recommendationStart: Date
    let canAnimate: Bool
    let reduceMotion: Bool
    @Environment(\.scenePhase) private var scenePhase
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            GeometryReader { geometry in
                let size: CGFloat = 20
                let width = SongChordInk.nominalWidth(title, at: size)
                let fit = min(1, max(1, geometry.size.width - ChordSegmentPressStyle.capInsets.leading * 2 - 10) / max(1, width))
                SongChordInk(symbol: title, size: size * fit)
                    .foregroundStyle(p.ink)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }.frame(height: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(ChordSegmentPressStyle(p: p, recommended: rank != nil, pulseStart: !reduceMotion && canAnimate && scenePhase == .active ? recommendationStart : nil))
        .overlay {
            if skin == .flat {
                ChartRecommendationCorners(rank: rank, p: p).padding(ChordSegmentPressStyle.capInsets).allowsHitTesting(false)
            } else if rank != nil && (reduceMotion || differentiateWithoutColor) {
                    Path { path in
                        path.move(to: CGPoint(x: 1, y: 1))
                        path.addQuadCurve(to: CGPoint(x: 8, y: 8), control: CGPoint(x: 8, y: 1))
                    }
                    .stroke(p.ink.opacity(0.58), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
                    .frame(width: 10, height: 10)
                    .padding(ChordSegmentPressStyle.capInsets)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .accessibilityLabel(title)
        .accessibilityValue(rank == nil ? "" : L10n.text("Suggested chord"))
    }
}

// One silhouette joins the degree row to the composer, with the timing picker in the cutout.
private struct ChordKeyboardDeck: Shape {
    let footWidth: CGFloat
    let shoulder: CGFloat
    func path(in rect: CGRect) -> Path {
        let x = rect.maxX, y = rect.maxY, foot = x - footWidth
        let r: CGFloat = 8
        var path = Path()
        path.move(to: CGPoint(x: r, y: 0))
        for (corner, next) in [
            (CGPoint(x: x, y: 0), CGPoint(x: x, y: y)),
            (CGPoint(x: x, y: y), CGPoint(x: foot, y: y)),
            (CGPoint(x: foot, y: y), CGPoint(x: foot, y: shoulder)),
            (CGPoint(x: foot, y: shoulder), CGPoint(x: 0, y: shoulder)),
            (CGPoint(x: 0, y: shoulder), CGPoint.zero),
            (CGPoint.zero, CGPoint(x: x, y: 0))
        ] {
            path.addArc(tangent1End: corner, tangent2End: next, radius: r)
        }
        path.closeSubpath()
        return path
    }
}

private struct ChordSegmentPressStyle: ButtonStyle {
    static let capInsets = EdgeInsets(top: 4, leading: 4, bottom: 4, trailing: 4)
    @Environment(\.controlSkin) private var skin
    let p: InstrumentPalette
    var recommended = false
    var pulseStart: Date? = nil
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background {
                if skin == .sculpted {
                    HardwareKeySurface(p: p, radius: 9, pressed: configuration.isPressed)
                        .overlay {
                            if recommended, !configuration.isPressed {
                                ChartHintPulse(dark: p.dark, start: pulseStart)
                                    .transition(.identity)
                            }
                        }
                        .transaction { transaction in
                            transaction.animation = nil
                            transaction.disablesAnimations = true
                        }
                        .padding(Self.capInsets)
                        .allowsHitTesting(false).accessibilityHidden(true)
                } else {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(p.top.opacity(configuration.isPressed ? 0.45 : 1))
                        .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(p.edge.opacity(0.35)) }
                        .padding(Self.capInsets)
                }
            }
            .offset(y: configuration.isPressed ? 1 : 0)
            .contentShape(Rectangle())
    }
}

private struct ChartHintPulse: View {
    let dark: Bool
    let start: Date?
    var body: some View {
        if let start {
            TimelineView(.periodic(from: start, by: 1.0 / 15)) { tick in
                let elapsed = max(0, tick.date.timeIntervalSince(start))
                let wave = (1 + cos(elapsed * .pi / 2.4)) / 2
                litFace.opacity(0.48 + 0.52 * wave)
            }
        } else {
            litFace.opacity(0.925)
        }
    }

    private var litFace: some View {
        Group {
            if dark {
                emission
                    .clipShape(RoundedRectangle(cornerRadius: 7.5, style: .continuous))
                    .padding(.horizontal, 1.4).padding(.vertical, 2)
            } else {
                lampFace
            }
        }
        .compositingGroup()
    }

    private var emission: some View {
        Canvas { context, size in
            // Two overlapping pools: scattering in the resin and the brighter lamp below.
            func pool(centerY: CGFloat, radiusX: CGFloat, radiusY: CGFloat, colors: [Color]) {
                var layer = context
                layer.translateBy(x: size.width / 2, y: size.height * centerY)
                layer.scaleBy(x: size.width * radiusX, y: size.height * radiusY)
                let bounds = CGRect(x: -1, y: -1, width: 2, height: 2)
                layer.fill(Path(ellipseIn: bounds), with: .radialGradient(
                    Gradient(colors: colors), center: .zero, startRadius: 0, endRadius: 1))
            }
            if dark {
                pool(centerY: 0.89, radiusX: 0.63, radiusY: 0.55, colors: [
                    Color(hex: 0xE89139), Color(hex: 0x9E591E).opacity(0.78),
                    Color(hex: 0x81431B).opacity(0.38), .clear
                ])
                pool(centerY: 0.85, radiusX: 0.50, radiusY: 0.22, colors: [
                    Color(hex: 0xFFE5AD), Color(hex: 0xFFC16D).opacity(0.96),
                    Color(hex: 0xDD882E).opacity(0.72), .clear
                ])
            } else {
                pool(centerY: 0.88, radiusX: 0.85, radiusY: 0.84, colors: [
                    Color(hex: 0xFFDA94), Color(hex: 0xFFDEAA).opacity(0.88),
                    Color(hex: 0xF4CFA5).opacity(0.36), .clear
                ])
                pool(centerY: 0.86, radiusX: 0.65, radiusY: 0.30, colors: [
                    Color(hex: 0xFFFAE0), Color(hex: 0xFFF3C8),
                    Color(hex: 0xFFE7B4).opacity(0.7), .clear
                ])
            }
        }
    }

    // Separate the translucent face from its solid lower lip. The luminous area
    // falls off sideways before it reaches either wall of the cap.
    private var lampFace: some View {
        let cap = RoundedRectangle(cornerRadius: 9, style: .continuous)
        let face = RoundedRectangle(cornerRadius: 7.5, style: .continuous)
        let top = Color(hex: 0xD0C0AE)
        let wall = Color(hex: 0xC5AB89)
        return ZStack {
            cap.fill(LinearGradient(stops: [
                .init(color: Color(hex: 0xE8DCCE), location: 0),
                .init(color: top, location: 0.26),
                .init(color: wall, location: 0.72),
                .init(color: Color(hex: 0xDBC099), location: 0.91),
                .init(color: Color(hex: 0xB99D79), location: 1)
            ], startPoint: .top, endPoint: .bottom))
            face.fill(LinearGradient(stops: [
                .init(color: Color(hex: 0xE7DBCB), location: 0),
                .init(color: top, location: 0.17),
                .init(color: wall, location: 1)
            ], startPoint: .top, endPoint: .bottom))
            .overlay {
                emission
                .clipShape(face)
            }
            .overlay {
                face.strokeBorder(LinearGradient(colors: [
                    .white.opacity(0.35), .white.opacity(0.04), .clear
                ], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.25)
                .blur(radius: 0.65)
            }
            .mask {
                LinearGradient(stops: [
                    .init(color: .black, location: 0.91),
                    .init(color: .clear, location: 1)
                ], startPoint: .top, endPoint: .bottom)
            }
            .blur(radius: 0.8)
            .padding(.horizontal, 1.7)
            .padding(.top, 1.6)
            .padding(.bottom, 2.8)
        }
        .shadow(color: Color(hex: 0x785832).opacity(0.27), radius: 1.6, y: 1.4)
    }
}

private struct ChartHeaderKey: ButtonStyle {
    let p: InstrumentPalette
    var charcoal = false

    func makeBody(configuration: Configuration) -> some View {
        HardwareButtonStyle(p: p, charcoal: charcoal, radius: 8)
            .makeBody(configuration: configuration)
            .scaleEffect(0.86)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }
}

private struct ChartNotchPressStyle: ButtonStyle {
    let dark: Bool
    let open: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(SongPaper.ink(dark).opacity(0.83))
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .offset(x: 2, y: configuration.isPressed ? 1 : 0)
            .frame(width: 22, height: 44)
            .background {
                ChartPaperNotch(dark: dark, pressed: configuration.isPressed || open)
            }
            .frame(width: 44, height: 44, alignment: .trailing)
            .contentShape(Rectangle())
    }
}

private struct ChartPaperNotch: View {
    let dark: Bool
    let pressed: Bool

    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width, y: size.height / 2)
            var cut = Path()
            cut.addArc(center: center, radius: size.width, startAngle: .degrees(90),
                       endAngle: .degrees(270), clockwise: false)
            cut.closeSubpath()
            context.clip(to: cut)
            let stock = Color(hex: dark ? 0x393731 : 0xE9DFCE)
            context.fill(cut, with: .color(stock))
            if pressed { context.fill(cut, with: .color(.black.opacity(0.09))) }
            // Shade only the cut paper edge, leaving the backing flat under the ink.
            var rim = context
            rim.addFilter(.blur(radius: 0.85))
            rim.translateBy(x: 0.5, y: 0.7)
            var arc = Path()
            arc.addArc(center: center, radius: size.width, startAngle: .degrees(90),
                       endAngle: .degrees(270), clockwise: false)
            rim.stroke(arc, with: .color(.black.opacity(dark ? 0.35 : 0.23)), lineWidth: 1.4)
        }
    }
}
