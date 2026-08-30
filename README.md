# Resolve Scripting Toolkit

This private repository is only a synchronization source for a predefined set of approved DaVinci Resolve scripts and LUTs across managed colorist workstations.

## Scope

The repository contains only approved deployment assets and the minimum installer and synchronization code required to keep managed workstations consistent.

Script and LUT development, testing, validation, and other production workflows happen elsewhere.

Only assets that are approved for workstation deployment belong here.

The repository is intentionally simple: GitHub `main` is the source of truth, and each workstation pulls and deploys the managed assets.

## Managed assets

```text
Scripts/
├── Utility/
├── Edit/
├── Color/
├── Deliver/
└── Fusion/

LUT/
└── 01_TRANSFORMS/
    ├── DWG/
    └── UTILITY/
```

Only `LUT/01_TRANSFORMS/` is managed under the Resolve LUT directory. Other local Resolve LUT content is outside the toolkit scope and is left untouched.

## Installation and synchronization

Platform installers are provided under `Install/` for macOS and Windows. The workstation runtime pulls `main`, deploys the approved scripts and LUTs, restores missing managed files, and retires managed files removed from the repository.

The synchronization process runs at startup and after DaVinci Resolve closes. There is no workstation-to-GitHub push path.

Keep this repository narrowly focused on synchronization. Do not use it as a script or DCTL development environment.
