# TouchKey — Android Gaming Keymapper

**TouchKey** is a lightweight Flutter + Kotlin Android gaming controller that maps physical keyboard (Bluetooth / USB OTG) and laptop keyboard/mouse (`scrcpy` + Python PC bridge) inputs to on-screen touch gestures on Android 9 (API 28) and newer without root.

## Features
- **In-Game Floating Overlay (`FloatingOverlayService`)**:
  - Draggable control hub (`ON/PAUSED`, `HUD`, `MAP`, `+ BTN`, `✕`).
  - **Green Edit / Manual Mapping Mode (`MAP`)**: Tap `+ BTN` while a game is open to spawn a new unmapped `?` button, drag it onto any game control, and tap it to assign a keyboard key or mouse button.
  - Full-screen coordinate alignment (`FLAG_LAYOUT_IN_SCREEN | FLAG_LAYOUT_NO_LIMITS`) and automatic rotation handling.
- **Accessibility Touch Engine (`TouchKeyAccessibilityService`)**:
  - Single-touch `tap`, `longPress`, `swipe`, and API 26+ continuation-based `hold` gestures via `AccessibilityService.dispatchGesture`.
  - Hardware `onKeyEvent` capture (`flagRequestFilterKeyEvents`) with key-repeat suppression.
- **Game Profiles & Settings**:
  - Pre-configured **Free Fire** default profile (`W`, `A`, `S`, `D`, `SPACE`, `R`, `F`, `MOUSE_LEFT`, `MOUSE_RIGHT`), customizable profiles, and persistent `SharedPreferences` storage.
- **scrcpy PC Bridge (`pc_bridge/touchkey_bridge.py`)**:
  - Lightweight Python companion forwarding laptop keyboard & mouse events over `adb forward tcp:27185 tcp:27185`.

## Platform Limitations (Stock Android 9+, Non-Root)
- `AccessibilityService.dispatchGesture` cancels any in-progress gesture when another gesture starts, so simultaneous multi-touch is not supported without root.
- Android reserves system/IME shortcuts and does not allow background apps to intercept every hardware key in every third-party app.

## Local Build & Test
```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
```

## scrcpy PC Bridge Setup
```bash
# Terminal 1
scrcpy

# Terminal 2
cd pc_bridge
pip install -r requirements.txt
python touchkey_bridge.py
```

## GitHub Actions CI & Automatic Releases
- **CI (`.github/workflows/ci.yml`)**: Runs `flutter analyze`, `flutter test`, and `flutter build apk --debug` on every push/PR to `main`.
- **Automatic Release (`.github/workflows/release.yml`)**: Pushing a version tag (e.g. `v1.0.0`) automatically runs tests, builds the release APK, packages `pc_bridge`, and publishes a GitHub Release with downloadable assets:
  ```bash
  git tag v1.0.0
  git push origin v1.0.0
  ```
