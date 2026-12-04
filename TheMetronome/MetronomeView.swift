import SwiftUI

@main
struct TheMetronomeApp: App {
    @StateObject private var model = MetronomeModel()
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(ControlSkin.preference) private var design = ControlSkin.sculpted
    var body: some Scene { WindowGroup { MetronomeView(model: model).background(KeyboardGestures()).preferredColorScheme(model.dark ? .dark : .light)
        .environment(\.controlSkin, design)
        .onAppear { model.updateScreenScenePhase(scenePhase) }
        .onChange(of: scenePhase) { _, phase in model.updateScreenScenePhase(phase) }
    } }
}

struct MetronomeView: View {
    @ObservedObject var model: MetronomeModel
    @StateObject private var songFiles = SongFilePresenter()
    @State private var settings = false
    @State private var visibleTunerInstrument: TunerInstrumentSelection?
    @State private var tunerPanel: TunerView.Panel?
    @State private var mode = SessionMemory.initialMode()
    @AppStorage(SessionMemory.preferenceKey) private var rememberLastSetup = SessionMemory.enabledByDefault
    @State private var modesOpen = false
    @State private var selectingMode = false
    @State private var curtainVisible = false
    @State private var curtainOpacity = 0.0
    @State private var curtainOpen = false
    @State private var modeRevealBlur: CGFloat = 0
    @State private var modeTransitionID = UUID()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.controlSkin) private var design
    @State private var panel: InstrumentPanelKind?
    @State private var liveListRoute: LiveListRoute?
    private struct LiveListRoute: Identifiable { let id = UUID(); var setlistID: UUID?; var songID: UUID? = nil; var action: LiveSetlistAction }
    @State private var panelSession = UUID()
    private func present(_ kind: InstrumentPanelKind) { modesOpen = false; panelSession = UUID(); panel = kind }
    var p: InstrumentPalette { InstrumentPalette(dark: model.dark) }
    var body: some View {
        GeometryReader { geometry in
            let scale = min(geometry.size.width / 414, geometry.size.height / 774)
            ZStack(alignment: .top) {
              Group {
                if mode == .metronome { instrumentFace }
                else {
                    VStack(spacing: 0) {
                        modeHeader.frame(height: 48)
                        if mode == .practice { landingDisplay.frame(width: 365, height: 144).padding(.top, 4) }
                        Spacer().frame(height: 12)
                        if mode == .tuner {
                            TunerView(p: p, model: model, sheet: $tunerPanel,
                                      exposed: !curtainVisible && !settings && !modesOpen && panel == nil,
                                      rememberLastSetup: rememberLastSetup)
                                .padding(.bottom, geometry.safeAreaInsets.bottom == 0
                                         && geometry.size.height < 700
                                         && visibleTunerInstrument?.usesSculptedConsole(design) == true ? 14 : 0)
                        } else if mode == .live {
                            LiveModeHome(model: model, open: present, openSong: { id, action in
                                liveListRoute = LiveListRoute(setlistID: nil, songID: id, action: action)
                            }) { id, action in
                                modesOpen = false
                                liveListRoute = LiveListRoute(setlistID: id, action: action)
                            }
                        } else {
                            ModeLanding(model: model, mode: mode, open: present)
                        }
                    }
                }
              }
            }
                .accessibilityElement(children: .contain)
                .accessibilityHidden(modesOpen || settings || panel != nil || liveListRoute != nil)
                .frame(width: 414, height: 774, alignment: .top)
                .scaleEffect(scale, anchor: .top)
                .frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)
                .blur(radius: modeRevealBlur)
        }.accessibilityHidden(modesOpen || settings || panel != nil || liveListRoute != nil).background {
            if design == .flat, mode == .tuner, let visibleTunerInstrument,
               visibleTunerInstrument.profile != .chromatic, !p.dark {
                LinearGradient(colors: [Color(hex: 0xF6F0E7), Color(hex: 0xF2EBE2)], startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea()
            } else if mode == .tuner, !p.dark,
                      visibleTunerInstrument?.usesSculptedConsole(design) == true {
                LinearGradient(colors: [Color(hex: 0xE8DFD4), Color(hex: 0xE2DACE)],
                               startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea()
            } else { InstrumentBody(p: p).ignoresSafeArea() }
        }.onPreferenceChange(TunerInstrumentPreference.self) { visibleTunerInstrument = $0 }
            .overlay {
                GeometryReader { geometry in
                    let scale = min(geometry.size.width / 414, geometry.size.height / 774)
                    ZStack(alignment: .top) {
                        if modesOpen {
                            Color.black.opacity(0.38).ignoresSafeArea()
                                .onTapGesture { modesOpen = false }
                                .accessibilityIdentifier("mode-backdrop")
                                .transition(.opacity).zIndex(0)
                            modeMenu.frame(width: 414, height: 774, alignment: .top)
                                .scaleEffect(scale, anchor: .top)
                                .frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)
                                .transition(selectingMode ? .opacity : .modifier(active: ModeUnfold(progress: 0), identity: ModeUnfold(progress: 1))).zIndex(1)
                        }
                    }.allowsHitTesting(modesOpen)
                        .animation(reduceMotion ? nil : (selectingMode ? .easeOut(duration: 0.12) : .easeInOut(duration: 0.24)), value: modesOpen)
                }
            }
            .fullScreenCover(isPresented: $settings) {
                SettingsView(model: model, tunerSettings: mode == .tuner,
                             chromaticTuner: visibleTunerInstrument?.profile == .chromatic || visibleTunerInstrument == nil,
                             rememberLastSetup: Binding(get: { rememberLastSetup }, set: setRememberLastSetup))
            }
            .overlay {
                if let panel { InstrumentPanel(model: model, kind: panel, initialSetlistID: panel == .setlists ? model.activeSetlistID : nil) { self.panel = nil }.id(panelSession) }
            }
            .overlay {
                if let route = liveListRoute {
                    SetlistPanel(model: model, p: p, initialSetlistID: route.setlistID, startInSongLibrary: route.songID != nil, initialSongID: route.songID, startCreating: route.action == .create, initialAction: route.action) { liveListRoute = nil }.id(route.id)
                }
            }
            .onChange(of: model.error) { _, value in if value != nil && !settings { present(.audio) } }
            .overlay {
                if curtainVisible {
                    ModeCurtain(open: curtainOpen).opacity(curtainOpacity)
                        .ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
                        .id(modeTransitionID)
                        .onAppear {
                            let token = modeTransitionID
                            if modeRevealBlur > 0 {
                                withAnimation(.linear(duration: 0.40)) {
                                    modeRevealBlur = 0
                                }
                            }
                            withAnimation(.timingCurve(0.22, 0.75, 0.22, 1, duration: 0.80), completionCriteria: .removed) {
                                curtainOpen = true
                            } completion: {
                                guard modeTransitionID == token else { return }
                                curtainVisible = false
                            }
                        }
                }
            }
            .ignoresSafeArea(.keyboard, edges: .bottom)
            .environmentObject(songFiles)
            .background { SongFileAnchor(presenter: songFiles).accessibilityHidden(true) }
            .onOpenURL { songFiles.review($0, in: model) }
            .onAppear {
                #if DEBUG
                if ProcessInfo.processInfo.arguments.contains("--modes") { modesOpen = true }
                if ProcessInfo.processInfo.arguments.contains("--settings") { settings = true }
                if let route = ProcessInfo.processInfo.arguments.first(where: { $0.hasPrefix("--panel=") }), let kind = InstrumentPanelKind(rawValue: String(route.dropFirst(8))) { present(kind) }
                #endif
            }
    }
    private func setRememberLastSetup(_ enabled: Bool) {
        rememberLastSetup = enabled
        if enabled { SessionMemory.saveMode(mode) }
        else { SessionMemory.clearSelections() }
    }

    private var modeHeader: some View {
        HStack(spacing: 12) {
            Button { selectingMode = false; modesOpen.toggle() } label: {
                ModeTriggerLabel(mode: mode, expanded: modesOpen)
            }.buttonStyle(.plain).accessibilityIdentifier("mode-menu")
                .accessibilityLabel(mode.title)
                .accessibilityValue(L10n.text(modesOpen ? "Collapse" : "Expand"))
            Spacer(minLength: 8)
            if mode == .tuner, let instrument = visibleTunerInstrument, !instrument.usesSculptedConsole(design) {
                instrument.pickerButton(p: p) { tunerPanel = .library }.buttonStyle(.plain)
            }
            Button { modesOpen = false; settings = true } label: {
                Image(systemName: "gearshape.fill").font(.system(size: 23)).frame(width: 40, height: 38)
            }.accessibilityLabel("Settings").accessibilityIdentifier("settings")
        }.padding(.horizontal, 16).foregroundStyle(p.ink)
    }
    private var landingDisplay: some View {
        Group {
            if mode == .live {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Ready?").font(InstrumentType.display(58))
                    Text("Choose a song. Follow the beat.").font(.system(size: 15)).foregroundStyle(p.muted)
                }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading).padding(.horizontal, 25)
            } else {
                HStack(alignment: .center, spacing: 20) {
                    Button { present(.tempo) } label: {
                        Text(String(model.bpm)).font(InstrumentType.display(100)).monospacedDigit()
                    }.buttonStyle(.plain).accessibilityIdentifier("practice-tempo")
                    VStack(alignment: .leading, spacing: 12) {
                        Text("BPM").technical(14, spacing: 2)
                        HStack(spacing: 14) {
                            Button { present(.meter) } label: { Text("\(model.rhythm.beats)/\(model.rhythm.denominator)").font(InstrumentType.value(22)) }
                            Button { present(.division) } label: { RhythmScore(rhythm: model.rhythm, color: p.ink).frame(width: 42, height: 30) }
                        }.buttonStyle(.plain)
                    }
                }.frame(maxWidth: .infinity, maxHeight: .infinity).padding(.horizontal, 24)
            }
        }.frame(width: 365, height: 144).insetPanel(p).foregroundStyle(p.ink)
    }
    private var modeMenu: some View {
        ModeChooser(current: mode, p: p, close: { modesOpen = false }) { choice in
            model.endSoundPreview()
            let token = UUID()
            modeTransitionID = token
            let enter = {
                var transaction = Transaction(animation: nil)
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    selectingMode = true
                    mode = choice
                    if rememberLastSetup { SessionMemory.saveMode(choice) }
                    modesOpen = false
                }
            }
            guard !reduceMotion, choice != mode else {
                curtainVisible = false
                modeRevealBlur = 0
                enter()
                return
            }
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                curtainOpen = false
                curtainOpacity = 1
                curtainVisible = true
                // The tuner can render its sharp face behind the curtain while audio waits.
                modeRevealBlur = choice == .tuner ? 0 : 3
                enter()
            }
        }
    }
    private var instrumentFace: some View {
        ZStack(alignment: .topLeading) {
            modeHeader.frame(width: 414, height: 48).position(x: 207, y: 24)

            Button { present(.tempo) } label: {
                HStack(alignment: .center, spacing: 28) {
                    Text(String(model.bpm))
                        .font(InstrumentType.display(112))
                        .tracking(0).minimumScaleFactor(0.70).lineLimit(1)
                        .frame(width: 150, alignment: .center)
                        .shadow(color: p.dark ? .clear : .white.opacity(0.35), radius: 0, y: 1)
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            RhythmGlyph(count: 1, compound: model.rhythm.usesCompoundPulse, noteValue: model.rhythm.divisionNoteValue(1)).fill(p.ink).frame(width: 20, height: 23)
                            Text("BPM").technical(14, spacing: 2)
                        }
                        Text("\(model.rhythm.beats)/\(model.rhythm.denominator)  \(model.marking)").technical(12, spacing: 1).lineLimit(1).minimumScaleFactor(0.65)
                        if model.interrupted {
                            Text("AUDIO INTERRUPTED").technical(8, spacing: 1).foregroundStyle(InstrumentPalette.orange)
                        } else if model.needsManualResume {
                            Text("Ready to resume").font(.caption)
                        } else if model.event?.countIn == true || model.event?.silent == true {
                            Text(L10n.text(model.event?.countIn == true ? "COUNT IN" : "SILENT BAR")).technical(8, spacing: 1).foregroundStyle(InstrumentPalette.orange)
                        }
                    }.padding(.top, 39)
                    Spacer(minLength: 0)
                }.padding(.horizontal, 35).frame(width: 365, height: 144).insetPanel(p)
            }.buttonStyle(.plain).position(x: 207, y: 114)
                .accessibilityLabel(L10n.format("Tempo, %d BPM. Tap to enter a value", model.bpm)).accessibilityIdentifier("tempoDisplay")

            if !model.soundEnabled && !modesOpen {
                Button { model.soundEnabled = true } label: {
                    Image(systemName: "speaker.slash").font(.system(size: 17)).frame(width: 44, height: 44)
                }.position(x: 310, y: 65).accessibilityLabel("Turn sound on").accessibilityIdentifier("home-muted")
            }

            PedalDisplayStatus(pedal: model.pedal, p: p) { present(.pedal) }
                .frame(width: 44, height: 44).position(x: 365, y: 65)

            SectionLabel(text: "01  PULSE", p: p).frame(width: 360).position(x: 207, y: 206)
            beatKeys.frame(width: 360, height: 86).position(x: 207, y: 269)

            HStack { Text("02  TEMPO").technical(9, spacing: 2); Spacer(); Rectangle().fill(p.edge.opacity(0.65)).frame(width: 98, height: 0.5) }.frame(width: 360).position(x: 207, y: 345)
            TempoDial(model: model, p: p).frame(width: 204, height: 204).position(x: 206, y: 436)
            Button { model.setBPM(model.bpm - 1) } label: {
                Text("−").font(.system(size: 30, weight: .regular, design: .monospaced)).frame(width: 60, height: 57)
            }.buttonStyle(HardwareButtonStyle(p: p, radius: 11)).position(x: 57, y: 447).accessibilityLabel("Decrease tempo").accessibilityIdentifier("decrease")
            Button { model.setBPM(model.bpm + 1) } label: {
                Text("+").font(.system(size: 30, weight: .regular, design: .monospaced)).frame(width: 60, height: 57)
            }.buttonStyle(HardwareButtonStyle(p: p, radius: 11)).position(x: 357, y: 447).accessibilityLabel("Increase tempo").accessibilityIdentifier("increase")

            Button { present(.meter) } label: { selector("METER", value: "\(model.rhythm.beats)/\(model.rhythm.denominator)") }
                .buttonStyle(HardwareButtonStyle(p: p, radius: 9)).frame(width: 170, height: 61).position(x: 112, y: 576)
                .accessibilityLabel(Text(L10n.text("METER"))).accessibilityIdentifier("home-meter").accessibilityValue("\(model.rhythm.beats)/\(model.rhythm.denominator)")
            Button { present(.division) } label: { selector("DIVISION", value: "") }
                .buttonStyle(HardwareButtonStyle(p: p, radius: 9)).frame(width: 167, height: 61).position(x: 304, y: 576)
                .accessibilityLabel(Text(L10n.text("DIVISION"))).accessibilityIdentifier("home-division")

            Button { model.toggle(); model.tickFeedback() } label: {
                Group {
                    if model.needsManualResume && !model.interrupted { Label("Resume", systemImage: "play.fill") }
                    else { TransportGlyph(playing: model.transportActive) }
                }.frame(width: 223, height: 100)
            }.buttonStyle(HardwareButtonStyle(p: InstrumentPalette(dark: false), charcoal: !model.dark, radius: 13)).position(x: 138.5, y: 677)
                .disabled(model.interrupted && !model.transportActive)
                .accessibilityLabel(model.transportLabel).accessibilityIdentifier("transport")
            Button { model.tap() } label: {
                VStack(spacing: 19) {
                    LED(on: true, color: InstrumentPalette.amber, size: 13)
                    Text("TAP").technical(16, spacing: 1)
                }.frame(width: 121, height: 100)
            }.buttonStyle(HardwareButtonStyle(p: p, radius: 13)).position(x: 327.5, y: 677)
                .accessibilityLabel("Tap tempo").accessibilityIdentifier("tap")
            Button { present(model.activeSetlist != nil ? .setlists : (model.currentSong != nil ? .songLibrary : .presets)) } label: {
                Text(model.presetCaption).technical(9, spacing: 1.6).lineLimit(1).frame(width: 360, height: 28)
            }.buttonStyle(.plain).position(x: 207, y: 753).accessibilityLabel(L10n.text(model.activeSetlist != nil ? "Setlists" : model.currentSong != nil ? "Song library" : "Saved presets")).accessibilityValue(model.presetCaption).accessibilityIdentifier("presets")
        }.foregroundStyle(p.ink)
    }
    func selector(_ title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L10n.text(title)).technical(9, spacing: 1.4)
            HStack {
                Spacer()
                if title == "DIVISION" {
                    RhythmScore(rhythm: model.rhythm, color: p.ink).frame(width: 92, height: 32)
                } else { Text(value).font(InstrumentType.value(24)) }
                Spacer()
                Image(systemName: "chevron.down").font(.system(size: 11, weight: .medium))
            }.frame(height: 32)
        }.padding(.horizontal, 14).frame(maxWidth: .infinity).frame(height: 61)
    }
    private var beatKeys: some View {
        let count = model.rhythm.pulseCount
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 9), count: count <= 6 ? count : (count + 1) / 2), spacing: 7) {
            ForEach(0..<count, id: \.self) { index in
                let active = model.playing && model.event?.beat == index
                let accent = model.rhythm.displayedAccent(index)
                let strength = model.rhythm.displayStrength(index)
                Button { model.cycleAccent(index) } label: {
                    Text(accent == 0 ? "–" : String(index + 1))
                        .font(.system(size: count > 6 ? 20 : 26, weight: strength == 2 ? .bold : strength == 4 ? .semibold : .regular, design: .monospaced))
                        .foregroundStyle(strength == 2 ? p.ink : strength == 4 ? p.pulseSecondary : p.pulseWeak)
                        .frame(maxWidth: .infinity)
                        .frame(height: count > 6 ? 39 : 86, alignment: .center)
                        .overlay(alignment: .topLeading) {
                            LED(on: active, color: InstrumentPalette.amber, size: count > 6 ? 7 : 11,
                                intensity: strength == 2 ? 1 : strength == 4 ? 0.80 : strength == 3 ? 0.44 : 0.56)
                                .padding(count > 6 ? 5 : 12)
                        }
                }.buttonStyle(HardwareButtonStyle(p: p, radius: 12))
                    .accessibilityLabel(L10n.format("Beat %d, %@", index + 1, L10n.text(strength == 2 ? "strong" : strength == 4 ? "secondary" : "weak"))).accessibilityValue(L10n.text(accent == 0 ? "Muted" : !model.rhythm.followsMeter ? "Even sound" : accent == 2 ? "Accented sound" : "Meter sound")).accessibilityIdentifier("beat-\(index + 1)").accessibilityHint("Tap to change accent")
            }
        }
    }
}
