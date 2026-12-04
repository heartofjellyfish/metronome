# Repository workflow

- Default to working on `main` and pushing to `origin/main` when publishing changes.
- The user prefers direct commits to main; do not create pull requests or require code review unless explicitly requested.
- Continue running checks appropriate to the change before publishing.
- After every completed app change, automatically build and install the updated app on the connected iPhone. Report any connection/build/install failure explicitly; do not claim deployment succeeded without a successful install. Physical lock-screen, background and headphone tests remain deferred until requested.

# Interaction acceptance checks

- Before changing a control, identify the user's next action in three states: stopped setup, active playback, and repeated comparison/audition. Do not equate immediate application with automatic dismissal.
- Division choices apply immediately and stay open in both stopped and playing states; only explicit close/back exits. Meter and preset choices stay open during playback and return after stopped one-off choices. Sound auditions stay open in either state.
- A persistent picker must show the current model selection after every change, not its initial selection. Verify multiple consecutive choices, closing, reopening and playback remaining active.
- Give each visible datum one job. Remove decorative option numbers and synonymous subtitles when the icon/title already communicates the same fact. Preserve useful units, grouping and musical distinctions.
- Settings owns the three recommended sounds. The full sound library lists each instrument once, without another copy of the recommendation shelf.
- For UX work, inspect the resulting screenshots and test user journeys, including the second and third action. Functional assertions alone do not establish interaction quality. Explain any remaining judgment call rather than claiming all UX is correct.

# Startup performance

- A responsive first screen in under one second on the connected iPhone is a product requirement. Keep audio-file decoding, downloads and catalog preparation off the launch path.
- When expanding sounds, measure first-screen launch and first-play setup separately. Report measured environment and limitations; never infer a phone launch time from simulator or desktop timings.
- Keep shipped audio compact, local and cached after initial playback. Do not add loading screens or mandatory setup before basic playback.

# App aesthetics and marketing preferences

- Before creating or revising App visuals, screenshots or marketing copy, read `AppStore/brand-preferences.md` and follow the user’s recorded preferences.

# Tuner design and catalog

- Before changing a tuner page or its controls, read [Tuner page standards](Design/Tuner/page-standards.md). Use the guzheng and guitar references when reviewing illustration, alignment, and completion feedback.
- For Chinese peg-tuned instruments, follow the pipa workflow in the page standards and consult the [per-instrument evidence](Design/Tuner/chinese-expansion-plan.md).
- Before changing supported instruments, discovery, or presets, read [Instrument catalog plan](Design/Tuner/instrument-catalog-plan.md). It distinguishes current support, proposed changes, and candidates. Preserve existing instrument and preset IDs when reorganizing.
- Follow the [tuner release scope](Design/Tuner/release-scope.md) for the App Store update and parallel session boundaries.
