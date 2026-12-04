import Foundation

enum InstrumentSound: Int, CaseIterable {
    case wood, click, bell, hiHat, shaker, rim, acousticClosed, acousticOpen, acousticPedal, acousticStick, acousticShaker, naturalHiHat, snap, clap, ride, crossStick, stageClick
    // Retired raw values remain decodable for existing presets.
    static let allCases: [InstrumentSound] = [.wood, .click, .bell, .rim, .acousticPedal, .acousticStick, .acousticShaker, .naturalHiHat, .snap, .clap, .ride, .crossStick, .stageClick]
    static let recommended: [InstrumentSound] = [.naturalHiHat, .wood, .click]
    var title: String { L10n.text(["WOOD", "CLICK", "BELL", "SYNTH HAT", "SHAKER", "RIMSHOT", "CLOSED", "OPEN", "PEDAL", "STICK", "SHAKER", "HI-HAT", "SNAP", "CLAP", "RIDE", "CROSS-STICK", "STAGE CLICK"][rawValue]) }
    var illustration: Int { [0,1,2,3,4,5,3,3,3,6,4,3,7,8,9,10,11][rawValue] }
    var detail: String {
        ["REAL WOODBLOCK / DRY & FOCUSED", "SHORT / CLEAR / PRECISE", "REAL HAND BELL / ROUND & RINGING",
         "CLOSED HAT / DYNAMIC STROKES", "SOFT GRAIN / LIGHT SUBDIVISIONS", "REAL SNARE / HEAD & RIM",
         "REAL CLOSED HI-HAT / FOUR TAKES", "HALF-OPEN ACCENT / CLOSED SUBDIVISIONS",
         "REAL PEDAL CHICK / FOUR TAKES", "REAL DRUMSTICKS / FOUR HITS",
         "REAL SHAKER / FOUR TAKES", "CLOSED STROKES / NATURAL ACCENTS", "REAL FINGER SNAPS / DRY & LIGHT", "SOLO HAND CLAPS / FOUR TAKES", "REAL RIDE / FOCUSED PING", "SNARE SIDE STICK / DRY KNOCK", "BRIGHT / SHORT / FOCUSED"][rawValue]
    }
}

/// Shared musical levels for every renderer, with an audible three-step hierarchy.
enum BeatIntensity {
    static func gain(_ strength: Int) -> Float {
        switch strength {
        case 2: return 1
        case 4: return 0.30
        case 5: return 0.60
        case 3: return 0.18
        case 1: return 0.25
        default: return 0
        }
    }
}

/// Performance dynamics are separate from metrical roles and sample scheduling.
/// Tiny, reproducible level variation never moves a hit or reverses the hierarchy.
struct DynamicHumanizer {
    private var seed: UInt64 = 0x48554D414E
    mutating func nextGain() -> Float {
        seed = seed &* 6364136223846793005 &+ 1442695040888963407
        let unit = Double(UInt32(truncatingIfNeeded: seed >> 32)) / Double(UInt32.max)
        return Float(0.98 + unit * 0.04) // ±2% amplitude; preserve even the 5% context steps.
    }
}

struct Rhythm: Codable, Equatable {
    var bpm = 96
    var beats = 4
    var denominator = 4
    var compoundPulse: Bool? = true
    var compoundMeterVersion: Int?
    var isCompound: Bool { [4, 8, 16].contains(denominator) && [6, 9, 12].contains(beats) }
    var usesCompoundPulse: Bool { isCompound && (compoundPulse ?? false) && (denominator == 8 || compoundMeterVersion == 2) }
    var pulseCount: Int { usesCompoundPulse ? beats / 3 : beats }
    var beatUnit: String {
        usesCompoundPulse ? [4: "𝅗𝅥.", 8: "♩.", 16: "♪."][denominator]!
            : [2: "𝅗𝅥", 4: "♩", 8: "♪", 16: "𝅘𝅥𝅯"][denominator, default: "♩"]
    }
    func divisionNoteValue(_ count: Int) -> Int {
        if usesCompoundPulse { return count == 1 ? denominator / 2 : count >= 4 ? denominator * 2 : denominator }
        return denominator * (count == 3 ? 2 : [5,6,7].contains(count) ? 4 : count)
    }
    func divisionTitle(_ count: Int) -> String {
        guard usesCompoundPulse else { return L10n.text([1: "ONE", 2: "TWO", 3: "TRIPLET", 4: "FOUR"][count, default: "ONE"]) }
        if count == 1 { return L10n.text("BIG BEAT") }
        if count == 2 { return L10n.text("DUPLET") }
        return L10n.text([2: "HALVES", 4: "QUARTERS", 8: "EIGHTHS", 16: "SIXTEENTHS", 32: "32ND NOTES"][divisionNoteValue(count), default: "DIVISIONS"])
    }
    var grouping: [Int]?
    static func groupingOptions(_ numerator: Int) -> [[Int]] {
        switch numerator {
        case 5: [[3, 2], [2, 3]]
        case 7: [[2, 2, 3], [2, 3, 2], [3, 2, 2]]
        case 9: [[3, 3, 3], [2, 2, 2, 3]]
        default: []
        }
    }
    var effectiveGrouping: [Int] {
        let options = Self.groupingOptions(beats)
        if let grouping, options.contains(grouping) { return grouping }
        return options.first ?? []
    }
    // Meter hierarchy is independent of the audible accent switch and manual mutes.
    func metricalStrength(_ beat: Int) -> Int {
        if beat == 0 { return 2 }
        if usesCompoundPulse { return (pulseCount == 2 && beat == 1) || (pulseCount == 4 && beat == 2) ? 4 : 1 }
        if isCompound && !usesAdditiveNine {
            if beat % 3 != 0 { return 3 }
            return (beats == 6 && beat == 3) || (beats == 12 && beat == 6) ? 4 : 1
        }
        if beats == 4 { return beat == 2 ? 4 : 1 }
        var boundary = 0
        for group in effectiveGrouping.dropLast() {
            boundary += group
            if beat == boundary { return 4 }
        }
        return 1
    }
    private var usesAdditiveNine: Bool { beats == 9 && grouping == [2, 2, 2, 3] && !usesCompoundPulse }
    func displayStrength(_ beat: Int) -> Int { metricalStrength(beat) }

    func withDivision(from other: Rhythm) -> Rhythm {
        var copy = self
        copy.subdivision = other.subdivision
        copy.divisionMask = other.divisionMask
        copy.swing = other.swing
        return copy
    }
    var subdivision = 1
    // Optional additions keep previously saved rhythms decodable.
    var divisionMask: Int?
    var crossRhythm: Int?
    var polyrhythmStoredSecondary: Int?
    var polyrhythmPrimary: Int?
    var polyrhythmPrimarySound: Int?
    var polyrhythmSecondarySound: Int?
    // Optional fields preserve the timing of older saved presets until explicitly reconfigured.
    var polyrhythmTempoIsSecondary: Bool?
    var polyrhythmThird: Int?
    var polyrhythmThirdSound: Int?
    var polyrhythmThirdMuted: Bool?
    var polyrhythmReference: Int?
    var polyrhythmCycleSeconds: Double?
    var silentBarMask: Int?
    var thirdPulseSound: Int { validPulseSound(polyrhythmThirdSound, fallback: .rim) }
    var polyCounts: [Int] { [polyrhythmPrimary ?? 3, crossRhythm ?? polyrhythmStoredSecondary ?? 2] + (polyrhythmThird.map { [$0] } ?? []) }
    var polyReference: Int { min(polyCounts.count - 1, max(0, polyrhythmReference ?? 0)) }
    var polySeconds: Double { polyrhythmCycleSeconds ?? (60 * Double(polyrhythmCycleBeats) / Double(bpm)) }
    var polyDisplayTempo: Double { 60 * Double(polyCounts[polyReference]) / polySeconds }
    mutating func setPolyTempo(_ value: Int) { polyrhythmCycleSeconds = 60 * Double(polyCounts[polyReference]) / Double(value) }
    func isSilentBar(_ index: Int) -> Bool {
        let slot = index % max(1, audibleBars + silentBars)
        return silentBarMask.map { $0 & (1 << slot) != 0 } ?? (slot >= audibleBars)
    }
    var polyrhythmPrimaryMuted: Bool?
    var polyrhythmSecondaryMuted: Bool?
    var polyrhythmCycleBeats: Int { crossCount > 0 && polyrhythmTempoIsSecondary == true ? crossCount : 1 }
    var primaryPulseSound: Int { validPulseSound(polyrhythmPrimarySound, fallback: .wood) }
    var secondaryPulseSound: Int { validPulseSound(polyrhythmSecondarySound, fallback: .bell) }
    private func validPulseSound(_ raw: Int?, fallback: InstrumentSound) -> Int {
        guard let raw, InstrumentSound.allCases.contains(where: { $0.rawValue == raw }) else { return fallback.rawValue }
        return raw
    }
    var swing: Double?
    var enabledMask: Int { divisionMask ?? ((1 << subdivision) - 1) }
    var crossCount: Int { crossRhythm ?? 0 }
    var clockBaseCount: Int { crossCount > 0 ? (polyrhythmPrimary ?? subdivision) : subdivision }
    var swingRatio: Double { subdivision.isMultiple(of: 2) ? min(0.75, max(0.5, swing ?? 0.5)) : 0.5 }
    var clockDivisions: Int {
        guard crossCount > 0 else { return subdivision }
        func lcm(_ lhs: Int, _ rhs: Int) -> Int {
            var a = lhs, b = rhs
            while b != 0 { let r = a % b; a = b; b = r }
            return lhs / a * rhs
        }
        return lcm(lcm(clockBaseCount, crossCount), polyrhythmThird ?? 1)
    }
    var divisionSummary: String {
        if swingRatio > 0.5 { return L10n.format("Swing %d%%", Int((swingRatio * 100).rounded())) }
        if divisionMask != nil { return L10n.text("Pattern") }
        return L10n.format("%d / BEAT", subdivision)
    }
    mutating func setDivision(_ count: Int, mask: Int? = nil) {
        subdivision = min(8, max(1, count)); divisionMask = mask; swing = nil
    }
    var accents = [2, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1]
    var sound = 0
    // Optional storage decodes older saved rhythms without resetting their other settings.
    var dynamics: Bool? = true
    var followsMeter: Bool {
        get { dynamics ?? true }
        set { dynamics = newValue }
    }
    var countIn = 0
    var ramp = false
    var start = 60
    var end = 90
    var every = 8
    var increment = 2
    var gap = false
    var audibleBars = 2
    var silentBars = 2

    func displayedAccent(_ beat: Int) -> Int {
        let value = accents[beat]
        return value > 0 && beat == 0 ? 2 : value
    }
    func beatStrength(_ beat: Int, counting: Bool = false) -> Int {
        let accent = counting ? (beat == 0 ? 2 : 1) : accents[beat]
        if accent == 0 { return 0 }
        if !followsMeter { return 5 }
        if accent == 2 || beat == 0 { return 2 }
        return metricalStrength(beat)
    }

    /// Scale the existing role gain; main beats retain their established nominal levels.
    /// Expanded compound note units descend one level further than big-beat counting.
    func subdivisionGainScale(beat: Int, division: Int, counting: Bool = false) -> Float {
        guard followsMeter else { return 1 }
        let main = beatStrength(beat, counting: counting)
        guard main != 0 else { return 0 }
        let expanded = isCompound && !usesCompoundPulse && !usesAdditiveNine
        let parent = expanded && main != 2 ? beatStrength(beat - beat % 3, counting: counting) : main
        // A muted neighbouring group start must not silence independently enabled note units.
        let role = parent == 0 ? metricalStrength(beat - beat % 3) : parent
        let context: Float = role == 2 ? 1 : role == 4 ? 0.945 : 0.89
        if division == 0 { return expanded && main == 3 ? context : 1 }
        let light: Bool = subdivision == 4 ? division % 2 == 1
            : usesCompoundPulse && subdivision == 6 ? division % 2 == 1 : false
        let level: Float = expanded ? (light ? 0.065 : 0.105) : (light ? 0.105 : 0.18)
        return level * context / BeatIntensity.gain(3)
    }

    mutating func setMeter(beats: Int, denominator: Int, compound: Bool, grouping: [Int]? = nil) {
        let oldCompound = usesCompoundPulse
        let changed = self.beats != beats || self.denominator != denominator
        self.beats = beats; self.denominator = denominator; compoundPulse = compound; compoundMeterVersion = 2
        self.grouping = grouping
        if changed || oldCompound != usesCompoundPulse {
            accents = [2] + Array(repeating: 1, count: 11)
            subdivision = usesCompoundPulse ? 3 : 1
            divisionMask = nil; swing = nil
        }
    }
    mutating func sanitize() {
        bpm = min(300, max(20, bpm)); beats = min(12, max(1, beats))
        denominator = [2, 4, 8, 16].contains(denominator) ? denominator : 4
        subdivision = min(8, max(1, subdivision))
        if let mask = divisionMask {
            let valid = mask & ((1 << subdivision) - 1)
            divisionMask = valid == 0 || valid == (1 << subdivision) - 1 ? nil : valid
        }
        if let crossRhythm, !(1...12).contains(crossRhythm) { self.crossRhythm = nil }
        if let polyrhythmStoredSecondary { self.polyrhythmStoredSecondary = min(12, max(1, polyrhythmStoredSecondary)) }
        if let polyrhythmPrimary { self.polyrhythmPrimary = min(12, max(1, polyrhythmPrimary)) }
        if let polyrhythmThird { self.polyrhythmThird = min(12, max(1, polyrhythmThird)) }
        if let seconds = polyrhythmCycleSeconds, !seconds.isFinite || seconds <= 0 { polyrhythmCycleSeconds = nil }
        if let swing { self.swing = swing.isFinite && subdivision.isMultiple(of: 2) ? min(0.75, max(0.5, swing)) : nil }
        accents = Array((accents + Array(repeating: 1, count: 12)).prefix(12)).map { min(2, max(0, $0)) }
        if let grouping, !Self.groupingOptions(beats).contains(grouping) { self.grouping = nil }
        switch sound {
        case 3, 6, 7: sound = 11
        case 4: sound = 10
        default: if InstrumentSound(rawValue: sound) == nil { sound = 0 }
        }
         countIn = min(2, max(0, countIn))
        start = min(300, max(20, start)); end = min(300, max(20, end))
        every = min(32, max(1, every)); increment = min(20, max(1, increment))
        audibleBars = min(16, max(1, audibleBars)); silentBars = min(16, max(1, silentBars))
    }
}

struct SectionClockPosition {
    var anchor: Int
    var limit: Double
    var ended: Bool
    var cue: Int
    var rhythm: Rhythm
}

struct ClockEvent {
    let beat: Int
    let bar: Int
    let bpm: Int
    let countIn: Bool
    let silent: Bool
    var gainScale: Float = 1
    var hitInterval: Double = .infinity
    var thirdStrength: Int = 0
    var crossStrength: Int = 0
    var cycleIndex: Int = 0
    var cyclePosition: Double = 0
    var renderTime: TimeInterval = 0
    var cycleDuration: Double = 1
    var section: SectionClockPosition? = nil

    /// Two revolutions: paint on the first, erase on the second.
    func continuousSweep(at time: TimeInterval) -> Double {
        let elapsed = renderTime > 0 && cycleDuration > 0 ? (time - renderTime) / cycleDuration : 0
        let position = (Double(cycleIndex % 2) + cyclePosition + elapsed).truncatingRemainder(dividingBy: 2)
        return position < 0 ? position + 2 : position
    }

    func chartUnits(at time: TimeInterval, rhythm: Rhythm) -> Double {
        let unitsPerPulse = Double(rhythm.beats) / Double(rhythm.pulseCount)
        let pulses = Double(bar * rhythm.pulseCount + beat)
        let divisions = Double(rhythm.clockDivisions)
        let ticks = (pulses + cyclePosition) * divisions
        let elapsed = renderTime > 0 && cycleDuration > 0 ? (time - renderTime) / cycleDuration * divisions : 0
        // Convert through swing's long/short pair, so each subdivision still meets
        // the click even when a newly published audio event lies ahead of the UI.
        let ratio = rhythm.crossCount == 0 ? rhythm.swingRatio : 0.5
        let pair = floor((ticks + 1e-8) / 2)
        let phase = max(0, ticks - 2 * pair)
        let recorded = phase <= 1 ? phase * 2 * ratio : 2 * ratio + (phase - 1) * 2 * (1 - ratio)
        let timeTicks = pair * 2 + recorded + elapsed
        let currentPair = floor(timeTicks / 2)
        let phaseTime = timeTicks - 2 * currentPair
        let logical = phaseTime <= 2 * ratio ? phaseTime / (2 * ratio) : 1 + (phaseTime - 2 * ratio) / (2 * (1 - ratio))
        return max(0, (2 * currentPair + logical) / divisions * unitsPerPulse)
    }

    func continuousCycle(at time: TimeInterval) -> Double {
        guard renderTime > 0, cycleDuration > 0 else { return cyclePosition }
        // Audio buffers can publish an upcoming tick. Extrapolate backwards too:
        // clamping to that tick would repeatedly freeze/jump the sweep.
        let position = (cyclePosition + (time - renderTime) / cycleDuration).truncatingRemainder(dividingBy: 1)
        return position < 0 ? position + 1 : position
    }
}

/// Driven by audio sample frames, never a UI timer. Owned exclusively by the render thread.
final class SampleClock {
    var rhythm = Rhythm()
    private(set) var tempo = 96
    private(set) var tick = -1
    private var framesUntilTick: Double = 0
    private var first = true
    private var lastRampBar = -1
    private var countInBars = 0
    private var barLimit: Int?
    private var humanizer = DynamicHumanizer()
    // Floating-point arithmetic may leave a sub-billionth of a sample at an
    // exact boundary. Treat it consistently during rendering and catch-up.
    private let sampleEpsilon = 1e-8
    var nextTickIsDue: Bool { framesUntilTick <= sampleEpsilon }
    let rate: Double
    init(rate: Double) { self.rate = rate }

    func update(_ value: Rhythm) {
        if value.bpm != rhythm.bpm { tempo = value.bpm }
        if value.ramp != rhythm.ramp {
            tempo = value.ramp ? value.start : value.bpm
            first = value.ramp
            lastRampBar = -1
        }
        // Changes to the pulse grid restart at a clean bar, never index stale accents.
        if value.beats != rhythm.beats || value.denominator != rhythm.denominator || value.usesCompoundPulse != rhythm.usesCompoundPulse || value.clockDivisions != rhythm.clockDivisions {
            // Restart this bar's grid, preserving completed count-in and practice progress.
            let bar = max(0, tick / (rhythm.pulseCount * rhythm.clockDivisions))
            tick = bar * value.pulseCount * value.clockDivisions - 1; framesUntilTick = 0
        }
        rhythm = value
    }
    var nextTickIsDownbeat: Bool { (tick + 1).isMultiple(of: rhythm.pulseCount * rhythm.clockDivisions) }
    var nextTickPhase: Double { framesUntilTick }

    func reset(_ value: Rhythm, barLimit: Int? = nil, phase: Double = 0) {
        rhythm = value; tempo = value.ramp ? value.start : value.bpm
        tick = -1; framesUntilTick = phase; first = true
        lastRampBar = -1; countInBars = value.countIn; self.barLimit = barLimit
        humanizer = DynamicHumanizer()
    }
    /// Called only after the renderer stops. Preserve the musical grid across sample-rate changes.
    func copy(atRate newRate: Double) -> SampleClock {
        let copy = SampleClock(rate: newRate)
        copy.rhythm = rhythm; copy.tempo = tempo; copy.tick = tick
        copy.framesUntilTick = framesUntilTick * newRate / rate
        copy.first = first; copy.lastRampBar = lastRampBar
        copy.countInBars = countInBars; copy.barLimit = barLimit; copy.humanizer = humanizer
        return copy
    }
    /// Move the timeline, without rendering missed sounds. O(ticks), not O(audio samples).
    func skip(seconds: Double) {
        guard seconds.isFinite, seconds > 0 else { return }
        var frames = seconds * rate
        while frames >= 1 - sampleEpsilon {
            if !nextTickIsDue {
                let jump = min(floor(frames + sampleEpsilon), ceil(framesUntilTick - sampleEpsilon))
                framesUntilTick -= jump; frames -= jump
            } else { _ = advance(); frames -= 1 }
        }
        framesUntilTick -= frames
    }
    func advance() -> (ClockEvent, Int)? {
        defer { framesUntilTick -= 1 }
        guard nextTickIsDue else { return nil }
        let ticksPerBar = rhythm.pulseCount * rhythm.clockDivisions
        // Stop scheduling hits at the exact boundary; renderers may finish their tails.
        if let barLimit, tick + 1 >= ticksPerBar * barLimit { return nil }
        tick += 1
        let bar = tick / ticksPerBar
        let beat = (tick / rhythm.clockDivisions) % rhythm.pulseCount
        let primary = tick % rhythm.clockDivisions == 0
        let counting = bar < countInBars
        let practiceBar = max(0, bar - countInBars)
        if primary && beat == 0 && !counting && rhythm.ramp && practiceBar != lastRampBar {
            lastRampBar = practiceBar
            if first { tempo = rhythm.start; first = false }
            else if practiceBar > 0 && practiceBar % rhythm.every == 0 {
                let direction = rhythm.end >= rhythm.start ? 1 : -1
                let next = tempo + direction * rhythm.increment
                tempo = direction > 0 ? min(rhythm.end, next) : max(rhythm.end, next)
            }
        }
        let silent = !counting && rhythm.gap && rhythm.isSilentBar(practiceBar)
        let cycle = rhythm.crossCount > 0 ? rhythm.polySeconds : 60 / Double(tempo)
        let interval = cycle / Double(rhythm.clockDivisions)
        let swingScale = rhythm.crossCount == 0 ? (tick.isMultiple(of: 2) ? rhythm.swingRatio * 2 : (1 - rhythm.swingRatio) * 2) : 1
        framesUntilTick += rate * interval * swingScale
        let mainStrength = rhythm.crossCount > 0 ? 2 : rhythm.beatStrength(beat, counting: counting)
        let position = tick % rhythm.clockDivisions
        let step = rhythm.clockDivisions / rhythm.clockBaseCount
        let baseHit = position % step == 0 && (rhythm.crossCount > 0 || rhythm.enabledMask & (1 << (position / step)) != 0)
        let crossHit = rhythm.crossCount > 0 && position % (rhythm.clockDivisions / max(1, rhythm.crossCount)) == 0
        let strength = silent || mainStrength == 0 || !baseHit ? 0 : !rhythm.followsMeter ? 5
            : primary ? mainStrength : 3
        let variation = humanizer.nextGain()
        let gainScale: Float = strength == 0 ? 0 : !rhythm.followsMeter ? 1
            : (rhythm.crossCount > 0 ? 1 : rhythm.subdivisionGainScale(beat: beat, division: position / step, counting: counting)) * variation
        let lower = crossHit && !silent && mainStrength > 0 ? (primary ? 2 : 1) : 0
        let third = rhythm.crossCount > 0 && rhythm.polyrhythmThird != nil && position % (rhythm.clockDivisions / max(1, rhythm.polyrhythmThird ?? 1)) == 0 && !silent ? (primary ? 2 : 1) : 0
        return (ClockEvent(beat: beat, bar: practiceBar, bpm: tempo, countIn: counting, silent: silent, gainScale: gainScale, hitInterval: interval * swingScale, thirdStrength: third, crossStrength: lower, cycleIndex: tick / rhythm.clockDivisions, cyclePosition: Double(position) / Double(rhythm.clockDivisions), cycleDuration: cycle), strength)
    }
}

/// A short decaying, band-limited voice. Zero attack sample and short release avoid discontinuities.
struct ClickVoice {
    var age = 1.0
    var frequency = 1200.0
    var strength = 0.0
    var sound = 0
    private var accent = 1
    private var duration = 0.12
    private var chokeTime = -1.0
    private var seed: UInt64 = 0x484154
    private var lowNoise = 0.0
    private var highNoise = 0.0
    private var cachedRate = 0.0
    private var lowCoefficient = 0.0
    private var highCoefficient = 0.0
    mutating func chokeHat() {
        if sound == InstrumentSound.hiHat.rawValue && age < duration && chokeTime < 0 { chokeTime = 0 }
    }
    mutating func trigger(sound: Int, strength: Int, gainScale: Float = 1) {
        age = 0; self.sound = sound; accent = strength
        chokeTime = -1; lowNoise = 0; highNoise = 0
        duration = sound == 16 ? 0.040 : sound == 3 ? 0.06 : sound == 4 ? 0.10 : 0.12
        self.strength = 0.65 * Double(BeatIntensity.gain(strength) * gainScale)
        // Stage click keeps presence without pushing the downbeat above 4 kHz.
        frequency = sound == 16 ? 2300 * (strength == 2 ? 1.20 : 1)
            : (sound == 0 ? 1050 : sound == 1 ? 1800 : 1450) * (strength == 2 ? 1.35 : 1)
    }
    mutating func sample(rate: Double) -> Float {
        guard age < duration else { return 0 }
        if cachedRate != rate {
            cachedRate = rate
            lowCoefficient = exp(-2 * .pi * 3500 / rate)
            highCoefficient = exp(-2 * .pi * min(10500, rate * 0.40) / rate)
        }
        let t = age; age += 1 / rate
        let attack = min(1, t / (sound == 16 ? 0.0012 : 0.0008))
        let wave: Double
        switch sound {
        case 0: wave = (sin(2 * .pi * frequency * t) + 0.35 * sin(2 * .pi * frequency * 1.47 * t)) * exp(-t * 115) / 1.35
        case 1: wave = sin(2 * .pi * frequency * t) * exp(-t * 190)
        case 16: wave = (sin(2 * .pi * frequency * t) + 0.08 * sin(2 * .pi * frequency * 2 * t)) / 1.08 * exp(-t * 125)
        case 2: wave = (sin(2 * .pi * frequency * t) + 0.3 * sin(2 * .pi * frequency * 2.76 * t)) * exp(-t * 48) / 1.3
        case 3, 4:
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            let noise = Double(UInt32(truncatingIfNeeded: seed >> 32)) / Double(UInt32.max) * 2 - 1
            lowNoise = lowCoefficient * lowNoise + (1 - lowCoefficient) * noise
            highNoise = highCoefficient * highNoise + (1 - highCoefficient) * noise
            let band = highNoise - lowNoise
            if sound == 3 {
                // Inharmonic, band-limited metal modes under a bright filtered noise attack.
                let metal = (sin(2 * .pi * 4211 * t) + sin(2 * .pi * 5873 * t)
                    + sin(2 * .pi * 7331 * t) + sin(2 * .pi * 9479 * t)) / 4
                let decay = accent == 3 ? 0.007 : 0.011
                wave = (band * 1.65 + metal * 0.24) * exp(-t / decay)
            } else {
                let swell = min(1, t / 0.003)
                wave = band * 1.9 * swell * exp(-t / (accent == 2 ? 0.019 : 0.013))
            }
        default:
            let body = (sin(2 * .pi * 1730 * t) + 0.45 * sin(2 * .pi * 2890 * t)
                + 0.20 * sin(2 * .pi * 4130 * t)) / 1.65
            wave = body * exp(-t * 135)
        }
        let release = min(1, max(0, (duration - t) / 0.004))
        let choke = chokeTime < 0 ? 1 : max(0, 1 - chokeTime / 0.003)
        if chokeTime >= 0 { chokeTime += 1 / rate }
        return Float(wave * attack * strength * release * choke)
    }
}
