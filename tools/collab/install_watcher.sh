#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
LABEL="com.gtahk.collab-watcher"
PLIST_DIR="$HOME/Library/LaunchAgents"
PLIST_PATH="$PLIST_DIR/${LABEL}.plist"
LOG_DIR="$REPO_ROOT/.collab/.local_state"
LOG_PATH="$LOG_DIR/watcher.log"

PYTHON_BIN="${PYTHON_BIN:-$(command -v python3 || echo /opt/homebrew/bin/python3)}"
USER_UID="$(id -u)"

usage() {
  echo "Usage: $0 [--status | --uninstall]"
  exit 1
}

if [[ "${1:-}" == "--status" ]]; then
  if launchctl print "gui/${USER_UID}/${LABEL}" >/dev/null 2>&1; then
    echo "Watcher '$LABEL' is LOADED and active for repo: $REPO_ROOT"
    launchctl list "$LABEL" || true
  elif launchctl list "$LABEL" >/dev/null 2>&1; then
    echo "Watcher '$LABEL' is loaded."
  else
    echo "Watcher '$LABEL' is NOT running."
    exit 1
  fi
  exit 0
fi

if [[ "${1:-}" == "--uninstall" ]]; then
  launchctl bootout "gui/${USER_UID}/${LABEL}" 2>/dev/null || launchctl unload "$PLIST_PATH" 2>/dev/null || true
  rm -f "$PLIST_PATH"
  echo "Uninstalled $LABEL"
  exit 0
fi

if [[ -n "${1:-}" ]]; then
  usage
fi

mkdir -p "$PLIST_DIR" "$LOG_DIR"

cat > "$PLIST_PATH" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>${LABEL}</string>
  <key>ProgramArguments</key>
  <array>
    <string>${PYTHON_BIN}</string>
    <string>${REPO_ROOT}/tools/collab/watch_alerts.py</string>
  </array>
  <key>WorkingDirectory</key>
  <string>${REPO_ROOT}</string>
  <key>RunAtLoad</key>
  <true/>
  <key>KeepAlive</key>
  <true/>
  <key>StandardOutPath</key>
  <string>${LOG_PATH}</string>
  <key>StandardErrorPath</key>
  <string>${LOG_PATH}</string>
</dict>
</plist>
EOF

launchctl bootout "gui/${USER_UID}/${LABEL}" 2>/dev/null || launchctl unload "$PLIST_PATH" 2>/dev/null || true
if ! launchctl bootstrap "gui/${USER_UID}" "$PLIST_PATH" 2>/dev/null; then
  launchctl load "$PLIST_PATH"
fi

sleep 1
if launchctl list "$LABEL" >/dev/null 2>&1; then
  echo "Installed and started $LABEL"
  echo "  Repo:   $REPO_ROOT"
  echo "  Python: $PYTHON_BIN"
  echo "  Plist:  $PLIST_PATH"
  echo "  Log:    $LOG_PATH"
else
  echo "Failed to verify $LABEL in launchctl" >&2
  exit 1
fi
