# Common Runtime

`resolve_toolkit_sync.py` performs the pull-only Git synchronization and deploys toolkit-managed Scripts and LUTs.

`resolve_toolkit_watcher.py` runs as a machine-level background process. It performs an initial sync and then syncs when DaVinci Resolve transitions from running to stopped.

These files are internal infrastructure and do not appear in Resolve's Workspace -> Scripts menu.
