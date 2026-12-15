#!/bin/sh
# Build AgentPanel.swift into /Applications/Agent Panel.app and restart it.
set -eu
cd "$(dirname "$0")"
APP="/Applications/Agent Panel.app"

swiftc -O AgentPanel.swift -o AgentPanel
mkdir -p "$APP/Contents/MacOS"
cp AgentPanel "$APP/Contents/MacOS/AgentPanel"
cat > "$APP/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Agent Panel</string>
  <key>CFBundleDisplayName</key><string>Agent Panel</string>
  <key>CFBundleIdentifier</key><string>com.jinkim.agent-panel</string>
  <key>CFBundleExecutable</key><string>AgentPanel</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
</dict>
</plist>
EOF
codesign --force --sign - "$APP" >/dev/null 2>&1 || true

# Login item points at the app; kickstart restarts the running copy.
launchctl kickstart -k "gui/$(id -u)/com.jinkim.agent-panel"
echo "built: $APP"
