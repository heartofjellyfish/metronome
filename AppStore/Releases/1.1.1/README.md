# MusicThings 1.1.1

App Store record `6819347521`. Candidate build `205` in `codex/musicthings-111-candidate` starts from GitHub `main` at `4bea79e` and integrates the approved pipa, erhu, guzheng and guqin refinements with the finalized 402 yangqin. The production catalog keeps the existing instruments and adds these five Chinese instruments. Existing instrument and preset IDs carry forward.

## Store draft

- English (U.S.) uses the saved App Store Connect draft. Its subtitle is `Guitar, Ukulele, Bass, Setlist` and its keywords retain `bluetooth`.
- The Simplified and Traditional Chinese names, subtitles, keywords, descriptions, promotional text and version notes were saved to the 1.1.1 draft. The titles lead with guitar tuning and metronome. Traditional Chinese uses `烏克麗麗`, `國樂` and `古箏`.
- The priority terms come from Astro’s China mainland and Taiwan iPhone snapshots on November 29. The main terms in mainland China were 吉他调音器 66, 节拍器 68 and 调音器 65. In Taiwan they were 吉他調音器 60, 節拍器 69 and 調音器 66. Mainland secondary terms prioritize 古筝 and 古琴. Taiwan prioritizes 二胡 and 古箏. The values are relative popularity scores.
- The main screenshot order is guitar, metronome, bass, guzheng, erhu, pipa, guqin and 402 yangqin. Use the guzheng, erhu and guqin cards for the Chinese-instrument product page. Screenshots are drawn around actual candidate captures, 1320 × 2868 for iPhone and 2064 × 2752 for iPad. Preview tone states use simulator test inputs. Verified in App Store Connect: eight new iPhone screenshots per Chinese locale. Each iPad locale has six new screenshots in front of the four existing assets.

## Release checks

- 65 tuner unit tests and seven iPhone simulator UI journeys passed. They cover the release catalog, a hidden profile falling back to Chromatic, pipa presets, guzheng and guqin retuning, string touch targets in both skins the 402 bridge detail, and all 61 yangqin playing positions.
- The production `1.1.1 (205)` archive built. App Store export reported that Xcode has no Apple account available to the command-line exporter and that the distribution signing identity is missing. A valid App Store distribution identity is required to export. Select the resulting processed build in the existing App Store Connect version.
- The Release QA build installed separately on iPhone as Music 1.1.1 QA (205). The attempt to launch it remotely timed out, so startup performance and microphone pickup on the physical device remain unverified.
- First-use microphone permission, real instrument pickup, upgrade data and cold launch on a physical iPhone are release checks. Simulator test inputs cover logic and do not measure room audio or phone launch time.
- App Store Connect reports `Missing Info` for both China mainland declarations on AI Generated or Synthetic Content and Security Assessment. The candidate uses local pitch analysis and has no customer-facing generation or chat. Confirm the declarations in the account, then verify their status before scheduling promotion. [Apple's China mainland declaration guidance](https://developer.apple.com/help/app-store-connect/manage-compliance-information/view-china-mainland-compliance-information)
- Use the existing App Store record and select the matching build before submission. Launch the region-specific product pages and campaign links after the version is visible. Record first-time downloads by territory, search source and campaign over comparable 14-day windows.
