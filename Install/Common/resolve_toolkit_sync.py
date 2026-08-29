#!/usr/bin/env python3
"""Pull GitHub -> local toolkit -> managed Resolve Script/LUT folders.

Only Scripts/* and LUT/01_TRANSFORMS/* are managed. Everything else in the
Resolve LUT folder is untouched. Existing managed files are backed up once.
"""
from __future__ import annotations
import json, os, shutil, subprocess, sys, time
from pathlib import Path

REPO_SSH = "git@github.com:vedhas-k/resolve-scripting-toolkit.git"
BRANCH = "main"

if os.name == "nt":
    BASE = Path(os.environ.get("PROGRAMDATA", r"C:\ProgramData")) / "Resolve Scripting Toolkit"
    SCRIPTS_DEST = Path(os.environ.get("PROGRAMDATA", r"C:\ProgramData")) / r"Blackmagic Design\DaVinci Resolve\Fusion\Scripts"
    LUT_DEST = Path(os.environ.get("PROGRAMDATA", r"C:\ProgramData")) / r"Blackmagic Design\DaVinci Resolve\LUT\01_TRANSFORMS"
    GIT = shutil.which("git") or r"C:\Program Files\Git\cmd\git.exe"
else:
    BASE = Path("/Library/Application Support/Resolve Scripting Toolkit")
    SCRIPTS_DEST = Path("/Library/Application Support/Blackmagic Design/DaVinci Resolve/Fusion/Scripts")
    LUT_DEST = Path("/Library/Application Support/Blackmagic Design/DaVinci Resolve/LUT/01_TRANSFORMS")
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
    if not KEY.exists() or not KNOWN_HOSTS.exists():
        raise RuntimeError("Toolkit SSH credentials are not installed.")
    if not (REPO / ".git").exists():
        log("Cloning repository.")
        r = run([GIT, "clone", "--branch", BRANCH, "--single-branch", REPO_SSH, str(REPO)], check=False)
        if r.returncode:
            raise RuntimeError("Git clone failed: " + (r.stderr or r.stdout).strip())
    else:
        for args, label in [
            ([GIT, "-C", str(REPO), "fetch", "origin", BRANCH], "Git fetch"),
            ([GIT, "-C", str(REPO), "reset", "--hard", f"origin/{BRANCH}"], "Git reset"),
            ([GIT, "-C", str(REPO), "clean", "-fd"], "Git clean"),
        ]:
            r = run(args, check=False)
            if r.returncode:
                raise RuntimeError(f"{label} failed: " + (r.stderr or r.stdout).strip())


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
        prefix, rel = key.split("/", 1)
        root = SCRIPTS_DEST if prefix == "Scripts" else LUT_DEST
        path = root / Path(rel)
        try:
            if path.is_file():
                path.unlink()
                log(f"Removed retired toolkit file: {path}")
        except Exception as exc:
            log(f"Could not retire {key}: {exc}")


def deploy() -> None:
    old = load_manifest()
    new: set[str] = set()
    for category in ("Utility", "Edit", "Color", "Deliver", "Fusion"):
        deploy_tree(REPO / "Scripts" / category, SCRIPTS_DEST / category, f"Scripts/{category}", new, old)
    deploy_tree(REPO / "LUT" / "01_TRANSFORMS", LUT_DEST, "LUT/01_TRANSFORMS", new, old)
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
