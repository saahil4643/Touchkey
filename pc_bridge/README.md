# TouchKey PC Bridge (for scrcpy)

## Why a PC-side bridge is needed
`scrcpy` mirrors your Android screen and forwards standard text/clicks to the focused window, but it does **not** forward arbitrary laptop keyboard & mouse events to a background Android keymapper service.

`touchkey_bridge.py` captures laptop keyboard and mouse button events using `pynput` and forwards them over an `adb forward` TCP tunnel (`127.0.0.1:27185`) directly to `TouchKey`'s `KeyboardInputService` on the phone.

## Setup
1. Connect your Android phone via USB (with USB Debugging enabled) and verify `adb devices`.
2. Launch `scrcpy` in one terminal:
   ```bash
   scrcpy
   ```
3. On your phone, open **TouchKey**, grant **Accessibility Service** and **Floating Overlay** permissions, set **Settings -> Input Source** to `scrcpy PC` (or `Both`), and tap **Start Controller**.
4. In a second terminal on your laptop:
   ```bash
   cd pc_bridge
   pip install -r requirements.txt
   python touchkey_bridge.py
   ```

## Useful Commands
- Test connectivity with the phone service:
  ```bash
  python touchkey_bridge.py --test-ping
  ```
- Pause/resume forwarding while keeping `scrcpy` open: press `F12` (or `--pause-key F10`).
- Use custom key aliases:
  ```bash
  python touchkey_bridge.py --config custom_aliases.json
  ```
