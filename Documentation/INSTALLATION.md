# Installation & Synchronization

## What the installer does

Each workstation is enrolled as a machine, not as a shared GitHub user. The installer:

1. Verifies or installs Git.
2. Verifies or installs Python 3.12.
3. Generates a unique Ed25519 SSH key for the workstation.
4. Uses that key as a read-only GitHub deploy key for `vedhas-k/resolve-scripting-toolkit`.
5. Creates a machine-local repository clone.
6. Deploys toolkit scripts and LUTs to the documented system-wide Resolve locations.
7. Installs a background watcher.

## SSH security model

Every workstation gets its own private key. The private key never enters the repository and should never be copied to another workstation.

The installer prints the public key. Add it in GitHub under:

`Settings -> Deploy keys -> Add deploy key`

Use read-only access. A workstation therefore cannot push changes to the repository.

## Synchronization model

The watcher does not perform five-minute polling.

It performs:

- one sync when the machine watcher starts;
- one sync when DaVinci Resolve transitions from running to stopped.

The sync is pull-only and resets the local clone to `origin/main`. This prevents local edits to the managed clone from diverging from GitHub.

## File deployment

The repository is the source of truth, but the installer does not replace the entire Resolve Scripts or LUT directories. Instead it deploys only toolkit-managed files.

Scripts map as:

`repo/Scripts/Utility/* -> Resolve Scripts/Utility/`

`repo/Scripts/Edit/* -> Resolve Scripts/Edit/`

`repo/Scripts/Color/* -> Resolve Scripts/Color/`

`repo/Scripts/Deliver/* -> Resolve Scripts/Deliver/`

`repo/Scripts/Fusion/* -> Resolve Scripts/Fusion/`

LUTs map as:

`repo/LUT/01_TRANSFORMS/* -> Resolve LUT/01_TRANSFORMS/`

Only `LUT/01_TRANSFORMS/` is managed. Other content in the Resolve LUT directory is left untouched.

Existing files that are unrelated to the toolkit are preserved. On first collision with an existing unmanaged file, the sync runtime creates a backup in the toolkit state directory before replacing it. Toolkit-managed files are tracked in a manifest so a file deleted from GitHub can be removed from the Resolve destination without deleting unrelated user files.

## Resolve locations

macOS:

`/Library/Application Support/Blackmagic Design/DaVinci Resolve/Fusion/Scripts`

`/Library/Application Support/Blackmagic Design/DaVinci Resolve/LUT`

Windows:

`%PROGRAMDATA%\Blackmagic Design\DaVinci Resolve\Fusion\Scripts`

`%PROGRAMDATA%\Blackmagic Design\DaVinci Resolve\Support\LUT`

## Machine runtime locations

macOS:

`/Library/Application Support/Resolve Scripting Toolkit/`

Windows:

`%PROGRAMDATA%\Resolve Scripting Toolkit\`

The runtime contains the machine clone, SSH key, watcher, manifest and logs.

## Updating the runtime

Syncs update Scripts and LUTs only. The installer copies `Install/Common/resolve_toolkit_sync.py` and `resolve_toolkit_watcher.py` into the machine runtime, so changes to those files or to the installers reach a workstation only when its installer is run again. Re-running the installer keeps the existing SSH key and deploy key.

## First test

Test one macOS workstation and one Windows workstation before enrolling the rest.

After installation:

1. Restart Resolve once.
2. Confirm the toolkit scripts appear in Workspace -> Scripts.
3. Add a small test file to the repository, commit and push it.
4. With Resolve running, confirm it is not deployed until Resolve closes.
5. Close Resolve and check the toolkit log for `SYNC OK`.
6. Start Resolve again and confirm the new script is present.

## Notes on Python 3.12

The runtime is standardized on Python 3.12. Python 3.12.10 was the last 3.12 release with binary installers for macOS/Windows; later 3.12 releases are security-only source releases. When Python 3.12 is missing, the macOS installer installs the final 3.12 binary package from python.org and the Windows installer installs Python 3.12 with winget.
