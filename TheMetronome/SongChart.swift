import Foundation

struct SongChart: Codable, Equatable {
    enum Mode: String, CaseIterable, Codable {
        case major = "Major"
        case minor = "Natural minor"
        case harmonicMinor = "Harmonic minor"
        case dorian = "Dorian"

        var chords: [String] {
            switch self {
            case .major: SongChart.basic
            case .minor: ["1m", "2dim", "b3", "4m", "5m", "b6", "b7"]
            case .harmonicMinor: ["1m", "2dim", "b3", "4m", "5", "b6", "7dim"]
            case .dorian: ["1m", "2m", "b3", "4", "5m", "6dim", "b7"]
            }
        }
    }

    struct KeyChange: Codable, Hashable {
        var tonic: Int
        var mode: Mode? = nil
    }

    enum KeyLocation: Equatable {
        case song
        case section(UUID)
        case chord(UUID, UUID)
        case end(UUID)
    }

    struct Chord: Codable, Equatable, Identifiable {
        var id = UUID()
        var symbol: String
        // Counts the song meter's denominator unit; nil means not yet timed.
        var beats: Double?
        var keyChange: KeyChange? = nil
    }
    struct Meter: Codable, Hashable {
        var beats: Int
        var denominator: Int
        var compound: Bool
        var grouping: [Int]? = nil

        var isValid: Bool { (1...12).contains(beats) && [2, 4, 8, 16].contains(denominator) }

        func apply(to rhythm: inout Rhythm) {
            guard isValid else { return }
            rhythm.setMeter(beats: beats, denominator: denominator, compound: compound,
                            grouping: grouping ?? (rhythm.beats == beats ? rhythm.grouping : nil))
        }
    }

    struct Section: Codable, Equatable, Identifiable {
        var id = UUID()
        var name: String
        var chords: [Chord] = []
        var lyrics: String = ""
        var rowRepeats: [String: Int]? = nil
        var tonic: Int? = nil
        // nil preserves legacy four-bar rows; otherwise these chord IDs are the authored line endings.
        var lineBreaks: [UUID]? = nil
        var trailingKeyChange: KeyChange? = nil
        var meter: Meter? = nil
        var bpm: Int? = nil

        var isTitleOnly: Bool {
            chords.isEmpty && lyrics.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && tonic == nil && trailingKeyChange == nil && meter == nil && bpm == nil
                && (rowRepeats?.isEmpty ?? true)
        }

        func beatsPerBar(inheriting beats: Int) -> Int {
            meter.flatMap { $0.isValid ? $0.beats : nil } ?? beats
        }

        func rhythm(inheriting base: Rhythm) -> Rhythm {
            var result = base
            meter?.apply(to: &result)
            if let bpm { result.bpm = min(300, max(20, bpm)) }
            return result
        }
    }
    // Per-song shortcuts are a convenience, never a restriction on chord notation.
    var rememberedKeys: [String: String]? = nil
    var keyboardChords: [String] {
        (1...7).map { degree in
            let saved = rememberedKeys?[String(degree)]
            return saved.flatMap { Self.valid($0) && Self.rootDegree($0) == degree ? $0 : nil } ?? (mode?.chords ?? Self.basic)[degree - 1]
        }
    }
    /// Stores only slots promoted from the song. Explicit pins remain in rememberedKeys.
    var automaticKeys: [Int: String]? = nil

    var songChordSymbols: [String] {
        var seen = Set<String>()
        return sections.flatMap(\.chords).map(\.symbol).filter {
            seen.insert($0).inserted && Self.valid($0)
        }
    }

    var songKeyboardChords: [String] {
        let defaults = keyboardChords
        let assignments = songShortcutAssignments()
        return defaults.indices.map { slot in
            if rememberedKeys?[String(slot + 1)] == defaults[slot] { return defaults[slot] }
            return assignments[slot] ?? defaults[slot]
        }
    }

    fileprivate func songShortcutAssignments(adding symbol: String? = nil) -> [Int: String] {
        let defaults = mode?.chords ?? Self.basic
        var result: [Int: String] = [:]
        var baseSeen = Set<Int>()
        func learn(_ chord: String) {
            guard let degree = Self.rootDegree(chord), (1...7).contains(degree) else { return }
            let slot = degree - 1
            guard result[slot] == nil else { return }
            if defaults[slot] == chord {
                if !baseSeen.insert(slot).inserted { result[slot] = chord }
            } else if Self.valid(chord) {
                result[slot] = chord
            }
        }
        // Replay the written order for older charts too. Two uses establish the
        // plain key before a later inversion can claim it.
        for section in sections {
            for chord in section.chords { learn(chord.symbol) }
        }
        for (slot, chord) in automaticKeys ?? [:] where defaults.indices.contains(slot) {
            guard Self.rootDegree(chord) == slot + 1, Self.valid(chord) else { continue }
            if result[slot] != defaults[slot] { result[slot] = chord }
        }
        if let symbol { learn(symbol) }
        return result
    }

    static func rootDegree(_ symbol: String) -> Int? {
        symbol.first(where: { $0.isNumber }).flatMap { Int(String($0)) }
    }
    static func variants(for degree: Int) -> [String] {
        let root = String(degree)
        return [root, root + "m", "b" + root, "#" + root, root + "7"]
    }
    var tonic: Int? = nil
    var sections: [Section] = []
    // Absence in an older or shared chart retains its original tonic-based numbering.
    var sixBasedMinor: Bool? = nil
    var minorNumberingApplies: Bool { mode == .minor || mode == .harmonicMinor }
    var usesMinorSix: Bool { sixBasedMinor == true && minorNumberingApplies }

    var prefersChordNames: Bool? = nil
    var mode: Mode? = nil
    var capo: Int? = nil
    var prefersCapoShapes: Bool? = nil
    var recentChordVariants: [String: [String]]? = nil

    var capoFret: Int { min(12, max(0, capo ?? 0)) }
    var hasSectionTiming: Bool { sections.contains { !$0.chords.isEmpty && ($0.meter?.isValid == true || $0.bpm != nil) } }

    func variants(for degree: Int, shortcut: String) -> [String] {
        var result: [String] = []
        for symbol in (recentChordVariants?[String(degree)] ?? []) + songChordSymbols + [(mode?.chords ?? Self.basic)[degree - 1]] + Self.variants(for: degree)
            where symbol != shortcut && Self.valid(symbol) && Self.rootDegree(symbol) == degree && !result.contains(symbol) {
            result.append(symbol)
        }
        return result
    }
    /// Quick variations stay in the same harmonic family. The first inversion is
    /// available even on a blank chart, before there is anything to learn from.
    func drawerVariants(for symbol: String) -> [String] {
        guard let degree = Self.rootDegree(symbol) else { return [] }
        let head = String(symbol.prefix { $0 != "/" })
        let root = String(head.prefix(head.first == "#" || head.first == "b" ? 2 : 1))
        let minor = head.dropFirst(root.count).hasPrefix("m") && !head.dropFirst(root.count).hasPrefix("maj")
        let third = (degree + 1) % 7
        let accidental = root.first == "b" ? -1 : root.first == "#" ? 1 : 0
        var delta = (Self.scale[degree - 1] + accidental + (minor || head.contains("dim") ? 3 : 4) - Self.scale[third] + 12) % 12
        if delta > 6 { delta -= 12 }
        var common = [minor ? root + "m7" : root + "sus4", root + "7", root]
        if abs(delta) <= 1 {
            let bass = (delta == -1 ? "b" : delta == 1 ? "#" : "") + String(third + 1)
            common.insert(head + "/" + bass, at: 0)
        }
        let used = (recentChordVariants?[String(degree)] ?? []) + songChordSymbols
        var seen: Set<String> = [symbol]
        return Array((used + common + Self.variants(for: degree)).filter {
            Self.rootDegree($0) == degree && Self.valid($0) && seen.insert($0).inserted
        }.prefix(3))
    }

    static let pitches = ["C", "Db", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B"]
    static func pitchLabel(_ pitch: Int) -> String {
        guard pitches.indices.contains(pitch) else { return "—" }
        return pitches[pitch].replacingOccurrences(of: "b", with: "♭").replacingOccurrences(of: "#", with: "♯")
    }

    static let scale = [0, 2, 4, 5, 7, 9, 11]
    static let basic = ["1", "2m", "3m", "4", "5", "6m", "7"]

    struct KeyMap {
        var chords: [UUID: KeyChange] = [:]
        var starts: [UUID: KeyChange] = [:]
        var ends: [UUID: KeyChange] = [:]
        var following: [UUID: KeyChange] = [:]
    }

    var songKey: KeyChange? {
        tonic.flatMap { Self.pitches.indices.contains($0) ? KeyChange(tonic: $0, mode: mode) : nil }
    }

    var keyMap: KeyMap {
        var keys = KeyMap()
        var running = songKey
        for section in sections {
            // Older charts can override the song key for just one section.
            var local = section.tonic.map { KeyChange(tonic: $0) } ?? running
            keys.starts[section.id] = local
            for chord in section.chords {
                if let change = chord.keyChange {
                    running = change
                    local = change
                }
                keys.chords[chord.id] = local
            }
            if let change = section.trailingKeyChange {
                running = change
                local = change
            }
            keys.ends[section.id] = local
            keys.following[section.id] = running
        }
        return keys
    }

    func keyChange(at location: KeyLocation) -> KeyChange? {
        switch location {
        case .song: songKey
        case .section(let sectionID):
            sections.first { $0.id == sectionID }?.tonic.map { KeyChange(tonic: $0) }
        case .chord(let sectionID, let chordID):
            sections.first { $0.id == sectionID }?.chords.first { $0.id == chordID }?.keyChange
        case .end(let sectionID):
            sections.first { $0.id == sectionID }?.trailingKeyChange
        }
    }

    func forSection(_ id: UUID?) -> SongChart {
        usingKey(id.flatMap { keyMap.starts[$0] } ?? songKey)
    }

    func usingKey(_ key: KeyChange?, shapes: Bool = false) -> SongChart {
        var result = self
        result.tonic = key.map { ($0.tonic - (shapes ? capoFret : 0) + 12) % 12 }
        result.mode = key?.mode
        return result
    }

    /// Preserve both sounding root and bass, including when a new key needs enharmonic spelling.
    func rebase(_ symbol: String, from previous: KeyChange, to next: KeyChange) -> String {
        guard previous.tonic != next.tonic else { return symbol }
        let destination = usingKey(next)
        let name = usingKey(previous).display(symbol, letters: true)
        if let exact = destination.parse(name, letters: true) { return exact }
        let roots = ["1", "b2", "2", "b3", "3", "4", "#4", "5", "b6", "6", "b7", "7"]
        return symbol.split(separator: "/").map { part in
            var suffix = part
            let accidental = suffix.first == "b" ? -1 : (suffix.first == "#" ? 1 : 0)
            if accidental != 0 { suffix.removeFirst() }
            guard let digit = suffix.popFirst(), let degree = digit.wholeNumberValue, (1...7).contains(degree) else {
                return String(part)
            }
            let interval = (previous.tonic - next.tonic + Self.scale[degree - 1] + accidental + 24) % 12
            return roots[interval] + suffix
        }.joined(separator: "/")
    }

    static let sectionNames = [
        "Verse", "Chorus", "Intro", "Pre-chorus", "Bridge", "Outro",
        "Hook", "Post-chorus", "Instrumental", "Interlude", "Solo",
        "Build-up", "Drop", "Breakdown"
    ]

    func sectionRecommendations(after sectionID: UUID?, label: (String) -> String = { $0 }) -> [String] {
        let end = sections.firstIndex { $0.id == sectionID }.map { $0 + 1 } ?? sections.count
        let arrangement = sections.prefix(end).map { section in
            Self.sectionNames.first { name in
                [name, label(name)].contains { base in
                    section.name == base || (section.name.hasPrefix(base + " ") &&
                        Int(section.name.dropFirst(base.count + 1)) != nil)
                }
            }
        }
        let current = arrangement.last.flatMap { $0 }
        let completedTwoCycles = arrangement.filter { $0 == "Verse" }.count >= 2 &&
            arrangement.filter { $0 == "Chorus" }.count >= 2
        if current == "Chorus", completedTwoCycles {
            return arrangement.contains("Bridge") ? ["Outro", "Interlude", "Solo"] : ["Bridge", "Outro", "Interlude"]
        }
        let defaults: [String]
        switch current {
        case nil where arrangement.isEmpty: defaults = ["Intro", "Verse", "Chorus"]
        case "Intro": defaults = ["Verse", "Chorus", "Interlude"]
        case "Verse" where arrangement.contains("Hook"): defaults = ["Hook", "Chorus", "Outro"]
        case "Verse":
            let verseCount = arrangement.filter { $0 == "Verse" }.count
            defaults = ["Pre-chorus", "Chorus", verseCount == 1 ? "Verse" : "Bridge"]
        case "Pre-chorus": defaults = ["Chorus", "Verse", "Bridge"]
        case "Chorus": defaults = ["Verse", "Bridge", "Interlude"]
        case "Bridge": defaults = ["Chorus", "Outro", "Solo"]
        case "Hook": defaults = ["Verse", "Outro", "Instrumental"]
        case "Post-chorus": defaults = ["Verse", "Bridge", "Outro"]
        case "Build-up": defaults = ["Drop", "Breakdown", "Verse"]
        case "Drop": defaults = ["Breakdown", "Verse", "Outro"]
        case "Breakdown": defaults = ["Build-up", "Drop", "Verse"]
        default: defaults = ["Chorus", "Verse", "Outro"]
        }
        var candidates: [String] = []
        if let current {
            for index in arrangement.indices.dropLast().reversed() where arrangement[index] == current {
                if let next = arrangement[index + 1], next != current, !candidates.contains(next) {
                    candidates.append(next)
                }
            }
        }
        for name in defaults where !candidates.contains(name) {
            candidates.append(name)
        }
        return Array(candidates.prefix(3))
    }

    static func valid(_ symbol: String) -> Bool {
        symbol.range(of: #"^[b#]?[1-7](m|m7b5|7b9|m9|13|dim|aug|sus2|sus4|7sus4|maj7|m7|m(?:[mM]aj7|\(maj7\))|7|6|9|add9)?(/[b#]?[1-7])?$"#, options: .regularExpression) != nil
    }
    func display(_ symbol: String, letters: Bool) -> String {
        if !letters, usesMinorSix {
            // Fixed A/C anchors preserve the spelling of roots and slash basses in any key.
            return rebase(symbol, from: .init(tonic: 9), to: .init(tonic: 0))
        }
        guard letters, let tonic, (0..<12).contains(tonic) else { return symbol }
        return symbol.split(separator: "/").map { part in
            var s = String(part), accidental = 0
            if s.first == "b" { accidental = -1; s.removeFirst() }
            if s.first == "#" { accidental = 1; s.removeFirst() }
            guard let first = s.first, let degree = Int(String(first)), (1...7).contains(degree) else { return String(part) }
            s.removeFirst()
            let names = ["C", "D", "E", "F", "G", "A", "B"]
            let naturals = [0, 2, 4, 5, 7, 9, 11]
            let tonicLetter = String(Self.pitches[tonic].prefix(1))
            let letterIndex = ((names.firstIndex(of: tonicLetter) ?? 0) + degree - 1) % 7
            let pitch = (tonic + Self.scale[degree - 1] + accidental + 12) % 12
            var difference = (pitch - naturals[letterIndex] + 12) % 12
            if difference > 6 { difference -= 12 }
            let sign = difference > 0 ? "#" : "b"
            return names[letterIndex] + String(repeating: sign, count: abs(difference)) + s
        }.joined(separator: "/")
    }
    func parse(_ text: String, letters: Bool) -> String? {
        let text = text.replacingOccurrences(of: "♭", with: "b")
            .replacingOccurrences(of: "♯", with: "#")
            .replacingOccurrences(of: "ø7", with: "m7b5")
            .replacingOccurrences(of: "ø", with: "m7b5")
        if !letters {
            guard Self.valid(text) else { return nil }
            return usesMinorSix ? rebase(text, from: .init(tonic: 0), to: .init(tonic: 9)) : text
        }
        guard let tonic, (0..<12).contains(tonic) else { return nil }
        let names = ["C", "D", "E", "F", "G", "A", "B"]
        let naturals = [0, 2, 4, 5, 7, 9, 11]
        let tonicLetter = names.firstIndex(of: String(Self.pitches[tonic].prefix(1)))!
        var parts: [String] = []
        for part in text.split(separator: "/", omittingEmptySubsequences: false) {
            var value = String(part)
            guard let first = value.first, let letter = names.firstIndex(of: String(first)) else { return nil }
            value.removeFirst()
            var offset = 0, accidentalCount = 0
            while value.first == "#" || value.first == "b" {
                offset += value.removeFirst() == "#" ? 1 : -1
                accidentalCount += 1
                if accidentalCount > 2 { return nil }
            }
            let degreeIndex = (letter - tonicLetter + 7) % 7
            let pitch = (naturals[letter] + offset + 24) % 12
            let expected = (tonic + Self.scale[degreeIndex]) % 12
            var difference = (pitch - expected + 12) % 12
            if difference > 6 { difference -= 12 }
            guard abs(difference) <= 1 else { return nil }
            let accidental = difference == 0 ? "" : (difference > 0 ? "#" : "b")
            parts.append(accidental + String(degreeIndex + 1) + value)
        }
        let symbol = parts.joined(separator: "/")
        return Self.valid(symbol) ? symbol : nil
    }

    struct Prediction {
        var lights: [String] = []
        var inline: String?
    }

    static func sectionFamily(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: #"[\s\d]+$"#, with: "", options: .regularExpression).lowercased()
    }

    /// Match the played arrangement and authored rows, independently of copied UUIDs.
    func repeatedSections(beats: Int, keys: KeyMap) -> [UUID: String] {
        struct Entry: Hashable {
            let symbol: String
            let duration: Double?
            let key: KeyChange?
        }
        struct Signature: Hashable {
            let family: String
            let entries: [Entry]
            let start: KeyChange?
            let trailing: KeyChange?
            let sectionTonic: Int?
            let meter: Meter?
            let tempo: Int?
            let lyrics: String
            let rowLengths: [Int]
            let repeats: [String: Int]
        }
        var first = [Signature: String]()
        var matches = [UUID: String]()
        for section in sections where !section.chords.isEmpty {
            let family = Self.sectionFamily(section.name)
            guard !family.isEmpty else { continue }
            let signature = Signature(family: family,
                entries: section.chords.map { Entry(symbol: $0.symbol, duration: $0.beats, key: $0.keyChange) },
                start: keys.starts[section.id], trailing: section.trailingKeyChange, sectionTonic: section.tonic,
                meter: section.meter, tempo: section.bpm, lyrics: section.lyrics,
                rowLengths: Self.rows(section, beatsPerBar: beats).map(\.count), repeats: section.rowRepeats ?? [:])
            if let name = first[signature] { matches[section.id] = name }
            else { first[signature] = section.name }
        }
        return matches
    }

    func prediction(after prefix: [String], keys: [String], priorSections: ArraySlice<Section>, sectionName: String) -> Prediction {
        let scale = mode?.chords ?? Self.basic
        let rules = ["1": ["5","4","6m"], "5": ["1","6m","4"], "6m": ["4","2m","5"],
                     "4": ["5","1","2m"], "2m": ["5","57","1"], "3m": ["6m","4","2m"], "37": ["6m","4","2m"]]
        var scores = Dictionary(uniqueKeysWithValues: scale.map { ($0, 1.0) })
        let opening = [scale[0],scale[3],scale[5]]
        for chord in prefix.last.map({ rules[$0] ?? [scale[0],scale[3],scale[4]] }) ?? opening {
            scores[chord, default: 0] += 2
        }
        let total = scores.values.reduce(0,+)
        scores = scores.mapValues { $0 / total }
        func blend(_ counts: [String: Double], strength: Double) {
            guard !counts.isEmpty else { return }
            let denominator = counts.values.reduce(strength,+)
            scores = scores.mapValues { $0 * strength }
            for (symbol, weight) in counts { scores[symbol, default: 0] += weight }
            scores = scores.mapValues { $0 / denominator }
        }

        let context = Array(prefix.suffix(6))
        var counts = Array(repeating: [String: Double](), count: context.count + 1)
        for section in sections {
            let chords = section.chords
            for i in chords.indices {
                let symbol = chords[i].symbol
                counts[0][symbol, default: 0] += 1
                var length = 0
                while length < min(i, context.count), chords[i-length].keyChange == nil,
                      chords[i-length-1].symbol == context[context.count-length-1] {
                    length += 1
                    counts[length][symbol, default: 0] += 1
                }
            }
        }
        blend(counts[0], strength: 8)
        for transitions in counts.dropFirst() { blend(transitions, strength: 2.5) }
        var aligned: [String: Double] = [:]
        var matchingEndings = Set<String>()
        for section in priorSections where section.chords.count > prefix.count {
            let same = Self.sectionFamily(section.name) == Self.sectionFamily(sectionName)
            let preceding = section.chords.prefix(prefix.count)
            let match = zip(context.reversed(), preceding.reversed()).prefix { $0.0 == $0.1.symbol }.count
            let target = section.chords[prefix.count].symbol
            if context.count >= 3 && match == context.count { matchingEndings.insert(target) }
            if prefix.isEmpty { aligned[target, default: 0] += same ? 2 : 0.2 }
            else if match >= 2 || (same && match == 1) { aligned[target, default: 0] += Double(min(match,4)) * (same ? 2 : 0.6) }
        }
        blend(aligned, strength: 3)
        let ranked = scores.keys.sorted { scores[$0] == scores[$1] ? $0 < $1 : scores[$0]! > scores[$1]! }
        guard let best = ranked.first else { return Prediction() }
        let confidence = scores[best]!
        let repeatsKnownEnding = matchingEndings.count == 1 && matchingEndings.contains(best)
        let hidden = (confidence >= 0.85 || repeatsKnownEnding) && !keys.contains(best) && counts[0][best] != nil ? best : nil
        if hidden != nil || confidence >= 0.90 { return Prediction(lights: keys.contains(best) ? [best] : [], inline: hidden) }
        if let longest = counts.dropFirst(2).last(where: { !$0.isEmpty }), longest.count == 1,
           let only = longest.first, only.value >= 2, only.key == best || confidence < 0.85 {
            return Prediction(lights: keys.contains(only.key) ? [only.key] : [], inline: hidden)
        }
        var lights: [String] = [], mass = 0.0
        for symbol in ranked where keys.contains(symbol) {
            let weight = scores[symbol]!
            if lights.count == 4 || (lights.count >= 2 && (mass >= 0.80 || weight < 0.08)) { break }
            lights.append(symbol); mass += weight
        }
        return Prediction(lights: lights, inline: hidden)
    }

}

extension SongChart {
    /// Derived layout, never persisted. A chord crossing a bar retains its identity
    /// and is tied into the following bar rather than silently losing its duration.
    struct Measure: Identifiable, Equatable {
        struct Part: Identifiable, Equatable {
            var id: String
            var chordID: UUID
            var symbol: String
            var beats: Double?
            var continuation: Bool
        }
        var id: String
        var parts: [Part]
        var capacity: Double
        var total: Double { parts.compactMap(\.beats).reduce(0, +) }
        var split: Bool { parts.count > 1 }
        var needsBeatMarks: Bool {
            guard let first = parts.first?.beats else { return true }
            return abs(total - capacity) > 0.001 || parts.contains { $0.beats != first }
        }
    }
    static func measures(_ chords: [Chord], beatsPerBar: Int, breaks: Set<UUID> = []) -> [Measure] {
        let capacity = Double(max(1, beatsPerBar))
        var result: [Measure] = [], parts: [Measure.Part] = [], used = 0.0
        func flush() {
            guard let first = parts.first else { return }
            result.append(.init(id: first.id, parts: parts, capacity: capacity))
            parts = []; used = 0
        }
        for chord in chords {
            guard let value = chord.beats, value.isFinite, value > 0, value <= capacity * 64 else {
                flush()
                parts.append(.init(id: chord.id.uuidString, chordID: chord.id, symbol: chord.symbol, beats: nil, continuation: false))
                flush(); continue
            }
            var remaining = value, segment = 0
            while remaining > 0.001 {
                let length = min(remaining, capacity - used)
                parts.append(.init(id: "\(chord.id)-\(segment)", chordID: chord.id, symbol: chord.symbol, beats: length, continuation: segment > 0))
                used += length; remaining -= length; segment += 1
                if used >= capacity - 0.001 { flush() }
            }
            if breaks.contains(chord.id) { flush() }
        }
        flush()
        return result
    }
    /// The same authored rows are used for editing, reading and live playback.
    static func rows(_ section: Section, beatsPerBar: Int) -> [[Measure]] {
        let beatsPerBar = section.beatsPerBar(inheriting: beatsPerBar)
        let lineEndings = section.lineBreaks.map(Set.init)
        let bars = measures(section.chords, beatsPerBar: beatsPerBar, breaks: lineEndings ?? [])
        var rows: [[Measure]] = [], row: [Measure] = []
        for (i, bar) in bars.enumerated() {
            row.append(bar)
            let chord = bar.parts.last!.chordID
            let endsChord = i + 1 == bars.count || bars[i + 1].parts.first?.chordID != chord
            if (lineEndings == nil && row.count == 4) || (endsChord && lineEndings?.contains(chord) == true) {
                rows.append(row); row = []
            }
        }
        if !row.isEmpty { rows.append(row) }
        return rows
    }

}

/// Editing operations live outside SwiftUI so complete input journeys can be tested.
struct SongChartDraft {
    struct Snapshot {
        var chart: SongChart
        var sectionID: UUID?
        var selectedChord: UUID?
        var duration: Double?
        var splitNextChord: UUID?
    }
    var chart: SongChart
    var sectionID: UUID?
    var selectedChord: UUID?
    var duration: Double?
    var splitNextChord: UUID?
    private(set) var history: [Snapshot] = []
    init(chart: SongChart, defaultDuration: Double?) {
        self.chart = chart; self.duration = defaultDuration; sectionID = chart.sections.last?.id
    }
    var index: Int? { chart.sections.firstIndex { $0.id == sectionID } }
    var prefix: [String] {
        guard let index else { return [] }
        let values = chart.sections[index].chords
        let end = selectedChord.flatMap { id in values.firstIndex { $0.id == id } } ?? values.count
        let lastChange = values.prefix(end).lastIndex { $0.keyChange != nil } ?? 0
        if selectedChord == nil, chart.sections[index].trailingKeyChange != nil { return [] }
        if end < values.count, values[end].keyChange != nil { return [] }
        return values[lastChange..<end].map(\.symbol)
    }
    mutating func remember() {
        history.append(.init(chart: chart, sectionID: sectionID, selectedChord: selectedChord, duration: duration, splitNextChord: splitNextChord))
        if history.count > 100 { history.removeFirst() }
    }
    mutating func undo() {
        guard let previous = history.popLast() else { return }
        chart = previous.chart; sectionID = previous.sectionID; selectedChord = previous.selectedChord; duration = previous.duration; splitNextChord = previous.splitNextChord
    }
    func availableSectionName(_ name: String) -> String {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let names = Set(chart.sections.map(\.name))
        guard names.contains(clean) || names.contains(clean + " 1") else { return clean }
        var suffix = 2
        while names.contains("\(clean) \(suffix)") { suffix += 1 }
        return "\(clean) \(suffix)"
    }
    mutating func addSection(_ name: String) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        remember()
        let candidate = availableSectionName(clean)
        if let index, let last = chart.sections[index].chords.last {
            chart.sections[index].lineBreaks?.removeAll { $0 == last.id }
        }
        let section = SongChart.Section(name: candidate, lineBreaks: [])
        chart.sections.insert(section, at: index.map { $0 + 1 } ?? chart.sections.count); sectionID = section.id; selectedChord = nil; splitNextChord = nil
    }
    var keyLocation: SongChart.KeyLocation {
        guard let sectionID else { return .song }
        return selectedChord.map { .chord(sectionID, $0) } ?? .end(sectionID)
    }

    mutating func pinShortcut(_ symbol: String) {
        guard SongChart.valid(symbol), let degree = SongChart.rootDegree(symbol) else { return }
        remember()
        chart.rememberedKeys = (chart.rememberedKeys ?? [:]).merging([String(degree): symbol]) { _, new in new }
    }

    mutating func resetShortcut(_ degree: Int) {
        guard chart.rememberedKeys?[String(degree)] != nil else { return }
        remember()
        chart.rememberedKeys?[String(degree)] = nil
    }

    mutating func insert(_ symbol: String, defaultSection: String = "Verse", keepingShortcut: String? = nil) {
        guard SongChart.valid(symbol) else { return }
        remember()
        let activeChart = chart.usingKey(chart.key(at: keyLocation))
        var assignments = activeChart.songShortcutAssignments(adding: symbol)
        if let keepingShortcut, let degree = SongChart.rootDegree(keepingShortcut),
           degree == SongChart.rootDegree(symbol) {
            assignments[degree - 1] = keepingShortcut
        }
        if !assignments.isEmpty { chart.automaticKeys = assignments }
        if let degree = SongChart.rootDegree(symbol),
           activeChart.keyboardChords[degree - 1] != symbol {
            let slot = String(degree)
            var variants = chart.recentChordVariants ?? [:]
            let recent = variants[slot] ?? []
            variants[slot] = [symbol] + Array(recent.filter { $0 != symbol }.prefix(3))
            chart.recentChordVariants = variants
        }
        if index == nil {
            let section = SongChart.Section(name: defaultSection, lineBreaks: [])
            chart.sections.append(section); sectionID = section.id
        }
        guard let index else { return }
        if let selectedChord, let c = chart.sections[index].chords.firstIndex(where: { $0.id == selectedChord }) {
            chart.sections[index].chords[c].symbol = symbol
        } else {
            let change = chart.sections[index].trailingKeyChange
            chart.sections[index].chords.append(.init(symbol: symbol, beats: duration, keyChange: change))
            chart.sections[index].trailingKeyChange = nil
        }
        selectedChord = splitNextChord; splitNextChord = nil
    }
    var canSplit: Bool {
        guard let index, let selectedChord, let value = chart.sections[index].chords.first(where: { $0.id == selectedChord })?.beats else { return false }
        return value.isFinite && value >= 1
    }
    /// A split preserves total duration and every following chord's identity and position.
    mutating func splitSelected() {
        guard canSplit, let index, let c = chart.sections[index].chords.firstIndex(where: { $0.id == selectedChord }), let length = chart.sections[index].chords[c].beats else { return }
        remember()
        chart.sections[index].chords[c].beats = length / 2
        let second = SongChart.Chord(symbol: chart.sections[index].chords[c].symbol, beats: length / 2)
        chart.sections[index].chords.insert(second, at: c + 1)
        if let selectedChord, let boundary = chart.sections[index].lineBreaks?.firstIndex(of: selectedChord) {
            chart.sections[index].lineBreaks?[boundary] = second.id
        }
        splitNextChord = second.id; duration = length / 2
    }
    mutating func pressReturn(beatsPerBar: Int) {
        guard let selectedChord else {
            newLine(beatsPerBar: beatsPerBar)
            return
        }
        splitNextChord = nil
        guard let index, let chordsIndex = chart.sections[index].chords.firstIndex(where: { $0.id == selectedChord }),
              chart.sections[index].chords.indices.contains(chordsIndex + 1) else {
            self.selectedChord = nil
            return
        }
        let next = chart.sections[index].chords[chordsIndex + 1]
        self.selectedChord = next.id
        duration = next.beats
    }

    mutating func newLine(beatsPerBar: Int) {
        guard let index, let target = selectedChord ?? chart.sections[index].chords.last?.id else { return }
        guard chart.sections[index].lineBreaks?.contains(target) != true else {
            selectedChord = nil; splitNextChord = nil; return
        }
        remember()
        let previous = chart.sections[index]
        let previousRows = SongChart.rows(previous, beatsPerBar: beatsPerBar)
        var breaks = previous.lineBreaks ?? previousRows.dropLast().compactMap { row in
            row.last?.parts.last?.chordID
        }
        if !breaks.contains(target) { breaks.append(target) }
        chart.sections[index].lineBreaks = breaks
        if let repeats = previous.rowRepeats {
            let rows = SongChart.rows(chart.sections[index], beatsPerBar: beatsPerBar)
            var retained: [String: Int] = [:]
            for (offset, row) in rows.enumerated() {
                if let old = previousRows.firstIndex(of: row), let count = repeats[String(old)] {
                    retained[String(offset)] = count
                }
            }
            chart.sections[index].rowRepeats = retained.isEmpty ? nil : retained
        }
        selectedChord = nil; splitNextChord = nil
    }
    func selectedRow(beatsPerBar: Int) -> Int? {
        guard let index else { return nil }
        let rows = SongChart.rows(chart.sections[index], beatsPerBar: beatsPerBar)
        if let selectedChord { return rows.firstIndex { $0.contains { $0.parts.contains { $0.chordID == selectedChord } } } }
        return rows.isEmpty ? nil : rows.count - 1
    }
    func canRepeatRow(_ row: Int, beatsPerBar: Int) -> Bool {
        guard let index else { return false }
        let section = chart.sections[index]
        let beatsPerBar = section.beatsPerBar(inheriting: beatsPerBar)
        let rows = SongChart.rows(section, beatsPerBar: beatsPerBar)
        guard rows.indices.contains(row), let first = rows[row].first, !first.parts[0].continuation else { return false }
        guard row + 1 == rows.count || rows[row + 1].first?.parts.first?.continuation != true else { return false }
        return rows[row].allSatisfy { abs($0.total - Double(beatsPerBar)) < 0.001 && $0.parts.allSatisfy { $0.beats != nil } }
    }
    mutating func setSectionTiming(meter: SongChart.Meter?, bpm: Int?, inheritedBeats: Int) {
        guard let index else { return }
        var section = chart.sections[index]
        guard section.meter != meter || section.bpm != bpm else { return }
        let previous = SongChart.rows(section, beatsPerBar: inheritedBeats)
        let previousBeats = section.beatsPerBar(inheriting: inheritedBeats)
        section.meter = meter
        section.bpm = bpm
        let newBeats = section.beatsPerBar(inheriting: inheritedBeats)
        if let repeats = section.rowRepeats, previousBeats != newBeats {
            let rows = SongChart.rows(section, beatsPerBar: inheritedBeats)
            var retained: [String: Int] = [:]
            for (offset, row) in rows.enumerated() {
                if let old = previous.firstIndex(of: row), let count = repeats[String(old)] {
                    retained[String(offset)] = count
                }
            }
            section.rowRepeats = retained.isEmpty ? nil : retained
        }
        remember()
        chart.sections[index] = section
        duration = selectedChord == nil ? Double(newBeats) : duration
    }
    mutating func toggleRowRepeat(_ row: Int, beatsPerBar: Int) {
        guard canRepeatRow(row, beatsPerBar: beatsPerBar), let index else { return }
        remember()
        if chart.sections[index].rowRepeats == nil { chart.sections[index].rowRepeats = [:] }
        let next: Int? = chart.sections[index].rowRepeats?[String(row)] == 2 ? nil : 2
        chart.sections[index].rowRepeats?[String(row)] = next
    }
    mutating func setDuration(_ value: Double?) {
        if let value, !value.isFinite || value <= 0 { return }
        remember(); duration = value
        if let index, let selectedChord, let c = chart.sections[index].chords.firstIndex(where: { $0.id == selectedChord }) {
            if chart.sections[index].chords[c].beats != value { chart.sections[index].rowRepeats = nil }
            chart.sections[index].chords[c].beats = value
        }
    }
    mutating func remove() {
        guard let index else { return }
        if chart.sections[index].isTitleOnly {
            deleteSection()
            return
        }
        guard !chart.sections[index].chords.isEmpty else { return }
        remember()
        if selectedChord == nil, let last = chart.sections[index].chords.last, chart.sections[index].lineBreaks?.contains(last.id) == true {
            chart.sections[index].lineBreaks?.removeAll { $0 == last.id }
            return
        }
        let removedID = selectedChord ?? chart.sections[index].chords.last?.id
        if let removedID { chart.sections[index].lineBreaks?.removeAll { $0 == removedID } }
        chart.sections[index].rowRepeats = nil
        if let removedID, let position = chart.sections[index].chords.firstIndex(where: { $0.id == removedID }) {
            let removed = chart.sections[index].chords.remove(at: position)
            if let change = removed.keyChange {
                if chart.sections[index].chords.indices.contains(position) {
                    if chart.sections[index].chords[position].keyChange == nil {
                        chart.sections[index].chords[position].keyChange = change
                    }
                } else if chart.sections[index].trailingKeyChange == nil {
                    chart.sections[index].trailingKeyChange = change
                }
            }
        }
        selectedChord = nil; splitNextChord = nil
    }
    mutating func renameSection(_ name: String) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let index, !clean.isEmpty else { return }
        remember(); chart.sections[index].name = clean
    }
    mutating func setLyrics(_ text: String) {
        guard let index else { return }
        remember(); chart.sections[index].lyrics = text
    }
    mutating func moveSection(by offset: Int) {
        guard let index, chart.sections.indices.contains(index + offset) else { return }
        remember()
        let previous = chart.keyMap.chords
        chart.sections.swapAt(index, index + offset)
        preservePitches(previous)
    }
    struct SectionCompletion {
        let source: SongChart.Section
        let offset: Int
        let barCount: Int
        let preview: [String]
        let firstRowEnd: Int
    }

    func sectionCompletion(draftName: String?, beats: Int, barsPerLine: Int = 4) -> SectionCompletion? {
        guard selectedChord == nil, let index else { return nil }
        let current = chart.sections[index]
        let name = draftName ?? current.name
        let written = draftName == nil ? current.chords : []
        let previous = chart.sections.prefix(index + (draftName == nil ? 0 : 1))
        guard !SongChart.sectionFamily(name).isEmpty,
              let source = previous.last(where: { SongChart.sectionFamily($0.name) == SongChart.sectionFamily(name) && !$0.chords.isEmpty }),
              source.chords.count > written.count,
              source.chords.allSatisfy({ $0.keyChange == nil && $0.beats.map { $0.isFinite && $0 > 0 } == true }),
              source.trailingKeyChange == nil,
              draftName != nil || (current.trailingKeyChange == nil && written.allSatisfy { $0.keyChange == nil }),
              source.beatsPerBar(inheriting: beats) == (draftName == nil ? current.beatsPerBar(inheriting: beats) : beats),
              zip(written, source.chords).allSatisfy({ $0.symbol == $1.symbol && $0.beats == $1.beats }) else { return nil }
        let rows = SongChart.rows(source, beatsPerBar: beats)
        let rest = source.chords.dropFirst(written.count)
        let remainingIDs = Set(rest.map(\.id))
        let remainingRows = rows.map { $0.filter { $0.parts.contains { remainingIDs.contains($0.chordID) } } }.filter { !$0.isEmpty }
        // An unbroken authored row can span the entire verse. Offer one reading
        // phrase at a time, even when the musician never entered a hard return.
        let firstLine = remainingRows.first?.prefix(min(4, max(1, barsPerLine)))
        let previewIDs = firstLine?.flatMap(\.parts).filter { !$0.continuation && remainingIDs.contains($0.chordID) } ?? []
        guard let lastID = firstLine?.last?.parts.last?.chordID,
              let lastIndex = source.chords.firstIndex(where: { $0.id == lastID }) else { return nil }
        return SectionCompletion(source: source, offset: written.count, barCount: remainingRows.reduce(0) { $0 + $1.count },
                                 preview: Array(previewIDs.prefix(4).map(\.symbol)), firstRowEnd: lastIndex + 1)
    }

    mutating func acceptSection(_ suggestion: SectionCompletion, draftName: String?, beats: Int, oneRow: Bool = false) {
        if let draftName { addSection(draftName) } else { remember() }
        guard let index else { return }
        let source = suggestion.source
        var target = chart.sections[index]
        let end = oneRow ? suggestion.firstRowEnd : source.chords.count
        let copies = source.chords[suggestion.offset..<end].map { SongChart.Chord(symbol: $0.symbol, beats: $0.beats) }
        target.chords += copies
        let mapping = Dictionary(uniqueKeysWithValues: zip(source.chords.map(\.id), target.chords.map(\.id)))
        let rows = SongChart.rows(source, beatsPerBar: beats)
        let breaks = source.lineBreaks ?? rows.dropLast().compactMap { $0.last?.parts.last?.chordID }
        let untouched = Set(source.chords.prefix(max(0, suggestion.offset - 1)).map(\.id))
        let previousBreaks = target.lineBreaks ?? SongChart.rows(chart.sections[index], beatsPerBar: beats).dropLast().compactMap { $0.last?.parts.last?.chordID }
        target.lineBreaks = Array(Set(previousBreaks + breaks.filter { !untouched.contains($0) }.compactMap { mapping[$0] }))
        if end == source.chords.count, let last = copies.last, target.lineBreaks?.contains(last.id) == false {
            target.lineBreaks?.append(last.id)
        }
        // Map repeat marks by the chords they cover. A musician's existing row breaks stay authoritative.
        let targetRows = SongChart.rows(target, beatsPerBar: beats)
        for (row, measures) in rows.enumerated() where source.rowRepeats?[String(row)] == 2 {
            let ids = measures.flatMap(\.parts).compactMap { mapping[$0.chordID] }
            if let matched = targetRows.firstIndex(where: { $0.flatMap(\.parts).map(\.chordID) == ids }),
               ids.contains(where: Set(copies.map(\.id)).contains) {
                var marks = target.rowRepeats ?? [:]; marks[String(matched)] = 2; target.rowRepeats = marks
            }
        }
        chart.sections[index] = target
    }
    mutating func duplicateSection() {
        guard let index else { return }
        remember()
        let original = chart.sections[index]
        var name = original.name + " 2", suffix = 3
        while chart.sections.contains(where: { $0.name == name }) { name = original.name + " \(suffix)"; suffix += 1 }
        let copiedChords = original.chords.map { SongChart.Chord(symbol: $0.symbol, beats: $0.beats, keyChange: $0.keyChange) }
        let mapping = Dictionary(uniqueKeysWithValues: zip(original.chords.map(\.id), copiedChords.map(\.id)))
        var previous = chart.keyMap.chords
        for (source, target) in mapping { previous[target] = previous[source] }
        let copy = SongChart.Section(name: name, chords: copiedChords, lyrics: original.lyrics, rowRepeats: original.rowRepeats, tonic: original.tonic, lineBreaks: original.lineBreaks.map { $0.compactMap { mapping[$0] } }, trailingKeyChange: original.trailingKeyChange, meter: original.meter, bpm: original.bpm)
        chart.sections.insert(copy, at: index + 1); sectionID = copy.id; selectedChord = nil; splitNextChord = nil
        preservePitches(previous)
    }
    mutating func deleteSection() {
        guard let index else { return }
        remember()
        let previous = chart.keyMap.chords
        chart.sections.remove(at: index)
        preservePitches(previous)
        sectionID = chart.sections.isEmpty ? nil : chart.sections[min(index, chart.sections.count - 1)].id
        selectedChord = nil; splitNextChord = nil
    }
}

extension SongChart {
    func key(at location: KeyLocation) -> KeyChange? {
        let keys = keyMap
        switch location {
        case .song: return songKey
        case .section(let sectionID): return keys.starts[sectionID]
        case .chord(_, let chordID): return keys.chords[chordID]
        case .end(let sectionID): return keys.ends[sectionID]
        }
    }
}

extension SongChartDraft {
    mutating func setKey(_ change: SongChart.KeyChange?, at location: SongChart.KeyLocation, transpose: Bool = false) {
        guard chart.keyChange(at: location) != change else { return }
        let previous = chart.keyMap.chords
        switch location {
        case .song:
            remember()
            chart.tonic = change?.tonic
            chart.mode = change?.mode
        case .section(let sectionID):
            guard let section = chart.sections.firstIndex(where: { $0.id == sectionID }) else { return }
            remember()
            chart.sections[section].tonic = change?.tonic
        case .chord(let sectionID, let chordID):
            guard let section = chart.sections.firstIndex(where: { $0.id == sectionID }),
                  let chord = chart.sections[section].chords.firstIndex(where: { $0.id == chordID }) else { return }
            remember()
            chart.sections[section].chords[chord].keyChange = change
        case .end(let sectionID):
            guard let section = chart.sections.firstIndex(where: { $0.id == sectionID }) else { return }
            remember()
            chart.sections[section].trailingKeyChange = change
        }
        if !transpose { preservePitches(previous) }
    }

    private mutating func preservePitches(_ previous: [UUID: SongChart.KeyChange]) {
        let next = chart.keyMap.chords
        for section in chart.sections.indices {
            for chord in chart.sections[section].chords.indices {
                let value = chart.sections[section].chords[chord]
                guard let after = next[value.id] else { continue }
                if let before = previous[value.id] {
                    if before.tonic != after.tonic {
                        chart.sections[section].chords[chord].symbol = chart.rebase(value.symbol, from: before, to: after)
                    }
                } else {
                    let keyedChart = chart.usingKey(after)
                    if keyedChart.usesMinorSix, let resolved = keyedChart.parse(value.symbol, letters: false) {
                        chart.sections[section].chords[chord].symbol = resolved
                    }
                }
            }
        }
    }
}
