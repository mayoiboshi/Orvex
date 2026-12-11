#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
AGENT_LABEL="dev.orvex.resign"
PLIST_PATH="$HOME/Library/LaunchAgents/${AGENT_LABEL}.plist"
STATE_DIR="${ORVEX_RESIGN_STATE_DIR:-$HOME/.local/state/orvex-resign}"
TRIGGER_IN_DIR="$STATE_DIR/trigger-in"
TRIGGER_OUT_DIR="$STATE_DIR/trigger-out"

ACTION="install"
VARIANT="prod"

while [ "$#" -gt 0 ]; do
  case "$1" in
    --install) ACTION="install"; shift ;;
    --uninstall) ACTION="uninstall"; shift ;;
    --status) ACTION="status"; shift ;;
    --variant) VARIANT="${2:-prod}"; shift 2 ;;
    -h|--help)
      echo "Usage: scripts/install-lan-resign-agent.sh [--install|--uninstall|--status] [--variant prod|test|both]"
      exit 0 ;;
    *)
      echo "Unknown option: $1" >&2
      exit 2 ;;
  esac
done

case "$VARIANT" in
  prod|test|both) ;;
  *) echo "Invalid --variant: $VARIANT" >&2; exit 2 ;;
esac

if [ "$ACTION" = "status" ]; then
  if launchctl list "$AGENT_LABEL" >/dev/null 2>&1; then
    echo "LaunchAgent 已加载：$AGENT_LABEL ($PLIST_PATH)"
  else
    echo "LaunchAgent 未加载：$AGENT_LABEL"
  fi
  "$SCRIPT_DIR/resign-lan.sh" --status
  exit 0
fi

if [ "$ACTION" = "uninstall" ]; then
  launchctl bootout "gui/$(id -u)/$AGENT_LABEL" 2>/dev/null || true
  launchctl unload "$PLIST_PATH" 2>/dev/null || true
  rm -f "$PLIST_PATH"
  echo "已卸载 LaunchAgent：$AGENT_LABEL"
  exit 0
fi

mkdir -p "$HOME/Library/LaunchAgents" "$STATE_DIR" "$TRIGGER_IN_DIR" "$TRIGGER_OUT_DIR"
python3 - "$STATE_DIR/agent-config.json" "$VARIANT" <<'PY'
import json, sys
with open(sys.argv[1], "w", encoding="utf-8") as f:
    json.dump({"variant": sys.argv[2]}, f)
PY

cat > "$PLIST_PATH" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>${AGENT_LABEL}</string>
  <key>LimitLoadToSessionType</key>
  <string>Aqua</string>
  <key>ProgramArguments</key>
  <array>
    <string>/bin/bash</string>
    <string>${REPO_ROOT}/scripts/resign-lan.sh</string>
    <string>--daemon-run</string>
  </array>
  <key>WorkingDirectory</key>
  <string>${REPO_ROOT}</string>
  <key>StartInterval</key>
  <integer>21600</integer>
  <key>WatchPaths</key>
  <array>
    <string>${TRIGGER_IN_DIR}</string>
  </array>
  <key>StandardOutPath</key>
  <string>${STATE_DIR}/agent.log</string>
  <key>StandardErrorPath</key>
  <string>${STATE_DIR}/agent.log</string>
</dict>
</plist>
PLIST

launchctl bootout "gui/$(id -u)/$AGENT_LABEL" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$PLIST_PATH" 2>/dev/null || launchctl load "$PLIST_PATH"
echo "已安装并启用 Aqua LaunchAgent：${AGENT_LABEL}（默认续签: ${VARIANT}，每 6 小时检查 + 监听快捷指令触发）"
