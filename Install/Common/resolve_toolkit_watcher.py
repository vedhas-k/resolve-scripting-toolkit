#!/usr/bin/env python3
"""Run an initial sync and sync again whenever DaVinci Resolve closes."""
from __future__ import annotations
import os, subprocess, sys, time
from pathlib import Path

HERE = Path(__file__).resolve().parent
SYNC = HERE / "resolve_toolkit_sync.py"


def resolve_running() -> bool:
    if os.name == "nt":
        r = subprocess.run(
            ["powershell.exe", "-NoProfile", "-NonInteractive", "-Command",
             "if (Get-Process -Name 'Resolve' -ErrorAction SilentlyContinue) { exit 0 } else { exit 1 }"],
            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL
        )
        return r.returncode == 0
    r = subprocess.run(
        ["pgrep", "-f", "/DaVinci Resolve.app/Contents/MacOS/Resolve"],
        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL
    )
    return r.returncode == 0


def sync() -> None:
    subprocess.run([sys.executable, str(SYNC)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def main() -> None:
    sync()
    was_running = resolve_running()
    while True:
        running = resolve_running()
        if was_running and not running:
            sync()
        was_running = running
        time.sleep(2 if running else 5)


if __name__ == "__main__":
    main()
