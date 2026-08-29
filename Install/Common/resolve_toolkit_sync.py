#!/usr/bin/env python3
"""Resolve Scripting Toolkit machine sync.

Pull-only: GitHub -> local clone -> Resolve Scripts/LUT directories.
Existing non-toolkit files are preserved. Toolkit-managed files are tracked
in a manifest so removed toolkit files can be retired safely.
"""
from __future__ import annotations
import json, os, shutil, subprocess, sys, time
from pathlib import Path

REPO_SSH = "git@github.com:vedhas-k/resolve-scripting-toolkit.git"
BRANCH = "main"

if os.name == "nt":
    PROGRAMDATA = Path(os.environ.get("PROGRAMDATA", r"C:\ProgramData"))
    BASE = PROGRAMDATA / "Resolve Scripting Toolkit"
    SCRIPTS_DEST = PROGRAMDATA / r"Blackmagic Design\DaVinci Resolve\Fusion\Scripts"
    LUT_DEST = PROGRAMDATA / r"Blackmagic Design\DaVinci Resolve\Support\LUT"
    GIT = shutil.which("git") or r"C:\Program Files\Git\cmd\git.exe"
else:
    BASE = Path("/Library/Application Support/Resolve Scripting Toolkit")
    SCRIPTS_DEST = Path("/Library/Application Support/Blackmagic Design/DaVinci Resolve/Fusion/Scripts")
    LUT_DEST = Path("/Library/Application Support/Blackmagic Design/DaVinci Resolve/LUT")
    GIT = shutil.which("git") or "/usr/bin/git"

REPO = BASE / "repo"
SSH_DIR = BASE / "ssh"
KEY = SSH_DIR / "id_ed25519"
KNOWN_HOSTS = SSH_DIR / "known_hosts"
STATE = BASE / "state"
MANIFEST = STATE / "manifest.json"
BACKUPS = STATE / "backups"
LOG = STATE / "sync.log"


def log(msg: str) -> None:
    STATE.mkdir(parents=True, exist_ok=True)
    line = time.strftime("%Y-%m-%d %H:%M:%S ") + msg
    try:
        with LOG.open("a", encoding="utf-8") as f:
            f.write(line + "\n")
    except Exception:
        pass
    print(line, flush=True)


def run(args, check=True):
    env = os.environ.copy()
    if KEY.exists() and KNOWN_HOSTS.exists():
        env["GIT_SSH_COMMAND"] = (
            f'ssh -i "{KEY}" -o IdentitiesOnly=yes '
            f'-o StrictHostKeyChecking=yes -o UserKnownHostsFile="{KNOWN_HOSTS}"'
        )
    return subprocess.run(args, text=True, capture_output=True, env=env, check=check)


def ensure_repo() -> None:
    BASE.mkdir(parents=True, exist_ok=True)
    SSH_DIR.mkdir(parents=True, exist_ok=True)
    STATE.mkdir(parents=True, exist_ok=True)
    if not Path(GIT).exists():
        raise RuntimeError(f"Git not found: {GIT}")
    if not KEY.exists():
        raise RuntimeError(f"SSH key missing: {KEY}")
    if not KNOWN_HOSTS.exists():
        raise RuntimeError(f"known_hosts missing: {KNOWN_HOSTS}")

    if not (REPO / ".git").exists():
        log("Cloning repository.")
        r = run([GIT, "clone", "--branch", BRANCH, "--single-branch", REPO_SSH, str(REPO)], check=False)
        if r.returncode:
            raise RuntimeError("Git clone failed: " + (r.stderr or r.stdout).strip())
        return

    r = run([GIT, "-C", str(REPO), "fetch", "origin", BRANCH], check=False)
    if r.returncode:
        raise RuntimeError("Git fetch failed: " + (r.stderr or r.stdout).strip())
    r = run([GIT, "-C", str(REPO), "reset", "--hard", f"origin/{BRANCH}"], check=False)
    if r.returncode:
        raise RuntimeError("Git reset failed: " + (r.stderr or r.stdout).strip())
    run([GIT, "-C", str(REPO), "clean", "-fd"], check=False)


def load_manifest() -> set[str]:
    try:
        return set(json.loads(MANIFEST.read_text(encoding="utf-8"))) if MANIFEST.exists() else set()
    except Exception:
        return set()


def save_manifest(paths: set[str]) -> None:
    STATE.mkdir(parents=True, exist_ok=True)
    MANIFEST.write_text(json.dumps(sorted(paths), indent=2), encoding="utf-8")


def backup_existing(path: Path, relative: str) -> None:
    if not path.exists() or not path.is_file():
        return
    backup = BACKUPS / relative
    backup.parent.mkdir(parents=True, exist_ok=True)
    if not backup.exists():
        shutil.copy2(path, backup)


def deploy_tree(src_root: Path, dest_root: Path, prefix: str, new: set[str], old: set[str]) -> None:
    if not src_root.exists():
        return
    for src in src_root.rglob("*"):
        if not src.is_file():
            continue
        rel = src.relative_to(src_root)
        key = f"{prefix}/{rel.as_posix()}"
        dest = dest_root / rel
        dest.parent.mkdir(parents=True, exist_ok=True)
        if dest.exists() and key not in old:
            backup_existing(dest, key)
        shutil.copy2(src, dest)
        new.add(key)


def remove_retired(old: set[str], new: set[str]) -> None:
    for key in sorted(old - new):
        try:
            prefix, rel = key.split("/", 1)
            root = SCRIPTS_DEST if prefix == "Scripts" else LUT_DEST
            path = root / Path(rel)
            if path.exists() and path.is_file():
                path.unlink()
                log(f"Removed retired toolkit file: {path}")
        except Exception as exc:
            log(f"Could not retire {key}: {exc}")


def deploy() -> None:
    old = load_manifest()
    new: set[str] = set()
    for category in ("Utility", "Edit", "Color", "Deliver", "Fusion"):
        deploy_tree(REPO / "Scripts" / category, SCRIPTS_DEST / category,
                    f"Scripts/{category}", new, old)
    deploy_tree(REPO / "LUT", LUT_DEST, "LUT", new, old)
    remove_retired(old, new)
    save_manifest(new)


def sync_once() -> int:
    try:
        ensure_repo()
        deploy()
        log("SYNC OK")
        return 0
    except Exception as exc:
        log(f"SYNC FAILED: {exc}")
        return 1


if __name__ == "__main__":
    sys.exit(sync_once())
