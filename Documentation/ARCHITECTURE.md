# ARCHITECTURE.md

## Purpose

The toolkit distributes approved DaVinci Resolve scripts and LUTs so that managed colorist workstations remain consistent.

```text
Source of Truth
      ↓
Toolkit Repository
      ↓
Synchronization Process
      ↓
Managed Workstations
```

GitHub `main` is the source of truth for the approved assets in this repository.

The synchronization process pulls those assets to managed workstations, restores missing managed files, and removes obsolete managed files when the repository says they are no longer approved.

The repository distributes released assets only. Drafts, experiments and test footage stay out. Fixes are made on a branch and checked in Resolve before they reach `main`, because every workstation pulls `main` automatically.

The implementation is intentionally simple and limited to installation and synchronization.
