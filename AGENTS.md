# Resolve Scripting Toolkit

## Purpose
DaVinci Resolve scripting toolkit for post-production, color, conform, media-management and workflow automation.

## Supported Environment
- DaVinci Resolve 20+
- macOS primary platform
- Lua and Python

## Core Principles
- Preserve existing behaviour unless explicitly instructed otherwise.
- Prefer small, targeted changes over large refactors.
- Avoid introducing external dependencies.
- Maintain backwards compatibility whenever practical.
- Do not rename or move files without approval.

## Resolve Scripting Rules
- Always check that Resolve, Project Manager, Project and Timeline objects exist before operating.
- Handle nil values gracefully.
- Fail safely and provide useful logging.
- Timeline operations should be non-destructive.
- Metadata and comments workflows must preserve existing user data.

## Lua Standards
- Keep scripts self-contained.
- Use descriptive function names.
- Add comments only where they improve maintainability.
- Prefer readability over cleverness.

## Git Workflow
- One logical change per commit.
- Do not force push.
- Ask before deleting files.
- Update documentation when behaviour changes.

## Testing Checklist
- Script loads without syntax errors.
- Resolve API calls are validated.
- Empty selections and missing clips are handled.
- Existing workflows remain functional.

## Repository Structure
- Documentation/: user and developer documentation.
- Install/: installation and deployment assets.
- LUT/: LUT resources.
- Scripts/: Resolve automation scripts.

## Future Areas
- Resolve workflow automation.
- DCTL utilities.
- Media management.
- QC and verification tools.
- Pipeline integration and automation.