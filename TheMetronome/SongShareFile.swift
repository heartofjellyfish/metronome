import Foundation
import UniformTypeIdentifiers

extension UTType {
    static let metronomeSong = UTType(exportedAs: "com.heartofjellyfish.themetronome.song")
}

/// Send the arrangement, without a library ID or setlist memberships.
struct SongShareFile: Codable {
    static let filenameExtension = "metronome-song"
    private static let sectionalVersion = 2
    private static let maximumSize = 4 * 1024 * 1024
    // At four chords per bar this permits 8,192 bars, counting every repeated pass.
    private static let maximumPlaybackEntries = 32_768

    private let version: Int
    let name: String
    let rhythm: Rhythm
    let notes: String?
    let chart: SongChart?

    enum FileError: Error {
        case invalidSong
    }

    init(_ song: SavedPreset) {
        version = song.chart?.sections.contains(where: { $0.meter != nil || $0.bpm != nil }) == true ? Self.sectionalVersion : 1
        name = song.name
        rhythm = song.rhythm
        notes = song.notes
        chart = song.chart
    }

    static func decode(_ data: Data) throws -> Self {
        guard data.count <= maximumSize else { throw FileError.invalidSong }
        let song = try JSONDecoder().decode(Self.self, from: data)
        try song.validate()
        return song
    }

    private func validate() throws {
        guard version == 1 || version == Self.sectionalVersion,
              !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw FileError.invalidSong
        }
        guard let chart else { return }
        func validKey(_ tonic: Int?) -> Bool { tonic.map(SongChart.pitches.indices.contains) ?? true }
        guard validKey(chart.tonic) else { throw FileError.invalidSong }
        var sectionIDs = Set<UUID>(), chordIDs = Set<UUID>()
        var remainingEntries = Self.maximumPlaybackEntries
        var meter = rhythm
        meter.sanitize()
        for section in chart.sections {
            guard sectionIDs.insert(section.id).inserted, validKey(section.tonic), validKey(section.trailingKeyChange?.tonic) else {
                throw FileError.invalidSong
            }
            guard section.meter?.isValid != false, section.bpm.map({ (20...300).contains($0) }) != false else {
                throw FileError.invalidSong
            }
            let capacity = Double(section.beatsPerBar(inheriting: meter.beats))
            let breaks = section.lineBreaks.map(Set.init)
            var used = 0.0, row = 0, bars = 0
            var passes = section.rowRepeats?["0"] == 2 ? 2 : 1
            func nextRow() {
                row += 1
                passes = section.rowRepeats?[String(row)] == 2 ? 2 : 1
                bars = 0
            }
            func finishBar() {
                used = 0
                bars += 1
                if breaks == nil && bars == 4 { nextRow() }
            }
            func countPart() throws {
                remainingEntries -= passes
                if remainingEntries < 0 { throw FileError.invalidSong }
            }
            // Follow the same bar splits and row endings as SongChart.measures
            // and rows, stopping before allocating the measures or repeated entries.
            for chord in section.chords {
                guard chordIDs.insert(chord.id).inserted, validKey(chord.keyChange?.tonic) else { throw FileError.invalidSong }
                var hasPart = false
                if let duration = chord.beats, duration.isFinite, duration > 0, duration <= capacity * 64 {
                    var remaining = duration
                    while remaining > 0.001 {
                        try countPart()
                        hasPart = true
                        let part = min(remaining, capacity - used)
                        used += part
                        remaining -= part
                        if used >= capacity - 0.001 { finishBar() }
                    }
                } else {
                    if used > 0 { finishBar() }
                    try countPart()
                    hasPart = true
                    finishBar()
                }
                if breaks?.contains(chord.id) == true {
                    if used > 0 { finishBar() }
                    if hasPart { nextRow() }
                }
            }
        }
    }

    static func read(from url: URL) throws -> Self {
        guard url.isFileURL, url.pathExtension.lowercased() == filenameExtension else {
            throw FileError.invalidSong
        }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        var coordinationError: NSError?
        var result: Result<Self, Error> = .failure(FileError.invalidSong)
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) { file in
            result = Result {
                let handle = try FileHandle(forReadingFrom: file)
                defer { try? handle.close() }
                return try decode(handle.read(upToCount: maximumSize + 1) ?? Data())
            }
        }
        if let coordinationError { throw coordinationError }
        return try result.get()
    }

    func temporaryFile() throws -> URL {
        try validate()
        let data = try JSONEncoder().encode(self)
        guard data.count <= Self.maximumSize else { throw FileError.invalidSong }
        let forbidden = CharacterSet.controlCharacters.union(CharacterSet(charactersIn: "/\\:"))
        let cleanName = name.components(separatedBy: forbidden).joined(separator: " ")
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let shortName = String(cleanName.unicodeScalars.prefix(55))
            .trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".")))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent(shortName.isEmpty ? "Metronome Song" : shortName)
            .appendingPathExtension(Self.filenameExtension)
        do {
            try data.write(to: file, options: .atomic)
            return file
        } catch {
            try? FileManager.default.removeItem(at: directory)
            throw error
        }
    }
}
