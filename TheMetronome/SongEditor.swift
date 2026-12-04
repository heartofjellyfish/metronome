import SwiftUI
import UIKit

private enum SongSettingIcon {
    case tempo, meter(Int, Int), key, division, sound, mode, notation

    @ViewBuilder var glyph: some View {
        switch self {
        case .tempo:
            Image(systemName: "metronome")
        case let .meter(beats, unit):
            HStack(spacing: -0.5) {
                Text(verbatim: String(beats)).offset(y: -2)
                Text(verbatim: "⁄")
                Text(verbatim: String(unit)).offset(y: 2)
            }
            .font(.system(size: 12, weight: .bold, design: .rounded))
            .lineLimit(1).minimumScaleFactor(0.7)
        case .key:
            Text(verbatim: "♯♭").font(.system(size: 16, weight: .medium))
        case .division:
            Canvas { context, _ in
                var notes = Path()
                notes.addEllipse(in: CGRect(x: 1, y: 11, width: 6, height: 4.5))
                notes.addEllipse(in: CGRect(x: 10, y: 9, width: 6, height: 4.5))
                notes.move(to: CGPoint(x: 5.5, y: 13))
                notes.addLine(to: CGPoint(x: 5.5, y: 3.5))
                notes.addLine(to: CGPoint(x: 16, y: 1))
                notes.addLine(to: CGPoint(x: 16, y: 11))
                notes.addLine(to: CGPoint(x: 14.5, y: 11))
                notes.addLine(to: CGPoint(x: 14.5, y: 4))
                notes.addLine(to: CGPoint(x: 7, y: 5.8))
                notes.addLine(to: CGPoint(x: 7, y: 13))
                notes.closeSubpath()
                context.fill(notes, with: .foreground)
            }.frame(width: 18, height: 17)
        case .sound:
            Path { line in
                let points = [CGPoint(x: 0, y: 8), CGPoint(x: 3, y: 8), CGPoint(x: 5, y: 2),
                              CGPoint(x: 7, y: 14), CGPoint(x: 10, y: 4), CGPoint(x: 12, y: 11),
                              CGPoint(x: 14, y: 6), CGPoint(x: 16, y: 8), CGPoint(x: 18, y: 8)]
                line.addLines(points)
            }
            .stroke(style: StrokeStyle(lineWidth: 1.35, lineCap: .round, lineJoin: .round))
            .frame(width: 18, height: 16)
        case .mode:
            Image(systemName: "stairs")
        case .notation:
            Text(verbatim: "C/1").font(.system(size: 11, weight: .semibold))
        }
    }
}

@Observable private final class SongTextDraft {
    @ObservationIgnored private(set) var name: String
    private(set) var hasName: Bool
    private(set) var nameTaken = false
    @ObservationIgnored private let isNameTaken: (String) -> Bool
    private let originalName: String
    private(set) var nameChanged = false
    func rename(_ value: String) {
        name = value
        let clean = value.trimmingCharacters(in: .whitespacesAndNewlines)
        let changed = clean != originalName
        if changed != nameChanged { nameChanged = changed }
        let available = !clean.isEmpty
        if hasName != available { hasName = available }
        let conflict = available && isNameTaken(clean)
        if nameTaken != conflict { nameTaken = conflict }
    }
    var notes: String
    init(_ song: SavedPreset, isNameTaken: @escaping (String) -> Bool) {
        self.isNameTaken = isNameTaken
        originalName = song.name.trimmingCharacters(in: .whitespacesAndNewlines)
        name = song.name
        hasName = !song.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        notes = song.notes ?? ""
    }
}

/// UIKit keeps the insertion point and marked text locally. Only changes to name validity refresh Save.
private struct SongNameInput: UIViewRepresentable {
    let text: SongTextDraft
    let p: InstrumentPalette
    func makeCoordinator() -> Coordinator { Coordinator(text) }
    func makeUIView(context: Context) -> UITextField {
        let field = UITextField()
        field.text = text.name
        field.textColor = UIColor(p.ink)
        field.font = .preferredFont(forTextStyle: .body)
        field.adjustsFontForContentSizeCategory = true
        field.returnKeyType = .done
        field.accessibilityLabel = L10n.text("Song name")
        field.accessibilityIdentifier = "song-name"
        field.delegate = context.coordinator
        field.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .editingChanged)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return field
    }
    func updateUIView(_ field: UITextField, context: Context) {
        field.textColor = UIColor(p.ink)
    }
    final class Coordinator: NSObject, UITextFieldDelegate {
        let text: SongTextDraft
        init(_ text: SongTextDraft) { self.text = text }
        @objc func changed(_ field: UITextField) { text.rename(field.text ?? "") }
        func textFieldShouldReturn(_ field: UITextField) -> Bool { field.resignFirstResponder(); return true }
    }
}

struct SongEditor: View {
    let model: MetronomeModel
    let initial: SavedPreset
    let isNew: Bool
    let membershipChanges: [UUID: Bool]
    let p: InstrumentPalette
    let addToSetlist: (() -> Void)?
    let delete: (() -> Void)?
    let cancel: () -> Void
    let save: (SavedPreset) -> Void
    @State private var text: SongTextDraft
    @State private var draftChart: SongChart?
    private let chartAtOpen: SongChart
    private var chart: SongChart { draftChart ?? chartAtOpen }
    @State private var confirmingChartDeletion = false
    @State private var affectedSetlistNames: [String] = []
    @State private var discardChanges = false
    @State private var confirmingSharedSave = false
    @State private var moreContentBelow = false
    @State private var editingChart = false
    private enum SongSection: String {
        case name = "Song name", notes = "Notes", chart = "Chord chart"
    }
    @State private var draftNames: Bool?
    private var usesNames: Bool { chart.tonic != nil && (draftNames ?? (chartDisplay.resolved(chart).prefersChordNames == true)) }
    private var chartDisplay = ChartDisplayPreferences()
    @State private var chartWidth: CGFloat = 300
    @State private var chartContentHeight: CGFloat?
    @State private var customMeter = false
    @State private var draft = Rhythm()
    @State private var setupExpanded = false
    @State private var picker: String?
    @State private var divisionChanged = false
    @State private var discardDivision = false
    @State private var divisionEditing = false
    private enum Input: Hashable { case notes }
    @FocusState private var typing: Input?
    static func title(for route: String) -> String {
        L10n.text(["tempo": "BPM", "meter": "METER", "division": "DIVISION", "sound": "SOUND LIBRARY", "custom": "Customize rhythm"][route] ?? "Edit song")
    }
    init(model: MetronomeModel, initial: SavedPreset, p: InstrumentPalette, isNew: Bool = false, membershipChanges: [UUID: Bool] = [:], addToSetlist: (() -> Void)? = nil, delete: (() -> Void)? = nil, cancel: @escaping () -> Void, save: @escaping (SavedPreset) -> Void) {
        self.model = model; self.initial = initial; self.p = p
        chartDisplay = ChartDisplayPreferences(songID: initial.id)
        _text = State(initialValue: SongTextDraft(initial) {
            model.songNameIsTaken($0, excluding: initial.id)
        })
        var initialHarmony = initial.chart ?? ChartDisplayPreferences.newChart()
        if isNew && initial.chart == nil { initialHarmony.mode = .major }
        self.chartAtOpen = initialHarmony
        _draftChart = State(initialValue: initial.chart)
        _draft = State(initialValue: initial.rhythm.performanceCopy)
        self.isNew = isNew
        self.membershipChanges = membershipChanges
        self.addToSetlist = addToSetlist; self.delete = delete
        self.cancel = cancel; self.save = save
    }
    var body: some View {
        VStack(spacing: 0) {
            SheetActionHeader(title: picker.map { Self.title(for: divisionEditing ? "custom" : $0) }
                             ?? L10n.text(isNew ? "New song" : "Edit song")) {
                if picker != nil {
                    Button(action: backFromPicker) { ActionIconLabel.back }
                        .buttonStyle(HardwareButtonStyle(p: p))
                        .accessibilityIdentifier("song-picker-back")
                } else {
                    Button(action: requestCancel) { ActionIconLabel.cancel }
                        .buttonStyle(HardwareButtonStyle(p: p)).accessibilityIdentifier("cancel-song")
                }
            } trailing: {
                if picker == nil {
                    Button(action: requestSave) { ActionIconLabel.save }
                        .buttonStyle(HardwareButtonStyle(p: p, charcoal: canSave))
                        .disabled(!canSave).opacity(canSave ? 1 : 0.45)
                        .accessibilityIdentifier("save-song")
                }
            }.editorHeaderSwipe { if picker == nil { requestCancel() } else { backFromPicker() } }
            .padding(.horizontal, 20).padding(.top, 18).padding(.bottom, 8)
            GeometryReader { space in
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        fields(previewHeight: min(132, max(60, space.size.height - 460))).fixedSize(horizontal: false, vertical: picker == nil)
                        if picker == nil, let delete {
                            Spacer(minLength: 0)
                            Button(action: delete) {
                                Label("Delete song", systemImage: "trash")
                                    .foregroundStyle(p.dark ? Color(hex: 0xFFABA0) : Color(hex: 0x91362C))
                                    .padding(.horizontal, 14).frame(minHeight: 44)
                            }.buttonStyle(HardwareButtonStyle(p: p)).accessibilityIdentifier("editor-delete-song")
                        }
                    }.padding(.horizontal, 20)
                        .padding(.top, picker == nil ? 6 : 20)
                        .padding(.bottom, 20)
                        .frame(minHeight: picker == nil ? space.size.height : nil, alignment: .topLeading)
                        .onGeometryChange(for: Bool.self) { content in
                            content.frame(in: .named("songEditorViewport")).maxY > space.size.height + 1
                        } action: { moreContentBelow = $0 }
                }.scrollBounceBehavior(.basedOnSize, axes: .vertical)
                    .coordinateSpace(name: "songEditorViewport")
                    .scrollDismissesKeyboard(.interactively)
                    .overlay(alignment: .bottom) {
                        if moreContentBelow {
                            Divider().padding(.horizontal, 20).allowsHitTesting(false)
                        }
                    }
                    .id(picker)
            }.padding(.bottom, 14)
        }.onChange(of: picker) { _, _ in typing = nil; dismissTextInput() }
            .onDisappear { model.endSoundPreview() }
            .discardAlert($discardChanges, discard: cancel)
            .discardAlert($discardDivision) { divisionEditing = false }
            .alert(Text(verbatim: text.name), isPresented: $confirmingSharedSave) {
                Button("Keep editing", role: .cancel) {}
                Button("Save") { commitSong() }
                    .accessibilityIdentifier("confirm-shared-song-save")
            } message: {
                Text(verbatim: ([L10n.text("This song will be updated in:")] + affectedSetlistNames).joined(separator: "\n"))
            }
            .fullScreenCover(isPresented: $editingChart) {
                SongChartEditor(songID: initial.id, title: text.name, bpm: draft.bpm, beats: draft.beats, denominator: draft.denominator, p: p, cancel: { editingChart = false }, save: { updated in
                    draftNames = updated.prefersChordNames == true
                    draftChart = updated
                    editingChart = false
                }, chart: chart, directEdit: true, songEditorNames: usesNames)
            }
    }
    private var editedSong: SavedPreset {
        SavedPreset(id: initial.id, name: text.name.trimmingCharacters(in: .whitespacesAndNewlines),
                    rhythm: draft.performanceCopy, notes: text.notes.isEmpty && initial.notes == nil ? nil : text.notes,
                    chart: draftChart ?? (isNew ? chartAtOpen : nil))
    }

    private var contentChanged: Bool {
        text.nameChanged || text.notes != (initial.notes ?? "") || draft.performanceCopy != initial.rhythm.performanceCopy || draftChart != initial.chart
    }
    private var dirty: Bool { contentChanged || !membershipChanges.isEmpty }
    private var canSave: Bool { text.hasName && !text.nameTaken && (isNew || dirty) }
    private func backFromPicker() {
        model.endSoundPreview()
        if divisionEditing && divisionChanged { discardDivision = true }
        else if divisionEditing { divisionEditing = false }
        else { picker = nil }
    }
    private func requestCancel() {
        dismissTextInput()
        if dirty { discardChanges = true } else { cancel() }
    }

    private func commitSong() {
        if let draftNames { chartDisplay.setNames(draftNames) }
        if let basis = draftChart?.sixBasedMinor, basis != chartAtOpen.sixBasedMinor, draftChart?.minorNumberingApplies == true {
            UserDefaults.standard.set(basis, forKey: ChartDisplayPreferences.minorNumbersDefault)
        }
        save(editedSong)
    }

    private func requestSave() {
        text.rename(text.name)
        guard canSave else { return }
        dismissTextInput()
        let affectedSetlists = model.setlists.filter { list in
            membershipChanges[list.id] ?? list.songs.contains { $0.id == initial.id }
        }
        if !isNew && contentChanged && !affectedSetlists.isEmpty {
            affectedSetlistNames = affectedSetlists.map(\.name)
            confirmingSharedSave = true
        } else {
            commitSong()
        }
    }

    private func fields(previewHeight: CGFloat) -> some View {
        @Bindable var fields = text
        return VStack(alignment: .leading, spacing: 4) {
            if let picker {
                if picker == "division" {
                    DivisionPanel(rhythm: $draft, editing: $divisionEditing, draftChanged: $divisionChanged, playing: false, p: p, stopPreview: model.endSoundPreview)
                } else if picker == "sound" {
                    SoundFamilies(selectedSound: draft.sound, p: p) { sound in
                        draft.sound = sound
                        model.previewRhythm(draft)
                    }
                } else if picker == "tempo" {
                    TempoKeypad(initial: draft.bpm, title: "SET TEMPO", p: p, feedback: model.tickFeedback) { bpm in
                        draft.bpm = bpm
                        self.picker = nil
                    }
                } else {
                    MeterPicker(rhythm: $draft, customMeter: $customMeter, p: p,
                                feedback: model.tickFeedback, finishSelection: {})
                }
            } else {
                section(.name) {
                    SongNameInput(text: text, p: p).frame(minHeight: 22).padding(.horizontal, 15).padding(.vertical, 11).insetPanel(p, radius: 10)
                    if text.nameTaken {
                        Text("A song with this name already exists.")
                            .font(.footnote)
                            .foregroundStyle(SongPaper.sectionInk(p.dark))
                            .accessibilityIdentifier("song-name-conflict")
                    }
                }

                songSetup
                section(.chart) {
                    if chart.sections.isEmpty {
                        Button(action: openChartEditor) {
                            Label("Add chord chart", systemImage: "plus").font(.subheadline)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("song-chart")
                        .padding(.vertical, 4)
                        .insetPanel(p, radius: 10)
                    } else {
                        ScrollView {
                            Button(action: openChartEditor) {
                                SongChartSheet(title: text.name, bpm: draft.bpm, beats: draft.beats, denominator: draft.denominator,
                                               chart: chart, letters: usesNames, showsShapes: chart.prefersCapoShapes != false,
                                               editing: false, sectionID: nil, selectedChord: nil, selectSection: { _ in },
                                               selectChord: { _, _ in }, setKey: {}, setLocalKey: { _ in }, setShapes: { _ in },
                                               addSection: {}, repeatRow: { _, _ in }, dark: p.dark, display: chartDisplay,
                                               inlineWidth: chartWidth)
                                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { chartWidth = max(1, $0) }
                                    .padding(.horizontal, 12)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Edit chord chart")
                            .accessibilityIdentifier("song-chart")
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { chartContentHeight = $0 }
                        }
                        .frame(height: min(previewHeight, chartContentHeight ?? previewHeight))
                        .clipped()
                        .accessibilityIdentifier("song-chart-preview")
                        .padding(.vertical, 5)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .insetPanel(p, radius: 10)
                    }
                }
                section(.notes) {
                    TextField("", text: $fields.notes, axis: .vertical).accessibilityLabel("Notes").lineLimit(2...5).padding(.horizontal, 15).padding(.vertical, 10).insetPanel(p, radius: 10).accessibilityIdentifier("song-notes").focused($typing, equals: .notes)
                        .contentShape(Rectangle()).simultaneousGesture(TapGesture().onEnded { typing = .notes })
                }
                if let addToSetlist {
                    Button(action: addToSetlist) {
                        Label("Manage setlists", systemImage: "music.note.list").frame(maxWidth: .infinity, minHeight: 44)
                    }.buttonStyle(HardwareButtonStyle(p: p)).accessibilityIdentifier("editor-add-to-setlist")
                }
            }
        }
    }
    private func section<Content: View>(_ item: SongSection, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 0) {
                Text(L10n.text(item.rawValue))
                    .font(.footnote)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("song-group-\(item.rawValue)")
                if item == .chart { Spacer() }
                if item == .chart, !chart.sections.isEmpty {
                    Menu {
                        Button {
                            dismissTextInput()
                            editingChart = true
                        } label: {
                            Label("Edit", systemImage: "pencil")
                        }.accessibilityIdentifier("song-menu-edit-chart")
                        Divider()
                        Button(role: .destructive) { confirmingChartDeletion = true } label: {
                            Label("Delete", systemImage: "trash")
                        }.accessibilityIdentifier("song-delete-chart")
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.body.weight(.semibold)).frame(width: 44, height: 44).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel("Chord chart options")
                        .accessibilityIdentifier("song-chart-options")
                        .alert("Delete chord chart?", isPresented: $confirmingChartDeletion) {
                            Button("Cancel", role: .cancel) {}
                            Button("Delete", role: .destructive) {
                                var metadata = SongChart(tonic: chart.tonic, sixBasedMinor: chart.sixBasedMinor,
                                                         prefersChordNames: chart.prefersChordNames, mode: chart.mode)
                                metadata.capo = chart.capo
                                metadata.prefersCapoShapes = chart.prefersCapoShapes
                                draftChart = metadata
                            }
                        }
                }
            }.frame(minHeight: 30).foregroundStyle(p.muted)
            content()
        }
    }

    private var songSetup: some View {
        VStack(spacing: 2) {
            Button {
                setupExpanded.toggle()
            } label: {
                HStack(spacing: 6) {
                    Text("Time & key")
                        .font(.footnote)
                    Image(systemName: setupExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .accessibilityHidden(true)
                }
                .foregroundStyle(p.muted)
                .frame(maxWidth: .infinity, minHeight: 30, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(.isHeader)
            .accessibilityLabel(L10n.text("Time & key") + ", " + L10n.text(setupExpanded ? "Collapse" : "Expand"))
            .accessibilityIdentifier("song-details-setup")

            VStack(spacing: 0) {
                field("BPM", value: String(draft.bpm), route: "tempo", icon: .tempo)
                Divider()
                field("METER", value: "\(draft.beats)/\(draft.denominator)", route: "meter", icon: .meter(draft.beats, draft.denominator))
                Divider()
                harmonyMenu("Key", value: keySummary, id: "song-key", icon: .key) {
                    harmonyChoice(L10n.text("Unspecified"), selected: chart.tonic == nil) { changeKey(nil, mode: chart.mode) }
                    ForEach(SongChart.pitches.indices, id: \.self) { pitch in
                        harmonyChoice(SongChart.pitchLabel(pitch), selected: chart.tonic == pitch) {
                            changeKey(pitch, mode: chart.mode)
                        }
                    }
                }
                if setupExpanded {
                    setupGroup("Metronome") {
                        settingRow("DIVISION", route: "division", icon: .division) {
                            RhythmScore(rhythm: draft, color: p.ink, alignsTrailingInk: true).frame(width: 90, height: 40)
                        }
                        field("SOUND", value: InstrumentSound(rawValue: draft.sound)?.title ?? "", route: "sound", icon: .sound, secondary: true)
                    }
                    setupGroup("Harmony") {
                        harmonyMenu("Mode", value: L10n.text(chart.mode?.rawValue ?? "Unspecified"), id: "song-mode", icon: .mode, secondary: true) {
                            harmonyChoice(L10n.text("Unspecified"), selected: chart.mode == nil) { changeKey(chart.tonic, mode: nil) }
                            ForEach(SongChart.Mode.allCases, id: \.self) { mode in
                                harmonyChoice(L10n.text(mode.rawValue), selected: chart.mode == mode) { changeKey(chart.tonic, mode: mode) }
                            }
                        }
                        harmonyMenu("Notation", value: L10n.text(usesNames ? "Chord names" : "Nashville numbers"), id: "song-notation", icon: .notation, secondary: true) {
                            ForEach([false, true], id: \.self) { names in
                                harmonyChoice(L10n.text(names ? "Chord names" : "Nashville numbers"), selected: names == usesNames) {
                                    var updated = chart
                                    updated.prefersChordNames = names
                                    draftChart = updated
                                    draftNames = names
                                }.disabled(names && chart.tonic == nil)
                            }
                        }
                    }
                }
            }
            .insetPanel(p, radius: 12)
        }
    }

    private var keySummary: String {
        guard let tonic = chart.tonic else { return L10n.text("Unspecified") }
        let name = SongChart.pitchLabel(tonic)
        switch chart.mode {
        case .minor: return name + "m"
        case .harmonicMinor, .dorian: return name + " " + L10n.text(chart.mode!.rawValue)
        default: return name
        }
    }

    private func changeKey(_ tonic: Int?, mode: SongChart.Mode?) {
        var arrangement = SongChartDraft(chart: chart, defaultDuration: nil)
        arrangement.setKey(tonic.map { .init(tonic: $0, mode: mode) }, at: .song)
        arrangement.chart.mode = mode
        draftChart = arrangement.chart
    }

    private func harmonyChoice(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            if selected { Label(title, systemImage: "checkmark") } else { Text(verbatim: title) }
        }
    }

    private func harmonyMenu<Options: View>(_ title: String, value: String, id: String,
                                             icon: SongSettingIcon, secondary: Bool = false,
                                             @ViewBuilder options: () -> Options) -> some View {
        Menu(content: options) {
            HStack {
                settingLabel(title, icon: icon)
                Spacer(minLength: 2)
                Text(verbatim: value).font(.system(size: secondary ? 15 : 17, weight: .medium))
                    .lineLimit(1).minimumScaleFactor(0.85).layoutPriority(1)
                Image(systemName: "chevron.up.chevron.down").font(.caption)
            }.foregroundStyle(p.ink).padding(.horizontal, 16).frame(minHeight: 42).contentShape(Rectangle())
        }.accessibilityLabel(L10n.text(title)).accessibilityValue(value).accessibilityIdentifier(id)
    }

    private func setupGroup<Rows: View>(_ key: String, @ViewBuilder rows: () -> Rows) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 9) {
                Rectangle().fill(p.muted.opacity(0.4)).frame(height: 1).accessibilityHidden(true)
                Text(L10n.text(key))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(p.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .layoutPriority(1)
                    .accessibilityAddTraits(.isHeader)
                Rectangle().fill(p.muted.opacity(0.4)).frame(height: 1).accessibilityHidden(true)
            }
            .padding(.horizontal, 16)
            .padding(.top, 15)
            rows()
        }
    }

    private func settingLabel(_ title: String, icon: SongSettingIcon) -> some View {
        HStack(spacing: 9) {
            icon.glyph
                .foregroundStyle(Color(hex: 0xF4F0E5))
                .font(.system(size: 14, weight: .medium))
                .frame(width: 19)
                .background {
                    let stamp = RoundedRectangle(cornerRadius: 5, style: .continuous)
                    stamp.fill(Color(hex: 0x504E47))
                        .overlay {
                            stamp.fill(LinearGradient(colors: [p.light.opacity(0.04), .clear],
                                                      startPoint: .topLeading, endPoint: .bottomTrailing))
                        }
                        .overlay {
                            stamp.strokeBorder(LinearGradient(colors: [p.light.opacity(0.18), .clear, .black.opacity(0.08)],
                                                              startPoint: .topLeading, endPoint: .bottomTrailing),
                                               lineWidth: 0.55)
                        }
                        .shadow(color: .black.opacity(0.12), radius: 0.65, y: 0.45)
                        .frame(width: 25, height: 25)
                }
                .accessibilityHidden(true)
            Text(L10n.text(title))
                .font(.subheadline)
        }
        .foregroundStyle(p.ink)
    }

    private func openChartEditor() {
        dismissTextInput()
        editingChart = true
    }

    private func field(_ title: String, value: String, route: String, icon: SongSettingIcon, secondary: Bool = false) -> some View {
        settingRow(title, route: route, icon: icon) {
            Text(value).font(.system(size: secondary ? 15 : 17, weight: .medium))
        }
    }
    private func settingRow<Value: View>(_ title: String, route: String, icon: SongSettingIcon,
                                         @ViewBuilder value: () -> Value) -> some View {
        Button { dismissTextInput(); picker = route } label: {
            HStack {
                settingLabel(title, icon: icon)
                Spacer()
                value()
                Image(systemName: "chevron.right").font(.caption)
            }.padding(.horizontal, 16).frame(minHeight: 42).contentShape(Rectangle())
        }.buttonStyle(InsetRowButtonStyle(p: p)).accessibilityIdentifier("song-\(route)")
    }

}
