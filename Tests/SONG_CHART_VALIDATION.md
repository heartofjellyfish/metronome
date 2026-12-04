# Song chart validation

2026-11-17. Native SwiftUI implementation on top of d93e69e.

- `python3 Tests/run_chart_checks.py`: 242 assertions passed, plus legacy SavedPreset decode and chart round-trip compatibility. Covers all 12 keys, altered slash chords, deterministic suggestions, draft undo, measure boundaries, unequal beats, sustained chords and invalid duration bounds.
- Xcode Debug builds succeeded for iPhone 18 Pro simulator (iOS 27.2) and connected iPhone (iOS 27.2.1). Xcode reported Running TheMetronome on iPhone after installation.
- Simulator journeys: create song; add Intro; consecutive degree input; four measures per row; two 2-beat chords sharing an underline; choose C/D/C without dismissing key picker; switch to letter chords; save/read; relaunch and reopen persisted chart; enter section lyrics. Screenshots inspected in Device Hub.
- Chart has no transport control. Suggestions use curated transitions plus same-song sequence counts, not a downloaded corpus or AI. Lyrics are section text, not syllable/chord anchors.
- Nine locale resources include chart strings. Existing manually maintained translations were preserved; the repository localization generator currently omits some pre-existing resource keys, so its output was merged rather than replacing those resources.
- Remaining device coverage: compact phone, accessibility text sizes, dark mode, and physical background/headphone journeys. No physical launch latency claim.

## Flexible shortcuts revision

- Removed the separate prediction row; three ranked predictions highlight fixed-position shortcut keys, with slow 1.6-second breathing and a static Reduce Motion fallback.
- Full bar / Half bar / More replaces the ambiguous note and 1–4 row. Half bars use half the meter numerator, including 1.5 units in 3/4.
- No modal constraints. Long-press variants and the existing composer preserve the user's exact degree/chord spelling; per-song shortcuts are optional in storage for legacy compatibility.
- Foundation checks: 262 assertions plus legacy SavedPreset compatibility. Added shortcut memory, undo, persistence, major 2, flat 7, slash chords, recommendation membership and odd-meter half-bar coverage.
- Simulator: verified Half bar → long-press 7 → flat 7 → tap flat 7 again; both chords share a bar. Long-press 2m → 2 retains major 2 and updates its shortcut. Screenshots inspected.

## Rehearsal feedback revision

- Opening suggestions are exactly 1, 4, 6m; ranked dots sit below fixed hardware keys. No recommendation font-weight, fill, scale or animation changes.
- Full bar / Half bar / Two bars; continuation measures display a dash. Optional per-section four-measure row repeat annotations round-trip with legacy storage.
- Splitting a selected chord preserves its ID, total duration and every following chord. Two successive key presses replace the first and second halves in place. Half bar on a selected full bar invokes the same split.
- `python3 Tests/run_chart_checks.py`: 280 assertions passed, plus actual SavedPreset legacy decode and chart round-trip. Added split sequencing/undo, repeated-row persistence and safety, held bars and new-section selection reset.
- Simulator (iPhone 18 Pro, iOS 27.2): selected existing 6m → Half bar → 3m → 6m, verified one shared measure and untouched following 4/5; applied Row ×2; appended Two bars 5 and verified a continuation dash. Saved, restarted, reopened and checked persistence.
- Entered Verse 4/6m/4/1/5/4/6m/6m, Pre-chorus 4/4/5/5 and Chorus 6m/2m/5/1/6m/4/1/5. Opening suggestions verified in new sections. Inspected read mode fitting all four sections on this simulator; dragged edit mode and verified the title/key/tempo/meter scroll out of view.
- Screenshot inspection caught compressed repeat-row widths and truncated split accidentals. Explicit full-width grids, a consistent repeat gutter and flexible chord text sizing resolved both on the inspected device.
- Verified visible song-edit pencil and large chord-chart entry in both song editor and performance screen. Started playback, opened/closed chart, verified playback still running, then stopped.
- New UI strings checked for one definition in each of nine locales. Compact phones, accessibility sizes and dark-mode visual coverage remain deferred; one-page fitting is bounded by readability and long charts remain scrollable.
