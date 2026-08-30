#!/usr/bin/env python3
"""Pull and deploy Resolve Scripting Toolkit content safely."""

from __future__ import annotations

import argparse
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
from datetime import datetime, timezone
from pathlib import Path


def log(state_dir: Path, message: str) -> None:
    state_dir.mkdir(parents=True, exist_ok=True)
    stamp = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    line = f"{stamp} {message}"
    print(line, flush=True)
    with (state_dir / "sync.log").open("a", encoding="utf-8") as handle:
        handle.write(line + "\n")


def run(command: list[str], cwd: Path) -> None:
    subprocess.run(command, cwd=cwd, check=True, text=True)


def update_checkout(repo: Path) -> None:
    run(["git", "fetch", "--prune", "origin", "main"], repo)
    run(["git", "reset", "--hard", "origin/main"], repo)
    run(["git", "clean", "-ffd"], repo)


def copy_file(source: Path, destination: Path) -> None:
    destination.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=destination.parent, delete=False) as handle:
        temporary = Path(handle.name)
    try:
        shutil.copy2(source, temporary)
        os.replace(temporary, destination)
    finally:
        temporary.unlink(missing_ok=True)


def load_manifest(path: Path) -> set[str]:
    if not path.exists():
        return set()
    return set(json.loads(path.read_text(encoding="utf-8")).get("files", []))


def save_manifest(path: Path, managed: set[str]) -> None:
    path.write_text(json.dumps({"files": sorted(managed)}, indent=2) + "\n", encoding="utf-8")


def deploy_tree(source_root: Path, destination_root: Path, prefix: str, previous: set[str],
                current: set[str], backup_root: Path) -> None:
    if not source_root.exists():
        return
    for source in sorted(path for path in source_root.rglob("*") if path.is_file()):
        relative = source.relative_to(source_root)
        key = f"{prefix}/{relative.as_posix()}"
        destination = destination_root / relative
        if destination.exists() and key not in previous:
            backup = backup_root / key
            backup.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(destination, backup)
        copy_file(source, destination)
        current.add(key)


def destination_for(key: str, scripts_root: Path, luts_root: Path) -> Path:
    category, relative = key.split("/", 1)
    if category == "scripts":
        return scripts_root / relative
    if category == "luts":
        return luts_root / relative
    raise ValueError(f"Unknown manifest category: {category}")


def remove_empty_parents(path: Path, stop_at: Path) -> None:
    parent = path.parent
    while parent != stop_at and parent.exists():
        try:
            parent.rmdir()
        except OSError:
            return
        parent = parent.parent


def sync(arguments: argparse.Namespace) -> None:
    repo = Path(arguments.repo)
    state_dir = Path(arguments.state_dir)
    scripts_root = Path(arguments.scripts_root)
    luts_root = Path(arguments.luts_root)
    manifest_path = state_dir / "managed-files.json"
    previous = load_manifest(manifest_path)

    update_checkout(repo)
    backup_root = state_dir / "backups" / datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    current: set[str] = set()
    deploy_tree(repo / "Scripts", scripts_root, "scripts", previous, current, backup_root)
    deploy_tree(repo / "LUT" / "01_TRANSFORMS", luts_root / "01_TRANSFORMS",
                "luts/01_TRANSFORMS", previous, current, backup_root)

    for key in previous - current:
        destination = destination_for(key, scripts_root, luts_root)
        if destination.exists():
            destination.unlink()
            remove_empty_parents(destination, scripts_root if key.startswith("scripts/") else luts_root)

    save_manifest(manifest_path, current)
    log(state_dir, f"SYNC OK ({len(current)} managed files)")


def resolve_is_running(process_name: str) -> bool:
    if os.name == "nt":
        completed = subprocess.run(
            ["tasklist", "/FI", f"IMAGENAME eq {process_name}", "/NH"],
            capture_output=True, text=True, check=False,
        )
        return process_name.lower() in completed.stdout.lower()
    return subprocess.run(
        ["pgrep", "-x", process_name], capture_output=True, text=True, check=False
    ).returncode == 0


def watch(arguments: argparse.Namespace) -> None:
    state_dir = Path(arguments.state_dir)
    try:
        sync(arguments)
    except Exception as error:
        log(state_dir, f"SYNC FAILED: {error}")

    was_running = resolve_is_running(arguments.resolve_process)
    log(state_dir, f"WATCHING {arguments.resolve_process}")
    while True:
        time.sleep(arguments.interval)
        is_running = resolve_is_running(arguments.resolve_process)
        if was_running and not is_running:
            try:
                sync(arguments)
            except Exception as error:
                log(state_dir, f"SYNC FAILED: {error}")
        was_running = is_running


def parse_arguments() -> argparse.Namespace:
    parser = argparse.ArgumentParser()
    parser.add_argument("action", choices=("sync", "watch"))
    parser.add_argument("--repo", required=True)
    parser.add_argument("--scripts-root", required=True)
    parser.add_argument("--luts-root", required=True)
    parser.add_argument("--state-dir", required=True)
    parser.add_argument("--resolve-process", required=True)
    parser.add_argument("--interval", type=int, default=5)
    return parser.parse_args()


def main() -> int:
    arguments = parse_arguments()
    if arguments.action == "sync":
        sync(arguments)
    else:
        watch(arguments)
    return 0


if __name__ == "__main__":
    sys.exit(main())
