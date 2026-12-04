import XCTest
@testable import TheMetronome

final class SongFileQueueTests: XCTestCase {
    @MainActor func testReviewsWaitForDismissalAndAnExplicitReopenIsAllowed() async {
        let queue = SongFileRequestQueue()
        let first = URL(fileURLWithPath: "/songs/First.metronome-song")
        let second = URL(fileURLWithPath: "/songs/Second.metronome-song")
        let firstStarted = expectation(description: "First review opened")
        let secondFinished = expectation(description: "Second review finished")
        let reopened = expectation(description: "First song reopened")
        var closeFirst: CheckedContinuation<Void, Never>?
        var order: [String] = []
        queue.enqueue(source: first) {
            order.append("first")
            await withCheckedContinuation {
                closeFirst = $0
                firstStarted.fulfill()
            }
            order.append("dismissed")
        }
        queue.enqueue(source: second) {
            order.append("second")
            secondFinished.fulfill()
        }
        queue.enqueue(source: first) { XCTFail("Duplicate delivery during the first review") }
        queue.enqueue(source: second) { XCTFail("Duplicate delivery while the second review is queued") }
        await fulfillment(of: [firstStarted], timeout: 3)
        XCTAssertEqual(order, ["first"])
        closeFirst?.resume()
        await fulfillment(of: [secondFinished], timeout: 3)
        queue.enqueue(source: first) {
            order.append("reopened")
            reopened.fulfill()
        }
        await fulfillment(of: [reopened], timeout: 3)
        XCTAssertEqual(order, ["first", "dismissed", "second", "reopened"])
    }

    func testSongImportRejectsUnsupportedAndIncompleteAttachments() throws {
        let original = SongShareFile(SavedPreset(name: "Bridge", rhythm: Rhythm()))
        let data = try JSONEncoder().encode(original)
        let fields = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        for change: [String: Any] in [["version": 3], ["name": "   "], ["chart": ["tonic": 12, "sections": []]]] {
            let invalid = fields.merging(change) { _, replacement in replacement }
            XCTAssertThrowsError(try SongShareFile.decode(JSONSerialization.data(withJSONObject: invalid)))
        }
        XCTAssertThrowsError(try SongShareFile.decode(Data(data.dropLast())))
        XCTAssertThrowsError(try SongShareFile.decode(Data(count: 4 * 1024 * 1024 + 1)))
    }

    func testSectionTimingAttachmentsUseNewVersionWithoutChangingLegacyExports() throws {
        let chord = SongChart.Chord(symbol: "1", beats: 6)
        let section = SongChart.Section(name: "Bridge", chords: [chord], lineBreaks: [chord.id],
                                        meter: .init(beats: 6, denominator: 8, compound: true), bpm: 102)
        let chart = SongChart(sections: [section])
        let encoded = try JSONEncoder().encode(SongShareFile(SavedPreset(name: "New", rhythm: Rhythm(), chart: chart)))
        let fields = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        XCTAssertEqual(fields["version"] as? Int, 2)
        XCTAssertEqual(try SongShareFile.decode(encoded).chart, chart)
        let legacy = try JSONEncoder().encode(SongShareFile(SavedPreset(name: "Legacy", rhythm: Rhythm())))
        let old = try XCTUnwrap(JSONSerialization.jsonObject(with: legacy) as? [String: Any])
        XCTAssertEqual(old["version"] as? Int, 1)
        XCTAssertEqual(try SongShareFile.decode(legacy).name, "Legacy")
        var invalid = chart
        invalid.sections[0].meter?.denominator = 3
        XCTAssertThrowsError(try SongShareFile.decode(JSONEncoder().encode(SongShareFile(SavedPreset(name: "Invalid", rhythm: Rhythm(), chart: invalid)))))
    }

    func testShareLimitCountsHeldBarsAndOnlyTheRowsThatRepeat() throws {
        func longHolds(_ count: Int) -> [SongChart.Chord] {
            (0..<count).map { _ in SongChart.Chord(symbol: "1", beats: 256) }
        }
        // An authored row with 16,384 held-chord segments repeats in full.
        let authored = SongChart.Section(name: "Chorus", chords: longHolds(256),
                                         rowRepeats: ["0": 2], lineBreaks: [])
        // The legacy row repeats just its first four bars. The last chord ends
        // part way into a bar; appending another chord creates one more entry.
        let legacy = SongChart.Section(name: "Verse", chords: longHolds(511) + [.init(symbol: "5", beats: 238)],
                                       rowRepeats: ["0": 2])
        for section in [authored, legacy] {
            func file(_ section: SongChart.Section) -> SongShareFile {
                SongShareFile(SavedPreset(name: section.name, rhythm: Rhythm(), chart: SongChart(sections: [section])))
            }
            let accepted = try file(section).temporaryFile()
            defer { try? FileManager.default.removeItem(at: accepted.deletingLastPathComponent()) }
            XCTAssertEqual(try SongShareFile.read(from: accepted).chart?.sections.first, section)
            var overLimit = section
            overLimit.chords.append(.init(symbol: "4", beats: 2))
            let rejected = file(overLimit)
            XCTAssertThrowsError(try rejected.temporaryFile())
            XCTAssertThrowsError(try SongShareFile.decode(JSONEncoder().encode(rejected)))
        }
    }
}
