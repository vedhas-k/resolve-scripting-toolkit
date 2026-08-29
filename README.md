# Resolve Scripting Toolkit

Private, cross-platform DaVinci Resolve toolkit for grading and conform workstations.

## Structure

```text
resolve-scripting-toolkit/
├── Scripts/
│   ├── Utility/
│   ├── Edit/
│   ├── Color/
│   ├── Deliver/
│   └── Fusion/
├── LUT/
│   └── 01_TRANSFORMS/
│       ├── DWG/
│       └── UTILITY/
├── Install/
│   ├── Common/
│   ├── macOS/
│   └── Windows/
├── Documentation/
└── README.md
```

## Deployment model

GitHub `main` is the source of truth. Each workstation has a unique, read-only SSH deploy key and a machine-local clone.

The toolkit runtime is Python 3.12. The machine agent performs one sync when it starts and another immediately after DaVinci Resolve changes from running to not running. It does not poll GitHub every five minutes.

Toolkit scripts are deployed into Resolve's system-wide Scripts location and toolkit LUTs into Resolve's system-wide LUT location. Existing unrelated files are preserved. Toolkit-managed files are tracked by a local manifest so files removed from GitHub can be retired without deleting unrelated Resolve files.

## First-time installation

### macOS

Run `Install/macOS/install.command` as the one-time bootstrap installer. It checks Git, installs Python 3.12 when necessary, creates a unique machine SSH key, verifies GitHub access, clones the repository, performs the first deployment and installs a system launchd watcher.

### Windows

Run `Install/Windows/install.ps1` as Administrator. It checks/installs Git and Python 3.12, creates a unique machine SSH key, verifies GitHub access, clones the repository, performs the first deployment and installs a SYSTEM scheduled task.

For both platforms, the public SSH key is displayed by the installer. Add it to the repository's **Settings → Deploy keys** with **read-only** access before continuing.

## Update behavior

A workstation pulls `main` and deploys the repository contents:

- once when the updater starts;
- once after every Resolve close.

There is no workstation-to-GitHub push path.

## Resolve menu behavior

Resolve enumerates scripts from its Scripts directories at startup. After installing or adding a new script, restart Resolve once so the new menu item is enumerated.

## Documentation

See `Documentation/INSTALLATION.md` for the full onboarding and security model.
