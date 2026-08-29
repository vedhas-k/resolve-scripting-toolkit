#!/usr/bin/env python3
"""Sync the Resolve toolkit at startup and whenever Resolve closes."""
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
    for pattern in (
        "DaVinci Resolve.app/Contents/MacOS/Resolve",
        "/Contents/MacOS/Resolve",
    ):
        r = subprocess.run(["pgrep", "-f", pattern],
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        if r.returncode == 0:
            return True
    r = subprocess.run(["pgrep", "-x", "Resolve"],
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return r.returncode == 0

def sync() -> None:
    subprocess.run([sys.executable, str(SYNC)],
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

def main() -> None:
    sync()
    previous = resolve_running()
    while True:
        current = resolve_running()
        if previous and not current:
            sync()
        previous = current
        time.sleep(2 if current else 5)

if __name__ == "__main__":
    main()
