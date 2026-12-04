import SwiftUI

/// The performance surface shares the transport and clock with the instrument.
/// Opening, closing and muting this view never starts, stops or resets that clock.
struct PerformanceView: View {
    @ObservedObject var model: MetronomeModel
    let back: () -> Void
    @State private var chartKey: String?
    @State private var chartToEdit: SavedPreset?
    @State private var editing = false
    @State private var headerHeight: CGFloat = 200
    private enum Layout {
        static let gap: CGFloat = 18
        static let controlHeight: CGFloat = 64
        static let bottomInset: CGFloat = 22
        static let sideInset: CGFloat = 22
        static let backKeySize: CGFloat = 34
        static let backTargetSize: CGFloat = 44
        static let navigationInset = sideInset - (backTargetSize - backKeySize) / 2
    }
    private func beatScreenHeight(in available: CGFloat) -> CGFloat {
        let controlRows: CGFloat = showsSongNavigation ? 2 : 1
        let controls = controlRows * Layout.controlHeight + (controlRows + 1) * Layout.gap + Layout.bottomInset
        return max(220, min(580, available - headerHeight - controls))
    }
    private var chart: SongChart? {
        guard let chart = model.performanceChart, chart.sections.contains(where: { !$0.chords.isEmpty }) else { return nil }
        return chart
    }
    private var notes: String { model.currentSong?.notes?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "" }
    private var p: InstrumentPalette { InstrumentPalette(dark: model.dark) }
    private var position: Int? { model.activeSetlist?.songs.firstIndex { $0.id == model.selectedSongID } }
    private var hasPrevious: Bool {
        if let position { return position > 0 }
        return model.adjacentLibrarySong(-1) != nil
    }
    private var showsSongNavigation: Bool { model.activeSetlist != nil || nextSong != nil || hasPrevious }
    private var nextSong: SavedPreset? {
        guard let list = model.activeSetlist else { return model.adjacentLibrarySong(1) }
        guard let position, list.songs.indices.contains(position + 1) else { return nil }
        return list.songs[position + 1]
    }
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                VStack(spacing: Layout.gap) {
                    ScrollView {
                        VStack(spacing: Layout.gap) {
                            songHeader
                                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
                                    if abs(headerHeight - $0) > 0.5 { headerHeight = $0 }
                                }
                            stage
                                .frame(height: beatScreenHeight(in: geometry.size.height))
                                .frame(maxWidth: .infinity).padding(.horizontal, Layout.sideInset)
                        }
                    }.scrollBounceBehavior(.basedOnSize)
                    if showsSongNavigation { songNavigation.padding(.horizontal, Layout.sideInset) }
                    GeometryReader { controls in
                      HStack(spacing: 14) {
                        Button { model.tap(live: true) } label: {
                            Text("TAP").font(.system(size: 16, weight: .medium)).lineLimit(1).minimumScaleFactor(0.7)
                                .frame(maxWidth: .infinity, minHeight: Layout.controlHeight)
                        }.buttonStyle(HardwareButtonStyle(p: p)).frame(width: (controls.size.width - 14) * 0.4).accessibilityIdentifier("performance-tap")
                        Button { model.toggle() } label: {
                            Group {
                                if model.needsManualResume && !model.interrupted {
                                    Label("Resume", systemImage: "play.fill")
                                } else { TransportGlyph(playing: model.transportActive) }
                            }.frame(maxWidth: .infinity).frame(height: Layout.controlHeight).contentShape(Rectangle())
                        }.buttonStyle(HardwareButtonStyle(p: p, charcoal: true))
                            .disabled(model.interrupted && !model.transportActive)
                            .accessibilityLabel(model.transportLabel)
                            .accessibilityIdentifier("performance-play")
                            .layoutPriority(1)
                      }
                    }.frame(height: Layout.controlHeight).padding(.horizontal, Layout.sideInset)
                }.padding(.bottom, Layout.bottomInset).frame(maxWidth: 600).frame(maxWidth: .infinity)
                    .simultaneousGesture(DragGesture(minimumDistance: 24, coordinateSpace: .global).onEnded { drag in
                        if drag.startLocation.x <= 24, drag.translation.width > 65,
                           drag.translation.width > 2 * abs(drag.translation.height) { back() }
                    })
                    .accessibilityHidden(editing)
                    .allowsHitTesting(!editing)
                    .background { InstrumentBody(p: p).ignoresSafeArea() }
                if editing, let current = model.currentSong {
                    overlayPanel {
                        SongEditor(model: model, initial: current, p: p, cancel: { editing = false }) { value in
                            model.editSong(value.id, name: value.name, rhythm: value.rhythm, notes: value.notes, chart: value.chart); editing = false
                        }.id(current.id)
                    }
                }
            }
        }.foregroundStyle(p.ink).preferredColorScheme(model.dark ? .dark : .light)
            .fullScreenCover(item: $chartToEdit) { song in
                SongChartEditor(songID: song.id, title: song.name, bpm: song.rhythm.bpm, beats: song.rhythm.beats,
                                denominator: song.rhythm.denominator, p: p, cancel: { chartToEdit = nil },
                                save: { chart in
                                    model.updateSongChart(song.id, chart: chart)
                                    chartToEdit = nil
                                }, chart: song.chart ?? ChartDisplayPreferences.newChart(), directEdit: true)
            }
            .onChange(of: model.selectedSongID) { _, _ in
                chartToEdit = nil
                editing = false
            }
    }

    @ViewBuilder
    private var stage: some View {
        PerformanceChartStage(model: model, chart: model.performanceChart ?? SongChart(), palette: p, notes: notes) { chartToEdit = model.currentSong }
            .id(model.selectedSongID)
            .onPreferenceChange(LiveChartKey.self) { chartKey = $0 }
    }

    private func editCurrentSong() {
        guard model.currentSong != nil else { return }
        editing = true
    }

    private var backKey: some View {
        Button(action: back) {
            HStack(spacing: 13) {
                Image(systemName: "chevron.backward").font(.system(size: 16, weight: .medium))
                    .frame(width: Layout.backKeySize, height: Layout.backKeySize)
                    .background { HardwareKeySurface(p: InstrumentPalette(dark: true), radius: 8) }
                    .frame(width: Layout.backTargetSize, height: Layout.backTargetSize).contentShape(Rectangle())
                Text(verbatim: model.activeSetlist?.name ?? L10n.text("Song Library"))
                    .font(.subheadline.weight(.medium)).foregroundStyle(Color(hex: 0xD4D0C7))
                    .lineLimit(2).truncationMode(.middle)
            }.contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(model.activeSetlist?.name ?? L10n.text("Song Library"))
        .accessibilityIdentifier("close-performance")
    }

    private var songHeader: some View {
        let panel = InstrumentPalette(dark: true)
        let rhythm = model.performanceRhythm
        let tempo = chart?.hasSectionTiming == true ? rhythm.bpm : model.bpm
        return VStack(alignment: .leading, spacing: 6) {
            backKey.padding(.horizontal, Layout.navigationInset)
            HStack(spacing: 16) {
                if let position {
                    Text(String(format: "%02d", position + 1))
                        .font(InstrumentType.display(40)).foregroundStyle(Color(hex: 0xBDB9AF))
                        .fixedSize()
                        .accessibilityLabel(L10n.format("Song %d", position + 1))
                        .accessibilityIdentifier("performance-position")
                    Rectangle().fill(panel.muted.opacity(0.45)).frame(width: 1, height: 54)
                }
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 8) {
                        let title = Text(verbatim: model.currentSong?.name ?? L10n.text("Song library"))
                        ViewThatFits(in: .horizontal) {
                            title.font(.system(size: 32, weight: .bold)).fixedSize()
                            title.font(.system(size: 28, weight: .bold)).fixedSize()
                            title.font(.system(size: 24, weight: .bold)).fixedSize()
                            title.font(.system(size: 28, weight: .bold)).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                        }
                        .tracking(-1).foregroundStyle(Color(hex: 0xF6F2E9))
                            .accessibilityIdentifier("performance-song")
                            .accessibilityAddTraits(.isButton)
                            .accessibilityAction(.default, editCurrentSong)
                        if model.currentSong != nil {
                            Canvas { context, _ in
                                var sliders = Path()
                                for (x, y) in [(CGFloat(5), CGFloat(6)), (15, 14)] {
                                    sliders.move(to: CGPoint(x: x, y: 2))
                                    sliders.addLine(to: CGPoint(x: x, y: 18))
                                    sliders.move(to: CGPoint(x: x - 3, y: y))
                                    sliders.addLine(to: CGPoint(x: x + 3, y: y))
                                }
                                let stroke = StrokeStyle(lineWidth: 2.5, lineCap: .round)
                                context.translateBy(x: -0.5, y: -0.6)
                                context.stroke(sliders, with: .color(.white.opacity(0.21)), style: stroke)
                                context.translateBy(x: 0.8, y: 1)
                                context.stroke(sliders, with: .color(Color(white: 0.065)), style: stroke)
                            }.frame(width: 20, height: 20).accessibilityHidden(true)
                        }
                    }
                    HStack(spacing: 6) {
                        Text("\(tempo) BPM").monospacedDigit().accessibilityIdentifier("performance-tempo")
                        Text("·")
                        Text("\(rhythm.beats)/\(rhythm.denominator)").accessibilityIdentifier("performance-meter")
                        if let chartKey {
                            Text("·")
                            Text(verbatim: chartKey).accessibilityIdentifier("live-chart-key")
                        }
                    }.font(.subheadline).foregroundStyle(Color(hex: 0xDAD6CD))
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture(perform: editCurrentSong)
                .contextMenu {
                    if model.currentSong != nil {
                        Button("Edit song", action: editCurrentSong)
                        Button("Edit chord chart") { chartToEdit = model.currentSong }
                            .accessibilityIdentifier("performance-edit-chart")
                    }
                }
            }.padding(.horizontal, Layout.sideInset)
        }.padding(.top, 8).padding(.bottom, 14).foregroundStyle(panel.ink)
            .background {
                LinearGradient(colors: [Color(hex: 0x2A2928), Color(hex: 0x20201F)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    .overlay { MaterialGrain().opacity(0.055).blendMode(.overlay) }
            }
    }

    private var songNavigation: some View {
        HStack(spacing: 12) {
            Button { model.performPedal(.previous) } label: {
                Image(systemName: "backward.end.fill").frame(width: 58, height: Layout.controlHeight)
            }.buttonStyle(HardwareButtonStyle(p: p))
                .disabled(!hasPrevious).opacity(hasPrevious ? 1 : 0.4)
                .accessibilityLabel(PedalAction.previous.title).accessibilityIdentifier("performance-previous")
            Button { model.performPedal(.next) } label: {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(L10n.text(nextSong == nil ? (model.activeSetlist == nil ? "Last song" : "End of setlist") : "Up next")).font(.system(size: 12)).foregroundStyle(p.muted)
                        if let nextSong { Text(nextSong.name).font(.system(size: 18, weight: .semibold)).lineLimit(1) }
                    }
                    Spacer(minLength: 0)
                    if let nextSong {
                        Text("\(nextSong.rhythm.bpm) BPM").font(.system(size: 13)).foregroundStyle(p.muted).fixedSize()
                        Image(systemName: "forward.end.fill").font(.system(size: 18, weight: .semibold))
                    }
                }.padding(.horizontal, 14).frame(maxWidth: .infinity).frame(height: Layout.controlHeight).contentShape(Rectangle())
            }.buttonStyle(HardwareButtonStyle(p: p)).disabled(nextSong == nil).opacity(nextSong == nil ? 0.45 : 1)
                .accessibilityIdentifier("performance-next")
        }
    }
    private func overlayPanel<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.3).ignoresSafeArea()
            content().frame(maxWidth: 550).background { InstrumentBody(p: p) }
                .clipShape(RoundedRectangle(cornerRadius: 22)).padding(10)
        }.accessibilityElement(children: .contain)
    }
}

struct PerformanceBeatCue: View {
    @ObservedObject var model: MetronomeModel
    let p: InstrumentPalette
    var body: some View {
        let rhythm = model.performanceRhythm
        let count = rhythm.pulseCount
        let current = model.playing ? model.event?.beat : nil
        let idleLabel = L10n.text(model.interrupted ? "Audio interrupted" : model.needsManualResume ? "Ready to resume" : "Ready?")
        let recovery = model.interrupted || model.needsManualResume
        let strength = current.map { rhythm.beatStrength($0, counting: model.event?.countIn == true) } ?? 0
        GeometryReader { geometry in
            VStack(spacing: 6) {
                Text(">")
                    .font(.system(size: 40, weight: .bold))
                    .opacity(strength == 2 ? 1 : strength == 4 ? 0.45 : 0)
                    .frame(height: 36)
                    .accessibilityHidden(true)
                Text(current.map { String($0 + 1) } ?? idleLabel)
                    .font(InstrumentType.display(recovery ? 40 : current == nil ? min(86, geometry.size.width * 0.25) : min(geometry.size.height * 0.72, geometry.size.width * 0.72)))
                    .monospacedDigit().lineLimit(1).minimumScaleFactor(0.65)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .foregroundStyle(current != nil && strength == 0 ? p.muted : p.ink)
                    .contentTransition(.identity)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: min(count, 6)), spacing: 10) {
                    ForEach(0..<count, id: \.self) { index in
                        let accent = rhythm.beatStrength(index)
                        Circle().fill(current == index ? p.ink : .clear)
                            .frame(width: 12, height: 12)
                            .overlay(Circle().stroke(p.ink.opacity(accent == 0 ? 0.25 : 0.7), lineWidth: 1.2))
                            .overlay { if accent == 2 { Circle().stroke(p.ink.opacity(0.7), lineWidth: 1.2).padding(-4) } }
                            .frame(height: 22)
                    }
                }.frame(maxWidth: 260).padding(.bottom, 2)
            }.padding(22).frame(maxWidth: .infinity, maxHeight: .infinity)
        }.foregroundStyle(p.ink)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Beat indicator")
            .accessibilityValue(current.map { String($0 + 1) } ?? (recovery ? idleLabel : L10n.text("Stopped")))
            .accessibilityIdentifier("performance-beat")
    }
}
