# Windows Installer

Run `install.ps1` on the machine being enrolled.

The installer uses the documented system-wide DaVinci Resolve locations, installs/verifies Git and Python 3.12, generates a unique read-only SSH deploy-key pair for the machine, clones the private repository into `%PROGRAMDATA%\Resolve Scripting Toolkit\repo`, deploys toolkit-managed Scripts and LUTs, and installs a SYSTEM scheduled task.

The watcher performs one sync at service startup and another immediately after DaVinci Resolve closes. It does not poll GitHub while Resolve is running.

The installer never copies or shares a private SSH key between machines. The public key is displayed during installation and must be added to the repository's Deploy keys with read-only access.
