import Foundation

enum LiveChartLayout: String, CaseIterable {
    case full, large

    var title: String {
        switch self {
        case .full: "Full chart"
        case .large: "Play along"
        }
    }
}

/// The chart uses denominator units, while the clock can group three units into a
/// compound pulse. Keep the mapping at the display boundary.
struct ChartPlayback {
    struct Entry: Equatable {
        var symbol: String
        var key: SongChart.KeyChange?
        var row: Int
        var paperIndex: Int
        var pass: Int
        var start: Double
        var duration: Double?
        var chordStart: Int
        var continuation: Bool
        var nextUntimed: Int
        var nextTimed: Int? = nil
        var block = 0
    }

    struct Block {
        var range: Range<Int>
        var units: Double?
        var meter: SongChart.Meter?
        var bpm: Int?
    }

    struct Row: Equatable {
        var section: String
        var sectionID: UUID
        var bars: [[Int]]
        var passes: Int

        /// Wrap only the live presentation. A measure and its chord cells stay together.
        var displayLines: [[[Int]]] {
            var lines: [[[Int]]] = []
            var line: [[Int]] = []
            var cells = 0
            for bar in bars {
                if !line.isEmpty, cells + bar.count > 4 {
                    lines.append(line)
                    line = []
                    cells = 0
                }
                line.append(bar)
                cells += bar.count
            }
            if !line.isEmpty { lines.append(line) }
            return lines
        }
    }

    enum Position: Equatable {
        case chord(Int)
        case manual(Int)
        case end(Int)

        var index: Int {
            switch self {
            case .chord(let index), .manual(let index), .end(let index): index
            }
        }
    }

    let beatsPerBar: Int
    let rows: [Row]
    let entries: [Entry]
    let blocks: [Block]
    private let total: Double
    private let chordEnds: [Int: Double]

    init(_ chart: SongChart, beatsPerBar: Int) {
        self.beatsPerBar = max(1, beatsPerBar)
        let keys = chart.keyMap
        var entries: [Entry] = [], rows: [Row] = [], ends: [Int: Double] = [:], blocks: [Block] = []
        var offset = 0.0
        for section in chart.sections {
            let firstEntry = entries.count
            for (row, measures) in SongChart.rows(section, beatsPerBar: beatsPerBar).enumerated() {
                let passes = section.rowRepeats?[String(row)] == 2 ? 2 : 1
                let entriesPerPass = measures.reduce(0) { $0 + $1.parts.count }
                var bars: [[Int]] = []
                for pass in 1...passes {
                    for measure in measures {
                        var bar: [Int] = []
                        for part in measure.parts {
                            let index = entries.count
                            let start = part.continuation ? entries.last?.chordStart ?? index : index
                            let key = keys.chords[part.chordID]
                            let displayKey = chart.usingKey(key, shapes: chart.capoFret > 0 && chart.prefersCapoShapes != false)
                            let symbol = displayKey.display(part.symbol, letters: chart.prefersChordNames == true)
                            let paperIndex = index - (pass - 1) * entriesPerPass
                            entries.append(Entry(symbol: symbol, key: key, row: rows.count, paperIndex: paperIndex,
                                                 pass: pass, start: offset,
                                                 duration: part.beats, chordStart: start,
                                                 continuation: part.continuation, nextUntimed: 0))
                            if let duration = part.beats {
                                offset += duration
                                ends[start] = offset
                            }
                            if pass == 1 { bar.append(index) }
                        }
                        if pass == 1 { bars.append(bar) }
                    }
                }
                rows.append(Row(section: section.name, sectionID: section.id, bars: bars, passes: passes))
            }
            var first = firstEntry
            while first < entries.count {
                let timed = entries[first].duration != nil
                var end = first
                var units = 0.0
                while end < entries.count, (entries[end].duration != nil) == timed {
                    entries[end].block = blocks.count
                    units += entries[end].duration ?? 0
                    end += 1
                }
                blocks.append(Block(range: first..<end, units: timed ? units : nil, meter: section.meter, bpm: section.bpm))
                first = end
            }
        }
        var barrier = entries.count
        var nextTimed: Int?
        for index in entries.indices.reversed() {
            if entries[index].duration == nil { barrier = index }
            entries[index].nextUntimed = barrier
            entries[index].nextTimed = nextTimed
            if entries[index].duration != nil { nextTimed = index }
        }
        self.rows = rows
        self.entries = entries
        self.blocks = blocks
        total = offset
        chordEnds = ends
    }

    func position(elapsed: Double, from anchor: Int) -> Position? {
        guard entries.indices.contains(anchor) else { return nil }
        let offset = entries[anchor].start + max(0, elapsed)
        let barrier = entries[anchor].nextUntimed
        if barrier < entries.count, offset >= entries[barrier].start { return .manual(barrier) }
        if offset >= total { return .end(entries.count - 1) }
        var low = anchor, high = barrier
        while low + 1 < high {
            let mid = (low + high) / 2
            if entries[mid].start <= offset { low = mid }
            else { high = mid }
        }
        return .chord(low)
    }

    func chordEnd(_ index: Int) -> Double? { chordEnds[entries[index].chordStart] }

    func nextChord(after index: Int) -> String? {
        let start = entries[index].chordStart
        return entries[(index + 1)...].first { $0.chordStart != start }?.symbol
    }
}

/// Owns sectional changes on the same sample clock that produces the clicks.
/// Score indices flow back to the UI with the click, so view timers never schedule a tempo change.
final class SectionalChartClock {
    private enum Phase { case countIn, timed, manual, ended }
    private struct Grid {
        var rhythm: Rhythm
        var authoredBPM: Int?
    }

    let clock: SampleClock
    private let playback: ChartPlayback
    private let grids: [Grid]
    private let savedBPM: Int
    private var liveBPM: Int
    private var tempoDirty = false
    private var phase: Phase = .ended
    private var anchor = 0
    private var frame = 0.0
    private var deadline = Double.infinity
    private var units = 0.0
    private var gridIndex = 0
    private var pending: (index: Int, revision: Int)?
    private var cueRevision = 0
    private var lastEvent: ClockEvent?
    private let epsilon = 1e-8

    init(playback: ChartPlayback, base: Rhythm, savedBPM: Int, anchor: Int, clock: SampleClock) {
        self.clock = clock
        self.playback = playback
        self.savedBPM = savedBPM
        liveBPM = base.bpm
        grids = playback.blocks.map { block in
            var rhythm = base
            block.meter?.apply(to: &rhythm)
            rhythm.ramp = false
            rhythm.gap = false
            return Grid(rhythm: rhythm, authoredBPM: block.bpm.map { min(300, max(20, $0)) })
        }
        if base.countIn > 0 {
            self.anchor = anchor
            gridIndex = playback.entries[anchor].block
            let rhythm = rhythm(for: gridIndex, countIn: base.countIn)
            clock.reset(rhythm)
            phase = .countIn
            units = Double(base.countIn * rhythm.beats)
            deadline = samples(for: units, rhythm: rhythm)
        } else {
            enter(anchor, at: 0, initial: true)
        }
    }

    private init(copy source: SectionalChartClock, clock: SampleClock) {
        self.clock = clock
        playback = source.playback
        grids = source.grids
        savedBPM = source.savedBPM
        liveBPM = source.liveBPM
        tempoDirty = source.tempoDirty
        phase = source.phase
        anchor = source.anchor
        frame = source.frame * (clock.rate / source.clock.rate)
        deadline = source.deadline * (clock.rate / source.clock.rate)
        units = source.units
        gridIndex = source.gridIndex
        pending = source.pending
        cueRevision = source.cueRevision
        lastEvent = source.lastEvent
    }

    func copy(with clock: SampleClock) -> SectionalChartClock { .init(copy: self, clock: clock) }

    func updateTempo(_ bpm: Int) {
        if liveBPM != bpm { liveBPM = bpm; tempoDirty = true }
    }

    func cue(_ index: Int, revision: Int) {
        guard playback.entries.indices.contains(index), playback.entries[index].duration != nil else { return }
        pending = (index, revision)
    }

    private func rhythm(for block: Int, countIn: Int = 0) -> Rhythm {
        let grid = grids[block]
        var rhythm = grid.rhythm
        rhythm.countIn = countIn
        rhythm.bpm = min(300, max(20, grid.authoredBPM.map { $0 + liveBPM - savedBPM } ?? liveBPM))
        return rhythm
    }

    // Swing redistributes two ticks without changing their combined length.
    private func samples(for units: Double, rhythm: Rhythm) -> Double {
        let divisions = Double(rhythm.clockDivisions)
        let ticks = units * Double(rhythm.pulseCount) / Double(rhythm.beats) * divisions
        let pairs = floor(ticks / 2)
        let phase = ticks - pairs * 2
        let ratio = rhythm.crossCount == 0 ? rhythm.swingRatio : 0.5
        let weighted = pairs * 2 + min(phase, 1) * 2 * ratio + max(0, phase - 1) * 2 * (1 - ratio)
        return weighted * clock.rate * 60 / (Double(rhythm.bpm) * divisions)
    }

    private func enter(_ index: Int, at boundary: Double, initial: Bool = false) {
        anchor = index
        let blockIndex = playback.entries[index].block
        let block = playback.blocks[blockIndex]
        if let blockUnits = block.units {
            gridIndex = blockIndex
            let rhythm = rhythm(for: gridIndex)
            units = blockUnits - (playback.entries[index].start - playback.entries[block.range.lowerBound].start)
            deadline = boundary + samples(for: units, rhythm: rhythm)
            clock.reset(rhythm, phase: boundary - frame)
            tempoDirty = false
            phase = .timed
        } else {
            if initial {
                gridIndex = blockIndex
                clock.reset(rhythm(for: gridIndex), phase: boundary - frame)
                tempoDirty = false
            }
            units = 0
            deadline = .infinity
            phase = .manual
        }
    }

    func advance() -> (ClockEvent, Int)? {
        defer { frame += 1 }
        let boundaryDue = frame + epsilon >= deadline
        var changed = false
        if let pending, cueCanStart(boundaryDue: boundaryDue) {
            let boundary = boundaryDue ? min(deadline, frame) : min(frame + clock.nextTickPhase, frame)
            enter(pending.index, at: boundary)
            cueRevision = pending.revision
            self.pending = nil
            changed = true
        } else if boundaryDue {
            if phase == .countIn {
                enter(anchor, at: min(deadline, frame), initial: true)
            } else {
                let next = playback.blocks[gridIndex].range.upperBound
                if playback.entries.indices.contains(next) { enter(next, at: min(deadline, frame)) }
                else {
                    anchor = playback.entries.count - 1
                    units = 0
                    deadline = .infinity
                    phase = .ended
                }
            }
            changed = true
        }
        if tempoDirty && clock.nextTickIsDue {
            let rhythm = rhythm(for: gridIndex, countIn: clock.rhythm.countIn)
            if deadline.isFinite {
                let elapsed = Double(clock.tick + 1) * Double(rhythm.beats) / Double(rhythm.pulseCount * rhythm.clockDivisions)
                deadline = frame + clock.nextTickPhase + samples(for: units, rhythm: rhythm) - samples(for: elapsed, rhythm: rhythm)
            }
            clock.update(rhythm)
            tempoDirty = false
        }
        let tick = clock.advance()
        guard var event = tick?.0 ?? (changed ? lastEvent : nil) else { return nil }
        if tick == nil { event.crossStrength = 0; event.thirdStrength = 0 }
        lastEvent = event
        event.section = SectionClockPosition(anchor: anchor, limit: phase == .timed ? units : 0,
                                             ended: phase == .ended, cue: cueRevision, rhythm: clock.rhythm)
        return (event, tick?.1 ?? 0)
    }

    private func cueCanStart(boundaryDue: Bool) -> Bool {
        if phase != .countIn, clock.nextTickIsDue && clock.nextTickIsDownbeat { return true }
        guard boundaryDue else { return false }
        if phase == .countIn { return true }
        let next = gridIndex + 1
        // A timed section starts on a new downbeat. A free passage or score
        // ending can arrive mid-bar without restarting the click grid.
        return playback.blocks.indices.contains(next) && playback.blocks[next].units != nil
    }
}

struct LiveChartSession {
    private(set) var anchor = 0
    private(set) var clockOrigin = 0.0
    private(set) var armedStart: Int?
    private(set) var pending: Jump?

    struct Jump: Equatable {
        var index: Int
        var downbeat: Double
    }

    mutating func begin() {
        anchor = armedStart ?? 0
        clockOrigin = 0
        armedStart = nil
        pending = nil
    }

    mutating func stop() { pending = nil }

    mutating func jump(to index: Int, at clock: Double?, beatsPerBar: Int) {
        if let clock {
            let beats = Double(beatsPerBar)
            pending = Jump(index: index, downbeat: max(0, (floor(clock / beats) + 1) * beats))
        } else {
            armedStart = index
        }
    }

    mutating func advance(to clock: Double) {
        guard let pending, clock >= pending.downbeat else { return }
        anchor = pending.index
        clockOrigin = pending.downbeat
        self.pending = nil
    }

    func location(at clock: Double) -> (index: Int, elapsed: Double) {
        if let pending, clock >= pending.downbeat {
            return (pending.index, clock - pending.downbeat)
        }
        return (anchor, max(0, clock - clockOrigin))
    }
}
