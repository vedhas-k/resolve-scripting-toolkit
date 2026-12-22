# Resolve Scripting Toolkit

A small, pull-only synchronization system that keeps approved DaVinci Resolve scripts and DCTL/LUT colour transforms identical across a group of macOS and Windows colour-grading workstations.

GitHub `main` is the single source of truth. Each workstation pulls from it automatically and deploys only the files the toolkit owns, leaving everything else in Resolve untouched.

## Why it exists

In a multi-seat colour department, scripts and colour-space transforms drift: one machine has an old version, another is missing a DCTL, someone has edited a file locally. This toolkit removes that drift with no manual copying and no interruption to a grading session.

## How it works

1. **One-time enrolment per machine.** A platform installer (`Install/macOS/install.command` or `Install/Windows/install.ps1`) installs or verifies Git and Python 3.12, generates a unique Ed25519 SSH key for that machine, and registers it as a **read-only GitHub deploy key**. Workstations can pull but can never push.
2. **Background watcher.** A launchd daemon (macOS) or SYSTEM scheduled task (Windows) syncs once at startup and again **each time DaVinci Resolve closes**. It never syncs while Resolve is open, so tools never change mid-session.
3. **Safe, scoped deployment.** Each sync resets the local clone to `origin/main` and deploys only toolkit-managed files into Resolve's system-wide Scripts and `LUT/01_TRANSFORMS` folders:
   - existing unmanaged files are backed up before they are first replaced;
   - a manifest tracks deployed files, so anything removed from the repository is also removed from workstations;
   - all other Resolve content is left alone.

Each workstation's sync log is in the toolkit's `state` folder (`SYNC OK` / `SYNC FAILED`).

## What it currently distributes

**Resolve scripts (Lua)**

| Area | Script | Purpose |
| --- | --- | --- |
| Edit | `OCF_StartTC_to_Proxy_Matcher_v2` | Pairs proxy and original camera clips by name (tagged `PROXY` / `OCF` in Comments) and copies the proxy's start timecode to the original |
| Edit | `Relink_Media_v2` | Relinks offline clips by matching name, timecode, duration and format against online media |
| Edit | `Retime_Detector_v2` | Exports the timeline as a DRT, reads Resolve's native retime data and colour-codes every retimed clip |
| Edit | `SourceTC_Reset_v3` | Resets start timecode for every clip in the current bin |
| Deliver | `Patch_Renders_v1/v2` | Renders the full clip under each timeline marker (current timeline / all timelines) |
| Deliver | `Stills_Renders_v3/v4` | Renders a still at every timeline marker (current timeline / all timelines) |

The Deliver scripts expect Resolve render presets named `PATCH` and `STILLS`.

**Colour transforms (`LUT/01_TRANSFORMS/DWG/`)**

Matrix-only DCTLs converting common camera and display encodings into DaVinci Wide Gamut / Intermediate, with no tone or gamut mapping: ACES AP0/AP1, ARRI LogC3/LogC4, Apple Log / Apple Log 2, DJI D-Log, Fujifilm F-Log / F-Log2 / F-Log2C, RED Log3G10, Rec.709 (linear, gamma 2.4, inverse OOTF), Sony S-Log3 (S-Gamut3 / S-Gamut3.Cine) and sRGB, plus a 65-point Blackmagic Film Gen 1 cube.

## Repository layout

```text
Scripts/                  Approved Resolve scripts, by Workspace -> Scripts menu
├── Utility/  Edit/  Color/  Deliver/  Fusion/
LUT/
└── 01_TRANSFORMS/        The only LUT area the toolkit manages
    ├── DWG/
    └── UTILITY/
Install/
├── macOS/                Installer and launchd watcher setup
├── Windows/              Installer and scheduled-task watcher setup
└── Common/               Shared Python sync and watcher runtime
Documentation/            Architecture, installation and LUT management notes
```

## Design choices

- **Narrow scope.** The repository holds the released version of each script and DCTL plus the code that deploys them. Drafts and experiments stay out, because every workstation pulls `main` automatically.
- **Per-machine read-only credentials.** No shared accounts and no private key ever leaves the machine it was generated on.
- **Event-driven, not polling.** Syncing on Resolve close avoids network traffic and file changes during a session.
- **Minimal footprint.** Standard-library Python, Git and the OS service manager; no extra dependencies.

See [`Documentation/INSTALLATION.md`](Documentation/INSTALLATION.md) for installation, file locations and a first-test checklist.
