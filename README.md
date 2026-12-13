# Wallrace

A Flutter wall-racing game with local duels, 32 deterministic offline bots, four tactical puzzles, and direct Wi-Fi multiplayer.

## Android

The Android app requires Android 7.0 (API 24) or later. With Flutter and the Android SDK installed, build an APK from the project directory.

```sh
flutter pub get
flutter build apk --release
```

Copy `build/app/outputs/flutter-apk/app-release.apk` to your phone and open it to install Wallrace. The APK uses the local debug signing key for sideloading. Android Studio or `flutter run` can launch the app on a connected device or emulator.

Local duels, bots, and Center Rush run offline.

## Web

From the project directory, run these commands with Flutter installed. This project was verified with Flutter 3.44.0.

```sh
flutter pub get
flutter run -d chrome
```

Use `flutter run -d web-server` to open the app manually in another browser. To serve an existing release build locally, run `python3 -m http.server --directory build/web 8000` and open http://localhost:8000.

## Wi-Fi multiplayer

1. Connect both Android devices to the same Wi-Fi network, or connect the guest to the host phone’s hotspot.
2. On the host, open **Multiplayer** and tap **Host game**.
3. Copy the displayed invite code. On the guest, open **Multiplayer**, enter the full code, and tap **Join**. If the host shows more than one code, use the one for the network the devices share.
4. Keep both apps open while you play. Either player can leave and host a fresh match.

The host device runs the match over the local network. Internet access and a separate computer or lobby process are unnecessary. Guest Wi-Fi that isolates devices can prevent joining. Use **Play a bot** from Multiplayer to start an offline match while waiting or after a failed connection.

The native app hosts Wi-Fi games. The web build can join when the browser allows access to the host’s local WebSocket endpoint.

## Puzzles, Blitz, and replays

- **Puzzles** gives you four fixed positions to solve in a limited number of moves. Use a hint or retry the position as needed.
- **Blitz duel** gives each player 30 seconds per turn. Enable it before a local or bot match, or select **Host a Blitz duel** when creating a Wi-Fi match. Running out of time loses the duel.
- In a completed Wi-Fi match, both players can request a **Rematch** and swap starting seats. If your opponent disconnects during a match, **Finish against bot** keeps the board and wall counts. Use the same app version on both devices for Blitz and rematches.
- Choose **Save replay** after a completed match. Open **Replays** to step through moves, see grades and engine suggestions, or delete saved matches. Replay storage is local to the app or browser.

### Keyboard controls

Focus the board, use the arrow keys to select a tile or wall intersection, and press Enter or Space to play. H selects horizontal walls, V selects vertical walls, and M or Escape returns to Move. Press Enter once to preview a selected wall and again to place it.

## Rules

- Two players start with ten walls each. Move an orb or place one wall per turn. Reach the opposite edge first.
- Jump a neighboring orb when the straight route is open. When the straight jump is blocked, take an open diagonal around it.
- Each wall blocks two tile edges. Walls cannot cross, overlap, or close any player's last route.
- Center Rush is local for four players. Each starts on a different edge with five walls. Reach the center first. Play skips anyone with no legal action.
- After the match, select **Analyze match** to see each player's average accuracy and individual move grades. Grades reflect a heuristic based on route length and wall inventory.

## Verify

```sh
flutter analyze
flutter test
flutter build web --no-web-resources-cdn
```

## Public release

See the [Play Store release checklist](docs/play-release/release-checklist.md) for the listing copy, privacy policy, and Data safety worksheet.
