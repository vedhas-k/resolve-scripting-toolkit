# Resolve Scripting Toolkit - Windows bootstrap installer
# This file is the Windows bootstrap entry point.

$ErrorActionPreference = 'Stop'
$RepoSSH = 'git@github.com:vedhas-k/resolve-scripting-toolkit.git'
$InstallRoot = Join-Path $env:LOCALAPPDATA 'Resolve-Scripting-Toolkit'
$RepoDir = Join-Path $InstallRoot 'repo'

Write-Host '[Resolve Toolkit] Windows bootstrap placeholder installed.'
Write-Host "Repository: $RepoSSH"
Write-Host "Install root: $RepoDir"
Write-Host '[Resolve Toolkit] Production bootstrap will be finalized after workstation validation.'
