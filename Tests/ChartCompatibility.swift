import Foundation
@main struct Compatibility {
 static func main() throws {
  let encoder = JSONEncoder(), decoder = JSONDecoder()
  let song = SavedPreset(name: "Legacy", rhythm: Rhythm(), notes: "Keep me")
  var json = try JSONSerialization.jsonObject(with: encoder.encode(song)) as! [String: Any]
  json.removeValue(forKey: "chart")
  let old = try decoder.decode(SavedPreset.self, from: JSONSerialization.data(withJSONObject: json))
  precondition(old.chart == nil && old.name == song.name && old.rhythm == song.rhythm && old.notes == song.notes)
  var new = old
  new.chart = SongChart(tonic: 0, sections: [.init(name: "Verse", chords: [.init(symbol: "1/3", beats: nil)])])
  let restored = try decoder.decode(SavedPreset.self, from: encoder.encode(new))
  precondition(restored == new)
  precondition(restored.id == old.id && restored.notes == old.notes && restored.rhythm == old.rhythm)
  new.chart?.mode = .minor
  for convention: Bool? in [nil, false, true] {
    new.chart?.sixBasedMinor = convention
    var payload = try JSONSerialization.jsonObject(with: encoder.encode(SongShareFile(new))) as! [String: Any]
    if convention == nil {
      var legacyChart = payload["chart"] as! [String: Any]
      legacyChart.removeValue(forKey: "sixBasedMinor")
      payload["chart"] = legacyChart
    }
    let imported = try SongShareFile.decode(JSONSerialization.data(withJSONObject: payload))
    precondition(imported.chart == new.chart)
    precondition(imported.chart?.display("1m", letters: false) == (convention == true ? "6m" : "1m"))
  }
  print("PASS: legacy SavedPreset decode; chart roundtrip; existing identity, notes and rhythm preserved")
 }
}
