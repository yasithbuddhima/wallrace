# Wallrace Data safety and App content worksheet

Scope is the Android app v1.2.0 (version code 3) and package dev.wallrace.game. Compare these draft answers with the final signed bundle and the exact prompts in Play Console before submitting.

## Data flow

| Data | What Wallrace does with it |
| --- | --- |
| Offline game state, actions, bot choice, and analysis | Processes these on the device. The current match and move history are in memory. |
| Actions in a Wi-Fi match | Sends moves and wall placements to the invited opponent over a direct LAN connection. Each device keeps the match state and action history in memory, including for post-match analysis. |
| Local IP addresses, port, and room code | Uses the network addresses for routing. The invite includes the host’s local IP, port, and single-session room code. The host uses the code to admit the guest. Players can choose to copy the invite to the device clipboard. |
| Saved replays | Stores moves, match type, outcome, and save time on the device when the player saves a replay. The Replays screen can delete it. The app does not send the saved replay off-device. |
| Support email | Outside the app. The publisher receives whatever the player chooses to send by email. The retention period and contact go in the privacy policy. |

The Android app uses [WebSocket transport](../../lib/lan_host_native.dart), [in-memory match history](../../lib/main.dart), and [structured move messages](../../lib/lobby.dart). Its [manifest](../../android/app/src/main/AndroidManifest.xml) requests network access. The build has no account, ads, billing, analytics, or app-level crash-reporting integration.

## Draft Data safety responses

| Play Console prompt | Suggested response for this build |
| --- | --- |
| Does the app collect or share covered types of user data? | **Yes, for collection.** Google defines collection to include covered information sent off-device. Gameplay actions cross devices in Wi-Fi games. |
| Which type covers Wi-Fi gameplay actions? | **App activity → Other actions.** Google lists gameplay under this type. |
| Required or optional? | **Optional.** Wi-Fi multiplayer is opt-in and the other modes remain playable offline. |
| Purpose | **App functionality.** Game actions keep the two boards synchronized. |
| Is gameplay data processed ephemerally? | **No.** The app retains the moves in memory beyond processing each move so players can review the match afterward. |
| Is it shared? | **No under the user-initiated transfer exception.** The two players explicitly host or join and reasonably expect their moves to reach the opponent. The privacy policy still describes the transfer. |
| Is all collected data encrypted in transit? | **No.** Local games use plain WebSockets. |
| Can users create accounts? | Select the option for an app without account creation. The account-deletion link applies to apps with account creation. |
| Is there a data deletion request mechanism? | **No dedicated workflow in the current app.** Starting a new match clears unsaved history. The Replays screen can delete saved copies. Confirm the Console response against the support process you actually implement, and claim a fixed automatic deletion window only if it is enforced. |

Record the local IP behavior when reviewing the form. Google classifies IP information by how it is used. Wallrace uses the address to reach a device for the current session, without deriving location or building an identifier profile. The random room code identifies one match. Confirm the IP classification against the final Console form and the final app’s actual behavior.

[Google Play Data safety definitions, exceptions, and IP guidance](https://support.google.com/googleplay/android-developer/answer/10787469) · [Account deletion requirements](https://support.google.com/googleplay/android-developer/answer/13327111)

## Other App content sections

| Section | Draft response |
| --- | --- |
| App access | All features are available without signing in. A second device on the same network is needed to review Wi-Fi multiplayer. Use the instructions below if Play Console requests reviewer notes. |
| Ads | No ads in this release. |
| Purchases | The app has no in-app purchases, subscriptions, or paid random items. Play Store pricing is a separate publisher choice. |
| Content rating | Abstract board gameplay with colored orbs and walls. People can play on the same device or across a local network. They exchange game actions and use manually shared room invites. The game has no in-app chat, profiles, or player-uploaded content. Answer the questionnaire’s multiplayer and interaction prompts according to their wording and use the rating Play assigns. |
| Target audience | Publisher decision. Select the actual intended age groups. If any selected group includes children, review the applicable Families requirements before submitting. |
| Privacy policy | Publish and enter {{PRIVACY_POLICY_URL}}. Add the policy link or text within the Android app. |

[Prepare your app for review](https://support.google.com/googleplay/android-developer/answer/9859455) · [Google Play User Data policy](https://support.google.com/googleplay/android-developer/answer/10144311)

## Reviewer instructions

Open Wallrace and choose **Local duel**, **Offline bot**, or **Center Rush**. A solo reviewer can play a complete match against a bot and open **Analyze match** afterward.

For Wi-Fi multiplayer, install Wallrace on two devices and connect them to the same Wi-Fi network or phone hotspot. Choose **Multiplayer → Host game** on the first device. On the second device, open **Multiplayer**, enter the full invite code displayed by the host, and choose **Join**. The host plays Jade and moves first. The **Play a bot** button in the multiplayer lobby starts an offline match.
