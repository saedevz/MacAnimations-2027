#!/bin/bash
# Installs for this user only: no admin password, no system files changed.
#   ./install.sh                 everything
#   ./install.sh boot            boot animation        (plays once now, then once per real boot)
#   ./install.sh wallpaper       live wallpapers and charger animation
#   ./install.sh goodnight       Goodnight app
set -euo pipefail
cd "$(dirname "$0")"
[ -d build/Wallpapers.app ] || ./build.sh
[ $# -gt 0 ] || set -- wallpaper goodnight boot
mkdir -p ~/Applications ~/Library/LaunchAgents ~/Library/Logs/MacAnimations
agent() { # label, app, extra plist
  local P=~/Library/LaunchAgents/$1.plist
  launchctl bootout "gui/$UID/$1" 2>/dev/null || true
  ditto "build/$2.app" ~/Applications/"$2.app"
  cat > "$P" <<X
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>Label</key><string>$1</string>
<key>ProgramArguments</key><array><string>$HOME/Applications/$2.app/Contents/MacOS/$2</string><string>--login</string></array>
<key>RunAtLoad</key><true/>
<key>ProcessType</key><string>Interactive</string>
<key>LimitLoadToSessionType</key><string>Aqua</string>
<key>StandardErrorPath</key><string>$HOME/Library/Logs/MacAnimations/$2.log</string>$3
</dict></plist>
X
  plutil -lint -s "$P"
  for i in 1 2 3; do launchctl bootstrap "gui/$UID" "$P" 2>/dev/null && return; sleep 1; done
  echo "Could not start $2. Log out and back in to start it."
}
for part in "$@"; do case $part in
  boot) agent local.bootanimation BootAnimation ""; echo "Boot animation installed." ;;
  wallpaper) agent local.moondesk MoonDesk "<key>KeepAlive</key><dict><key>SuccessfulExit</key><false/></dict><key>ThrottleInterval</key><integer>30</integer>"
    ditto build/Wallpapers.app ~/Applications/Wallpapers.app; echo "Wallpapers installed. Open the Wallpapers app to change them." ;;
  goodnight) cmp -s {build,~/Applications}/Goodnight.app/Contents/MacOS/Goodnight || ditto build/Goodnight.app ~/Applications/Goodnight.app; echo "Goodnight installed." ;;
  *) echo "Unknown part: $part (use boot, wallpaper or goodnight)"; exit 1 ;;
esac; done
