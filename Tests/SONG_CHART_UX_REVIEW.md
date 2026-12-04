# Song chart — 10 scenario UX review

2026-11-17, iPhone 18 Pro simulator, iOS 27.2. Heuristic self-review based on actual native UI actions and screenshots, not independent user research. Scenarios use a synthetic rehearsal song and sections, not ten transcribed commercial songs. Scores describe each tested task; they are not a monotonically improving product benchmark.

Each dimension is out of ten. Mean is the unweighted average. 10 requires no observed friction within the scenario; unknown coverage does not count as a pass.

|Round|Scenario|Intuition|Speed|Editing/recovery|Readability|Visual harmony|Mean|
|---|---|---:|---:|---:|---:|---:|---:|
|1|Four full bars: 1 4 6m 5|8|9|8|9|8|8.4|
|2|Four half-bar entries|8|9|8|9|8|8.4|
|3|Delete then undo final half bar|8|9|9|9|8|8.6|
|4|Split existing 6m into 3m + 6m|7|9|9|8|8|8.2|
|5|Two-bar 1 and 4 with continuation dashes|9|9|9|9|8|8.8|
|6|Enter 5sus4/7 through composer|7|7|8|8|8|7.6|
|7|Switch number chart to C letter chords|7|9|8|8|8|8.0|
|8|Attempt section modulation; inspect global C to D behavior|4|4|6|6|7|5.4|
|9|Read long five-section chart after saving|8|8|8|7|7|7.6|
|10|Rebuild, reopen, append, inspect cursor/complex keys, save from scrolled position|8|9|9|9|8|8.6|

## Changes made and verified

- Context action labels own their full button frames; Split / Row repeat no longer look like tiny floating text chips (carried from preceding polish).
- Incomplete four-bar rows place the insertion cursor in the next grid slot. Verified after appending 1 to a completed twelve-bar test section.
- Shortcut labels longer than five characters request a two-row layout on phone instead of truncating. Verified 5sus4/7 is readable. Tradeoff: more keyboard height and changing key positions after a complex spelling.
- Saving resets the scroll view to the song header. First scrollTo implementation failed in native testing; resetting scroll-view identity on edit/read transition succeeded in the final screenshot.

## Remaining issues

- Section-level key changes are unsupported. Global Key changes the entire chart; this is transposition, not modulation. Round 8 is a failed capability scenario.
- 123 / ABC remains cryptic to new users.
- First/second-half replacement state could be clearer.
- Complex shortcuts trade fixed positions and vertical space for readability; further design work is warranted.
- Long songs still scroll; no claim that arbitrary charts fit on one page.
- No coverage claimed for dark mode, compact phones, accessibility sizes, odd-meter UI, or true multi-key chart editing in this run.

Final scenario score: 8.6/10, not 10. This does not erase the modulation gap.


## Follow-up: section keys and typography

Native iPhone 18 Pro simulator, same persisted five-section chart. This is a targeted follow-up, not a rerun of all ten interaction journeys.

- Section key override now supports Chorus in D while Verse remains in C. Native letter chart verified Bm / Em / A / D in Chorus; data roundtrip, slash bass and input parsing covered by four added checks (284/284 total; SavedPreset compatibility passed).
- Typography pass 1: removed raised qualities, Unicode accidental substitution, independent split-bar scaling, and prime-mark durations. Uniform full-symbol sizing made long chords shrink the entire sheet too far. Rejected as final typography.
- Typography pass 2: consistent root size throughout the sheet; suffixes and slash bass use fixed relative sizes in the same handwritten family, without baseline offsets. Grid cells align at top; all chord slots and underline offsets match. Unequal durations appear below the underline as 3 + 1. Repeat annotation shares the chord slot height.
- Rechecked number and letter views, equal halves, unequal 3+1, Bb, continuation dashes, long Gsus4/B, section modulation, selected half-bar, save and scroll. No visible chord overlap or independent root-size changes in these samples.
- Targeted visual scores (font consistency / alignment / readability / visual harmony): pass 1 = 9 / 9 / 6 / 7, mean 7.75; pass 2 = 9 / 9 / 9 / 9, mean 9.0. These are subjective self-review scores, not evidence of universal 10/10 usability.
- Latest native build installed and Xcode reported Running TheMetronome on iPhone. No physical background/headphone test claimed.

Remaining: split replacement feedback and complex keyboard position changes still need full interaction iteration. Arbitrarily dense charts, compact devices and accessibility typography have not been visually accepted. The earlier unsupported-modulation finding is resolved for the tested section-key workflow; other earlier coverage limits remain.
