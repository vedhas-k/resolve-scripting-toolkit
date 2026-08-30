#!/bin/zsh
set -euo pipefail

REPO="git@github.com:vedhas-k/resolve-scripting-toolkit.git"
BASE="/Library/Application Support/Resolve Scripting Toolkit"
SSH_BASE="/Library/ResolveToolkit"
KEY="$BASE/ssh/id_ed25519"
KNOWN="$BASE/ssh/known_hosts_443"
RUNTIME="$BASE/runtime"
REPO_DIR="$BASE/repo"
PYTHON_PKG_URL="https://www.python.org/ftp/python/3.12.10/python-3.12.10-macos11.pkg"
SCRIPT_ROOT="/Library/Application Support/Blackmagic Design/DaVinci Resolve/Fusion/Scripts"
LUT_ROOT="/Library/Application Support/Blackmagic Design/DaVinci Resolve/LUT"

[[ $EUID -eq 0 ]] || exec sudo -E "$0" "$@"

echo "=== Resolve Scripting Toolkit | macOS ==="
mkdir -p "$BASE/ssh" "$BASE/state" "$RUNTIME"
chmod 700 "$BASE/ssh"

if ! command -v git >/dev/null 2>&1; then
  echo "Git not found. Opening Apple's Command Line Tools installer..."
  xcode-select --install >/dev/null 2>&1 || true
  echo "Finish the Command Line Tools installation, then run this installer again."
  exit 2
fi

PYTHON=""
for p in /usr/local/bin/python3.12 /Library/Frameworks/Python.framework/Versions/3.12/bin/python3.12; do
  [[ -x "$p" ]] && { PYTHON="$p"; break; }
done
if [[ -z "$PYTHON" ]] && command -v python3.12 >/dev/null 2>&1; then PYTHON="$(command -v python3.12)"; fi
if [[ -z "$PYTHON" ]]; then
  echo "Python 3.12 not found. Installing Python 3.12.10..."
  tmp="$(mktemp -d)"
  trap 'rm -rf "$tmp"' EXIT
  curl -fL "$PYTHON_PKG_URL" -o "$tmp/python.pkg"
  installer -pkg "$tmp/python.pkg" -target / >/dev/null
  for p in /usr/local/bin/python3.12 /Library/Frameworks/Python.framework/Versions/3.12/bin/python3.12; do
    [[ -x "$p" ]] && { PYTHON="$p"; break; }
  done
fi
[[ -n "$PYTHON" ]] || { echo "ERROR: Python 3.12 unavailable."; exit 1; }

if [[ ! -f "$KEY" ]]; then
  ssh-keygen -t ed25519 -N "" -C "resolve-toolkit-$(scutil --get ComputerName 2>/dev/null || hostname)" -f "$KEY"
fi
chmod 600 "$KEY"
chmod 644 "$KEY.pub"

KNOWN_TEMP="$(mktemp)"
trap 'rm -f "$KNOWN_TEMP"' EXIT
ssh-keyscan -p 443 -t ed25519 ssh.github.com 2>/dev/null | sed 's/^ssh.github.com /[ssh.github.com]:443 /' > "$KNOWN_TEMP"
if ! ssh-keygen -lf "$KNOWN_TEMP" | grep -q "SHA256:+DiY3wvvV6TuJJhbpZisF/zLDA0zPMSvHdkr4UvCOqU"; then
  echo "ERROR: GitHub SSH host fingerprint could not be verified."
  exit 1
fi
if [[ ! -f "$KNOWN" ]] || ! ssh-keygen -F "[ssh.github.com]:443" -f "$KNOWN" >/dev/null 2>&1 || ! ssh-keygen -lf "$KNOWN" 2>/dev/null | grep -q "SHA256:+DiY3wvvV6TuJJhbpZisF/zLDA0zPMSvHdkr4UvCOqU"; then
  install -m 644 "$KNOWN_TEMP" "$KNOWN"
fi

mkdir -p "$SSH_BASE"
ln -sfn "$BASE/ssh" "$SSH_BASE/ssh"
ln -sfn "$BASE/runtime" "$SSH_BASE/runtime"
ln -sfn "$BASE/repo" "$SSH_BASE/repo"
ln -sfn "$BASE/state" "$SSH_BASE/state"

export GIT_SSH_COMMAND="ssh -F /dev/null -o HostName=ssh.github.com -p 443 -i $SSH_BASE/ssh/id_ed25519 -o IdentitiesOnly=yes -o StrictHostKeyChecking=yes -o UserKnownHostsFile=$SSH_BASE/ssh/known_hosts_443"

echo ""
echo "=== ADD THIS READ-ONLY DEPLOY KEY TO GITHUB ==="
cat "$KEY.pub"
echo "=================================================="
echo "Repository: https://github.com/vedhas-k/resolve-scripting-toolkit/settings/keys"
read -r "REPLY?Press ENTER after adding the key, or Ctrl-C to stop: "

AUTH_OUTPUT="$(git ls-remote "$REPO" HEAD 2>&1)" || {
  echo "ERROR: GitHub could not access the repository with this deploy key."
  echo "$AUTH_OUTPUT"
  echo "Confirm that this exact public key is saved under this repository's Settings > Deploy keys."
  exit 3
}

INSTALLER_DIR="$(cd "$(dirname "$0")" && pwd)"
cp "$INSTALLER_DIR/../Common/resolve_toolkit_sync.py" "$RUNTIME/"
cp "$INSTALLER_DIR/../Common/resolve_toolkit_watcher.py" "$RUNTIME/"
chmod 755 "$RUNTIME"/*.py

if [[ ! -d "$REPO_DIR/.git" ]]; then
  git clone --branch main --single-branch "$REPO" "$REPO_DIR"
else
  git -C "$REPO_DIR" fetch origin main
  git -C "$REPO_DIR" reset --hard origin/main
  git -C "$REPO_DIR" clean -fd
fi

"$PYTHON" "$RUNTIME/resolve_toolkit_sync.py"

PLIST="/Library/LaunchDaemons/com.vedhas.resolve-toolkit-sync.plist"
cat > "$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>com.vedhas.resolve-toolkit-sync</string>
  <key>ProgramArguments</key>
  <array>
    <string>$PYTHON</string>
    <string>$RUNTIME/resolve_toolkit_watcher.py</string>
  </array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
  <key>StandardOutPath</key><string>$BASE/state/watcher.out.log</string>
  <key>StandardErrorPath</key><string>$BASE/state/watcher.err.log</string>
</dict>
</plist>
EOF
chmod 644 "$PLIST"
launchctl bootout system "$PLIST" >/dev/null 2>&1 || true
launchctl bootstrap system "$PLIST"
launchctl enable system/com.vedhas.resolve-toolkit-sync
launchctl kickstart -k system/com.vedhas.resolve-toolkit-sync

echo ""
echo "=== INSTALL COMPLETE ==="
echo "Scripts: $SCRIPT_ROOT"
echo "LUTs:    $LUT_ROOT"
echo "Sync:    startup + every Resolve close"
echo "Logs:    $BASE/state"
echo "Restart Resolve once so newly installed scripts are enumerated."
