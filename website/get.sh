#!/bin/bash
# Installs MacAnimations 2027 for the current user. No admin password, no system files.
#   curl -fsSL https://macanimations-2027.vercel.app/get.sh | bash                    everything
#   curl -fsSL https://macanimations-2027.vercel.app/get.sh | bash -s -- wallpaper    one part: boot, wallpaper or goodnight
set -euo pipefail
main() {
  [ "$(uname)" = Darwin ] || { echo "MacAnimations only works on a Mac."; exit 1; }
  [ "$(sw_vers -productVersion | cut -d. -f1)" -ge 15 ] || { echo "MacAnimations needs macOS 15 or later."; exit 1; }
  T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
  echo "Downloading MacAnimations 2027..."
  curl -fsSL "${MACANIMATIONS_SITE:-https://macanimations-2027.vercel.app}/downloads/MacAnimations-2027.zip" -o "$T/m.zip"
  echo "4ec459767285b4c135e088febcc749d5637b08dc161ef3e31f691d7e69ad4338  $T/m.zip" | shasum -a 256 -c - >/dev/null || { echo "The download is damaged or incomplete. Nothing was installed. Try again."; exit 1; }
  ditto -xk "$T/m.zip" "$T"
  bash "$T/MacAnimations-2027/install.sh" "$@"
  echo "Done. To remove it: curl -fsSL https://macanimations-2027.vercel.app/uninstall.sh | bash"
}
main "$@"
