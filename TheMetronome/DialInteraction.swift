import Foundation

/// A six-tap window, with enough reset time to accommodate the full tempo range.
struct TapTempo {
    private var taps: [TimeInterval] = []
    var count: Int { taps.count }
    mutating func record(at time: TimeInterval) -> Int? {
        guard time.isFinite else { return nil }
        if let last = taps.last {
            guard time > last else { return nil }
            if time - last > 60 / Double(TempoScale.range.lowerBound) * 1.5 { taps.removeAll() }
        }
        taps.append(time); taps = Array(taps.suffix(6))
        guard taps.count >= 2 else { return nil }
        let intervals = zip(taps.dropFirst(), taps).map(-)
        let sorted = intervals.sorted(), median = sorted[sorted.count / 2]
        let valid = intervals.filter { abs($0 - median) < median * 0.3 }
        let tempo = 60 / (valid.reduce(0, +) / Double(valid.count))
        // Clamp before Int conversion, including extremely close accidental taps.
        return Int(min(Double(TempoScale.range.upperBound), max(Double(TempoScale.range.lowerBound), tempo)).rounded())
    }
}

/// The printed scale, pointer and drag use the same 270-degree sweep.
enum TempoScale {
    static let range = 20...300
    static let startAngle = -135.0
    static let endAngle = 135.0
    static let degreesPerBPM = (endAngle - startAngle) / Double(range.upperBound - range.lowerBound)
    static let progressiveLabelTempos = [60, 90, 120, 150, 180]
    // Each outer tick has a matching angle on the other side. The reachable
    // tempo range is wider on the fast side, so those ticks span more BPM.
    static let progressiveTickTempos = [20, 30, 40, 50] + Array(stride(from: 60, through: 180, by: 5))
        + [190, 215, 250, 300]
    // Matched slopes through the center keep equal turns equally fine from 60 to 180.
    private static let progressiveMarks: [(bpm: Double, angle: Double, degreesPerBPM: Double)] = [
        (Double(range.lowerBound), startAngle, 0.55),
        (30, -129, 0.65),
        (40, -122, 0.75),
        (50, -113, 0.9),
        (60, -104, 1.10),
        (120, 0, 1.95),
        (180, 104, 1.10),
        (190, 113, 0.55),
        (215, 122, 0.24),
        (250, 129, 0.155),
        (Double(range.upperBound), endAngle, 0.085)
    ]

    static func labelTempos(progressive: Bool) -> [Int] {
        progressive ? progressiveLabelTempos : [60, 120, 180, 240]
    }

    enum RotaryFeedback { case selection, minorDetent, majorDetent }

    static func rotaryFeedback(from previous: Int, to next: Int, progressive: Bool) -> RotaryFeedback {
        // Count landing on or passing a mark. Leaving a mark never fires it again.
        let crossesMajor = labelTempos(progressive: progressive).contains { mark in
            next > previous ? previous < mark && mark <= next : next <= mark && mark < previous
        }
        if crossesMajor { return .majorDetent }
        let crossesTen = next > previous ? next / 10 > previous / 10 : (next + 9) / 10 < (previous + 9) / 10
        return crossesTen ? .minorDetent : .selection
    }

    static func angle(for bpm: Int, progressive: Bool = false) -> Double {
        let value = min(range.upperBound, max(range.lowerBound, bpm))
        if progressive { return progressiveAngle(for: Double(value)) }
        return startAngle + Double(value - range.lowerBound) * degreesPerBPM
    }

    private static func progressiveAngle(for bpm: Double) -> Double {
        let upperIndex = progressiveMarks.indices.dropFirst().first { bpm <= progressiveMarks[$0].bpm }
            ?? (progressiveMarks.endIndex - 1)
        let left = progressiveMarks[upperIndex - 1]
        let right = progressiveMarks[upperIndex]
        let span = right.bpm - left.bpm
        let t = (bpm - left.bpm) / span
        let tSquared = t * t
        let tCubed = tSquared * t

        // Cubic Hermite interpolation uses each mark's angle and local sensitivity.
        return (2 * tCubed - 3 * tSquared + 1) * left.angle
            + (tCubed - 2 * tSquared + t) * span * left.degreesPerBPM
            + (3 * tSquared - 2 * tCubed) * right.angle
            + (tCubed - tSquared) * span * right.degreesPerBPM
    }

    static func bpm(atProgressiveAngle angle: Double) -> Int {
        var lower = range.lowerBound
        var upper = range.upperBound
        while lower < upper {
            let middle = (lower + upper + 1) / 2
            if angle < progressiveAngle(for: Double(middle) - 0.5) {
                upper = middle - 1
            } else {
                lower = middle
            }
        }
        return lower
    }
    static func wrappedDelta(from: Double, to: Double) -> Double {
        var delta = to - from
        if delta > 180 { delta -= 360 }
        if delta < -180 { delta += 360 }
        return delta
    }
}
struct DialInteraction {
    enum Tracking: String {
        case angle, distance, vertical, progressive

        static let appDefault: Tracking = {
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("--distance-tempo-ui-test") { return .distance }
            #endif
            let configuredMode = Bundle.main.object(forInfoDictionaryKey: "TempoDialTracking") as? String
            return configuredMode.flatMap(Tracking.init(rawValue:)) ?? .progressive
        }()

        func accepts(_ offset: CGPoint, outside centerDeadZone: CGFloat) -> Bool {
            self == .vertical || hypot(offset.x, offset.y) > centerDeadZone
        }
    }

    private static let pointsPerBPM = 2.5
    private var previousOffset: CGPoint?
    private(set) var pointerAngle: Double?
    private var value = 96.0

    mutating func begin(at offset: CGPoint, bpm: Int) {
        previousOffset = offset
        pointerAngle = nil
        value = Double(bpm)
    }

    mutating func move(to offset: CGPoint, tracking: Tracking) -> Int? {
        guard let previousOffset else { return nil }
        self.previousOffset = offset

        let change: Double
        switch tracking {
        case .angle, .distance, .progressive:
            let from = atan2(Double(previousOffset.x), -Double(previousOffset.y)) * 180 / .pi
            let to = atan2(Double(offset.x), -Double(offset.y)) * 180 / .pi
            let turn = TempoScale.wrappedDelta(from: from, to: to)
            if tracking == .progressive {
                let previousAngle = pointerAngle ?? TempoScale.angle(for: Int(value), progressive: true)
                let angle = min(TempoScale.endAngle, max(TempoScale.startAngle, previousAngle + turn))
                pointerAngle = angle
                return TempoScale.bpm(atProgressiveAngle: angle)
            }
            if tracking == .angle {
                change = turn / (2 * TempoScale.degreesPerBPM)
            } else {
                // Convert the turn to signed arc length at the finger's average radius.
                let radius = Double(hypot(previousOffset.x, previousOffset.y) + hypot(offset.x, offset.y)) / 2
                change = (turn * .pi / 180) * radius / Self.pointsPerBPM
            }
        case .vertical:
            change = Double(previousOffset.y - offset.y) / Self.pointsPerBPM
        }

        // Clamp the continuous value so a reversal at either stop responds immediately.
        value = min(Double(TempoScale.range.upperBound),
                    max(Double(TempoScale.range.lowerBound), value + change))
        return Int(value.rounded())
    }

    mutating func end() {
        previousOffset = nil
        pointerAngle = nil
    }
    var isTracking: Bool { previousOffset != nil }
}
