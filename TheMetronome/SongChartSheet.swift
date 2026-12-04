import SwiftUI
import UIKit

enum SongPaper {
    static func font(_ size: CGFloat) -> Font {
        InstrumentType.value(size)
    }
    static func uiFont(_ size: CGFloat) -> UIFont {
        UIFont(name: "HelveticaNeue-Medium", size: size) ?? .systemFont(ofSize: size, weight: .medium)
    }
    static func sectionInk(_ dark: Bool) -> Color { Color(hex: dark ? 0xFFABA0 : 0x91362C) }
    static func background(_ dark: Bool) -> Color { Color(hex: dark ? 0x292B28 : 0xF3EFE6) }
    static func ink(_ dark: Bool) -> Color { Color(hex: dark ? 0xECE7DB : 0x262622) }
}

struct SongChordInk: View {
    let symbol: String
    let size: CGFloat
    static func runs(_ symbol: String) -> [(String, CGFloat)] {
        let parts = symbol.split(separator: "/", maxSplits: 1).map(String.init)
        let head = parts.first ?? symbol
        var root = String(head.prefix(1))
        var rest = String(head.dropFirst())
        if root == "b" || root == "#" {
            root += rest.prefix(1); rest = String(rest.dropFirst())
        } else if rest.first == "b" || rest.first == "#" {
            root += rest.prefix(1); rest = String(rest.dropFirst())
        }
        var result: [(String, CGFloat)] = [(root, 1)]
        if !rest.isEmpty { result.append((rest, 0.7)) }
        if parts.count == 2 { result.append(("/" + parts[1], 0.74)) }
        return result
    }
    static func nominalWidth(_ symbol: String, at size: CGFloat) -> CGFloat {
        runs(symbol).reduce(0) { width, run in
            width + (run.0 as NSString).size(withAttributes: [.font: SongPaper.uiFont(size * run.1)]).width
        }
    }
    var body: some View {
        // Use the same medium weight and baseline for roots and suffixes.
        Self.runs(symbol).reduce(Text("")) { $0 + Text($1.0).font(SongPaper.font(size * $1.1)) }
            .lineLimit(1).minimumScaleFactor(0.65)
    }

}

struct ChartDisplayPreferences: DynamicProperty {
    struct Values: Codable {
        var sizeStep: Double
        var barsPerLine: Int
        var barlines: Bool
        var names: Bool?
    }

    struct Library: Codable {
        var defaults: Values?
        var songs: [UUID: Values] = [:]
    }

    let songID: UUID?
    final class Store: ObservableObject {
        static let shared = Store()
        @Published private(set) var library: Library
        private let defaults: UserDefaults
        init(defaults: UserDefaults = .standard) {
            self.defaults = defaults
            library = defaults.data(forKey: "chart.display.library")
                .flatMap { try? JSONDecoder().decode(Library.self, from: $0) } ?? Library()
        }
        func save(_ next: Library) {
            guard let data = try? JSONEncoder().encode(next) else { return }
            defaults.set(data, forKey: "chart.display.library")
            library = next
        }
    }
    @ObservedObject private var store: Store
    init(songID: UUID? = nil, store: Store = .shared) {
        self.songID = songID
        self.store = store
    }
    private var editsAllSongs = false
    func scopedToAllSongs(_ all: Bool) -> Self {
        var copy = self
        copy.editsAllSongs = all
        return copy
    }
    private var values: Values {
        let saved = store.library
        if let songID, let song = saved.songs[songID] { return song }
        let old = UserDefaults.standard
        return saved.defaults ?? Values(sizeStep: old.double(forKey: "chart.display.sizeStep"),
                                        barsPerLine: old.integer(forKey: "chart.display.barsPerLine"),
                                        barlines: old.bool(forKey: "chart.display.barlines"))
    }
    private func update(_ edit: (inout Values) -> Void) {
        guard let songID else { return }
        var saved = store.library
        var song = values
        edit(&song)
        if editsAllSongs { saved = Library(defaults: song) }
        else { saved.songs[songID] = song }
        store.save(saved)
    }
    func applyToAll(names: Bool) {
        var settings = values
        settings.names = names
        store.save(Library(defaults: settings))
    }
    func resolved(_ chart: SongChart) -> SongChart {
        var chart = chart
        if let names = values.names { chart.prefersChordNames = names && chart.tonic != nil }
        return chart
    }
    static let minorNumbersDefault = "chart.newSong.sixBasedMinor"
    static func newChart() -> SongChart {
        SongChart(sixBasedMinor: UserDefaults.standard.object(forKey: minorNumbersDefault) as? Bool ?? true)
    }
    func setNames(_ names: Bool) { update { $0.names = names } }
    var sizeStep: Double {
        get { values.sizeStep }
        nonmutating set { update { $0.sizeStep = newValue } }
    }
    var barsPerLine: Int {
        get { values.barsPerLine }
        nonmutating set { update { $0.barsPerLine = newValue } }
    }
    var barlines: Bool {
        get { values.barlines }
        nonmutating set { update { $0.barlines = newValue } }
    }
    var columnCount: Int { barsPerLine > 0 ? barsPerLine : .max }
    enum Size: Int, CaseIterable {
        case xs = -2, s, m, l, xl
        var label: String { String(describing: self).uppercased() }
        var stepLabel: String {
            switch self {
            case .xs: "−2"
            case .s: "−1"
            case .m: "0"
            case .l: "+1"
            case .xl: "+2"
            }
        }
    }
    var chordSize: Size {
        get {
            // Earlier sliders had one extra stop above XL.
            Size(rawValue: Int(min(2, max(-2, sizeStep.rounded())))) ?? .m
        }
        nonmutating set { sizeStep = Double(newValue.rawValue) }
    }
    var chordScale: CGFloat { pow(1.16, CGFloat(chordSize.rawValue)) }
}

extension View {
    func chartPaperSurface(_ palette: InstrumentPalette, skin: ControlSkin) -> some View {
        let outline = RoundedRectangle(cornerRadius: 18, style: .continuous)
        let paper = SongPaper.background(palette.dark)
        return background {
            if skin == .sculpted {
                outline.fill(paper.shadow(.inner(color: .black.opacity(palette.dark ? 0.34 : 0.13), radius: 3, x: 0, y: 2)))
            } else {
                outline.fill(paper).overlay { outline.strokeBorder(palette.edge.opacity(0.22), lineWidth: 1) }
            }
        }
    }
}

struct SongChartSheet: View {
    let title: String
    let bpm: Int
    let beats: Int
    let denominator: Int
    let chart: SongChart
    let letters: Bool
    let showsShapes: Bool
    let editing: Bool
    let sectionID: UUID?
    let selectedChord: UUID?
    let selectSection: (UUID) -> Void
    let selectChord: (UUID, UUID) -> Void
    let setKey: () -> Void
    let setLocalKey: (SongChart.KeyLocation) -> Void
    let setShapes: (Bool) -> Void
    let addSection: () -> Void
    let repeatRow: (UUID, Int) -> Void
    private static let viewportInset: CGFloat = 10
    var metadataPositionChanged: ((CGFloat) -> Void)? = nil
    var sectionPicker: AnyView? = nil
    var sectionOptionsExpanded = false
    var titleIdentifier = "chart-title"
    var notes: String? = nil
    var ghostChord: String? = nil
    var acceptGhost: (() -> Void)? = nil
    var sectionGhost: AnyView? = nil
    @State private var collapsedSections: Set<UUID> = []
    var dark = false
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .title2) private var chordSize: CGFloat = 31
    var display = ChartDisplayPreferences()
    var inlineWidth: CGFloat? = nil

    private var estimatedHeight: CGFloat {
        135 + chart.sections.reduce(CGFloat(0)) { total, section in
            let rows = SongChart.rows(section, beatsPerBar: beats).count
            return total + 66 + CGFloat(rows) * 60 + (section.lyrics.isEmpty ? 0 : CGFloat(section.lyrics.components(separatedBy: "\n").count) * 25)
        }
    }
    var body: some View {
        if let inlineWidth {
            inlineSections(width: inlineWidth)
        } else {
            fullSheet
        }
    }

    private var fullSheet: some View {
        GeometryReader { geometry in
            let keys = chart.keyMap
            let repeats = chart.repeatedSections(beats: beats, keys: keys)
            let compact = !editing && !typeSize.isAccessibilitySize && estimatedHeight > geometry.size.height
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: compact ? 12 : 22) {
                        VStack(alignment: .leading, spacing: compact ? 2 : 9) {
                            songHeading(compact).id("chart-top")
                            metadata
                                .onGeometryChange(for: CGFloat.self) { geometry in
                                    geometry.frame(in: .named("chartContent")).midY + Self.viewportInset
                                } action: { metadataPositionChanged?($0) }
                            if chart.capoFret > 0 { capoControls }
                        }
                        if editing, chart.sections.isEmpty, sectionPicker == nil {
                            ChartAddSectionButton(p: InstrumentPalette(dark: dark), expanded: true, action: addSection)
                                .accessibilityIdentifier("chart-empty-add")
                        }
                        ForEach(chart.sections) { section in
                            sectionView(section, repeatedFrom: repeats[section.id], keys: keys, compact: compact, inkSize: min(38, chordSize) * display.chordScale, width: max(1, geometry.size.width - 40))
                                .id(section.id)
                            if section.id == sectionID, let sectionPicker { sectionPicker.id("section-picker") }
                        }
                        if let notes, !notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Notes").font(.subheadline).foregroundStyle(.secondary)
                                Text(verbatim: notes).fixedSize(horizontal: false, vertical: true)
                                    .accessibilityIdentifier("import-song-notes")
                            }
                        }
                        if chart.sections.isEmpty, let sectionPicker { sectionPicker.id("section-picker") }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 20)
                        .padding(.top, compact ? 4 : 8).padding(.bottom, compact ? 4 : 6)
                        .coordinateSpace(name: "chartContent")
                }.id(editing).scrollDismissesKeyboard(.interactively).scrollIndicators(.hidden)
                    .accessibilityIdentifier("chart-paper")
                    .onChange(of: sectionPicker != nil) { _, open in
                        if open { proxy.scrollTo("section-picker", anchor: .bottom) }
                    }
                    .onChange(of: sectionOptionsExpanded) { _, expanded in
                        if expanded { proxy.scrollTo("section-picker", anchor: .bottom) }
                    }
                    .onChange(of: chart) { old, new in
                        guard editing, selectedChord == nil, let sectionID else { return }
                        let previous = old.sections.first { $0.id == sectionID }
                        let current = new.sections.first { $0.id == sectionID }
                        if previous?.chords.last?.id != current?.chords.last?.id || previous?.lineBreaks != current?.lineBreaks {
                            collapsedSections.remove(sectionID)
                            proxy.scrollTo("chart-end-\(sectionID.uuidString)", anchor: .bottom)
                        }
                    }
                    .padding(.vertical, Self.viewportInset)
            }
        }
    }
    @ViewBuilder private func editableLabel<Content: View>(action: @escaping () -> Void, @ViewBuilder label: () -> Content) -> some View {
        if editing { Button(action: action, label: label).buttonStyle(.plain) }
        else { label() }
    }

    private func songHeading(_ compact: Bool) -> some View {
        Text(title).font(InstrumentType.display(compact ? 36 : 42)).fixedSize(horizontal: false, vertical: true)
            .padding(.bottom, 5).overlay(alignment: .bottom) { Rectangle().frame(height: 1) }
            .accessibilityIdentifier(titleIdentifier)
    }
    private var metadata: some View {
        HStack(spacing: 12) {
            editableLabel(action: setKey) {
                Text(verbatim: "KEY = " + (chart.tonic.map(SongChart.pitchLabel) ?? "—")
                    + (chart.mode == .minor ? "m" : chart.mode.map { " " + L10n.text($0.rawValue) } ?? "")
                    + (!letters && chart.usesMinorSix ? " · 1 = " + chart.display("b3", letters: true) : ""))
                    .technical(12, spacing: 0.8).frame(minHeight: 44)
            }.accessibilityIdentifier("chart-key")
            Text("\(bpm) BPM").technical(12, spacing: 0.8).accessibilityLabel("\(bpm) BPM")
            Text("\(beats)/\(denominator)").technical(12, spacing: 0.8)
        }.foregroundStyle(InstrumentPalette(dark: dark).pulseSecondary)
    }
    private var capoControls: some View {
        HStack(spacing: 8) {
            editableLabel(action: setKey) {
                Text(L10n.text("Capo") + " \(chart.capoFret)").technical(12, spacing: 0.8).frame(minHeight: 44)
            }.accessibilityIdentifier("chart-capo")
            HStack(spacing: 2) {
                capoOption("Shapes", shapes: true)
                capoOption("Concert", shapes: false)
            }.padding(2).insetPanel(InstrumentPalette(dark: dark), radius: 12)
        }.foregroundStyle(InstrumentPalette(dark: dark).pulseSecondary)
    }

    private func capoOption(_ label: String, shapes: Bool) -> some View {
        let selected = letters && showsShapes == shapes
        return Button { setShapes(shapes) } label: {
            Text(L10n.text(label)).font(InstrumentType.value(13)).padding(.horizontal, 8)
                .frame(minWidth: 44, minHeight: 40)
        }
        .buttonStyle(InstrumentSelectionButtonStyle(p: InstrumentPalette(dark: dark), selected: selected))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(shapes ? "chart-capo-shapes" : "chart-capo-concert")
    }

    private func inlineSections(width: CGFloat) -> some View {
        let keys = chart.keyMap
        let repeats = chart.repeatedSections(beats: beats, keys: keys)
        return VStack(alignment: .leading, spacing: 10) {
            ForEach(chart.sections) { section in
                sectionView(section, repeatedFrom: repeats[section.id], keys: keys, compact: true, inkSize: min(24, chordSize * 0.60) * display.chordScale, width: width, inlinePreview: true)
            }
        }
    }

    private func sectionView(_ section: SongChart.Section, repeatedFrom: String?, keys: SongChart.KeyMap, compact: Bool, inkSize: CGFloat, width: CGFloat, inlinePreview: Bool = false) -> some View {
        let rows = SongChart.rows(section, beatsPerBar: beats)
        let active = editing && section.id == sectionID && selectedChord == nil && sectionPicker == nil
        let trailingBreak = section.chords.last.map { section.lineBreaks?.contains($0.id) == true } ?? false
        let changes = Dictionary(uniqueKeysWithValues: section.chords.compactMap { chord in
            chord.keyChange.map { (chord.id, $0) }
        })
        let timing = [section.meter.map { "\($0.beats)/\($0.denominator)" }, section.bpm.map { "\($0) BPM" }]
            .compactMap { $0 }.joined(separator: " · ")
        return VStack(alignment: .leading, spacing: compact ? 3 : 8) {
            let canFold = !inlinePreview && (!section.chords.isEmpty || !section.lyrics.isEmpty || section.trailingKeyChange != nil)
            let folded = canFold && collapsedSections.contains(section.id)
            HStack(spacing: 8) {
            editableLabel(action: { selectSection(section.id) }) {
                Text(section.name + (section.tonic.map { " · " + SongChart.pitchLabel($0) } ?? "") + (timing.isEmpty ? "" : " · " + timing))
                    .font(SongPaper.font(inlinePreview ? 17 : (compact ? 21 : 23)))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 4)
                    .overlay(alignment: .bottom) { Rectangle().frame(height: 1) }
                    .foregroundStyle(SongPaper.sectionInk(dark))
                    .frame(minHeight: inlinePreview ? 30 : 40, alignment: .leading)
            }.accessibilityIdentifier("chart-section-\(section.id)")
                if canFold {
                    Button {
                        if folded { collapsedSections.remove(section.id) } else { collapsedSections.insert(section.id) }
                    } label: {
                        Image(systemName: folded ? "chevron.forward" : "chevron.down")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(SongPaper.sectionInk(dark))
                            .frame(width: 44, height: 44, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L10n.text(folded ? "Expand" : "Collapse") + " " + section.name)
                    .accessibilityIdentifier("chart-fold-" + section.name)
                }
                if let repeatedFrom {
                    Text(verbatim: L10n.format("Repeats %@", repeatedFrom))
                        .font(.subheadline).foregroundStyle(.secondary)
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("chart-repeat-reference")
                }
            }
            if !folded {
            ForEach(rows.indices, id: \.self) { row in
                let cursor = active && row == rows.count - 1 && !trailingBreak
                let repeats = section.rowRepeats?[String(row)] == 2
                wrappedRow(rows[row], section: section, row: row, keys: keys, changes: changes,
                           compact: compact, inkSize: inkSize, width: width, repeats: repeats, cursor: cursor)
            }
            if (active || section.trailingKeyChange != nil) && (rows.isEmpty || trailingBreak || !active) {
                trailingControls(section, cursor: active)
            }
            if !section.lyrics.isEmpty {
                Text(section.lyrics).font(compact ? .callout : .body).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true).padding(.top, 5)
            }
            }
            Color.clear.frame(height: 1).id("chart-end-\(section.id.uuidString)")
        }.frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("chart-group-\(section.id)")
    }
    private func wrappedRow(_ measures: [SongChart.Measure], section: SongChart.Section, row: Int,
                            keys: SongChart.KeyMap, changes: [UUID: SongChart.KeyChange],
                            compact: Bool, inkSize: CGFloat, width: CGFloat, repeats: Bool, cursor: Bool) -> some View {
        let untimed = measures.allSatisfy { $0.parts.first?.beats == nil }
        let spacing: CGFloat = untimed ? 8 : 12
        let repeatWidth: CGFloat = 30
        let available = max(1, width - (repeats ? repeatWidth + spacing : 0))
        let widths = measures.map { measureWidth($0, keys: keys, changes: changes, size: inkSize, untimed: untimed) }
        let lines = chartLineRanges(widths, available: available, spacing: spacing, limit: display.columnCount)
        let cursorWidth: CGFloat = (ghostChord != nil || sectionGhost != nil ? 44 : 30) + (section.trailingKeyChange.map {
            (markTitle($0) as NSString).size(withAttributes: [.font: UIFont.systemFont(ofSize: 13, weight: .medium)]).width + 18
        } ?? 0)
        let lastLineWidth = lines.last.map { line in
            line.reduce(CGFloat(0)) { $0 + min(available, widths[$1]) } + CGFloat(line.count - 1) * spacing
        } ?? 0
        let inlineCursor = cursor && (lines.last?.count ?? 0) < display.columnCount && lastLineWidth + spacing + cursorWidth <= available

        return VStack(alignment: .leading, spacing: compact ? 3 : 8) {
            ForEach(lines, id: \.lowerBound) { line in
                let last = line.upperBound == measures.count
                HStack(alignment: .top, spacing: spacing) {
                    ForEach(line, id: \.self) { index in
                        let fitted = min(available, widths[index])
                        measureView(measures[index], section: section.id, keys: keys, changes: changes,
                                    compact: compact, inkSize: inkSize, scale: fitted / widths[index])
                            .frame(width: fitted)
                            .overlay(alignment: .trailing) {
                                if display.barlines && !untimed && index + 1 < line.upperBound {
                                    Rectangle().fill(.secondary.opacity(0.35)).frame(width: 1, height: inkSize).offset(x: spacing / 2)
                                        .allowsHitTesting(false).accessibilityHidden(true)
                                }
                            }
                    }
                    if last && repeats {
                        Text("×2").font(SongPaper.font(20)).frame(width: repeatWidth, height: 50)
                            .accessibilityIdentifier("chart-row-repeat-\(row)")
                    }
                    if last && inlineCursor { trailingControls(section).frame(width: max(1, available - lastLineWidth - spacing), alignment: .leading) }
                }.contextMenu {
                    if editing { Button(repeats ? "Remove ×2" : "Row ×2") { repeatRow(section.id, row) } }
                }
            }
            if cursor && !inlineCursor { trailingControls(section) }
        }
    }

    private func partSymbol(_ part: SongChart.Measure.Part, keys: SongChart.KeyMap) -> String {
        chart.usingKey(keys.chords[part.chordID], shapes: showsShapes).display(part.symbol, letters: letters)
    }

    private func markTitle(_ change: SongChart.KeyChange) -> String {
        "→ " + SongChart.pitchLabel(change.tonic) + (change.mode.map { " " + L10n.text($0.rawValue) } ?? "")
    }

    @ViewBuilder private func keyMark(_ change: SongChart.KeyChange, at location: SongChart.KeyLocation) -> some View {
        let label = Text(markTitle(change)).font(InstrumentType.value(13))
            .lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 5).padding(.vertical, 3)
            .foregroundStyle(SongPaper.sectionInk(dark))
            .background(SongPaper.sectionInk(dark).opacity(0.10), in: RoundedRectangle(cornerRadius: 5))
        if editing {
            Button { setLocalKey(location) } label: {
                label.frame(minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityIdentifier("chart-key-mark")
        } else {
            label.accessibilityIdentifier("chart-key-mark")
        }
    }

    private func measureWidth(_ measure: SongChart.Measure, keys: SongChart.KeyMap, changes: [UUID: SongChart.KeyChange], size: CGFloat, untimed: Bool) -> CGFloat {
        let widths = measure.parts.map { part -> CGFloat in
            let symbol = part.continuation ? "—" : partSymbol(part, keys: keys)
            let labelWidth = (!part.continuation ? changes[part.chordID] : nil).map {
                (markTitle($0) as NSString).size(withAttributes: [.font: UIFont.systemFont(ofSize: 13, weight: .medium)]).width + 17
            } ?? 0
            return max(34, SongChordInk.nominalWidth(symbol, at: size * 1.1) + 8) + labelWidth
        }
        return max(untimed ? 38 : 58, widths.reduce(0, +) + CGFloat(max(0, widths.count - 1)) * 8)
    }

    private func trailingControls(_ section: SongChart.Section, cursor: Bool = true) -> some View {
        let location = SongChart.KeyLocation.end(section.id)
        return HStack(spacing: 5) {
            if let change = section.trailingKeyChange {
                keyMark(change, at: location)
            }
            if cursor, let sectionGhost {
                sectionGhost
            } else if cursor {
                if ghostChord == nil {
                Button { setLocalKey(location) } label: {
                    Rectangle().frame(width: 2, height: 25).frame(minWidth: 30, minHeight: 50, alignment: .leading)
                        .contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .accessibilityLabel("Key from here").accessibilityIdentifier("chart-cursor")
                }
                if let ghostChord, let acceptGhost {
                    Button(action: acceptGhost) {
                        SongChordInk(symbol: ghostChord, size: min(38, chordSize) * display.chordScale)
                            .foregroundStyle(SongPaper.ink(dark).opacity(dark ? 0.58 : 0.53))
                            .frame(minWidth: 44, minHeight: 50, alignment: .leading).contentShape(Rectangle())
                    }.buttonStyle(.plain).contextMenu { Button("Key from here") { setLocalKey(location) } }.accessibilityLabel(L10n.format("Insert %@", ghostChord))
                        .accessibilityIdentifier("chart-inline-chord")
                }
            }
        }
    }

    private func measureView(_ measure: SongChart.Measure, section: UUID, keys: SongChart.KeyMap, changes: [UUID: SongChart.KeyChange], compact: Bool, inkSize: CGFloat, scale: CGFloat) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 8 * scale) {
                ForEach(measure.parts) { part in
                    let symbol = partSymbol(part, keys: keys)
                    let location = SongChart.KeyLocation.chord(section, part.chordID)
                    HStack(alignment: .firstTextBaseline, spacing: 5 * scale) {
                        if let change = changes[part.chordID], !part.continuation {
                            keyMark(change, at: location)
                                .layoutPriority(1)
                        }
                        editableLabel(action: { selectChord(section, part.chordID) }) {
                            SongChordInk(symbol: part.continuation ? "—" : symbol, size: inkSize * scale)
                                .frame(maxWidth: .infinity, minHeight: 44, alignment: .bottomLeading)
                                .padding(.horizontal, scale)
                                .background(selectedChord == part.chordID && editing ? Color.primary.opacity(0.1) : .clear, in: RoundedRectangle(cornerRadius: 5))
                        }
                            .accessibilityLabel(symbol + ", " + (part.beats.map { L10n.format("%@ beats", $0.formatted()) } ?? L10n.text("Untimed")) + (part.continuation ? ", " + L10n.text("Held chord") : ""))
                            .accessibilityIdentifier("chart-chord-\(part.id)")
                            .contextMenu {
                                if editing {
                                    Button("Key from here", systemImage: "arrow.right") { setLocalKey(location) }
                                }
                            }
                    }
                }
            }
            // Reserve the same baseline and underline space in every bar.
            Rectangle().frame(height: 1.3).padding(.top, 3).padding(.horizontal, 1)
                .opacity(measure.split ? 1 : 0)
            if measure.needsBeatMarks, measure.parts.first?.beats != nil {
                Text(measure.parts.map { $0.beats?.formatted() ?? "?" }.joined(separator: " + "))
                    .font(SongPaper.font(13)).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 2)
            }
        }.frame(minHeight: compact ? 50 : 56, alignment: .top)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(measure.split ? "chart-split-bar" : "chart-whole-bar")
    }
}

/// Open corners mark suggestions on paper and on flat keys.
struct ChartRecommendationCorners: View {
    let rank: Int?
    let p: InstrumentPalette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var extensionAmount: CGFloat = 1

    var body: some View {
        CornerMarks(extensionAmount: reduceMotion ? 1 : extensionAmount)
            .stroke(p.ink, style: StrokeStyle(lineWidth: 1, lineCap: .round, lineJoin: .round))
            .opacity(rank.map { [0.64, 0.48, 0.34][min($0, 2)] } ?? 0)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: rank)
        .task(id: rank) {
            guard rank != nil, !reduceMotion else { extensionAmount = 1; return }
            extensionAmount = 0.4
            do { try await Task.sleep(for: .milliseconds(16)) } catch { return }
            withAnimation(.easeOut(duration: 0.164)) { extensionAmount = 1 }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct CornerMarks: Shape {
    var extensionAmount: CGFloat

    var animatableData: CGFloat {
        get { extensionAmount }
        set { extensionAmount = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let inset: CGFloat = 4
        let length = min(7, rect.width / 4, rect.height / 4) * extensionAmount
        let topLeft = CGPoint(x: rect.minX + inset, y: rect.minY + inset)
        let bottomRight = CGPoint(x: rect.maxX - inset, y: rect.maxY - inset)
        var path = Path()
        path.move(to: CGPoint(x: topLeft.x, y: topLeft.y + length))
        path.addLine(to: topLeft)
        path.addLine(to: CGPoint(x: topLeft.x + length, y: topLeft.y))
        path.move(to: CGPoint(x: bottomRight.x - length, y: bottomRight.y))
        path.addLine(to: bottomRight)
        path.addLine(to: CGPoint(x: bottomRight.x, y: bottomRight.y - length))
        return path
    }
}

/// Fit complete measures to the paper without changing the chart's saved rows.
func chartLineRanges(_ widths: [CGFloat], available: CGFloat, spacing: CGFloat, limit: Int = .max) -> [Range<Int>] {
    var lines: [Range<Int>] = []
    var start = 0
    var used: CGFloat = 0
    for (index, width) in widths.enumerated() {
        let fitted = min(available, width)
        if index > start && (index - start == limit || used + spacing + fitted > available) {
            lines.append(start..<index)
            start = index
            used = 0
        }
        used += (index == start ? 0 : spacing) + fitted
    }
    if start < widths.count { lines.append(start..<widths.count) }
    return lines
}

/// Wraps the editor's controls when their available width changes.
struct ChartFlowLayout: Layout {
    var spacing: CGFloat = 12
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        positions(width: proposal.width ?? 320, subviews: subviews).size
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let layout = positions(width: bounds.width, subviews: subviews)
        for (index, view) in subviews.enumerated() {
            view.place(at: CGPoint(x: bounds.minX + layout.points[index].x, y: bounds.minY + layout.points[index].y),
                       proposal: .unspecified)
        }
    }
    private func positions(width: CGFloat, subviews: Subviews) -> (size: CGSize, points: [CGPoint]) {
        var x: CGFloat = 0, y: CGFloat = 0, height: CGFloat = 0
        var points: [CGPoint] = []
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > width { y += height + spacing; x = 0; height = 0 }
            points.append(CGPoint(x: x, y: y))
            x += size.width + spacing; height = max(height, size.height)
        }
        return (CGSize(width: width, height: y + height), points)
    }
}

struct ChartAddSectionButton: View {
    let p: InstrumentPalette
    var expanded = false
    var keyWidth: CGFloat? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: "plus").font(.system(size: 16, weight: .semibold))
                if expanded { Text(L10n.text("New section")).font(InstrumentType.value(15)) }
            }.padding(.horizontal, expanded ? 12 : 0)
                .frame(minWidth: 44, minHeight: 44)
                .frame(width: keyWidth).contentShape(Rectangle())
        }
        .buttonStyle(ChartKeyStyle(p: p, sectionKey: true))
        .accessibilityLabel("Add section")
    }
}

struct ChartKeyStyle: ButtonStyle {
    let p: InstrumentPalette
    var darkKey = false
    var sectionKey = false

    func makeBody(configuration: Configuration) -> some View {
        HardwareButtonStyle(p: p, charcoal: darkKey, radius: 8,
                            faceColor: sectionKey ? Color(hex: 0x91362C) : nil)
            .makeBody(configuration: configuration)
    }
}
