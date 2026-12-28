#!/bin/bash
# Removes everything install.sh added.
for a in local.bootanimation local.moondesk; do launchctl bootout "gui/$UID/$a" 2>/dev/null; rm -f ~/Library/LaunchAgents/$a.plist; done
for a in BootAnimation MoonDesk Goodnight Wallpapers; do rm -rf ~/Applications/$a.app; done
for d in local.bootanimation.state local.moondesk.settings local.macanimations; do defaults delete $d 2>/dev/null; done
rm -rf ~/Library/Logs/MacAnimations
echo "MacAnimations 2027 removed."
