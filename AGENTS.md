# AGENTS.md

## Project scope

This repository is only a synchronization toolkit for approved DaVinci Resolve scripts and LUTs across managed workstations.

It holds the released version of each script and DCTL. Workstations pull `main` automatically, so drafts and experiments stay out, and fixes are made on a branch and checked in Resolve before they are merged.

## Rules

- Keep the repository narrowly focused on synchronization.
- Do not add features unrelated to synchronization.
- Do not propose or add AI-agent systems.
- Do not propose or add analytics.
- Do not propose or add machine inventory systems.
- Do not propose or add deployment dashboards.
- Do not propose or add workflow engines or orchestration frameworks.
- Do not propose or add package-management features.
- Do not commit drafts or untested changes to `main`.
- Treat files under the managed asset directories as approved for deployment.
- Prefer the simplest possible implementation that preserves reliable synchronization.

When a requirement can be met with a smaller implementation, use the smaller implementation.
