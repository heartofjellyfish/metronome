import SwiftUI
import XCTest
@testable import TheMetronome

final class RedesignTests: XCTestCase {
    @MainActor
    func testChartHintRepeatsAndRespectsReducedMotion() async throws {
        try await verifyChartLamp(dark: false)
    }

    @MainActor
    func testDarkChartLampRepeatsAndClears() async throws {
        try await verifyChartLamp(dark: true)
    }

    @MainActor
    private func verifyChartLamp(dark: Bool) async throws {
        func keys(reduced: Bool, start: Date = .now, suggestedCount: Int = 3, titles: [String] = ["1", "1", "1", "1"]) -> some View {
            HStack(spacing: 0) {
                ForEach(0..<4) { index in
                    RecommendedChordKey(title: titles[index], rank: index < suggestedCount ? index : nil, p: .init(dark: dark),
                                        recommendationStart: start, canAnimate: true, reduceMotion: reduced, action: {})
                        .frame(width: 48, height: 48)
                }
            }.environment(\.controlSkin, .sculpted).environment(\.scenePhase, .active)
        }
        let host = UIHostingController(rootView: keys(reduced: false))
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let container = UIViewController()
        window.rootViewController = container
        container.addChild(host)
        container.view.addSubview(host.view)
        host.view.frame = CGRect(x: 12, y: 120, width: 192, height: 48)
        host.didMove(toParent: container)
        window.isHidden = false
        defer { window.isHidden = true }
        func snapshot() -> UIImage {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            return UIGraphicsImageRenderer(size: host.view.bounds.size, format: format).image { _ in
                host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
            }
        }
        func sample() throws -> [Int] {
            let cg = try XCTUnwrap(snapshot().cgImage)
            let context = try XCTUnwrap(CGContext(data: nil, width: cg.width, height: cg.height,
                bitsPerComponent: 8, bytesPerRow: cg.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(cg, in: host.view.bounds)
            let pixels = try XCTUnwrap(context.data).assumingMemoryBound(to: UInt8.self)
            return (0..<4).map { key in
                // Sample the warm light through the lower diffuser, away from the printed legend.
                let x = cg.width / 2 - 96 + 48 * key + 16
                let y = cg.height * 3 / 4
                let offset = (cg.width * y + x) * 4
                return 2 * Int(pixels[offset]) - Int(pixels[offset + 2])
            }
        }
        host.view.layoutIfNeeded()
        host.rootView = keys(reduced: false, suggestedCount: 0)
        try await Task.sleep(for: .milliseconds(85))
        let plain = try sample()
        for cycle in 0..<2 {
            host.rootView = keys(reduced: false, start: .now.addingTimeInterval(-2.4))
            try await Task.sleep(for: .milliseconds(85))
            let dim = try sample()
            let low = snapshot()
            host.rootView = keys(reduced: false)
            try await Task.sleep(for: .milliseconds(85))
            let firstFrame = try sample()
            if cycle == 0 {
                for (name, image) in [("low", low), ("peak", snapshot())] {
                    let attachment = XCTAttachment(image: image)
                    attachment.name = (dark ? "dark-" : "light-") + name
                    attachment.lifetime = .keepAlways
                    add(attachment)
                }
            }
            for key in 0..<3 {
                let contrast = firstFrame[key] - plain[key]
                XCTAssertGreaterThan(contrast, 12)
                XCTAssertGreaterThanOrEqual(dim[key] - plain[key], Int(0.30 * Double(contrast)))
                XCTAssertLessThanOrEqual(dim[key] - plain[key], Int(0.75 * Double(contrast)))
            }
        }
        var samples: [[Int]] = []
        for _ in 0..<10 {
            try await Task.sleep(for: .milliseconds(470))
            samples.append(try sample())
        }
        for key in 0..<4 {
            let values = samples.map { $0[key] }
            let range = values.max()! - values.min()!
            if key == 3 { XCTAssertLessThanOrEqual(range, 2) }
            else {
                XCTAssertGreaterThan(range, (values.max()! - plain[key]) / 4)
                XCTAssertGreaterThan(values.min()!, plain[key] + 8)
            }
        }
        // The high-contrast dark lamp can move ~8 channel units in one display update.
        let frameTolerance = dark ? 10 : 3
        for values in samples {
            XCTAssertEqual(values[0], values[1], accuracy: frameTolerance)
            XCTAssertEqual(values[0], values[2], accuracy: frameTolerance)
        }
        host.rootView = keys(reduced: false, suggestedCount: 2)
        try await Task.sleep(for: .milliseconds(50))
        let changed = try sample()
        XCTAssertEqual(changed[2], changed[3], accuracy: 2, "An expired recommendation must clear immediately")
        host.rootView = keys(reduced: true)
        try await Task.sleep(for: .milliseconds(350))
        let stationary = try sample()
        XCTAssertGreaterThan(stationary[0], plain[0] + 8)
        try await Task.sleep(for: .seconds(1))
        XCTAssertEqual(try sample(), stationary)
        host.rootView = keys(reduced: false, titles: ["1", "6m", "D/F#", "Am7"])
        try await Task.sleep(for: .milliseconds(85))
        let sizing = XCTAttachment(image: snapshot())
        sizing.name = dark ? "dark-legends" : "light-legends"
        sizing.lifetime = .keepAlways
        add(sizing)
    }

    func testContinuousNeedleInterpolatesAudioTimeAndWraps() {
        var e = ClockEvent(beat: 0, bar: 0, bpm: 90, countIn: false, silent: false)
        e.cyclePosition = 0.75; e.renderTime = 100; e.cycleDuration = 2
        XCTAssertEqual(e.continuousCycle(at: 100.25), 0.875, accuracy: 0.00001)
        XCTAssertEqual(e.continuousCycle(at: 100.5), 0, accuracy: 0.00001)
        XCTAssertEqual(e.continuousCycle(at: 99.9), 0.70, accuracy: 0.00001)
        var upcoming = e; upcoming.renderTime = 100.5; upcoming.cyclePosition = 0
        // Swapping to a future audio anchor must not change the displayed phase.
        for frame in 0..<120 {
            let time = 100 + Double(frame) / 60
            XCTAssertEqual(e.continuousCycle(at: time), upcoming.continuousCycle(at: time), accuracy: 0.00001)
        }
    }

    func testSweepAlternatesWithoutResetAtAudioAnchor() {
        var e = ClockEvent(beat: 0, bar: 0, bpm: 90, countIn: false, silent: false)
        e.cyclePosition = 0.75; e.renderTime = 100; e.cycleDuration = 2
        XCTAssertEqual(e.continuousSweep(at: 100.5), 1, accuracy: 0.00001)
        XCTAssertEqual(e.continuousSweep(at: 101.5), 1.5, accuracy: 0.00001)
        XCTAssertEqual(e.continuousSweep(at: 102.5), 0, accuracy: 0.00001)
        var next = e; next.cycleIndex = 1; next.cyclePosition = 0; next.renderTime = 100.5
        for frame in 0..<240 {
            let time = 100 + Double(frame) / 60
            XCTAssertEqual(e.continuousSweep(at: time), next.continuousSweep(at: time), accuracy: 0.00001)
        }
    }

    func testThreeVoicesAndReferenceHaveIdenticalCycle() throws {
        var r = Rhythm(); r.bpm = 60; r.polyrhythmPrimary = 3; r.crossRhythm = 2
        r.polyrhythmThird = 4; r.polyrhythmTempoIsSecondary = true
        for reference in 0...2 {
            r.polyrhythmReference = reference
            let clock = SampleClock(rate: 4800); clock.reset(r)
            var hits = [[Int](), [Int](), [Int]()]
            for frame in 0..<9600 {
                if let (e, strength) = clock.advance() {
                    if strength > 0 { hits[0].append(frame) }
                    if e.crossStrength > 0 { hits[1].append(frame) }
                    if e.thirdStrength > 0 { hits[2].append(frame) }
                }
            }
            XCTAssertEqual(hits, [[0,3200,6400], [0,4800], [0,2400,4800,7200]])
            XCTAssertEqual(r.polyDisplayTempo, [90.0,60.0,120.0][reference])
        }
        r.polyrhythmReference = 0; r.setPolyTempo(90)
        XCTAssertEqual(r.polySeconds, 2, accuracy: 0.00001)
        XCTAssertEqual(try JSONDecoder().decode(Rhythm.self, from: JSONEncoder().encode(r)), r)
        for a in 1...12 { for b in 1...12 { for c in 1...12 {
            r.polyrhythmPrimary = a; r.crossRhythm = b; r.polyrhythmThird = c
            XCTAssertEqual(r.clockDivisions % a, 0); XCTAssertEqual(r.clockDivisions % b, 0); XCTAssertEqual(r.clockDivisions % c, 0)
        } } }
    }
    func testSilentBarPatternAndRampRestart() {
        var r = Rhythm(); r.audibleBars = 3; r.silentBars = 1; r.silentBarMask = 5
        XCTAssertEqual((0..<8).map { r.isSilentBar($0) }, [true,false,true,false,true,false,true,false])
        r.ramp = true; r.start = 72; r.end = 90; r.increment = 5; r.every = 1
        let clock = SampleClock(rate: 600); clock.reset(r)
        clock.skip(seconds: 40); XCTAssertEqual(clock.tempo, 90)
        clock.reset(r); XCTAssertEqual(clock.advance()?.0.bpm, 72)
    }
    func testPolyrhythmTempoRefersToBAndMutePreservesVisualClock() throws {
        var r = Rhythm(); r.bpm = 60; r.polyrhythmPrimary = 3; r.crossRhythm = 2
        r.polyrhythmTempoIsSecondary = true
        let clock = SampleClock(rate: 4800); clock.reset(r)
        var a: [Int] = [], b: [Int] = []
        for frame in 0..<9600 {
            if let (event, strength) = clock.advance() {
                if strength > 0 { a.append(frame) }
                if event.crossStrength > 0 { b.append(frame) }
            }
        }
        XCTAssertEqual(a, [0, 3200, 6400])
        XCTAssertEqual(b, [0, 4800])
        r.polyrhythmPrimaryMuted = true; r.polyrhythmSecondaryMuted = true
        let decoded = try JSONDecoder().decode(Rhythm.self, from: JSONEncoder().encode(r))
        XCTAssertEqual(decoded.polyrhythmPrimaryMuted, true)
        clock.reset(decoded)
        var events = 0
        for _ in 0..<9600 { if clock.advance() != nil { events += 1 } }
        XCTAssertEqual(events, 6, "Muting audio must not freeze either ring")
        r.polyrhythmTempoIsSecondary = nil
        XCTAssertEqual(r.polyrhythmCycleBeats, 1, "Legacy presets retain their original cycle speed")
        r.crossRhythm = nil
        XCTAssertEqual(r.polyrhythmCycleBeats, 1)
    }
    func testSyncopatedSixteenthsUsePartialBeamsInsteadOfFlags() {
        var rhythm = Rhythm(); rhythm.setDivision(4, mask: 11)
        let score = RhythmEngraving(rhythm)
        XCTAssertEqual(score.notes.map(\.value), [16, 8, 16])
        XCTAssertTrue(score.notes.allSatisfy { !$0.rest })
        XCTAssertEqual(score.beams.filter { $0.level == 0 }, [.init(from: 0, to: 1, level: 0), .init(from: 1, to: 2, level: 0)])
        let partials = score.beams.filter { $0.level == 1 }
        XCTAssertEqual(partials.count, 2)
        XCTAssertEqual(partials[0].from, 0); XCTAssertGreaterThan(partials[0].to, 0); XCTAssertLessThan(partials[0].to, 1)
        XCTAssertEqual(partials[1].from, 2); XCTAssertGreaterThan(partials[1].to, 1); XCTAssertLessThan(partials[1].to, 2)
        for i in 0..<3 { XCTAssertTrue(score.connected(i)) }
        rhythm.setDivision(4, mask: 10)
        let rests = RhythmEngraving(rhythm)
        XCTAssertTrue(rests.beams.isEmpty) // isolated sixteenths have flags, not floating partial beams
    }
    func testPatternCatalogCoverageAndScoreOnsetsMatchAudio() {
        for n in [2, 3, 4] {
            let choices = RhythmPattern.choices(n)
            XCTAssertEqual(Set(choices.map(\.mask)), Set(1..<((1 << n)-1)))
            XCTAssertEqual(choices.count, Set(choices.map(\.id)).count)
            for pattern in choices {
                var r = pattern.applying(to: Rhythm()); r.bpm = 60
                let score = RhythmEngraving(r)
                var onset = 0.0, printed: [Int] = []
                for note in score.notes {
                    if !note.rest { printed.append(Int((onset * 4800).rounded())) }
                    onset += 4.0 / Double(note.value) * (note.dotted ? 1.5 : 1) * (n == 3 ? 2.0/3 : 1)
                }
                XCTAssertEqual(onset, 1, accuracy: 0.00001, pattern.id)
                let clock = SampleClock(rate: 4800); clock.reset(r)
                var sounded: [Int] = []
                for frame in 0..<4800 { if let (_, strength) = clock.advance(), strength > 0 { sounded.append(frame) } }
                XCTAssertEqual(printed, sounded, pattern.id)
            }
        }
        var r = Rhythm(); r.setDivision(4, mask: 3)
        XCTAssertEqual(RhythmEngraving(r).notes, [.init(value: 16), .init(value: 8, dotted: true)])
        r.setDivision(3, mask: 3)
        XCTAssertEqual(RhythmEngraving(r).notes.map(\.value), [8, 4])
    }
    func testCustomSixTupletSupportsPatternsBeyondTheShelfAndPersists() throws {
        var rhythm = Rhythm(); rhythm.bpm = 60; rhythm.setDivision(6, mask: 37)
        let restored = try JSONDecoder().decode(Rhythm.self, from: JSONEncoder().encode(rhythm))
        XCTAssertEqual(restored, rhythm)
        XCTAssertFalse([2,3,4].flatMap(RhythmPattern.choices).contains { $0.count == 6 && $0.mask == 37 })
        XCTAssertEqual(RhythmEngraving(rhythm, explicitSlots: true).notes.map(\.rest), [false,true,false,true,true,false])
        let clock = SampleClock(rate: 600); clock.reset(restored)
        var audible: [Int] = []
        for frame in 0..<600 { if let (_, strength) = clock.advance(), strength > 0 { audible.append(frame) } }
        XCTAssertEqual(audible, [0,200,500])
    }
    func testSwingTimingAndRecoveryAcrossAllEvenGrids() {
        for n in [2,4,6,8] {
            for ratio in [0.5, 2.0/3, 0.75] {
                var r = Rhythm(); r.bpm = 60; r.setDivision(n); r.swing = ratio
                let clock = SampleClock(rate: 4800); clock.reset(r)
                var frames: [Int] = []
                for i in 0..<4800 { if let (_, s) = clock.advance(), s > 0 { frames.append(i) } }
                let expected = (0..<n).map { i in Int((Double(i/2)*2 + (i.isMultiple(of: 2) ? 0 : ratio*2))*4800/Double(n)) }
                XCTAssertEqual(frames.count, n)
                for (a,b) in zip(frames,expected) { XCTAssertLessThanOrEqual(abs(a-b), 1) }
                let skipped = clock.copy(atRate: 4800), played = clock.copy(atRate: 4800)
                skipped.skip(seconds: 1.37)
                for _ in 0..<6576 { _ = played.advance() }
                for _ in 0..<4800 {
                    let a = skipped.advance(), b = played.advance()
                    XCTAssertEqual(a?.0.beat, b?.0.beat); XCTAssertEqual(a?.1,b?.1)
                }
            }
        }
    }
    func testPolyrhythmLayersRemainSeparateAndDivisionStaysIndependent() {
        var r = Rhythm(); r.bpm = 60; r.setDivision(4, mask: 9)
        r.polyrhythmPrimary = 3; r.crossRhythm = 2
        let clock = SampleClock(rate: 600); clock.reset(r)
        var upper: [Int] = [], lower: [Int] = []
        for frame in 0..<600 { if let (e,s) = clock.advance() { if s > 0 { upper.append(frame) }; if e.crossStrength > 0 { lower.append(frame) } } }
        XCTAssertEqual(upper,[0,200,400]); XCTAssertEqual(lower,[0,300])
        XCTAssertEqual(r.subdivision,4); XCTAssertEqual(r.enabledMask,9)
        r.setDivision(5); XCTAssertEqual(r.crossCount,2); XCTAssertEqual(r.clockBaseCount,3)
        r.crossRhythm = nil; XCTAssertEqual(r.clockDivisions,5)
    }
    @MainActor func testMIDIProfilesReconnectNewDeviceAndCollisionCancellation() {
        let d = UserDefaults(suiteName:"RedesignPedal")!; d.removePersistentDomain(forName:"RedesignPedal")
        defer { d.removePersistentDomain(forName:"RedesignPedal") }
        let p = PedalControl(defaults:d)
        p.updateMIDISources([12],bluetooth:[12],names:[12:"My pedal"])
        XCTAssertEqual(p.connectedName,"My pedal"); XCTAssertTrue(p.bindings.isEmpty); XCTAssertFalse(p.bluetoothConnected)
        p.learn(.toggle); p.receiveMIDI([0x90,60,100,0x80,60,0],source:12)
        XCTAssertTrue(p.bluetoothConnected)
        p.learn(.tap); p.receiveMIDI([0x90,60,100,0x80,60,0],source:12)
        XCTAssertEqual(p.conflict,.toggle); XCTAssertNotNil(p.bindings[.toggle]); XCTAssertNil(p.bindings[.tap])
        p.resolveConflict(replace:false); XCTAssertNotNil(p.bindings[.toggle])
        p.learn(.tap); p.receiveMIDI([0x90,60,100,0x80,60,0],source:12); p.resolveConflict(replace:true)
        XCTAssertNil(p.bindings[.toggle]); XCTAssertNotNil(p.bindings[.tap])
        p.updateMIDISources([15],bluetooth:[15],names:[15:"New pedal"])
        XCTAssertEqual(p.connectedName,"New pedal"); XCTAssertTrue(p.bindings.isEmpty)
        p.updateMIDISources([]); XCTAssertNil(p.connectedName); XCTAssertFalse(p.bluetoothConnected)
        p.updateMIDISources([12],bluetooth:[12],names:[12:"My pedal"])
        XCTAssertNotNil(p.bindings[.tap]); XCTAssertTrue(p.bluetoothConnected)
        p.updateMIDISources([12], bluetooth: [12], names: [12: "Stage pedal"])
        p.updateMIDISources([12], bluetooth: [12])
        XCTAssertEqual(p.connectedName, "Stage pedal")
        p.updateMIDISources([])
        let restored = PedalControl(defaults:d)
        XCTAssertEqual(restored.profileName, "Stage pedal")
        XCTAssertNil(restored.connectedName)
        XCTAssertNotNil(restored.bindings[.tap]); XCTAssertFalse(restored.bluetoothConnected)
    }
    @MainActor func testGenericProfilesNeverClaimDeviceIdentityAndPreserveLegacyBindings() throws {
        let d = UserDefaults(suiteName:"RedesignLegacyPedal")!; d.removePersistentDomain(forName:"RedesignLegacyPedal")
        defer { d.removePersistentDomain(forName:"RedesignLegacyPedal") }
        let key = PedalBinding(kind:.keyboard,code:40,label:"RETURN")
        d.set(try JSONEncoder().encode([PedalAction.toggle:key]),forKey:"pedalBindings")
        let p = PedalControl(defaults:d)
        XCTAssertEqual(p.bindings[.toggle],key)
        p.learn(.tap); p.receive(key,down:true,at:0); p.receive(key,down:false,at:1)
        p.resolveConflict(replace: false)
        XCTAssertNil(p.connectedName); XCTAssertFalse(p.bluetoothConnected)
        let restored = PedalControl(defaults: d)
        XCTAssertEqual(restored.bindings[.toggle],key); XCTAssertNil(restored.bindings[.tap])
    }
    @MainActor func testSongDraftAndTargetedImportDoNotSwitchPerformanceOrModifyPreset() throws {
        let d = UserDefaults.standard
        let keys = ["songLibraryStore", "setlists","activeSetlistID","selectedSongID","rhythm","presets","selectedPresetID"]
        let saved = keys.map { d.object(forKey:$0) }; defer { for (k,v) in zip(keys,saved) { d.set(v,forKey:k) } }
        let m = MetronomeModel(); defer { m.stop() }; m.setlists=[]; m.presets=[]; m.rhythm=Rhythm()
        m.rhythm.gap=true; m.rhythm.ramp=true; m.addPreset("Practice")
        m.addSetlist("A"); let a=m.activeSetlistID!
        m.addSetlist("B"); let b=m.activeSetlistID!
        m.importPreset(m.presets[0],into:a)
        XCTAssertEqual(m.activeSetlistID,b); XCTAssertTrue(m.presets[0].rhythm.hasPracticeEffects)
        let song=try XCTUnwrap(m.setlists.first{$0.id==a}?.songs.first)
        XCTAssertFalse(song.rhythm.hasPracticeEffects)
        m.activeSetlistID=a; m.loadSong(song)
        var draft=song.rhythm; draft.bpm=140; draft.setMeter(beats:7,denominator:8,compound:false); draft.setDivision(3,mask:5); draft.sound=16
        XCTAssertEqual(m.bpm,song.rhythm.bpm)
        m.editSong(song.id,name:"Opening",rhythm:draft)
        XCTAssertEqual(m.currentSong?.rhythm,draft); XCTAssertEqual(m.rhythm,draft)
        XCTAssertEqual(m.presets[0].name,"Practice")
    }
}
