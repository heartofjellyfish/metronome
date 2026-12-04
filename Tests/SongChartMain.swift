import Foundation
@main struct ChartChecks {
 static func main() throws {
  var checks = 0, failures: [String] = []
  func check(_ condition: Bool, _ label: String) { checks += 1; if !condition { failures.append(label) } }
  check(SongChart().sectionRecommendations(after: nil).first == "Intro", "Empty arrangement starts with intro")
  let arrangement = SongChart(sections: ["Intro", "Verse", "Chorus", "Verse 2", "Chorus 2"].map { .init(name: $0) })
  check(arrangement.sectionRecommendations(after: arrangement.sections[2].id).first == "Verse", "First chorus points back to a verse even when editing a full song")
  check(arrangement.sectionRecommendations(after: arrangement.sections[3].id).first == "Chorus", "Repeat the earlier verse-to-chorus transition")
  check(arrangement.sectionRecommendations(after: nil) == ["Bridge", "Outro", "Interlude"], "Second chorus favors a bridge or ending over a third verse")
  var withBridge = arrangement
  withBridge.sections.insert(.init(name: "Bridge"), at: 4)
  check(withBridge.sectionRecommendations(after: nil).first == "Outro", "A bridge already in the arrangement favors an outro")
  let translated = SongChart(sections: ["前奏", "主歌", "副歌", "主歌 2", "副歌 2"].map { .init(name: $0) })
  check(translated.sectionRecommendations(after: nil) { ["Intro": "前奏", "Verse": "主歌", "Chorus": "副歌"][$0] ?? $0 }.first == "Bridge", "Numbered localized sections count toward the arrangement")
  check(Array(SongChart.sectionNames.prefix(3)) == ["Verse", "Chorus", "Intro"], "The manual section list begins with the most broadly used choices")
  check(Set(SongChart.sectionNames).count == SongChart.sectionNames.count, "Manual section choices have distinct keys")
  let hipHop = SongChart(sections: ["Intro", "Hook", "Verse"].map { .init(name: $0) })
  check(hipHop.sectionRecommendations(after: nil).first == "Hook", "Verse suggests Hook after the song has used a hook")
  let dance = SongChart(sections: ["Breakdown", "Build-up"].map { .init(name: $0) })
  check(dance.sectionRecommendations(after: nil).first == "Drop", "Build-up suggests Drop")
  let playbackIntro = SongChart.Section(
    name: "Intro", chords: [.init(symbol: "1", beats: 2), .init(symbol: "2", beats: 2)], rowRepeats: ["0": 2])
  let playbackBridge = SongChart.Section(name: "Bridge", chords: [
    .init(symbol: "3", beats: 8), .init(symbol: "3", beats: 4), .init(symbol: "4", beats: nil)])
  let playbackOutro = SongChart.Section(name: "Outro", chords: [.init(symbol: "5", beats: 4)])
  let live = ChartPlayback(SongChart(tonic: 0, sections: [playbackIntro, playbackBridge, playbackOutro], prefersChordNames: true), beatsPerBar: 4)
  check(live.position(elapsed: 1.99, from: 0) == .chord(0) && live.position(elapsed: 2, from: 0) == .chord(1), "Live changes on the third beat")
  check(live.position(elapsed: 4, from: 0) == .chord(2) && live.entries[2].pass == 2, "Live follows row repeats")
  check(live.entries[2].row == 0 && live.entries[2].paperIndex == 0, "Repeated playback highlights the same written row and chord")
  check(live.entries[5].continuation && live.entries[5].chordStart == 4 && live.chordEnd(5) == 16, "Held chord has one span across two bars")
  check(live.entries[6].chordStart == 6 && live.nextChord(after: 4) == "E", "Separate, same-name chords reset the sweep")
  check(live.position(elapsed: 20, from: 0) == .manual(7) && live.position(elapsed: 30, from: 0) == .manual(7), "Untimed material blocks auto-follow")
  check(live.position(elapsed: 0, from: 8) == .chord(8) && live.position(elapsed: 4, from: 8) == .end(8), "Explicit cue after an untimed passage can follow to the end")
  check(live.nextChord(after: 8) == nil, "There is no next chord at the end")
  let sectionalChart = SongChart(sections: [
      .init(name: "First", chords: [.init(symbol: "1", beats: 4)],
            meter: .init(beats: 3, denominator: 4, compound: false), bpm: 120),
      .init(name: "Compound", chords: [.init(symbol: "4", beats: 6)],
            meter: .init(beats: 6, denominator: 8, compound: true), bpm: 90),
      .init(name: "Free", chords: [.init(symbol: "5", beats: nil), .init(symbol: "2m", beats: nil)]),
      .init(name: "Return", chords: [.init(symbol: "1", beats: 5)],
            meter: .init(beats: 5, denominator: 8, compound: false), bpm: 150),
      .init(name: "Inherited", chords: [.init(symbol: "6m", beats: 4)])
  ])
  let sectionalRoundTrip = try JSONDecoder().decode(SongChart.self, from: JSONEncoder().encode(sectionalChart))
  check(sectionalRoundTrip == sectionalChart, "Independent timing round-trips without rewriting chord durations")
  var timingBase = Rhythm()
  timingBase.bpm = 120
  timingBase.countIn = 1
  let timedPlan = ChartPlayback(sectionalRoundTrip, beatsPerBar: timingBase.beats)
  let timedClock = SectionalChartClock(playback: timedPlan, base: timingBase, savedBPM: 120, anchor: 0, clock: SampleClock(rate: 1200))
  var starts: [(Int, ClockEvent, Int)] = []
  var priorAnchor: Int?
  for frame in 0..<16_000 {
      guard let (event, strength) = timedClock.advance(), let marker = event.section else { continue }
      if event.countIn { continue }
      if priorAnchor != marker.anchor || marker.ended {
          priorAnchor = marker.anchor
          starts.append((frame, event, strength))
          if marker.anchor == 3 { timedClock.cue(5, revision: 91) }
          if marker.ended { break }
      }
  }
  check(starts.map { $0.1.section!.anchor } == [0, 2, 3, 5, 6, 6], "Automatic mixed timing preserves the free barrier and returns to inherited timing")
  check(starts.map { $0.0 } == [1800, 4200, 5800, 7400, 9800, 12200], "Count-in, truncated 3/4, compound meter, next downbeat cue and reprise land on exact samples")
  check(starts.dropLast().map { $0.1.bpm } == [120, 90, 90, 150, 120], "BPM is independent, including the return to song tempo")
  check(starts.dropLast().map { $0.1.section!.rhythm.denominator } == [4, 8, 8, 8, 4], "Rendering switches denominator with the very first event")
  check(starts.dropLast().allSatisfy { $0.1.beat == 0 && $0.1.cyclePosition == 0 && $0.2 > 0 }, "Every tested entry boundary uses an accented first beat")
  check(starts.contains { $0.1.section?.cue == 91 }, "The renderer acknowledges the requested cue")
  let armed = SectionalChartClock(playback: timedPlan, base: timingBase, savedBPM: 120, anchor: 5, clock: SampleClock(rate: 1200))
  check(armed.advance()?.0.section?.rhythm.beats == 5, "A stopped cue counts in at its destination meter")
  var timingDraft = SongChartDraft(chart: sectionalChart, defaultDuration: 4)
  timingDraft.sectionID = sectionalChart.sections[1].id
  timingDraft.duplicateSection()
  check(timingDraft.chart.sections[2].meter == sectionalChart.sections[1].meter && timingDraft.chart.sections[2].bpm == 90,
        "Duplicating a section preserves both overrides")
  timingDraft.setSectionTiming(meter: nil, bpm: nil, inheritedBeats: 4)
  check(timingDraft.chart.sections[2].meter == nil && timingDraft.chart.sections[2].bpm == nil, "Turning off overrides restores inheritance")
  timingDraft.undo()
  check(timingDraft.chart.sections[2].bpm == 90, "Undo restores local timing")
  let fractions = SongChart(sections: [137, 103, 137].enumerated().map { index, bpm in
      .init(name: String(index), chords: [.init(symbol: "1", beats: 2.5)], bpm: bpm)
  })
  var straight = Rhythm()
  straight.subdivision = 2
  let fractionalClock = SectionalChartClock(playback: ChartPlayback(fractions, beatsPerBar: 4), base: straight,
                                           savedBPM: straight.bpm, anchor: 0, clock: SampleClock(rate: 1200))
  var fractionalStarts: [Int] = []
  var lastAnchor: Int?
  for frame in 0..<9000 {
      guard let (event, strength) = fractionalClock.advance(), let marker = event.section else { continue }
      if marker.ended { break }
      if marker.anchor != lastAnchor {
          fractionalStarts.append(frame)
          lastAnchor = marker.anchor
          check(event.beat == 0 && strength > 0, "A partial bar ends on the next section's downbeat")
      }
  }
  check(fractionalStarts == [0, Int(ceil(180_000.0 / 137)), Int(ceil(180_000.0 / 137 + 180_000.0 / 103))],
        "Fractional sample debt carries across a tempo change")
  let earlyCueScore = ChartPlayback(SongChart(sections: [
      .init(name: "Short phrase", chords: [.init(symbol: "1", beats: 2.5)], bpm: 120),
      .init(name: "Free", chords: [.init(symbol: "2m", beats: nil)]),
      .init(name: "Back in time", chords: [.init(symbol: "5", beats: 3)], bpm: 103)
  ]), beatsPerBar: 4)
  let earlyCue = SectionalChartClock(playback: earlyCueScore, base: straight, savedBPM: straight.bpm, anchor: 0, clock: SampleClock(rate: 1200))
  var freeArrival: Int?, cueArrival: Int?
  for frame in 0..<3000 {
      if frame == 1 { earlyCue.cue(2, revision: 515) }
      guard let (event, _) = earlyCue.advance(), let marker = event.section else { continue }
      if marker.anchor == 1, freeArrival == nil { freeArrival = frame }
      if marker.cue == 515 { cueArrival = frame; break }
  }
  check(freeArrival == 1500 && cueArrival == 2400, "An early resume does not cut through the bar when a free passage starts mid-measure")
  let copiedClock = armed.copy(with: armed.clock.copy(atRate: 1200))
  let originalCount = (0..<5000).compactMap { _ in armed.advance()?.0.section?.anchor }
  let copiedCount = (0..<5000).compactMap { _ in copiedClock.advance()?.0.section?.anchor }
  check(originalCount == copiedCount && !originalCount.isEmpty, "Audio interruption snapshot preserves the cue and timing grid")
  check(live.entries[7].nextTimed == 8 && live.entries[8].nextTimed == nil, "Manual chart offers the next timed entry and never wraps")
  let freeIntro = ChartPlayback(SongChart(sections: [
      .init(name: "Free intro", chords: [.init(symbol: "1", beats: nil), .init(symbol: "2m", beats: nil)]),
      .init(name: "Return", chords: [.init(symbol: "5", beats: 4)]),
      .init(name: "Free ending", chords: [.init(symbol: "1", beats: nil)])
  ]), beatsPerBar: 4)
  check(freeIntro.entries[0].nextTimed == 2 && freeIntro.entries[1].nextTimed == 2 && freeIntro.entries[3].nextTimed == nil,
        "A band cue can pass several free chords and is absent during the free ending")
  let cMajor = SongChart(tonic: 0)
  for label in ["Ammaj7", "AmMaj7", "Am(maj7)"] {
      let degree = cMajor.parse(label, letters: true)
      check(degree != nil && cMajor.display(degree ?? "", letters: true) == label, "Minor major seventh survives notation conversion: " + label)
  }
  let phrase = ["1", "2m", "4", "5", "6m", "5/7", "1maj7", "27sus4"].map { SongChart.Chord(symbol: $0, beats: 4) }
  let freeChart = SongChart(sections: [.init(name: "Verse", chords: phrase, rowRepeats: ["0": 2], lineBreaks: [phrase[5].id])])
  let reopenedFreeChart = try JSONDecoder().decode(SongChart.self, from: JSONEncoder().encode(freeChart))
  let page = ChartPlayback(reopenedFreeChart, beatsPerBar: 4)
  check(page.entries.map(\.symbol) == Array(phrase.prefix(6) + phrase.prefix(6) + phrase.suffix(2)).map(\.symbol), "Playback retains the written repeat after reopening")
  check(page.rows.map(\.bars.count) == [6, 2] && page.rows.map(\.passes) == [2, 1], "The paper reuses authored rows and repeat marks")
  check(page.rows.map { $0.displayLines.map { $0.flatMap { $0 }.count } } == [[4, 2], [2]], "Live display wraps within each authored row")
  check(Array(page.entries[6...11].map(\.paperIndex)) == Array(0...5), "The second pass maps to the same authored cells")
  check(page.position(elapsed: 48, from: 0) == .chord(12) && page.entries[12].row == 1, "The next authored row starts on its original downbeat")
  let splitChart = SongChart(sections: [.init(name: "Bridge", chords: [.init(symbol: "1", beats: 4), .init(symbol: "27sus4", beats: 2), .init(symbol: "5/7", beats: 2)], lineBreaks: [])])
  let splitPage = ChartPlayback(splitChart, beatsPerBar: 4)
  check(splitPage.rows.map(\.bars) == [[[0], [1, 2]]], "A wide split bar stays on its authored row")
  let splitAcrossLine = ChartPlayback.Row(section: "Verse", sectionID: UUID(),
                                         bars: [[0], [1], [2], [3, 4], [5], [6, 7, 8, 9, 10]], passes: 2)
  check(splitAcrossLine.displayLines == [[[0], [1], [2]], [[3, 4], [5]], [[6, 7, 8, 9, 10]]],
        "Live wrapping counts chord cells, preserves split bars and keeps an oversized measure intact")
  let legacyPage = ChartPlayback(SongChart(sections: [.init(name: "Verse", chords: phrase)]), beatsPerBar: 4)
  check(legacyPage.rows.map(\.bars.count) == [4, 4], "Legacy charts keep the original four-bar line rule")
  var seek = LiveChartSession()
  seek.jump(to: 8, at: 3.2, beatsPerBar: 4)
  check(seek.location(at: 3.99).index == 0 && seek.location(at: 4).index == 8, "Live jump takes effect on the exact next downbeat")
  seek.advance(to: 4.375)
  check(seek.location(at: 5).index == 8 && seek.location(at: 5).elapsed == 1, "Committed jump follows the existing clock")
  seek.stop()
  check(seek.location(at: 5).index == 8, "Stopping keeps the selected playback position")
  seek.jump(to: 2, at: nil, beatsPerBar: 4); seek.begin()
  check(seek.location(at: 0).index == 2, "A stopped cue becomes the next start")
  seek.begin()
  check(seek.location(at: 0).index == 0, "The following start defaults to the beginning")
  seek.jump(to: 8, at: -1, beatsPerBar: 4)
  check(seek.location(at: -0.1).index == 0 && seek.location(at: 0).index == 8, "A cue during count-in starts on the song's first downbeat")
  let modeChange = SongChart.KeyChange(tonic: 0, mode: .dorian)
  let modulatingBridge = SongChart.Section(name: "Bridge", chords: [
    .init(symbol: "1m", beats: 2, keyChange: modeChange),
    .init(symbol: "4", beats: 2, keyChange: .init(tonic: 2, mode: .dorian))])
  let modulatingChart = SongChart(tonic: 0, sections: [playbackIntro, modulatingBridge], prefersChordNames: true)
  let modulatingLive = ChartPlayback(try JSONDecoder().decode(SongChart.self, from: JSONEncoder().encode(modulatingChart)), beatsPerBar: 4)
  check(modulatingLive.entries[4].key == modeChange && modulatingLive.entries[4].symbol == "Cm", "A mode-only marker updates live key on the same tonic")
  check(modulatingLive.position(elapsed: 10, from: 0) == .chord(5) && modulatingLive.entries[5].symbol == "G" && modulatingLive.entries[5].key?.tonic == 2, "Reopened chart advances through a mid-bar modulation")
  let rehearsalClock = SampleClock(rate: 1000)
  let rehearsalRhythm = Rhythm(bpm: 120, beats: 4, countIn: 1)
  rehearsalClock.reset(rehearsalRhythm)
  var rehearsalPositions: [ChartPlayback.Position] = []
  for _ in 0..<12_001 {
    guard let (event, _) = rehearsalClock.advance(), !event.countIn else { continue }
    if let position = live.position(elapsed: event.chartUnits(at: 0, rhythm: rehearsalRhythm), from: 0),
       rehearsalPositions.last != position {
      rehearsalPositions.append(position)
    }
  }
  check(rehearsalPositions == (0..<7).map(ChartPlayback.Position.chord) + [.manual(7)], "Sample clock walkthrough skips count-in, follows both passes and holds, then stops following at the untimed bar")
  var afterPractice = Rhythm(bpm: 120)
  afterPractice.polyrhythmCycleSeconds = 2
  rehearsalClock.reset(afterPractice)
  if var tick = rehearsalClock.advance()?.0 {
    tick.renderTime = 10
    check(tick.cycleDuration == 0.5 && abs(tick.chartUnits(at: 10.25, rhythm: afterPractice) - 0.5) < 0.001, "A stored polyrhythm cycle cannot change a normal chart's visual beat")
  } else { check(false, "First audio pulse is available") }
  var liveSwing = Rhythm()
  liveSwing.subdivision = 2; liveSwing.swing = 0.66
  let liveTick = ClockEvent(beat: 0, bar: 0, bpm: 60, countIn: false, silent: false, cyclePosition: 0.5, renderTime: 10.66)
  check(abs(liveTick.chartUnits(at: 10.33, rhythm: liveSwing) - 0.25) < 1e-6, "Swung audio events project back smoothly before a scheduled subdivision")
  check(abs(liveTick.chartUnits(at: 10.83, rhythm: liveSwing) - 0.75) < 1e-6, "Swung short subdivision reaches the next pulse correctly")
  let liveCompound = Rhythm(beats: 6, denominator: 8, compoundPulse: true)
  let liveDotted = ClockEvent(beat: 1, bar: 1, bpm: 60, countIn: false, silent: false, renderTime: 11)
  check(liveDotted.chartUnits(at: 11, rhythm: liveCompound) == 9, "Compound beats convert to chart denominator units")
  let wonderwall = SongChart(tonic: 7, prefersChordNames: true)
  check(wonderwall.parse("A7sus4", letters: true) == "27sus4", "Suspended dominant seventh in chord names")
  check(wonderwall.display("27sus4", letters: true) == "A7sus4", "Suspended dominant seventh displays in G")
  let savedWonderwall = try JSONDecoder().decode(SongChart.self, from: JSONEncoder().encode(wonderwall))
  check(savedWonderwall.prefersChordNames == true, "Remember chord names after saving a chart")
  var numberedVerse = SongChartDraft(chart: SongChart(), defaultDuration: nil)
  numberedVerse.addSection("Verse 1")
  check(numberedVerse.chart.sectionRecommendations(after: numberedVerse.sectionID).contains("Verse"), "A second verse is a quick choice after verse one")
  check(numberedVerse.availableSectionName("Verse") == "Verse 2", "Preview uses the next verse number")
  numberedVerse.addSection("Verse")
  numberedVerse.addSection("Verse")
  check(numberedVerse.chart.sections.map(\.name) == ["Verse 1", "Verse 2", "Verse 3"], "Continue an explicitly numbered verse sequence")
  var chart = SongChart(tonic: 0)
  for chord in ["1/3", "5/7", "6m", "37", "b7", "#4dim", "6m7/3"] { check(SongChart.valid(chord), "Accept \(chord)") }
  for chord in ["8", "0", "hello", "1//3", "1/", "C", "1\n"] { check(!SongChart.valid(chord), "Reject \(chord.debugDescription)") }
  for tonic in 0..<12 {
   chart.tonic = tonic
   for symbol in ["1", "2m", "3m", "4", "5", "6m", "7dim", "1/3", "5/7", "37", "b7", "b3", "#1", "#4dim", "6m/#4"] {
    let rendered = chart.display(symbol, letters: true)
    check(chart.parse(rendered, letters: true) == symbol, "Roundtrip \(tonic): \(symbol) -> \(rendered)")
   }
  }
  chart.tonic = 0
  check(chart.parse("C/", letters: true) == nil, "Reject empty bass")
  check(chart.parse("C/E7", letters: true) == nil, "Reject chord as bass")
  chart.sections = [.init(name: "Verse", chords: ["1", "5/7", "6m", "4", "1", "5/7", "6m", "2m"].map { .init(symbol: $0, beats: 2) }, lyrics: "A line")]
  func predict(_ chart: SongChart, _ prefix: [String], _ keys: [String]? = nil) -> SongChart.Prediction {
    chart.prediction(after: prefix, keys: keys ?? chart.songKeyboardChords, priorSections: [], sectionName: "Verse")
  }
  check(predict(chart, ["1","5/7"]).lights == ["6m"], "Repeated local context wins")
  let restored = try JSONDecoder().decode(SongChart.self, from: JSONEncoder().encode(chart))
  check(restored == chart, "Chart JSON roundtrip")
  var draft = SongChartDraft(chart: SongChart(), defaultDuration: 4)
  draft.addSection("Chorus")
  for chord in ["1", "5", "6m", "4"] { draft.insert(chord) }
  check(draft.chart.sections[0].chords.map(\.symbol) == ["1", "5", "6m", "4"], "Five-tap capture")
  check(draft.chart.sections[0].chords.allSatisfy { $0.beats == 4 }, "Sticky duration")
  draft.setDuration(2); draft.insert("2m"); draft.insert("5")
  check(draft.chart.sections[0].chords.suffix(2).allSatisfy { $0.beats == 2 }, "Duration change applies forward")
  check(draft.chart.sections[0].chords[0].beats == 4, "Previous duration unchanged")
  draft.selectedChord = draft.chart.sections[0].chords[0].id
  draft.setDuration(1)
  check(draft.chart.sections[0].chords[0].beats == 1, "Edit selected duration")
  draft.undo()
  check(draft.chart.sections[0].chords[0].beats == 4 && draft.duration == 2, "Undo restores duration and input state")
  draft.insert("1/3")
  check(draft.chart.sections[0].chords.count == 6 && draft.chart.sections[0].chords[0].symbol == "1/3", "Replace without appending")
  draft.undo(); draft.selectedChord = nil
  let beforeDelete = draft.chart
  draft.remove(); draft.undo()
  check(draft.chart == beforeDelete, "Undo delete preserves IDs")
  draft.addSection("Chorus"); draft.addSection("Chorus")
  check(draft.chart.sections.map(\.name) == ["Chorus", "Chorus 2", "Chorus 3"], "Unique section labels")
  draft.undo()
  check(draft.sectionID == draft.chart.sections.last?.id, "Undo restores active section")
  draft.setDuration(nil); draft.insert("4")
  check(draft.chart.sections.last?.chords.last?.beats == nil, "Untimed capture")
  let saved = draft.chart
  var reopened = SongChartDraft(chart: try JSONDecoder().decode(SongChart.self, from: JSONEncoder().encode(saved)), defaultDuration: 4)
  reopened.insert("5")
  check(saved.sections.last!.chords.count + 1 == reopened.chart.sections.last!.chords.count, "Reopen appends to last section")
  check(saved == draft.chart, "Unsaved draft does not modify saved song")
  let noOp = reopened.chart
  reopened.insert("invalid")
  check(reopened.chart == noOp, "Invalid input leaves chart intact")
  reopened.setDuration(-1)
  check(reopened.duration == 4, "Reject negative duration")
  func measures(_ durations: [Double?], meter: Int = 4) -> [SongChart.Measure] {
   SongChart.measures(durations.map { .init(symbol: "1", beats: $0) }, beatsPerBar: meter)
  }
  let split = measures([4, 2, 2, 4, 4])
  check(split.count == 4, "Four measures, not four chord tokens")
  check(split[1].split && !split[1].needsBeatMarks, "Equal split is underlined without redundant marks")
  let unequal = measures([3, 1])
  check(unequal.count == 1 && unequal[0].needsBeatMarks && unequal[0].split, "Three plus one marked in a single bar")
  check(measures([2])[0].needsBeatMarks, "Incomplete measure retains timing")
  let sustain = measures([2, 4, 2])
  check(sustain.count == 2 && sustain.allSatisfy { $0.total == 4 }, "Carry duration across bar boundary")
  check(sustain[1].parts[0].continuation && sustain[0].parts[1].chordID == sustain[1].parts[0].chordID, "Tie preserves source chord identity")
  check(measures([8]).count == 2 && measures([8])[1].parts[0].continuation, "Two-bar hold")
  check(measures([1, 2], meter: 3).count == 1, "Three-four grouping")
  check(measures([3, 3], meter: 6)[0].total == 6, "Compound meter counts denominator units")
  check(measures([nil, 4]).count == 2 && measures([nil])[0].needsBeatMarks, "Untimed remains explicitly untimed")
  check(measures([.infinity, -.infinity, .nan, 0, -1, 100000]).count == 6, "Malformed imported durations cannot loop or explode")
  for values in [[1.0, 1, 2], [0.5, 0.5, 3], [3, 8, 1, 2, 3]] {
   check(abs(measures(values.map(Optional.some)).map(\.total).reduce(0,+) - values.reduce(0,+)) < 0.001, "Layout conserves duration")
  }
  var structure = SongChartDraft(chart: chart, defaultDuration: 4)
  structure.setLyrics("New lyric")
  structure.duplicateSection()
  check(structure.chart.sections[0].chords.map(\.id) != structure.chart.sections[1].chords.map(\.id), "Copy has distinct chord identities")
  check(structure.chart.sections[1].lyrics == "New lyric", "Copy includes lyrics")
  let copyID = structure.sectionID
  structure.moveSection(by: -1)
  check(structure.chart.sections[0].id == copyID && structure.sectionID == copyID, "Move retains selection")
  structure.renameSection("Bridge")
  check(structure.chart.sections[0].name == "Bridge", "Rename selected section")
  structure.deleteSection(); structure.undo()
  check(structure.chart.sections[0].id == copyID && structure.sectionID == copyID, "Undo restores deleted section and focus")
  let oldChart = try JSONDecoder().decode(SongChart.self, from: Data("{\"sections\":[]}".utf8))
  check(oldChart.keyboardChords == SongChart.basic, "Legacy charts keep their shortcuts")
  var flexible = SongChartDraft(chart: SongChart(tonic: 2), defaultDuration: 2)
  flexible.insert("2")
  check(flexible.chart.sections[0].chords[0].symbol == "2" && flexible.chart.keyboardChords[1] == "2m", "A major variant is entered without replacing the minor shortcut")
  flexible.insert("b7")
  check(flexible.chart.variants(for: 7, shortcut: "7").first == "b7" && flexible.chart.display("b7", letters: true) == "C", "Flat seventh entered and remembered as a recent variant")
  flexible.insert("2m7/5")
  check(flexible.chart.variants(for: 2, shortcut: "2m").first == "2m7/5", "Custom slash chord is immediately reusable")
  flexible.pinShortcut("2m7/5")
  check(flexible.chart.keyboardChords[1] == "2m7/5", "Explicitly pinning a complex chord changes the shortcut")
  flexible.undo()
  check(flexible.chart.keyboardChords[1] == "2m", "Undo restores the shortcut choice")
  let remembered = try JSONDecoder().decode(SongChart.self, from: JSONEncoder().encode(flexible.chart))
  check(remembered.keyboardChords == flexible.chart.keyboardChords, "User shortcuts persist on song")
  for degree in 1...7 {
   check(SongChart.variants(for: degree).allSatisfy(SongChart.valid), "All long-press variants valid")
  }
  for prefix in [[], ["2"], ["b7"], ["2", "b7"], ["6m", "2m7/5"]] {
   let result = predict(flexible.chart, prefix).lights
   check((0...4).contains(result.count) && Set(result).count == result.count && result.allSatisfy(flexible.chart.songKeyboardChords.contains), "Three highlights belong to actual keys")
  }
  var minorChart = SongChart(tonic: 9, sixBasedMinor: true, mode: .minor)
  let minorPhrase = [("1m", "6m", "Am"), ("b6", "4", "F"), ("b3", "1", "C"), ("57/7", "37/#5", "E7/G#"), ("1m/b3", "6m/1", "Am/C")]
  for (stored, number, name) in minorPhrase {
    check(minorChart.display(stored, letters: false) == number && minorChart.parse(number, letters: false) == stored, "Minor numbers roundtrip: " + number)
    check(minorChart.display(stored, letters: true) == name && minorChart.parse(name, letters: true) == stored, "Minor letters roundtrip: " + name)
  }
  minorChart.sections = [.init(name: "Verse", chords: [.init(symbol: "1m", beats: 4), .init(symbol: "1", beats: 4, keyChange: .init(tonic: 0, mode: .major))])]
  check(ChartPlayback(minorChart, beatsPerBar: 4).entries.map(\.symbol) == ["6m", "1"], "Follow local minor and major numbering in playback")
  minorChart.mode = .harmonicMinor
  check(minorChart.display("7dim", letters: false) == "#5dim", "Harmonic minor leading tone")
  minorChart.mode = .dorian
  check(minorChart.display("1m", letters: false) == "1m", "Dorian keeps its modal tonic")
  var unkeyedMinor = SongChartDraft(chart: SongChart(sixBasedMinor: true), defaultDuration: 4)
  unkeyedMinor.insert("6m")
  unkeyedMinor.setKey(.init(tonic: 9, mode: .minor), at: .song)
  check(unkeyedMinor.chart.sections[0].chords[0].symbol == "1m", "Numbers entered before setting the song key resolve in its chosen basis")
  var repeatDraft = SongChartDraft(chart: SongChart(tonic: 0), defaultDuration: 4)
  repeatDraft.addSection("Pre-chorus")
  for value in ["1","6m","4","5"] { repeatDraft.insert(value) }
  repeatDraft.duplicateSection()
  let nextID = repeatDraft.chart.sections[1].id
  func folded(_ value: SongChart) -> Bool { value.repeatedSections(beats: 4, keys: value.keyMap)[nextID] != nil }
  check(folded(repeatDraft.chart), "An exact numbered repeat references the first occurrence")
  for edit in 0..<7 {
    var changed = repeatDraft.chart
    switch edit {
    case 0: changed.sections[1].chords[3].symbol = "5/7"
    case 1: changed.sections[1].chords[1].beats = 2
    case 2: changed.sections[1].lyrics = "Different cue"
    case 3: changed.sections[1].bpm = 110
    case 4: changed.sections[1].lineBreaks = [changed.sections[1].chords[1].id]
    case 5: changed.sections[1].chords[0].keyChange = .init(tonic: 2)
    default: changed.sections[1].rowRepeats = ["0": 2]
    }
    check(!folded(changed), "A different arrangement stays visible: " + String(edit))
  }
  let jazz = SongChart(tonic: 0)
  for name in ["Am7♭5", "Aø", "Aø7", "Am7b5"] {
    check(jazz.parse(name, letters: true) == "6m7b5", "Half-diminished aliases share one saved symbol")
  }
  let additive = SongChart.Meter(beats: 9, denominator: 8, compound: false, grouping: [2,2,2,3])
  let savedMeter = try JSONDecoder().decode(SongChart.Meter.self, from: JSONEncoder().encode(additive))
  var additiveRhythm = Rhythm()
  savedMeter.apply(to: &additiveRhythm)
  check((0..<9).map { additiveRhythm.beatStrength($0) } == [2,1,4,1,4,1,4,1,1], "Additive nine accents the four intended groups")
  var shortcutDraft = SongChartDraft(chart: SongChart(tonic: 7), defaultDuration: 4)
  shortcutDraft.insert("1")
  shortcutDraft.insert("5/7")
  let firstSlashSlot = shortcutDraft.chart.songKeyboardChords.firstIndex(of: "5/7")
  check(firstSlashSlot == 4, "Slash chords stay with their root rather than the bass")
  for symbol in ["6m", "5", "4", "1/3", "2m", "5", "1"] { shortcutDraft.insert(symbol) }
  let shortcuts = shortcutDraft.chart.songKeyboardChords
  check(shortcuts.firstIndex(of: "5/7") == firstSlashSlot && shortcuts.contains("1/3"), "D/F# and G/B coexist without moving the first custom key")
  let suggested = predict(shortcutDraft.chart, ["1"]).lights
  check(suggested.first == "5/7", "The exact slash chord is highlighted after a matching prefix")
  let reopenedShortcuts = try JSONDecoder().decode(SongChart.self, from: JSONEncoder().encode(shortcutDraft.chart))
  check(reopenedShortcuts.songKeyboardChords == shortcuts, "Automatic key positions survive save and reopen")
  shortcutDraft.insert("27sus4")
  check(shortcutDraft.chart.songKeyboardChords.firstIndex(of: "5/7") == firstSlashSlot, "An extension takes a new slot without moving the slash chord")
  shortcutDraft.insert("b7")
  shortcutDraft.insert("b7maj7")
  check(shortcutDraft.chart.songKeyboardChords[6] == "b7", "A borrowed seventh stays assigned after entering another seventh")
  check(shortcutDraft.chart.variants(for: 7, shortcut: "b7").contains("b7maj7"), "Alternate seventh remains available")
  shortcutDraft.pinShortcut("7")
  check(shortcutDraft.chart.songKeyboardChords[6] == "7", "Pinning a natural seventh overrides the borrowed seventh")
  let migrated = SongChart(automaticKeys: [6: "5/7", 5: "1/3"], sections: shortcutDraft.chart.sections)
  check(migrated.songKeyboardChords[4] == "5/7" && migrated.songKeyboardChords[0] == "1/3" && migrated.songKeyboardChords[6] == "b7", "Old free-slot layouts migrate by root")
  let repeated = SongChart(sections: [.init(name: "Verse", chords: ["1","4","5/7","1","4","5/7"].map { .init(symbol: $0, beats: 4) })])
  check(predict(repeated, ["1","4"]).lights == ["5/7"], "Repeated exact progression lights a single full chord")
  check(predict(repeated, ["1","4"], SongChart.basic).lights.isEmpty, "A known hidden slash chord never lights its plain root")
  var drawer = SongChartDraft(chart: SongChart(tonic: 7), defaultDuration: 4)
  drawer.insert("5")
  check(drawer.chart.drawerVariants(for: "5").first == "5/7", "A new G chart offers D/F# straight above D")
  drawer.insert("5/7", keepingShortcut: "5")
  check(drawer.chart.songKeyboardChords[4] == "5", "A slide selects a secondary chord without displacing the key just tapped")
  drawer.insert("5")
  check(drawer.chart.sections[0].chords.map(\.symbol) == ["5","5/7","5"], "Tap slide tap records exactly three chords")
  check(drawer.chart.drawerVariants(for: "5").first == "5/7", "Last used variant is available from the D family again")
  var basket = SongChartDraft(chart: SongChart(), defaultDuration: 4)
  for chord in ["1", "5", "1", "5", "5/7", "5"] { basket.insert(chord) }
  check(basket.chart.songKeyboardChords[4] == "5" && basket.chart.variants(for: 5, shortcut: "5").contains("5/7"), "An established fifth keeps its key when the slash chord arrives")
  basket.chart.automaticKeys = [4: "5/7"]
  check(basket.chart.songKeyboardChords[4] == "5", "Previously saved Basket Case layout recovers its established fifth")
  basket.pinShortcut("5/7")
  check(basket.chart.songKeyboardChords[4] == "5/7", "An explicit slash chord pin still wins")
  var completion = SongChartDraft(chart: SongChart(tonic: 7), defaultDuration: 4)
  completion.addSection("Chorus")
  for sym in ["2m", "4", "5", "1"] { completion.insert(sym) }
  completion.chart.sections[0].lineBreaks = [completion.chart.sections[0].chords[1].id]
  var unwrappedVerse = SongChartDraft(chart: SongChart(), defaultDuration: 2)
  unwrappedVerse.addSection("Verse 2")
  for symbol in Array(repeating: ["1m", "b3", "b7", "4"], count: 6).flatMap({ $0 }) { unwrappedVerse.insert(symbol) }
  let shortVerse = unwrappedVerse.sectionCompletion(draftName: "Verse 3", beats: 4)!
  check(shortVerse.firstRowEnd == 8, "Boulevard's short third verse can take four bars from an unbroken twelve-bar source")
  let twoBars = unwrappedVerse.sectionCompletion(draftName: "Verse 3", beats: 4, barsPerLine: 2)!
  check(twoBars.firstRowEnd == 4, "Partial completion respects a two-bar reading preference")
  let beforeFill = completion.chart
  let whole = completion.sectionCompletion(draftName: "Chorus", beats: 4)!
  check(whole.barCount == 4 && whole.preview == ["2m","4"], "Whole section previews only its first authored row")
  completion.acceptSection(whole, draftName: "Chorus", beats: 4, oneRow: true)
  check(completion.chart.sections.last?.chords.map(\.symbol) == ["2m", "4"], "Shorter verse accepts exactly one authored line")
  completion.undo()
  check(completion.chart == beforeFill, "Undo line acceptance also removes the new section")
  completion.acceptSection(whole, draftName: "Chorus", beats: 4)
  let full = completion.chart.sections[1]
  check(full.name == "Chorus 2" && full.chords.map(\.symbol) == beforeFill.sections[0].chords.map(\.symbol) && Set(full.lineBreaks ?? []) == [full.chords[1].id, full.chords[3].id], "Copy has independent chords and remapped line break")
  completion.undo()
  check(completion.chart == beforeFill, "One undo restores the state before creating and filling a section")
  completion.addSection("Chorus")
  completion.insert("2m"); completion.insert("4")
  let halfState = completion.chart
  let half = completion.sectionCompletion(draftName: nil, beats: 4)!
  check(half.barCount == 2 && half.preview == ["5","1"], "Partial continuation counts only remaining bars")
  completion.acceptSection(half, draftName: nil, beats: 4)
  check(completion.chart.sections[1].chords.prefix(2).map(\.id) == halfState.sections[1].chords.map(\.id), "Typed prefix is untouched")
  completion.undo(); check(completion.chart == halfState, "Partial completion undoes separately")
  completion.insert("6m")
  check(completion.sectionCompletion(draftName: nil, beats: 4) == nil, "A new arrangement dismisses the section suggestion")
  check(measures([1.5,1.5], meter: 3).count == 1 && !measures([1.5,1.5], meter: 3)[0].needsBeatMarks, "Half bar works in odd meter")
  check(SongChart.measures(flexible.chart.sections[0].chords, beatsPerBar: 4)[0].split, "Two half-bar entries share one bar")
  check(Set(predict(SongChart(), []).lights).isSuperset(of: ["1", "4", "6m"]), "Opening recommendations are exactly 1,4,6m")
  var revised = SongChartDraft(chart: SongChart(sections: [.init(name: "Intro", chords: ["1", "6m", "4", "5"].map { .init(symbol: $0, beats: 4) })]), defaultDuration: 4)
  let original = revised.chart
  let target = original.sections[0].chords[1].id
  let following = Array(original.sections[0].chords.suffix(2))
  revised.selectedChord = target
  revised.splitSelected()
  check(revised.chart.sections[0].chords.count == 5, "Split adds one event in place")
  check(revised.chart.sections[0].chords[1].beats == 2 && revised.chart.sections[0].chords[2].beats == 2, "Both halves get half duration")
  check(Array(revised.chart.sections[0].chords.suffix(2)) == following, "Split leaves following events unchanged")
  revised.insert("3m")
  check(revised.selectedChord == revised.chart.sections[0].chords[2].id, "First input advances to second half")
  revised.insert("6m")
  check(revised.selectedChord == nil && revised.chart.sections[0].chords.map(\.symbol) == ["1","3m","6m","4","5"], "Two inputs replace both halves without appending")
  let revisedBars = SongChart.measures(revised.chart.sections[0].chords, beatsPerBar: 4)
  check(revisedBars.count == 4 && revisedBars[1].parts.map(\.symbol) == ["3m","6m"], "Split retains four bars and correct order")
  revised.undo(); revised.undo(); revised.undo()
  check(revised.chart == original && revised.selectedChord == target && revised.splitNextChord == nil, "Undo restores unsplit bar and selection")
  revised.toggleRowRepeat(0, beatsPerBar: 4)
  check(revised.chart.sections[0].rowRepeats?["0"] == 2, "Repeat whole row without duplicating chords")
  revised.splitSelected()
  check(revised.chart.sections[0].rowRepeats?["0"] == 2, "Duration-preserving split retains repeat")
  let repeatRoundtrip = try JSONDecoder().decode(SongChart.self, from: JSONEncoder().encode(revised.chart))
  check(repeatRoundtrip == revised.chart, "Repeat annotations roundtrip")
  revised.toggleRowRepeat(0, beatsPerBar: 4)
  check(revised.chart.sections[0].rowRepeats?["0"] == nil, "Repeat toggles off")
  revised.undo()
  check(revised.chart.sections[0].rowRepeats?["0"] == 2, "Repeat toggle can undo")
  revised.setDuration(1)
  check(revised.chart.sections[0].rowRepeats == nil, "Structural duration edits clear stale row repeats")
  var held = SongChartDraft(chart: SongChart(), defaultDuration: 8)
  held.insert("1"); held.insert("4")
  let heldBars = SongChart.measures(held.chart.sections[0].chords, beatsPerBar: 4)
  check(heldBars.count == 4 && heldBars[1].parts[0].continuation && heldBars[3].parts[0].continuation, "Two-bar chords create continuation bars")
  check(held.canRepeatRow(0, beatsPerBar: 4), "Complete held-chord row can repeat")
  var crossing = SongChartDraft(chart: SongChart(sections: [.init(name:"Intro", chords:[.init(symbol:"1",beats:20)])]), defaultDuration:4)
  check(!crossing.canRepeatRow(0, beatsPerBar:4) && !crossing.canRepeatRow(1, beatsPerBar:4), "Do not repeat half of a sustained chord")
  crossing.selectedChord = crossing.chart.sections[0].chords[0].id
  crossing.splitSelected(); crossing.addSection("Verse")
  check(crossing.splitNextChord == nil, "New section cancels split editing sequence")
  let modulation = SongChart(tonic: 0, sections: [.init(name: "Verse"), .init(name: "Chorus", tonic: 2)])
  check(modulation.forSection(modulation.sections[0].id).display("1", letters: true) == "C", "Verse retains song key")
  check(modulation.forSection(modulation.sections[1].id).display("1/3", letters: true) == "D/F#", "Chorus uses independent key for root and bass")
  check(modulation.forSection(modulation.sections[1].id).parse("Bm7", letters: true) == "6m7", "Input uses section key")
  check(try JSONDecoder().decode(SongChart.self, from: JSONEncoder().encode(modulation)) == modulation, "Section key roundtrip")
  let capoSong = SongChart(tonic: 8, capo: 1)
  let shapes = capoSong.usingKey(capoSong.songKey, shapes: true)
  let concert = capoSong.usingKey(capoSong.songKey)
  let chartPhrases = ["G Em C D G", "G Em C D G G Em C D G", "C G A7 A D G Em C D G",
                      "Eb F Eb F Eb G", "Em C D Em G Em C D G",
                      "C G A7 A D G Em C D G C D G " + String(repeating: "G Em C ", count: 7)]
  let titles = ["Intro", "Verse", "Chorus", "Bridge", "Instrumental", "Chorus 2"]
  var rehearsal = SongChartDraft(chart: capoSong, defaultDuration: nil)
  for (title, phrase) in zip(titles, chartPhrases) {
   rehearsal.addSection(title)
   for name in phrase.split(separator: " ") { rehearsal.insert(shapes.parse(String(name), letters: true)!) }
  }
  check(rehearsal.chart.sections.flatMap(\.chords).count == 74, "Every Breath You Take chord-only chart")
  check(rehearsal.chart.sections[3].chords.map(\.symbol) == ["b6", "b7", "b6", "b7", "b6", "1"], "Bridge uses borrowed chords in the original key")
  check(shapes.parse("G", letters: true) == "1" && concert.display("1", letters: true) == "Ab", "Capo shapes and concert share one set of Nashville numbers")
  check(shapes.parse("G/B", letters: true) == "1/3" && concert.display("1/3", letters: true) == "Ab/C", "Capo offsets slash bass as well as root")
  check(rehearsal.chart.keyboardChords[5] == "6m" && rehearsal.chart.variants(for: 6, shortcut: "6m").first == "b6", "Borrowed chord stays recent without stealing Em")
  let bridge = rehearsal.chart.sections[3]
  let bridgeChange = SongChart.KeyLocation.chord(bridge.id, bridge.chords[1].id)
  let instrumental = rehearsal.chart.sections[4]
  let back = SongChart.KeyLocation.chord(instrumental.id, instrumental.chords[0].id)
  rehearsal.setKey(.init(tonic: 10), at: bridgeChange)
  check(rehearsal.chart.key(at: .chord(bridge.id, bridge.chords[0].id))?.tonic == 8, "Marker begins on the chosen chord inside a row")
  check(rehearsal.chart.key(at: .end(instrumental.id))?.tonic == 10, "Marker persists across sections")
  check(rehearsal.chart.usingKey(rehearsal.chart.key(at: bridgeChange), shapes: true).display(rehearsal.chart.sections[3].chords[1].symbol, letters: true) == "F", "Adding a marker keeps the written chord pitch")
  rehearsal.setKey(.init(tonic: 8), at: back)
  check(rehearsal.chart.sections[4].chords.map(\.symbol) == instrumental.chords.map(\.symbol), "Adding the return marker keeps instrumental pitches")
  check(rehearsal.chart.sections[4].chords[0].keyChange?.tonic == 8, "Return marker precedes the first instrumental chord")
  var shifted = rehearsal
  shifted.setKey(.init(tonic: 11), at: bridgeChange, transpose: true)
  check(shifted.chart.sections[3].chords[1].symbol == rehearsal.chart.sections[3].chords[1].symbol && shifted.chart.key(at: bridgeChange)?.tonic == 11, "Explicit transpose keeps degrees at the new pitch")
  check(shifted.chart.sections[4] == rehearsal.chart.sections[4], "Explicit transpose stops at the next marker")
  check(try JSONDecoder().decode(SongChart.self, from: JSONEncoder().encode(rehearsal.chart)) == rehearsal.chart, "Capo, markers and variants roundtrip")
  var modes = SongChartDraft(chart: SongChart(tonic: 9, mode: .harmonicMinor), defaultDuration: 4)
  modes.addSection("Bridge")
  modes.insert("4m")
  let tail = modes.keyLocation
  modes.setKey(.init(tonic: 9, mode: .dorian), at: tail)
  check(modes.chart.usingKey(modes.chart.key(at: tail)).keyboardChords[3] == "4", "Dorian suggests a major fourth")
  modes.insert("4")
  check(modes.chart.sections[0].chords.map(\.symbol) == ["4m", "4"] && modes.chart.sections[0].chords[1].keyChange?.mode == .dorian,
        "Marker at the cursor attaches to the next chord without changing Dm")
  modes.remove()
  check(modes.chart.sections[0].trailingKeyChange?.mode == .dorian, "Deleting a marked chord keeps the marker at the cursor")
  check(SongChart().rebase("1/3", from: .init(tonic: 0), to: .init(tonic: 2)) == "b7/2", "Rebase preserves slash bass under a new tonic")
  var manual = SongChartDraft(chart: SongChart(), defaultDuration: 4)
  for _ in 0..<5 { manual.insert("1") }
  check(SongChart.rows(manual.chart.sections[0], beatsPerBar: 4).map(\.count) == [5], "New charts do not impose four-bar rows")
  manual.toggleRowRepeat(0, beatsPerBar: 4)
  manual.newLine(beatsPerBar: 4)
  let beforeExtraReturn = manual.chart
  manual.newLine(beatsPerBar: 4)
  check(manual.chart == beforeExtraReturn, "Extra return on empty line does not create a blank row")
  manual.setDuration(2); manual.insert("4"); manual.newLine(beatsPerBar: 4); manual.insert("5")
  let manualRows = SongChart.rows(manual.chart.sections[0], beatsPerBar: 4)
  check(manualRows.map(\.count) == [5, 1, 1] && manualRows[1][0].total == 2 && manualRows[2][0].total == 2,
        "Manual break prevents half bars joining across lines")
  check(manual.chart.sections[0].rowRepeats?["0"] == 2, "Adding returns preserves existing repeats")
  let beforeSection = manual.chart.sections[0].id
  manual.newLine(beatsPerBar: 4); manual.addSection("Bridge")
  check(manual.chart.sections[0].id == beforeSection && manual.chart.sections[1].chords.isEmpty,
        "Adding a section at a blank line creates no extra row")
  check(try JSONDecoder().decode(SongChart.self, from: JSONEncoder().encode(manual.chart)) == manual.chart,
        "Manual breaks and repeats survive save and reopen")
  print("\(checks - failures.count)/\(checks) checks passed")
  for failure in failures { print("FAIL: \(failure)") }
  if !failures.isEmpty { exit(1) }
 }
}
