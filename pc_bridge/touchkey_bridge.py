#!/usr/bin/env python3
"""
TouchKey PC Bridge for scrcpy
Captures laptop keyboard and mouse button events and forwards them over ADB
to TouchKey's KeyboardInputService (127.0.0.1:27185 on the Android device).
"""

import argparse
import json
import socket
import subprocess
import sys
import threading
import time
from typing import Dict, Optional, Set

try:
    from pynput import keyboard, mouse
except ImportError:
    print("Missing dependency: pynput. Install with: pip install -r requirements.txt")
    sys.exit(1)

DEFAULT_PORT = 27185

DEFAULT_KEY_ALIASES: Dict[str, str] = {
    "Key.space": "SPACE",
    "Key.shift": "SHIFT",
    "Key.shift_l": "SHIFT",
    "Key.shift_r": "SHIFT",
    "Key.ctrl": "CTRL",
    "Key.ctrl_l": "CTRL",
    "Key.ctrl_r": "CTRL",
    "Key.alt": "ALT",
    "Key.alt_l": "ALT",
    "Key.alt_r": "ALT",
    "Key.tab": "TAB",
    "Key.enter": "ENTER",
    "Key.esc": "ESC",
    "Key.up": "UP",
    "Key.down": "DOWN",
    "Key.left": "LEFT",
    "Key.right": "RIGHT",
}


def check_adb_device(serial: Optional[str] = None) -> str:
    cmd = ["adb", "devices"]
    try:
        out = subprocess.check_output(cmd, text=True, stderr=subprocess.STDOUT)
    except FileNotFoundError:
        raise RuntimeError("adb not found in PATH. Install Android Platform Tools.")
    except subprocess.CalledProcessError as exc:
        raise RuntimeError(f"adb devices failed: {exc.output}")

    devices = []
    for line in out.splitlines()[1:]:
        parts = line.strip().split()
        if len(parts) >= 2 and parts[1] == "device":
            devices.append(parts[0])

    if not devices:
        raise RuntimeError(
            "No authorized ADB device found. Enable USB debugging and accept the RSA prompt."
        )
    if serial:
        if serial not in devices:
            raise RuntimeError(f"Requested device '{serial}' not found. Connected: {devices}")
        return serial
    return devices[0]


def setup_adb_forward(port: int, serial: Optional[str] = None) -> None:
    base = ["adb"]
    if serial:
        base.extend(["-s", serial])
    cmd = base + ["forward", f"tcp:{port}", f"tcp:{port}"]
    subprocess.check_call(cmd)


class TouchKeyClient:
    def __init__(self, host: str, port: int) -> None:
        self.host = host
        self.port = port
        self._sock: Optional[socket.socket] = None
        self._lock = threading.Lock()

    def connect(self) -> None:
        sock = socket.create_connection((self.host, self.port), timeout=5.0)
        sock.settimeout(None)
        self._sock = sock
        # Read optional hello banner
        sock.settimeout(0.5)
        try:
            hello = sock.recv(1024).decode("utf-8", errors="ignore").strip()
            if hello:
                print(f"[TouchKey] Device says: {hello}")
        except socket.timeout:
            pass
        finally:
            sock.settimeout(None)

    def send(self, payload: dict) -> None:
        line = json.dumps(payload) + "\n"
        with self._lock:
            if self._sock is None:
                raise ConnectionError("Not connected to TouchKey on device.")
            self._sock.sendall(line.encode("utf-8"))

    def ping(self) -> str:
        self.send({"type": "ping"})
        if self._sock is None:
            return ""
        self._sock.settimeout(2.0)
        try:
            return self._sock.recv(1024).decode("utf-8", errors="ignore").strip()
        finally:
            self._sock.settimeout(None)

    def close(self) -> None:
        with self._lock:
            if self._sock is not None:
                try:
                    self._sock.close()
                except OSError:
                    pass
                self._sock = None


def normalize_key(key, aliases: Dict[str, str]) -> Optional[str]:
    if hasattr(key, "char") and key.char is not None:
        ch = key.char.upper()
        if ch == " ":
            return "SPACE"
        return aliases.get(ch, ch)
    key_str = str(key)
    if key_str in aliases:
        return aliases[key_str]
    if key_str.startswith("Key."):
        return key_str[4:].upper()
    return None


def main() -> int:
    parser = argparse.ArgumentParser(description="TouchKey scrcpy PC input bridge")
    parser.add_argument("--port", type=int, default=DEFAULT_PORT, help="ADB forwarded TCP port")
    parser.add_argument("--serial", type=str, default=None, help="ADB device serial")
    parser.add_argument("--config", type=str, default=None, help="Optional JSON key alias file")
    parser.add_argument("--pause-key", type=str, default="F12", help="Toggle input forwarding")
    parser.add_argument("--test-ping", action="store_true", help="Ping device and exit")
    args = parser.parse_args()

    aliases = dict(DEFAULT_KEY_ALIASES)
    if args.config:
        with open(args.config, "r", encoding="utf-8") as f:
            user_map = json.load(f)
            if isinstance(user_map, dict):
                aliases.update({str(k): str(v).upper() for k, v in user_map.items()})

    try:
        serial = check_adb_device(args.serial)
        print(f"[ADB] Connected device: {serial}")
        setup_adb_forward(args.port, serial)
        print(f"[ADB] Port forwarded: tcp:{args.port} -> device tcp:{args.port}")
    except Exception as exc:
        print(f"[Error] {exc}")
        return 1

    client = TouchKeyClient("127.0.0.1", args.port)
    try:
        client.connect()
    except Exception as exc:
        print(
            f"[Error] Could not connect to TouchKey on 127.0.0.1:{args.port}: {exc}\n"
            "Make sure TouchKey is running on the phone and 'Start Controller' is active\n"
            "with Input Source set to 'scrcpy PC' or 'Both'."
        )
        return 1

    if args.test_ping:
        print(f"[Ping] {client.ping()}")
        client.close()
        return 0

    forwarding_enabled = True
    pressed_keys: Set[str] = set()
    modifiers = {"shift": False, "ctrl": False, "alt": False}

    print(
        f"[TouchKey] Forwarding active! Press {args.pause_key} to pause/resume, Ctrl+C in terminal to quit."
    )

    def on_key_press(key):
        nonlocal forwarding_enabled
        code = normalize_key(key, aliases)
        if not code:
            return
        if code == args.pause_key.upper():
            forwarding_enabled = not forwarding_enabled
            state = "RESUMED" if forwarding_enabled else "PAUSED"
            print(f"[TouchKey] Forwarding {state}")
            return
        if code == "SHIFT":
            modifiers["shift"] = True
        elif code == "CTRL":
            modifiers["ctrl"] = True
        elif code == "ALT":
            modifiers["alt"] = True

        if not forwarding_enabled or code in pressed_keys:
            return
        pressed_keys.add(code)
        try:
            client.send(
                {
                    "type": "key",
                    "code": code,
                    "action": "down",
                    "shift": modifiers["shift"],
                    "ctrl": modifiers["ctrl"],
                    "alt": modifiers["alt"],
                }
            )
        except Exception as exc:
            print(f"[Connection lost] {exc}")

    def on_key_release(key):
        code = normalize_key(key, aliases)
        if not code:
            return
        if code == "SHIFT":
            modifiers["shift"] = False
        elif code == "CTRL":
            modifiers["ctrl"] = False
        elif code == "ALT":
            modifiers["alt"] = False

        if code in pressed_keys:
            pressed_keys.discard(code)
            if forwarding_enabled:
                try:
                    client.send({"type": "key", "code": code, "action": "up"})
                except Exception:
                    pass

    def on_click(x, y, button, pressed):
        if not forwarding_enabled:
            return
        btn_map = {
            mouse.Button.left: "MOUSE_LEFT",
            mouse.Button.right: "MOUSE_RIGHT",
            mouse.Button.middle: "MOUSE_MIDDLE",
        }
        name = btn_map.get(button)
        if not name:
            return
        try:
            client.send(
                {
                    "type": "mouse",
                    "button": name,
                    "action": "down" if pressed else "up",
                }
            )
        except Exception as exc:
            print(f"[Connection lost] {exc}")

    kb_listener = keyboard.Listener(on_press=on_key_press, on_release=on_key_release)
    ms_listener = mouse.Listener(on_click=on_click)
    kb_listener.start()
    ms_listener.start()

    try:
        while kb_listener.is_alive() and ms_listener.is_alive():
            time.sleep(0.25)
    except KeyboardInterrupt:
        print("\n[TouchKey] Stopping bridge...")
    finally:
        kb_listener.stop()
        ms_listener.stop()
        client.close()
    return 0


if __name__ == "__main__":
    sys.exit(main())
