import SwiftUI
import AVFoundation
import MediaPlayer

/// Main thread writes parameters; render thread only tries the lock once per buffer.
/// No waiting, allocations, dispatches or UI work in the audio rendering loop.
final class AudioMailbox {
    let lock = NSLock()
    var config = Rhythm()
    var event: ClockEvent?
    var serial = 0
    var configRevision = 0
    var audition: Rhythm?
    var auditionRevision = 0
    var sectionCue: (index: Int, revision: Int)?
    private var cueRevision = 0
    func set(_ value: Rhythm) { lock.lock(); config = value; configRevision += 1; audition = nil; auditionRevision += 1; lock.unlock() }
    func preview(_ value: Rhythm?) { lock.lock(); audition = value; auditionRevision += 1; lock.unlock() }
    func cueSection(_ index: Int) -> Int {
        lock.lock(); defer { lock.unlock() }
        cueRevision += 1
        sectionCue = (index, cueRevision)
        return cueRevision
    }
    func clearSectionCue() { lock.lock(); sectionCue = nil; lock.unlock() }
}

final class MetronomeAudio {
    let engine = AVAudioEngine()
    let mailbox = AudioMailbox()
    private var source: AVAudioSourceNode?
    private var acousticLibrary: AcousticLibrary?
    private var timeline: AudioTimeline?
    private var suspended: AudioTimeline?
    private final class AudioTimeline {
        let clock: SampleClock
        let sectional: SectionalChartClock?
        var renderedThrough = ProcessInfo.processInfo.systemUptime
        var rendered = false
        init(_ clock: SampleClock, sectional: SectionalChartClock?) {
            self.clock = clock
            self.sectional = sectional
        }
    }
    func suspend() {
        engine.stop() // The render callback has finished before copying its clock.
        if let timeline, timeline.rendered {
            let clock = timeline.clock.copy(atRate: timeline.clock.rate)
            let saved = AudioTimeline(clock, sectional: timeline.sectional?.copy(with: clock))
            saved.renderedThrough = timeline.renderedThrough; saved.rendered = true; suspended = saved
        }
        stop(deactivate: false, discardTimeline: false)
    }

    func start(_ rhythm: Rhythm, previewBars: Int? = nil, resuming: Bool = false, exclusive: Bool = false, audible: Bool = true,
               chart: ChartPlayback? = nil, chartAnchor: Int = 0, savedBPM: Int? = nil) throws {
        let saved = resuming ? suspended : nil
        stop(deactivate: false)

        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .default, options: exclusive ? [] : [.mixWithOthers])
        try? session.setPrefersNoInterruptionsFromSystemAlerts(true)
        try session.setPreferredIOBufferDuration(0.005)
        try session.setActive(true)
        let rate = session.sampleRate
        let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2)!
        if acousticLibrary == nil { acousticLibrary = try AcousticLibrary.bundled() }
        let acoustic = AcousticRenderer(library: acousticLibrary!, takeSeed: UInt64.random(in: .min ... .max))
        // Independent voice pools: the upper rhythm must not choke the lower lane's hi-hat.
        // Both share the already-decoded sample library.
        let thirdAcoustic = AcousticRenderer(library: acousticLibrary!, takeSeed: UInt64.random(in: .min ... .max))
        var thirdVoices = (ClickVoice(), ClickVoice(), ClickVoice(), ClickVoice())
        var thirdVoiceIndex = 0
        let crossAcoustic = AcousticRenderer(library: acousticLibrary!, takeSeed: UInt64.random(in: .min ... .max))
        let clock = saved?.clock.copy(atRate: rate) ?? SampleClock(rate: rate)
        let sectional = saved?.sectional?.copy(with: clock) ?? chart.map {
            SectionalChartClock(playback: $0, base: rhythm, savedBPM: savedBPM ?? rhythm.bpm, anchor: chartAnchor, clock: clock)
        }
        var resumeReference: TimeInterval?
        if let saved, sectional == nil {
            let now = ProcessInfo.processInfo.systemUptime
            // Catch up a long interruption off the realtime thread. The first callback
            // only aligns the short graph-start interval using the render host timestamp.
            clock.skip(seconds: max(0, now - saved.renderedThrough))
            resumeReference = now; clock.update(rhythm)
        } else if sectional == nil { clock.reset(rhythm, barLimit: previewBars) }
        let timeline = AudioTimeline(clock, sectional: sectional); self.timeline = timeline
        var alignOnFirstRender = resumeReference != nil
        if !resuming { mailbox.clearSectionCue() }
        mailbox.set(rhythm)
        var voices = (ClickVoice(), ClickVoice(), ClickVoice(), ClickVoice())
        var voiceIndex = 0
        var crossVoices = (ClickVoice(), ClickVoice(), ClickVoice(), ClickVoice())
        var crossVoiceIndex = 0
        var latest: ClockEvent?
        var serial = 0
        let box = mailbox
        var configRevision = -1, auditionRevision = -1
        var restoreAfterAudition: Rhythm?
        var auditionEndTick = 0
        let node = AVAudioSourceNode(format: format) { _, timestamp, count, buffers in
            let hostTime = timestamp.pointee.mHostTime
            let bufferStart = hostTime == 0 ? ProcessInfo.processInfo.systemUptime : AVAudioTime.seconds(forHostTime: hostTime)
            if alignOnFirstRender, let resumeReference {
                clock.skip(seconds: max(0, bufferStart - resumeReference))
                alignOnFirstRender = false
            }
            if box.lock.try() {
                if let sectional {
                    if configRevision != box.configRevision {
                        sectional.updateTempo(box.config.bpm)
                        configRevision = box.configRevision
                    }
                    if let cue = box.sectionCue {
                        sectional.cue(cue.index, revision: cue.revision)
                        box.sectionCue = nil
                    }
                } else if configRevision != box.configRevision {
                    clock.update(box.config); configRevision = box.configRevision; restoreAfterAudition = nil
                }
                if sectional == nil, auditionRevision != box.auditionRevision {
                    auditionRevision = box.auditionRevision
                    if let candidate = box.audition {
                        restoreAfterAudition = box.config
                        var temporary = box.config
                        temporary.subdivision = candidate.subdivision; temporary.divisionMask = candidate.divisionMask; temporary.swing = candidate.swing
                        temporary.sound = candidate.sound; temporary.crossRhythm = candidate.crossRhythm; temporary.polyrhythmPrimary = candidate.polyrhythmPrimary
                        temporary.polyrhythmPrimarySound = candidate.polyrhythmPrimarySound; temporary.polyrhythmSecondarySound = candidate.polyrhythmSecondarySound
                        clock.update(temporary)
                        let length = temporary.pulseCount * temporary.clockDivisions
                        auditionEndTick = (max(0, clock.tick) / length + 1) * length
                    } else if let restore = restoreAfterAudition { clock.update(restore); restoreAfterAudition = nil }
                }
                box.lock.unlock()
            }
            let audioBuffers = UnsafeMutableAudioBufferListPointer(buffers)
            for frame in 0..<Int(count) {
                if let restore = restoreAfterAudition, clock.nextTickIsDue, clock.tick + 1 >= auditionEndTick {
                    clock.update(restore); restoreAfterAudition = nil
                }
                let tick = sectional == nil ? clock.advance() : sectional?.advance()
                if let (event, strength) = tick {
                    var timedEvent = event
                    timedEvent.renderTime = bufferStart + Double(frame) / rate
                    latest = timedEvent; serial += 1
                    if strength > 0 && !(clock.rhythm.crossCount > 0 && clock.rhythm.polyrhythmPrimaryMuted == true) {
                        voices.0.chokeHat(); voices.1.chokeHat(); voices.2.chokeHat(); voices.3.chokeHat()
                        acoustic.chokeHats()
                        let sound = clock.rhythm.crossCount > 0 ? clock.rhythm.primaryPulseSound : clock.rhythm.sound
                        if ![1, 16].contains(sound) {
                            acoustic.trigger(sound: sound, strength: strength, beat: event.beat, beats: clock.rhythm.pulseCount, denominator: clock.rhythm.usesCompoundPulse ? 4 : clock.rhythm.denominator, counting: event.countIn, gainScale: event.gainScale, hitInterval: event.hitInterval)
                        } else { switch voiceIndex % 4 {
                        case 0: voices.0.trigger(sound: sound, strength: strength, gainScale: event.gainScale)
                        case 1: voices.1.trigger(sound: sound, strength: strength, gainScale: event.gainScale)
                        case 2: voices.2.trigger(sound: sound, strength: strength, gainScale: event.gainScale)
                        default: voices.3.trigger(sound: sound, strength: strength, gainScale: event.gainScale)
                        }
                        }
                        voiceIndex += 1
                    }
                    if event.crossStrength > 0 && clock.rhythm.polyrhythmSecondaryMuted != true {
                        let sound = clock.rhythm.secondaryPulseSound
                        if [1, 16].contains(sound) {
                            switch crossVoiceIndex % 4 {
                            case 0: crossVoices.0.trigger(sound: sound, strength: event.crossStrength, gainScale: 0.7)
                            case 1: crossVoices.1.trigger(sound: sound, strength: event.crossStrength, gainScale: 0.7)
                            case 2: crossVoices.2.trigger(sound: sound, strength: event.crossStrength, gainScale: 0.7)
                            default: crossVoices.3.trigger(sound: sound, strength: event.crossStrength, gainScale: 0.7)
                            }
                            crossVoiceIndex += 1
                        } else { crossAcoustic.chokeHats(); crossAcoustic.trigger(sound: sound, strength: event.crossStrength, gainScale: 0.7) }
                    }
                    if event.thirdStrength > 0 && clock.rhythm.polyrhythmThirdMuted != true {
                        let sound = clock.rhythm.thirdPulseSound
                        if [1, 16].contains(sound) {
                            switch thirdVoiceIndex % 4 {
                            case 0: thirdVoices.0.trigger(sound: sound, strength: event.thirdStrength, gainScale: 0.7)
                            case 1: thirdVoices.1.trigger(sound: sound, strength: event.thirdStrength, gainScale: 0.7)
                            case 2: thirdVoices.2.trigger(sound: sound, strength: event.thirdStrength, gainScale: 0.7)
                            default: thirdVoices.3.trigger(sound: sound, strength: event.thirdStrength, gainScale: 0.7)
                            }
                            thirdVoiceIndex += 1
                        } else { thirdAcoustic.chokeHats(); thirdAcoustic.trigger(sound: sound, strength: event.thirdStrength, gainScale: 0.7) }
                    }
                }
                let sample = voices.0.sample(rate: rate) + voices.1.sample(rate: rate) + voices.2.sample(rate: rate) + voices.3.sample(rate: rate) + crossVoices.0.sample(rate: rate) + crossVoices.1.sample(rate: rate) + crossVoices.2.sample(rate: rate) + crossVoices.3.sample(rate: rate) + acoustic.sample(rate: rate) + crossAcoustic.sample(rate: rate) + thirdAcoustic.sample(rate: rate) + thirdVoices.0.sample(rate: rate) + thirdVoices.1.sample(rate: rate) + thirdVoices.2.sample(rate: rate) + thirdVoices.3.sample(rate: rate)
                for buffer in audioBuffers { buffer.mData?.assumingMemoryBound(to: Float.self)[frame] = sample }
            }
            timeline.renderedThrough = bufferStart + Double(count) / rate
            timeline.rendered = true
            if box.lock.try() { box.event = latest; box.serial = serial; box.lock.unlock() }
            return noErr
        }
        source = node; engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        setAudible(audible)
        engine.prepare(); try engine.start()
    }
    func setAudible(_ enabled: Bool) {
        #if targetEnvironment(simulator)
        if ProcessInfo.processInfo.environment["METRONOME_SILENT_QA"] == "1" {
            engine.mainMixerNode.outputVolume = 0
            return
        }
        #endif
        engine.mainMixerNode.outputVolume = enabled ? 1 : 0
    }
    func stop(deactivate: Bool = true, discardTimeline: Bool = true) {
        engine.stop()
        if let source { engine.detach(source) }
        source = nil
        mailbox.lock.lock(); mailbox.event = nil; mailbox.serial = 0; mailbox.lock.unlock()
        timeline = nil
        if discardTimeline { suspended = nil }
        if deactivate { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
    }
}

struct SavedPreset: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
    var rhythm: Rhythm
    var notes: String? = nil
    var chart: SongChart? = nil
}

struct SongSetlist: Identifiable, Codable {
    var id = UUID()
    var name: String
    var songs: [SavedPreset] = []
}

/// Canonical catalog plus ordered references, saved together to avoid orphaned memberships.
struct SongLibraryStore: Codable {
    struct List: Codable { var id: UUID; var name: String; var songIDs: [UUID] }
    var version = 1
    var songs: [SavedPreset]
    var lists: [List]
    var additionOrder: [UUID]? = nil
}

enum SongLibrarySort: String, CaseIterable {
    case custom = "Custom order"
    case opened = "Recently opened"
    case added = "Recently added"
    case title = "Song name"

    static let preference = "songLibrary.sort"
}

/// Beat updates affect only views which read the current beat or running tempo.
@Observable private final class BeatDisplayState {
    var event: ClockEvent?
}

@MainActor
final class MetronomeModel: ObservableObject {
    var trainingBaseline: Rhythm?
    @Published var rhythm: Rhythm {
        didSet {
            if sectionalBase == nil, oldValue.beats != rhythm.beats || oldValue.denominator != rhythm.denominator {
                chartSession = LiveChartSession()
            }
            audio.mailbox.set(playbackRhythm)
            save()
            if playing { updateNowPlaying() }
        }
    }
    @Published var keepLiveScreenAwake = true {
        didSet {
            UserDefaults.standard.set(keepLiveScreenAwake, forKey: "keepLiveScreenAwake")
            updateScreenAwake()
        }
    }
    // Preserve the stored preference key for existing installations. The preference
    // is global: navigation and stopping playback must not disable it.
    private var screenScenePhase: ScenePhase = .inactive
    var screenShouldStayAwake: Bool { keepLiveScreenAwake || playing }
    func updateScreenScenePhase(_ phase: ScenePhase) {
        screenScenePhase = phase
        updateScreenAwake()
    }
    private func updateScreenAwake() {
        // Transient inactivity (Control Center, system prompts) is still foreground.
        UIApplication.shared.isIdleTimerDisabled = screenScenePhase != .background && screenShouldStayAwake
    }

    @Published var dark: Bool { didSet { UserDefaults.standard.set(dark, forKey: "dark") } }
    @Published var haptics = true { didSet { UserDefaults.standard.set(haptics, forKey: "haptics") } }
    @Published var soundEnabled = true { didSet { audio.setAudible(soundEnabled) } }
    @Published private(set) var playing = false
    @Published private(set) var chartSession = LiveChartSession()
    @Published private(set) var sectionalCueIndex: Int?
    private var sectionalCueRevision: Int?
    private var playingChart: SongChart?
    private var sectionalBase: Rhythm?
    private var heldSectionEvent: ClockEvent?
    private(set) var chartPlaybackRun = 0
    private(set) var heldChartClock: Double?
    @Published var liveChartLayout: LiveChartLayout {
        didSet { UserDefaults.standard.set(liveChartLayout.rawValue, forKey: "liveChartLayout") }
    }
    @Published private(set) var interrupted = false
    let pedal = PedalControl()
    private var resumeAfterInterruption = false
    @Published private(set) var needsManualResume = false
    private var liveTempoSongID: UUID?
    private var divisionAudition: Rhythm?
    private var playbackRhythm: Rhythm {
        divisionAudition.map { rhythm.withDivision(from: $0) } ?? rhythm
    }
    var performanceChart: SongChart? {
        guard selectedSongID != nil else { return nil }
        let saved = currentSong?.chart
        if transportActive || needsManualResume || heldSectionEvent != nil,
           playingChart?.hasSectionTiming == true || saved?.hasSectionTiming == true {
            return playingChart
        }
        return saved
    }
    var chartBaseRhythm: Rhythm { sectionalBase ?? rhythm }
    var sectionEvent: ClockEvent? { playing ? event : heldSectionEvent }
    var performanceRhythm: Rhythm {
        if selectedSongID != nil, let resolved = sectionEvent?.section?.rhythm { return resolved }
        if let chart = performanceChart, chart.hasSectionTiming,
           let first = chart.sections.first(where: { !$0.chords.isEmpty }) {
            var result = first.rhythm(inheriting: chartBaseRhythm)
            if first.bpm != nil, let stored = currentSong?.rhythm.bpm {
                result.bpm = min(300, max(20, result.bpm + rhythm.bpm - stored))
            }
            return result
        }
        return rhythm
    }

    private func resetChartPosition() {
        guard !transportActive || sectionalBase == nil && performanceChart?.hasSectionTiming != true else { return }
        chartSession = LiveChartSession()
        sectionalBase = nil
        heldSectionEvent = nil
        heldChartClock = nil
    }
    func auditionDivision(_ value: Rhythm?) {
        divisionAudition = value
        if playing { audio.mailbox.set(playbackRhythm) }
    }
    private var remoteTargets: [(MPRemoteCommand, Any)] = []
    private let displayState = BeatDisplayState()
    private(set) var event: ClockEvent? {
        get { displayState.event }
        set { displayState.event = newValue }
    }
    @Published var error: String?
    @Published var presets: [SavedPreset] { didSet { save() } }
    @Published private var selectedPresetID: UUID? {
        didSet { UserDefaults.standard.set(selectedPresetID?.uuidString, forKey: "selectedPresetID") }
    }
    var presetCaption: String {
        if let list = activeSetlist { return currentSong.map { $0.name + " · " + list.name } ?? list.name }
        if let song = currentSong { return song.name }
        guard let index = presets.firstIndex(where: { $0.id == selectedPresetID }) else { return L10n.text("PRESETS") }
        return presets[index].name
    }
    func isCurrentPreset(_ preset: SavedPreset) -> Bool {
        var saved = preset.rhythm; saved.sanitize()
        return preset.id == selectedPresetID && saved == rhythm
    }
    private var additionOrder: [UUID] = []
    @Published private(set) var songLibrary: [SavedPreset] = []
    @Published var setlists: [SongSetlist] = [] { didSet { persistSetlists() } }
    @Published var activeSetlistID: UUID? { didSet { UserDefaults.standard.set(activeSetlistID?.uuidString, forKey: "activeSetlistID") } }
    @Published private(set) var selectedSongID: UUID? { didSet { UserDefaults.standard.set(selectedSongID?.uuidString, forKey: "selectedSongID") } }
    var activeSetlist: SongSetlist? { setlists.first { $0.id == activeSetlistID } }
    var currentSong: SavedPreset? { songLibrary.first { $0.id == selectedSongID } }
    private static let libraryNames = Set((Bundle.main.localizations.compactMap { language in
        Bundle.main.path(forResource: language, ofType: "lproj").flatMap(Bundle.init(path:))?.localizedString(forKey: "Song library", value: nil, table: nil)
    } + ["Song Library"]).map { $0.lowercased() })

    static func reservedSetlistName(_ name: String) -> Bool {
        libraryNames.contains(name.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ").lowercased())
    }
    @discardableResult func addSetlist(_ name: String, activate: Bool = true) -> UUID? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !Self.reservedSetlistName(name) else { return nil }
        let list = SongSetlist(name: name)
        setlists.append(list)
        if activate {
            if sectionalBase != nil { stop(); resetChartPosition() }
            activeSetlistID = list.id
            selectedSongID = nil
        }
        return list.id
    }
    @discardableResult func duplicateSetlist(_ id: UUID) -> UUID? {
        guard let source = setlists.first(where: { $0.id == id }) else { return nil }
        let copy = SongSetlist(name: L10n.format("%@ copy", source.name), songs: source.songs)
        setlists.append(copy); return copy.id
    }
    func renameSetlist(_ name: String, in target: UUID? = nil) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !Self.reservedSetlistName(name),
              let index = setlists.firstIndex(where: { $0.id == (target ?? activeSetlistID) }) else { return }
        setlists[index].name = name
    }
    func deleteActiveSetlist() {
        guard let id = activeSetlistID else { return }
        deleteSetlist(id)
    }
    func deleteSetlist(_ id: UUID) {
        if activeSetlistID == id { activeSetlistID = nil }
        setlists.removeAll { $0.id == id }
    }
    func addSong(_ name: String, bpm: Int, source: Rhythm? = nil, into target: UUID? = nil, notes: String? = nil) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, let index = setlists.firstIndex(where: { $0.id == (target ?? activeSetlistID) }) else { return }
        var value = (source ?? rhythm).performanceCopy
        value.bpm = bpm; value.sanitize()
        setlists[index].songs.append(SavedPreset(name: name, rhythm: value, notes: notes))
    }
    private static func songNameKey(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: .caseInsensitive, locale: Locale(identifier: "en_US_POSIX"))
            .precomposedStringWithCanonicalMapping
    }

    func songNameIsTaken(_ name: String, excluding id: UUID? = nil) -> Bool {
        let key = Self.songNameKey(name)
        return songLibrary.contains { $0.id != id && Self.songNameKey($0.name) == key }
    }

    func availableSongName(_ name: String) -> String {
        Self.availableSongName(name, occupied: Set(songLibrary.map { Self.songNameKey($0.name) }))
    }

    private static func availableSongName(_ name: String, occupied: Set<String>) -> String {
        let base = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard occupied.contains(songNameKey(base)) else { return base }
        var number = 2
        while occupied.contains(songNameKey("\(base) (\(number))")) { number += 1 }
        return "\(base) (\(number))"
    }

    private func restoreUniqueSongNames() {
        var occupied = Set(songLibrary.map { Self.songNameKey($0.name) })
        var seen = Set<String>()
        var renamed: [UUID: SavedPreset] = [:]
        for index in songLibrary.indices {
            var song = songLibrary[index]
            guard !seen.insert(Self.songNameKey(song.name)).inserted else { continue }
            song.name = Self.availableSongName(song.name, occupied: occupied)
            occupied.insert(Self.songNameKey(song.name))
            songLibrary[index] = song
            renamed[song.id] = song
        }
        guard !renamed.isEmpty else { return }
        setlists = setlists.map { list in
            var updated = list
            updated.songs = list.songs.map { renamed[$0.id] ?? $0 }
            return updated
        }
        persistSetlists()
    }

    /// Library entries can exist independently of a setlist.
    @discardableResult func createLibrarySong(_ name: String, rhythm value: Rhythm, notes: String? = nil, chart: SongChart? = nil, id: UUID = UUID()) -> UUID? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !songNameIsTaken(name), !songLibrary.contains(where: { $0.id == id }) else { return nil }
        let song = SavedPreset(id: id, name: name, rhythm: value.performanceCopy, notes: notes, chart: chart)
        songLibrary.append(song)
        persistSetlists()
        return song.id
    }
    /// Catalog order is independent of each setlist's performance order.
    func moveLibrarySong(_ id: UUID, to destination: Int) {
        guard let index = songLibrary.firstIndex(where: { $0.id == id }),
              songLibrary.indices.contains(destination), index != destination else { return }
        var ordered = songLibrary
        let value = ordered.remove(at: index); ordered.insert(value, at: destination)
        songLibrary = ordered
        persistSetlists()
    }
    /// Apply an order draft to current songs, preserving edits, additions and deletions.
    func librarySongs(inOrder ids: [UUID]) -> [SavedPreset] {
        var remaining = Dictionary(uniqueKeysWithValues: songLibrary.map { ($0.id, $0) })
        return ids.compactMap { remaining.removeValue(forKey: $0) }
            + songLibrary.filter { remaining[$0.id] != nil }
    }
    func sortedLibrary(_ sort: SongLibrarySort) -> [SavedPreset] {
        switch sort {
        case .custom: return songLibrary
        case .opened: return librarySongs(inOrder: recentSongIDs)
        case .added: return librarySongs(inOrder: Array(additionOrder.reversed()))
        case .title: return songLibrary.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        }
    }
    func saveLibraryOrder(_ ids: [UUID]) {
        let ordered = librarySongs(inOrder: ids)
        guard !ordered.elementsEqual(songLibrary, by: { $0.id == $1.id }) else { return }
        songLibrary = ordered
        persistSetlists()
    }
    /// Permanent deletion removes every membership. UI must confirm this explicitly.
    func deleteLibrarySong(_ id: UUID) {
        guard songLibrary.contains(where: { $0.id == id }) else { return }
        if selectedSongID == id { stop(); resetChartPosition(); selectedSongID = nil }
        // Remove references first so persistence cannot fold the deleted song back in.
        setlists = setlists.map { list in var copy = list; copy.songs.removeAll { $0.id == id }; return copy }
        songLibrary.removeAll { $0.id == id }
        UserDefaults.standard.set(recentSongIDs.filter { $0 != id }.map(\.uuidString), forKey: "recentSongIDs")
        persistSetlists()
    }
    /// Import a preset as a new independent song. The original preset stays unchanged.
    func importPreset(_ preset: SavedPreset, into target: UUID? = nil) {
        guard let index = setlists.firstIndex(where: { $0.id == (target ?? activeSetlistID) }) else { return }
        let value = preset.rhythm.performanceCopy
        setlists[index].songs.append(SavedPreset(name: availableSongName(preset.name), rhythm: value))
    }
    func editSong(_ id: UUID, name: String, bpm: Int) {
        guard var song = songLibrary.first(where: { $0.id == id }) else { return }
        song.rhythm.bpm = min(300, max(20, bpm))
        editSong(id, name: name, rhythm: song.rhythm)
    }
    /// Songs are shared objects. Lists only store their order and membership.
    func editSong(_ id: UUID, name: String, rhythm value: Rhythm, notes: String? = nil, membershipChanges: [UUID: Bool] = [:]) {
        guard let song = songLibrary.first(where: { $0.id == id }) else { return }
        editSong(id, name: name, rhythm: value, notes: notes, membershipChanges: membershipChanges, chart: song.chart)
    }
    func editSong(_ id: UUID, name: String, rhythm value: Rhythm, notes: String? = nil, membershipChanges: [UUID: Bool] = [:], chart: SongChart?) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, !songNameIsTaken(clean, excluding: id),
              let index = songLibrary.firstIndex(where: { $0.id == id }) else { return }
        let updated = SavedPreset(id: id, name: clean, rhythm: value.performanceCopy, notes: notes ?? songLibrary[index].notes, chart: chart)
        let preserveLiveTempo = liveTempoSongID == id && updated.rhythm.bpm == songLibrary[index].rhythm.bpm
        if selectedSongID == id, updated.chart != songLibrary[index].chart { resetChartPosition() }
        songLibrary[index] = updated
        setlists = setlists.map { list in
            var copy = list
            if membershipChanges[list.id] == false {
                copy.songs.removeAll { $0.id == id }
            } else if let index = copy.songs.firstIndex(where: { $0.id == id }) {
                copy.songs[index] = updated
            } else if membershipChanges[list.id] == true {
                copy.songs.append(updated)
            }
            return copy
        }
        // Parameter changes keep the audio clock running; selecting a new song starts its bar.
        if selectedSongID == id {
            if let listID = activeSetlistID, membershipChanges[listID] == false { activeSetlistID = nil }
            var active = updated.rhythm
            if preserveLiveTempo { active.bpm = rhythm.bpm } else { liveTempoSongID = nil }
            rhythm = active
            updateNowPlaying()
        }
    }
    /// Saving a chart updates shared songs without touching the running audio clock or live tempo.
    func updateSongChart(_ id: UUID, chart: SongChart) {
        guard let index = songLibrary.firstIndex(where: { $0.id == id }) else { return }
        if selectedSongID == id, chart != songLibrary[index].chart { resetChartPosition() }
        songLibrary[index].chart = chart
        setlists = setlists.map { list in
            var copy = list
            if let index = copy.songs.firstIndex(where: { $0.id == id }) { copy.songs[index].chart = chart }
            return copy
        }
    }
    func addExistingSong(_ id: UUID, to target: UUID? = nil) {
        guard let song = songLibrary.first(where: { $0.id == id }),
              let list = setlists.firstIndex(where: { $0.id == (target ?? activeSetlistID) }),
              !setlists[list].songs.contains(where: { $0.id == id }) else { return }
        setlists[list].songs.append(song)
    }
    func listsContainingSong(_ id: UUID) -> [SongSetlist] {
        setlists.filter { list in list.songs.contains { $0.id == id } }
    }
    func adjustCurrentSongTempo(_ bpm: Int) {
        if performanceChart?.hasSectionTiming == true {
            setBPM(rhythm.bpm + bpm - performanceRhythm.bpm, live: true)
        } else {
            setBPM(bpm, live: true)
        }
    }
    func moveSong(_ id: UUID, by offset: Int, in target: UUID? = nil) {
        guard let list = setlists.first(where: { $0.id == (target ?? activeSetlistID) }),
              let index = list.songs.firstIndex(where: { $0.id == id }) else { return }
        moveSong(id, to: index + offset, in: list.id)
    }
    func moveSong(_ id: UUID, to destination: Int, in target: UUID? = nil) {
        guard let list = setlists.firstIndex(where: { $0.id == (target ?? activeSetlistID) }),
              let index = setlists[list].songs.firstIndex(where: { $0.id == id }),
              setlists[list].songs.indices.contains(destination), index != destination else { return }
        var ordered = setlists[list].songs
        let song = ordered.remove(at: index); ordered.insert(song, at: destination)
        setlists[list].songs = ordered
    }
    func deleteSong(_ id: UUID, from target: UUID? = nil) {
        guard let listID = target ?? activeSetlistID,
              let index = setlists.firstIndex(where: { $0.id == listID }) else { return }
        setlists[index].songs.removeAll { $0.id == id }
        if activeSetlistID == listID && selectedSongID == id { activeSetlistID = nil }
    }
    private var libraryQueue: [UUID] = []

    func beginLibraryPerformance(_ id: UUID, order: [UUID], resume: Bool = false) {
        guard order.contains(id) else { return }
        if !(resume && activeSetlistID == nil && selectedSongID == id) { loadStandaloneSong(id) }
        libraryQueue = order
    }

    func adjacentLibrarySong(_ offset: Int) -> SavedPreset? {
        guard activeSetlistID == nil, let id = selectedSongID,
              var index = libraryQueue.firstIndex(of: id) else { return nil }
        index += offset
        while libraryQueue.indices.contains(index) {
            if let song = songLibrary.first(where: { $0.id == libraryQueue[index] }) { return song }
            index += offset
        }
        return nil
    }

    func loadStandaloneSong(_ id: UUID) {
        guard let song = songLibrary.first(where: { $0.id == id }) else { return }
        libraryQueue = []
        activeSetlistID = nil
        loadSong(song)
    }
    func saveSetlistOrder(_ ids: [UUID]) {
        var seen = Set<UUID>()
        let ordered = ids.filter { seen.insert($0).inserted }.compactMap { id in setlists.first { $0.id == id } }
        setlists = ordered + setlists.filter { !seen.contains($0.id) }
    }
    func moveSetlist(_ id: UUID, to destination: Int) {
        guard let index = setlists.firstIndex(where: { $0.id == id }),
              setlists.indices.contains(destination), index != destination else { return }
        var ordered = setlists
        let list = ordered.remove(at: index); ordered.insert(list, at: destination)
        setlists = ordered
    }
    /// Commit a list draft once. Resolve current catalog objects, not stale editor copies.
    @discardableResult func saveSetlist(id: UUID?, name: String, songIDs: [UUID]) -> UUID? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !Self.reservedSetlistName(name) else { return nil }
        if let id, !setlists.contains(where: { $0.id == id }) { return nil }
        var seen = Set<UUID>()
        let catalog = Dictionary(songLibrary.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let songs = songIDs.filter { seen.insert($0).inserted }.compactMap { catalog[$0] }
        let value = SongSetlist(id: id ?? UUID(), name: name, songs: songs)
        if let index = setlists.firstIndex(where: { $0.id == value.id }) { setlists[index] = value }
        else { setlists.append(value) }
        if activeSetlistID == value.id, let selectedSongID, !songs.contains(where: { $0.id == selectedSongID }) {
            activeSetlistID = nil
        }
        return value.id
    }
    private var recentSongIDs: [UUID] {
        (UserDefaults.standard.stringArray(forKey: "recentSongIDs") ?? []).compactMap(UUID.init(uuidString:))
    }
    var recentSongs: [SavedPreset] {
        let catalog = Dictionary(uniqueKeysWithValues: songLibrary.map { ($0.id, $0) })
        return recentSongIDs.compactMap { catalog[$0] }
    }
    func clearRecentSongHistory() {
        objectWillChange.send()
        UserDefaults.standard.removeObject(forKey: "recentSongIDs")
    }
    func loadSong(_ input: SavedPreset, from target: UUID? = nil) {
        guard let song = songLibrary.first(where: { $0.id == input.id }) else { return }
        if let target {
            guard setlists.contains(where: { $0.id == target && $0.songs.contains(where: { $0.id == song.id }) }) else { return }
            libraryQueue = []
            activeSetlistID = target
        }
        var recent = UserDefaults.standard.stringArray(forKey: "recentSongIDs") ?? []
        recent.removeAll { $0 == song.id.uuidString }
        recent.insert(song.id.uuidString, at: 0)
        UserDefaults.standard.set(recent, forKey: "recentSongIDs")
        liveTempoSongID = nil
        if selectedSongID == song.id, rhythm == song.rhythm.performanceCopy { return }
        tapTempo = TapTempo()
        tapCount = 0
        let resume = playing; stop()
        heldChartClock = nil
        heldSectionEvent = nil
        sectionalBase = nil
        chartSession = LiveChartSession()
        let value = song.rhythm.performanceCopy
        selectedPresetID = nil; selectedSongID = song.id; rhythm = value
        if resume { start() }
    }
    func startSetlist(_ id: UUID) {
        guard let first = setlists.first(where: { $0.id == id })?.songs.first else { return }
        stop(); loadSong(first, from: id); start()
    }
    private func persistSetlists() {
        // Fold new/legacy list entries into the catalog, retaining songs removed from lists.
        var known = Set(songLibrary.map(\.id))
        for song in setlists.flatMap(\.songs) where known.insert(song.id).inserted { songLibrary.append(song) }
        additionOrder.removeAll { !known.contains($0) }
        var recorded = Set(additionOrder)
        additionOrder.append(contentsOf: songLibrary.map(\.id).filter { recorded.insert($0).inserted })
        let store = SongLibraryStore(songs: songLibrary, lists: setlists.map {
            SongLibraryStore.List(id: $0.id, name: $0.name, songIDs: $0.songs.map(\.id))
        }, additionOrder: additionOrder)
        if let data = try? JSONEncoder().encode(store) { UserDefaults.standard.set(data, forKey: "songLibraryStore") }
    }
    @Published var tapCount = 0
    private lazy var audio = MetronomeAudio()
    private var displayTimer: Timer?
    private var tapTempo = TapTempo()
    private var observers: [NSObjectProtocol] = []
    private var lastSerial = 0
    private var previewTimer: Timer?
    private let feedback = UISelectionFeedbackGenerator()
    private let tempoDetent = UIImpactFeedbackGenerator(style: .light)
    private let tempoMajorDetent = UIImpactFeedbackGenerator(style: .rigid)

    init() {
        let defaults = UserDefaults.standard
        var stored = defaults.data(forKey: "rhythm").flatMap { try? JSONDecoder().decode(Rhythm.self, from: $0) } ?? Rhythm()
        stored.sanitize(); rhythm = stored
        dark = defaults.bool(forKey: "dark")
        liveChartLayout = defaults.string(forKey: "liveChartLayout").flatMap(LiveChartLayout.init(rawValue:)) ?? .full
        keepLiveScreenAwake = defaults.object(forKey: "keepLiveScreenAwake") as? Bool ?? true
        presets = defaults.data(forKey: "presets").flatMap { try? JSONDecoder().decode([SavedPreset].self, from: $0) } ?? []
        selectedPresetID = defaults.string(forKey: "selectedPresetID").flatMap(UUID.init(uuidString:))
        if let store = defaults.data(forKey: "songLibraryStore").flatMap({ try? JSONDecoder().decode(SongLibraryStore.self, from: $0) }) {
            additionOrder = store.additionOrder ?? store.songs.map(\.id)
            songLibrary = store.songs
            let catalog = Dictionary(store.songs.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            setlists = store.lists.map { SongSetlist(id: $0.id, name: $0.name, songs: $0.songIDs.compactMap { catalog[$0] }) }
        } else {
            setlists = defaults.data(forKey: "setlists").flatMap { try? JSONDecoder().decode([SongSetlist].self, from: $0) } ?? []
            var seen = Set<UUID>()
            songLibrary = setlists.flatMap(\.songs).filter { seen.insert($0.id).inserted }
            additionOrder = songLibrary.map(\.id)
        }
        for index in setlists.indices where Self.reservedSetlistName(setlists[index].name) {
            let base = setlists[index].name
            var suffix = 2
            while setlists.contains(where: { $0.name.localizedCaseInsensitiveCompare("\(base) (\(suffix))") == .orderedSame }) {
                suffix += 1
            }
            setlists[index].name = "\(base) (\(suffix))"
        }
        activeSetlistID = defaults.string(forKey: "activeSetlistID").flatMap(UUID.init(uuidString:))
        selectedSongID = defaults.string(forKey: "selectedSongID").flatMap(UUID.init(uuidString:))
        haptics = defaults.object(forKey: "haptics") as? Bool ?? true
        // Deterministic launch states for simulator visual verification only.
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--stage-ui-test") {
            songLibrary = []; setlists = []; activeSetlistID = nil; selectedSongID = nil; rhythm = Rhythm()
        }
        if ProcessInfo.processInfo.arguments.contains("--organization-ui-test") {
            for route in ["ramp", "gap", "polyrhythm"] { defaults.removeObject(forKey: "training-" + route) }
            songLibrary = []; presets = []; setlists = []; selectedPresetID = nil; selectedSongID = nil; activeSetlistID = nil; rhythm = Rhythm()
        }
        if ProcessInfo.processInfo.arguments.contains("--reference") { rhythm = Rhythm() }
        if ProcessInfo.processInfo.arguments.contains("--dark") { dark = true }
        if ProcessInfo.processInfo.arguments.contains("--light") { dark = false }
        if ProcessInfo.processInfo.arguments.contains("--redesign-ui-test") {
            songLibrary = []
            var slow = Rhythm(); slow.bpm = 85; slow.sound = 16
            var fast = Rhythm(); fast.bpm = 140
            var practice = Rhythm(); practice.ramp = true; practice.gap = true
            presets = [SavedPreset(name: "Warm hands", rhythm: practice), SavedPreset(name: "Gossip", rhythm: fast)]
            let chinese = Locale.preferredLanguages.first?.hasPrefix("zh") == true
            setlists = [SongSetlist(name: chinese ? "周六演出" : "Saturday", songs: [SavedPreset(name: "Gossip", rhythm: fast), SavedPreset(name: "男孩别哭", rhythm: slow), SavedPreset(name: "夜来香", rhythm: Rhythm())])]
            songLibrary = setlists.flatMap(\.songs)
            #if targetEnvironment(simulator)
            if ProcessInfo.processInfo.arguments.contains("--live-chart-journey") {
                var liveRhythm = Rhythm()
                liveRhythm.bpm = 80
                let chart = SongChart(tonic: 0, sections: [
                    .init(name: "Intro", chords: [.init(symbol: "1", beats: 2), .init(symbol: "2", beats: 2)],
                          rowRepeats: ["0": 2]),
                    .init(name: "Bridge", chords: [.init(symbol: "3", beats: 8)]),
                    .init(name: "Rubato", chords: [.init(symbol: "4", beats: nil)]),
                    .init(name: "Final chorus", chords: [
                        .init(symbol: "5", beats: 8, keyChange: .init(tonic: 0, mode: .dorian)),
                        .init(symbol: "6m", beats: 4)])
                ], prefersChordNames: true)
                let timed = SavedPreset(name: "Live chart rehearsal", rhythm: liveRhythm, notes: "Watch the ending.", chart: chart)
                let notesOnly = SavedPreset(name: "Notes only", rhythm: liveRhythm, notes: "Capo 2.")
                let longChart = SongChart(tonic: 0, sections: [
                    "Intro", "Verse", "Pre-chorus", "Chorus", "Verse 2", "Chorus 2", "Bridge", "Outro"
                ].map { name in
                    SongChart.Section(name: name, chords: [
                        .init(symbol: "1", beats: 2), .init(symbol: "5", beats: 2),
                        .init(symbol: "6m", beats: 4), .init(symbol: "4", beats: 4), .init(symbol: "5", beats: 4)
                    ])
                }, prefersChordNames: true)
                let long = SavedPreset(name: "Long chart rehearsal", rhythm: liveRhythm, notes: (["Watch the bridge."] + (1...24).map { "Cue \($0): watch the bandleader." }).joined(separator: "\n"), chart: longChart)
                setlists = [SongSetlist(name: "Follow rehearsal", songs: [timed, notesOnly, long])]
                songLibrary = setlists.flatMap(\.songs)
            }
            #endif
            if ProcessInfo.processInfo.arguments.contains("--many-setlists") {
                setlists += (1...24).map { SongSetlist(name: "Tour \($0)", songs: songLibrary) }
                defaults.set([setlists[0].id.uuidString: 3], forKey: "performedSetlists")
            }
            if ProcessInfo.processInfo.arguments.contains("--long-list-test") {
                songLibrary = (1...42).map { SavedPreset(name: String(format: "Track %02d", $0), rhythm: fast) }
                setlists = (1...30).map { index in
                    SongSetlist(name: String(format: "Set %02d", index), songs: index == 30 ? songLibrary : [songLibrary[index - 1]])
                }
            }
            if ProcessInfo.processInfo.arguments.contains("--nine-song-setlist-test") {
                var tracks = (1...9).map { SavedPreset(name: String(format: "Track %02d", $0), rhythm: fast) }
                tracks[5].name = "昨天我给你打了电话但你没有接，提示你看到了但是我并没有收到什么信息"
                songLibrary = tracks
                setlists = [SongSetlist(name: "载歌在谷歌手赛 2026", songs: tracks)]
            }
            additionOrder = songLibrary.map(\.id)
            activeSetlistID = nil; selectedSongID = nil; selectedPresetID = nil
        }
        #endif
        restoreUniqueSongNames()
        observers.append(NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let type = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let options = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            Task { @MainActor in self?.handleInterruption(type: type, options: options) }
        })
        observers.append(NotificationCenter.default.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] note in
            let reason = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            if reason == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue {
                Task { @MainActor in
                    guard let self, self.transportActive || self.previewTimer != nil else { return }
                    self.stop()
                }
            }
        })
        observers.append(NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.playing, !self.interrupted, !self.audio.engine.isRunning else { return }
                self.stop(); self.error = L10n.text("Audio output changed. Press play to continue.")
            }
        })
        observers.append(NotificationCenter.default.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                if self.transportActive || self.previewTimer != nil {
                    self.stop()
                    self.error = L10n.text("Audio output changed. Press play to continue.")
                }
                self.audio = MetronomeAudio()
            }
        })
        pedal.perform = { [weak self] action in self?.performPedal(action) }
    }
    deinit {
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
        for (command, token) in remoteTargets { command.removeTarget(token) }
    }

    private func installRemoteCommands() {
        guard remoteTargets.isEmpty else { return }
        let center = MPRemoteCommandCenter.shared()
        register(center.playCommand, code: 0, label: "PLAY / PAUSE", explicitPlaying: true) { $0.start() }
        register(center.pauseCommand, code: 0, label: "PLAY / PAUSE", explicitPlaying: false) { $0.stop() }
        register(center.togglePlayPauseCommand, code: 0, label: "PLAY / PAUSE") { $0.toggle() }
        register(center.stopCommand, code: 1, label: "STOP") { $0.stop() }
        register(center.nextTrackCommand, code: 2, label: "NEXT") { $0.performPedal(.next) }
        register(center.previousTrackCommand, code: 3, label: "PREVIOUS") { $0.performPedal(.previous) }
    }
    private func register(_ command: MPRemoteCommand, code: Int, label: String, explicitPlaying: Bool? = nil, fallback: @escaping @MainActor (MetronomeModel) -> Void) {
        command.isEnabled = true
        let token = command.addTarget { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.handleMediaCommand(code: code, label: label, explicitPlaying: explicitPlaying) { fallback(self) }
            }
            return .success
        }
        remoteTargets.append((command, token))
    }
    func handleMediaCommand(code: Int, label: String, explicitPlaying: Bool?, fallback: () -> Void) {
        // An explicit system Pause must never start an already stopped player,
        // even when the physical pedal's media button was learned as a toggle.
        if let explicitPlaying, pedal.learning == nil,
           let binding = pedal.bindings[.toggle], binding.kind == .media, binding.code == code,
           transportActive == explicitPlaying { return }
        if !pedal.media(code, label: label) { fallback() }
    }
    func beginPedalLearning(_ action: PedalAction) {
        guard preparePedalInput() else { return }
        pedal.learn(action)
    }
    /// Opening pedal setup opts in to media input; device identity is not required for learning.
    @discardableResult func preparePedalInput() -> Bool {
        guard !interrupted else { return false }
        do {
            // Becoming the primary player allows iOS media buttons to reach us while learning.
            // No silent keep-alive audio and no first-screen audio work.
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default)
            try? session.setPrefersNoInterruptionsFromSystemAlerts(true)
            try session.setActive(true)
            updateNowPlaying()
            return true
        } catch { self.error = error.localizedDescription; return false }
    }
    func performPedal(_ action: PedalAction) {
        switch action {
        case .toggle: toggle()
        case .tap:
            tap(live: true)
        case .faster:
            adjustCurrentSongTempo((performanceChart?.hasSectionTiming == true ? performanceRhythm.bpm : bpm) + 1)
        case .slower:
            adjustCurrentSongTempo((performanceChart?.hasSectionTiming == true ? performanceRhythm.bpm : bpm) - 1)
        case .next, .previous:
            if let list = activeSetlist {
                let index = list.songs.firstIndex { $0.id == selectedSongID }
                let next = index.map { $0 + (action == .next ? 1 : -1) } ?? (action == .next ? 0 : list.songs.count - 1)
                if list.songs.indices.contains(next) { loadSong(list.songs[next]) }
                return
            }
            if let song = adjacentLibrarySong(action == .next ? 1 : -1) { loadSong(song); return }
            guard currentSong == nil, !presets.isEmpty else { return }
            let index = presets.firstIndex { $0.id == selectedPresetID }
            let next = index.map { $0 + (action == .next ? 1 : -1) } ?? (action == .next ? 0 : presets.count - 1)
            guard presets.indices.contains(next) else { return } // No surprise wrap to the first song.
            load(presets[next])
        }
    }
    func handleInterruption(type: UInt?, options: UInt) {
        if type == AVAudioSession.InterruptionType.began.rawValue {
            guard !interrupted else { return }
            interrupted = true; resumeAfterInterruption = playing
            if playing { freezeChartClock() }
            if playing || previewTimer != nil { audio.suspend() }
            playing = false
            displayTimer?.invalidate(); displayTimer = nil; previewTimer?.invalidate()
            updateScreenAwake()
            updateNowPlaying()
        } else if type == AVAudioSession.InterruptionType.ended.rawValue {
            guard interrupted else { return }
            interrupted = false
            needsManualResume = needsManualResume || resumeAfterInterruption
            let resume = resumeAfterInterruption && AVAudioSession.InterruptionOptions(rawValue: options).contains(.shouldResume)
            resumeAfterInterruption = false
            if resume { start(resuming: true) }
            else { updateNowPlaying() }
        }
    }

    var bpm: Int {
        if playing, let event, event.section != nil { return event.bpm }
        return playing && rhythm.ramp ? event?.bpm ?? rhythm.start : rhythm.bpm
    }
    var marking: String {
        switch bpm { case ..<40: return "GRAVE"; case ..<60: return "LARGO"; case ..<76: return "ADAGIO"; case ..<108: return "ANDANTE"; case ..<120: return "MODERATO"; case ..<168: return "ALLEGRO"; case ..<200: return "VIVACE"; default: return "PRESTO" }
    }
    func setBPM(_ bpm: Int, rotary: Bool = false, live: Bool = false) {
        let value = min(300, max(20, bpm))
        if value != rhythm.bpm { liveTempoSongID = live ? selectedSongID : nil }
        // A manual tempo change takes over from automation, so display and sound agree.
        if rhythm.ramp { rhythm.ramp = false }
        guard value != rhythm.bpm else { return }
        let previous = rhythm.bpm
        rhythm.bpm = value
        guard haptics else { return }
        guard rotary else { tickFeedback(); return }
        // A fast drag can skip values. Emit only the strongest feedback for that sample.
        switch TempoScale.rotaryFeedback(from: previous, to: value,
                                        progressive: DialInteraction.Tracking.appDefault == .progressive) {
        case .majorDetent:
            tempoMajorDetent.impactOccurred(intensity: 0.85)
            tempoMajorDetent.prepare()
        case .minorDetent:
            tempoDetent.impactOccurred(intensity: 0.55)
            tempoDetent.prepare()
        case .selection:
            tickFeedback()
        }
    }
    func prepareTempoFeedback() {
        guard haptics else { return }
        feedback.prepare()
        tempoDetent.prepare()
        tempoMajorDetent.prepare()
    }
    func tickFeedback() { if haptics { feedback.selectionChanged() } }
    var transportActive: Bool { playing || resumeAfterInterruption }
    var transportLabel: String {
        if interrupted && transportActive { return L10n.text("Cancel automatic resume") }
        if needsManualResume && !interrupted { return L10n.text("Resume") }
        return L10n.text(transportActive ? "Stop metronome" : "Start metronome")
    }
    func toggle() { (playing || resumeAfterInterruption) ? stop() : start() }
    var releaseTunerAudio: (() -> Void)?
    func start(resuming: Bool = false) {
        guard !playing, !interrupted else { return }
        releaseTunerAudio?()
        previewTimer?.invalidate()
        do {
            let continuing = resuming || needsManualResume
            let pendingChart = continuing ? playingChart : currentSong?.chart
            var session = chartSession
            if !continuing { session.begin() }
            let defaults = playbackRhythm
            let plan = pendingChart.flatMap { $0.hasSectionTiming ? ChartPlayback($0, beatsPerBar: defaults.beats) : nil }
                .flatMap { $0.entries.isEmpty ? nil : $0 }
            let anchor = plan?.entries.indices.contains(session.anchor) == true ? session.anchor : 0
            try audio.start(defaults, resuming: continuing, exclusive: !pedal.bindings.isEmpty, audible: soundEnabled,
                            chart: plan, chartAnchor: anchor, savedBPM: currentSong?.rhythm.bpm)
            if !continuing {
                playingChart = pendingChart
                sectionalBase = plan == nil ? nil : defaults
                chartSession = session
                chartPlaybackRun += 1
                heldChartClock = nil
                heldSectionEvent = nil
            }
            event = nil; lastSerial = 0; playing = true; needsManualResume = false
            if let song = currentSong {
                UserDefaults.standard.set(song.id.uuidString, forKey: "lastPlayedLiveSongID")
                UserDefaults.standard.set(activeSetlistID?.uuidString, forKey: "lastPlayedLiveSetlistID")
            }
            updateScreenAwake()
            displayTimer = Timer.scheduledTimer(withTimeInterval: 1 / 30, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.refreshBeat() }
            }
            if let displayTimer { RunLoop.main.add(displayTimer, forMode: .common) }
            updateNowPlaying()
        } catch { audio.stop(); self.error = error.localizedDescription }
    }
    func cueChart(to index: Int, at clock: Double?, beatsPerBar: Int) {
        if playing, sectionalBase != nil {
            sectionalCueIndex = index
            sectionalCueRevision = audio.mailbox.cueSection(index)
        } else {
            chartSession.jump(to: index, at: clock, beatsPerBar: beatsPerBar)
        }
    }

    private func advanceChartCue(at clock: Double) {
        if let pending = chartSession.pending, clock >= pending.downbeat {
            chartSession.advance(to: clock)
        }
    }

    private func freezeChartClock() {
        guard playing, let event, !event.countIn else { return }
        let clock = event.chartUnits(at: ProcessInfo.processInfo.systemUptime, rhythm: event.section?.rhythm ?? rhythm)
        heldChartClock = clock
        heldSectionEvent = event.section == nil ? nil : event
        if event.section == nil { advanceChartCue(at: clock) }
    }

    func stop() {
        freezeChartClock()
        chartSession.stop()
        sectionalCueIndex = nil
        sectionalCueRevision = nil
        needsManualResume = false
        resumeAfterInterruption = false
        playing = false; displayTimer?.invalidate(); displayTimer = nil
        previewTimer?.invalidate(); audio.stop(); event = nil
        updateScreenAwake()
        updateNowPlaying()
    }
    func refreshBeat() {
        let box = audio.mailbox
        box.lock.lock(); let e = box.event; let serial = box.serial; box.lock.unlock()
        guard serial != lastSerial else { return }
        let tempoChanged = event?.bpm != e?.bpm
        let meterChanged = event?.section?.rhythm.beats != e?.section?.rhythm.beats
            || event?.section?.rhythm.denominator != e?.section?.rhythm.denominator
        lastSerial = serial; event = e
        if let cue = e?.section?.cue, cue == sectionalCueRevision {
            sectionalCueIndex = nil
            sectionalCueRevision = nil
        }
        if e?.section == nil, chartSession.pending != nil, let e, !e.countIn {
            advanceChartCue(at: e.chartUnits(at: ProcessInfo.processInfo.systemUptime, rhythm: rhythm))
        }
        if playing && (tempoChanged || meterChanged) { updateNowPlaying() }
    }
    func tap(live: Bool = false, at time: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        if let bpm = tapTempo.record(at: time) {
            if live { adjustCurrentSongTempo(bpm) } else { setBPM(bpm) }
        }
        tapCount = tapTempo.count
        tickFeedback()
    }
    func cycleAccent(_ index: Int) { rhythm.accents[index] = (rhythm.displayedAccent(index) + 1) % 3; tickFeedback() }
    func endSoundPreview() {
        guard playing || previewTimer != nil else { return }
        previewTimer?.invalidate()
        previewTimer = nil
        audio.mailbox.preview(nil)
        if !playing && !interrupted && !needsManualResume { audio.stop() }
    }
    func previewRhythm(_ value: Rhythm) {
        guard !interrupted, !needsManualResume else { return }
        previewTimer?.invalidate()
        if playing { audio.mailbox.preview(value); return }
        var preview = value
        preview.countIn = 0; preview.ramp = false; preview.gap = false
        do {
            try audio.start(preview, previewBars: 1)
            previewTimer = Timer.scheduledTimer(withTimeInterval: Double(preview.pulseCount) * 60 / Double(preview.bpm) + 0.8, repeats: false) { [weak self] _ in
                Task { @MainActor in if self?.playing == false { self?.audio.stop() } }
            }
        } catch { audio.stop(); self.error = error.localizedDescription }
    }
    func setDynamics(_ followsMeter: Bool) {
        rhythm.followsMeter = followsMeter
        selectSound(rhythm.sound)
    }
    func selectSound(_ sound: Int) {
        rhythm.sound = sound; tickFeedback()
        guard !playing, !interrupted, !needsManualResume else { return }
        previewTimer?.invalidate()
        var preview = rhythm; preview.bpm = min(160, max(80, rhythm.bpm))
        preview.countIn = 0; preview.ramp = false; preview.gap = false
        let duration = Double(preview.pulseCount) * 60 / Double(preview.bpm) + 0.8
        do {
            try audio.start(preview, previewBars: 1)
            previewTimer = Timer.scheduledTimer(withTimeInterval: duration, repeats: false) { [weak self] _ in
                Task { @MainActor in if self?.playing == false { self?.audio.stop() } }
            }
        } catch { audio.stop(); self.error = error.localizedDescription }
    }
    func addPreset(_ name: String) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        let preset = SavedPreset(name: clean, rhythm: rhythm)
        presets.append(preset)
        // Saving is a snapshot, not a change of playback queue.
        if activeSetlistID == nil && currentSong == nil { selectedPresetID = preset.id }

    }
    func load(_ preset: SavedPreset) {
        activeSetlistID = nil; selectedSongID = nil
        let resume = playing; stop()
        resetChartPosition()
        var value = preset.rhythm; value.sanitize(); rhythm = value; selectedPresetID = preset.id
        if resume { start() }
    }
    private func save() {
        var stored = trainingBaseline ?? rhythm
        if let id = liveTempoSongID, selectedSongID == id, let song = currentSong { stored.bpm = song.rhythm.bpm }
        if let data = try? JSONEncoder().encode(stored) { UserDefaults.standard.set(data, forKey: "rhythm") }
        if let data = try? JSONEncoder().encode(presets) { UserDefaults.standard.set(data, forKey: "presets") }
    }
    private func updateNowPlaying() {
        installRemoteCommands()
        let grid = performanceRhythm
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [MPMediaItemPropertyTitle: currentSong?.name ?? presets.first(where: { $0.id == selectedPresetID })?.name ?? "metronome, just cleaner", MPMediaItemPropertyArtist: "\(bpm) BPM · \(grid.beats)/\(grid.denominator)", MPNowPlayingInfoPropertyIsLiveStream: true, MPNowPlayingInfoPropertyPlaybackRate: playing ? 1.0 : 0.0]
    }
}
