# Clipio 2.9.4 release evidence

Published 2026-11-30 at https://github.com/TD10w/Clipio/releases/tag/v2.9.4 (normal release, marked Latest).

## Source

- [PR #27](https://github.com/TD10w/Clipio/pull/27) (open-time scroll fix) and [PR #28](https://github.com/TD10w/Clipio/pull/28) (star folders), released by [PR #29](https://github.com/TD10w/Clipio/pull/29), which merged as `7a6bca2`. Tag `v2.9.4` points to it. App 2.9.4, build 76, bundle `com.clipio.app`.
- The owner authorized publication ("好的，发布吧") after trying both changes on a Developer ID preview build.
- `HistoryTests`: all 30 pass, including the new star-folder tests. UI tests now run here. Full suite: 17 failures on the feature branch vs 19 on the commit before it, in the same environment (input method, menu-bar access). The only new failure, `OnboardingUITests.testGettingStartedFromSettings`, passed twice when run alone. `testPinDuringSearch` was already failing before these changes.
- Shipped bundle checked: 2.9.4/76, `SUFeedURL` set, zh-Hans `star_group_links` = "链接".

## Distribution

- App and DMG notarized (profile `Clipio-Notary-Production`), stapled, and accepted by Gatekeeper as Notarized Developer ID.
- DMG SHA256 `6230ee143109f495ed363bf71e8ca417636c6d5cf3d4343d3f3c5b30d795a1eb`.
- ZIP SHA256 `607a4aaf85bf7a1a6d2d18e999992d0c31ed839350b9fac4760a677c62a61325`.

## Update channel

- `Clipio-76.zip` (10568027 bytes, identical to the release ZIP) and its checksum were uploaded to `clipio-updates`. Before the appcast was replaced, the public bytes matched and passed Ed25519 verification against the key embedded in the shipped 2.9.3 bundle.
- The public appcast (exact feed URL, no query) lists build 76 / 2.9.4 and matches the staged feed byte for byte on the first check. The build-75 feed is kept at `build/Release-2.9.4-76/previous-appcast.xml`.
- Still open: an in-app 2.9.3 → 2.9.4 update on the owner's Mac.
