#!/usr/bin/env python3
"""Native messaging host that streams ~/.cache/quickshell/firefox-theme.json to Firefox."""

from __future__ import annotations

import json
import os
import struct
import sys
import threading
import time
from pathlib import Path

THEME_FILE = Path.home() / ".cache" / "quickshell" / "firefox-theme.json"
POLL_INTERVAL = 0.25

_stdout_lock = threading.Lock()


def send_message(payload: dict) -> None:
    encoded = json.dumps(payload).encode("utf-8")
    header = struct.pack("<I", len(encoded))
    with _stdout_lock:
        sys.stdout.buffer.write(header)
        sys.stdout.buffer.write(encoded)
        sys.stdout.buffer.flush()


def read_theme() -> dict | None:
    try:
        raw = THEME_FILE.read_text(encoding="utf-8")
        data = json.loads(raw)
        if isinstance(data, dict) and isinstance(data.get("colors"), dict):
            return data
    except (OSError, json.JSONDecodeError):
        pass
    return None


def watch_loop(stop_event: threading.Event) -> None:
    last_mtime_ns: int | None = None
    last_payload: dict | None = None

    while not stop_event.is_set():
        try:
            st = os.stat(THEME_FILE)
            mtime_ns = st.st_mtime_ns
        except OSError:
            mtime_ns = None

        if mtime_ns is not None and mtime_ns != last_mtime_ns:
            last_mtime_ns = mtime_ns
            payload = read_theme()
            if payload is not None and payload != last_payload:
                last_payload = payload
                try:
                    send_message(payload)
                except OSError:
                    break

        stop_event.wait(POLL_INTERVAL)


def read_stdin_loop(stop_event: threading.Event) -> None:
    while not stop_event.is_set():
        raw_len = sys.stdin.buffer.read(4)
        if not raw_len or len(raw_len) < 4:
            stop_event.set()
            break
        msg_len = struct.unpack("<I", raw_len)[0]
        if msg_len == 0:
            continue
        raw_msg = sys.stdin.buffer.read(msg_len)
        if not raw_msg:
            stop_event.set()
            break
        try:
            msg = json.loads(raw_msg.decode("utf-8"))
        except (UnicodeDecodeError, json.JSONDecodeError):
            continue
        if isinstance(msg, dict) and msg.get("type") == "ping":
            payload = read_theme()
            if payload is not None:
                send_message(payload)


def main() -> int:
    stop_event = threading.Event()
    watcher = threading.Thread(target=watch_loop, args=(stop_event,), daemon=True)
    watcher.start()
    try:
        read_stdin_loop(stop_event)
    finally:
        stop_event.set()
        watcher.join(timeout=1.0)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
