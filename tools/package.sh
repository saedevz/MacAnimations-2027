#!/bin/bash
# Makes the website's downloads from the built apps and the last commit. Run ./build.sh --universal and commit first.
set -euo pipefail
cd "$(dirname "$0")/.."; SITE=https://macanimations-2027.vercel.app; D=website/downloads; T=$(mktemp -d); N=MacAnimations-2027
for a in BootAnimation MoonDesk Goodnight Wallpapers; do codesign --verify --strict build/$a.app; [ "$(lipo -archs build/$a.app/Contents/MacOS/$a | wc -w | tr -d ' ')" = 2 ]; done
mkdir -p "$T/$N/build" $D; for a in BootAnimation MoonDesk Goodnight Wallpapers; do ditto build/$a.app "$T/$N/build/$a.app"; done
cp install.sh uninstall.sh LICENSE README.md "$T/$N/"
rm -f $D/$N.zip $D/$N-source.zip; ditto -ck --norsrc --keepParent "$T/$N" $D/$N.zip
git archive --prefix=$N/ -o $D/$N-source.zip HEAD -- . ':!website'
cp uninstall.sh website/uninstall.sh
cat > website/get.sh <<G
#!/bin/bash
# Installs MacAnimations 2027 for the current user. No admin password, no system files.
#   curl -fsSL $SITE/get.sh | bash                    everything
#   curl -fsSL $SITE/get.sh | bash -s -- wallpaper    one part: boot, wallpaper or goodnight
set -euo pipefail
main() {
  [ "\$(uname)" = Darwin ] || { echo "MacAnimations only works on a Mac."; exit 1; }
  [ "\$(sw_vers -productVersion | cut -d. -f1)" -ge 15 ] || { echo "MacAnimations needs macOS 15 or later."; exit 1; }
  T=\$(mktemp -d); trap 'rm -rf "\$T"' EXIT
  echo "Downloading MacAnimations 2027..."
  curl -fsSL "\${MACANIMATIONS_SITE:-$SITE}/downloads/$N.zip" -o "\$T/m.zip"
  echo "$(shasum -a 256 $D/$N.zip | cut -d' ' -f1)  \$T/m.zip" | shasum -a 256 -c - >/dev/null || { echo "The download is damaged or incomplete. Nothing was installed. Try again."; exit 1; }
  ditto -xk "\$T/m.zip" "\$T"
  bash "\$T/$N/install.sh" "\$@"
  echo "Done. To remove it: curl -fsSL $SITE/uninstall.sh | bash"
}
main "\$@"
G
rm -rf "$T"; ls -la $D
