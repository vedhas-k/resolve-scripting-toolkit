# LUT Management

The toolkit manages only `LUT/01_TRANSFORMS/` from the repository.

On supported workstations, the sync service deploys repository files from:

- `LUT/01_TRANSFORMS/DWG/`
- `LUT/01_TRANSFORMS/UTILITY/`

into the matching DaVinci Resolve `LUT/01_TRANSFORMS` directory.

All other content already present in the Resolve `LUT` directory is outside the toolkit's scope and is left untouched.

On first installation, existing files in the managed area should be backed up before they are replaced by repository versions.
