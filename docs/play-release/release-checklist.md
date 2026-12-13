# Wallrace public release checklist

Android 1.2.0 · version code 3 · dev.wallrace.game

## Release documents

| Document | Use |
| --- | --- |
| [Store listing](store-listing.md) | App name, short and full descriptions, category, and release notes |
| [Privacy policy](privacy-policy.html) | Fill in the publisher details, then host this page at the public policy URL |
| [Data safety and App content worksheet](data-safety.md) | Draft Console declarations and reviewer instructions |

The current APK is a debug-signed sideload build. The APK targets API 36 and passed native-library and ZIP alignment checks for 16 KB pages. The automated tests include LAN rematches, Blitz timeouts, bot takeover, puzzle solutions, local replay storage, and keyboard controls. Two-phone testing and checks on the final Play bundle remain open. [Target API requirement](https://support.google.com/googleplay/android-developer/answer/11926878) · [16 KB verification](https://developer.android.com/guide/practices/page-sizes)

## Publisher details and privacy policy

- [ ] Confirm the publisher name that will appear on Google Play, the monitored support email, and the policy’s effective date.
- [ ] Set a support-email retention period that matches the publisher’s actual practice. Replace every placeholder in the privacy policy before publishing it.
- [ ] Host the policy at a public URL accessible without sign-in or geographic restrictions. Enter the URL in Play Console and add a privacy policy link or the policy text within the Android app.
- [ ] Confirm the final package name, store pricing, countries or regions, and intended age groups in Play Console.

[Google Play User Data policy](https://support.google.com/googleplay/android-developer/answer/10144311) · [Create and set up your app](https://support.google.com/googleplay/android-developer/answer/9859152)

## Listing assets

- [ ] Export a 512 × 512 Play Store icon using Wallrace’s launcher design.
- [ ] Prepare a 1024 × 500 feature graphic in JPEG or 24-bit PNG.
- [ ] Capture at least two phone screenshots from the Android app. Show a duel in progress and a distinct feature such as Wi-Fi multiplayer, Center Rush, or match analysis. Avoid displaying a live invite code or local IP in a public screenshot.
- [ ] Paste the listing copy and release notes. Review the derived content rating and the Data safety preview before submitting.

[Google Play preview asset specifications](https://support.google.com/googleplay/android-developer/answer/9866151) · [Prepare your app for review](https://support.google.com/googleplay/android-developer/answer/9859455)

## Signed Android App Bundle

- [ ] Configure release signing with the publisher’s Play upload key. Keep its keystore and passwords outside version control.
- [ ] Build the release Android App Bundle. If version code 3 is already used in Play Console, increment it before building.
- [ ] Verify the bundle signature and check that bundletool reports PAGE_ALIGNMENT_16K. Use a Play-generated install for device testing.
- [ ] Upload the signed bundle to a testing track and confirm Play App Signing and the pre-launch report in Play Console.

[Android signing guide](https://developer.android.com/studio/publish/app-signing) · [Play App Signing](https://support.google.com/googleplay/android-developer/answer/9842756) · [Prepare and roll out a release](https://support.google.com/googleplay/android-developer/answer/9859348)

## Test and submit

| Test | Expected result |
| --- | --- |
| Offline play on Android | Local duel, offline bot, and four-player Center Rush start and respond without internet access. A completed match opens analysis. |
| Two phones on the same Wi-Fi | The guest joins using the invite code. Moves and walls appear on both boards and the winner agrees on both devices. |
| Two phones on a phone hotspot | The guest joins the host’s invite and can finish a match. |
| Failed invite and disconnection | An invalid or unreachable invite shows a useful message. The lobby offers **Play a bot** and can start a new session. |
| Rematch and bot takeover | A rematch swaps the first player. A bot can take over a disconnected opponent’s seat without resetting the board. |
| Puzzles, Blitz, and replays | A solved puzzle advances, a Blitz timeout ends the duel, and a saved replay is available after restarting the app. |
| Store installation and small-screen layout | A Play-generated install starts successfully. The move and wall controls are usable on a narrow phone. |

- [ ] Record the build version, device models, Android versions, network setup, result, and issue details for each test.
- [ ] If the publisher uses a personal developer account created after November 13, 2023, run a closed test with at least 12 testers opted in continuously for 14 days, then apply for production access.
- [ ] Complete the listing, privacy policy, Data safety, content rating, and applicable App content declarations. Review the release and submit it for production review once the account and app are eligible.

[Optional Play Games on PC testing](https://developer.android.com/games/playgames/development-test) · [Testing requirements for new personal developer accounts](https://support.google.com/googleplay/android-developer/answer/14151465) · [Play Console release process](https://support.google.com/googleplay/android-developer/answer/9859348)
