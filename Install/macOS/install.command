#!/bin/bash
# Resolve Scripting Toolkit - macOS bootstrap installer
# This file is committed as text; chmod +x after cloning if needed.

set -u

REPO_SSH="git@github.com:vedhas-k/resolve-scripting-toolkit.git"
INSTALL_ROOT="${HOME}/Library/Application Support/Resolve-Scripting-Toolkit"
REPO_DIR="${INSTALL_ROOT}/repo"

log() { printf '[Resolve Toolkit] %s\n' "$1"; }

log "macOS bootstrap placeholder installed."
log "Repository: ${REPO_SSH}"
log "Install root: ${REPO_DIR}"
log "The production bootstrap will be added after workstation validation."
