#!/bin/bash
# Builds every app into build/. Installs nothing.
#   ./build.sh              for this Mac
#   ./build.sh --universal  for both Apple silicon and Intel
set -euo pipefail
cd "$(dirname "$0")"
command -v swiftc >/dev/null || { echo "Install Apple's command line tools first: xcode-select --install"; exit 1; }
if [ "$(sysctl -n hw.optional.arm64 2>/dev/null || true)" = 1 ]; then NATIVE=arm64; else NATIVE=x86_64; fi
ARCHS=$NATIVE; [ "${1:-}" = "--universal" ] && ARCHS="arm64 x86_64"
mk() { # name, bundle id, source dir, extra plist, extra source file
  local A="build/$1.app/Contents" bins=(); mkdir -p "$A/MacOS" "$A/Resources" build/obj
  for a in $ARCHS; do swiftc -O -swift-version 5 -target $a-apple-macosx15.0 shared/*.swift "$3"/*.swift ${5:-} -o "build/obj/$1-$a"; bins+=("build/obj/$1-$a"); done
  lipo -create "${bins[@]}" -output "$A/MacOS/$1"; codesign --force --sign - "$A/MacOS/$1" 2>/dev/null
  cat > "$A/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>$1</string><key>CFBundleIdentifier</key><string>$2</string><key>CFBundleName</key><string>$1</string>
<key>CFBundlePackageType</key><string>APPL</string><key>CFBundleShortVersionString</key><string>1.0</string><key>LSMinimumSystemVersion</key><string>15.0</string><key>NSHighResolutionCapable</key><true/>$4
</dict></plist>
P
}
icns() { # png, output
  local I="${1%.png}.iconset"; mkdir -p "$I"
  for s in 16 32 128 256 512; do sips -z $s $s "$1" --out "$I/icon_${s}x$s.png" >/dev/null; sips -z $((s*2)) $((s*2)) "$1" --out "$I/icon_${s}x$s@2x.png" >/dev/null; done
  iconutil -c icns "$I" -o "$2"
}
boot() { mk BootAnimation local.bootanimation boot '<key>LSUIElement</key><true/>'
  B=build/BootAnimation.app/Contents; $B/MacOS/BootAnimation --make-audio $B/Resources/score.wav; }
desk() { mk MoonDesk local.moondesk desk '<key>LSUIElement</key><true/>'
  D=build/MoonDesk.app/Contents; $D/MacOS/MoonDesk --make-audio $D/Resources/charge.wav; }
night() { mk Goodnight local.goodnight goodnight '<key>CFBundleIconFile</key><string>icon</string><key>NSAppleEventsUsageDescription</key><string>Goodnight asks macOS to shut down, restart or sleep after its animation.</string>'
  G=build/Goodnight.app/Contents; $G/MacOS/Goodnight --make-audio $G/Resources/goodnight.wav; $G/MacOS/Goodnight --make-icon build/icon.png; icns build/icon.png $G/Resources/icon.icns; }
gallery() { mk Wallpapers local.moonwallpapers gallery '<key>CFBundleIconFile</key><string>icon</string>' desk/Wallpaper.swift
  W=build/Wallpapers.app/Contents; $W/MacOS/Wallpapers --make-icon build/wicon.png; icns build/wicon.png $W/Resources/icon.icns; }
pids=(); for f in boot desk night gallery; do $f & pids+=($!); done
for p in "${pids[@]}"; do wait $p; done
for a in BootAnimation MoonDesk Goodnight Wallpapers; do codesign --force --sign - build/$a.app 2>/dev/null; codesign --verify --strict build/$a.app; echo "$a: $(lipo -archs build/$a.app/Contents/MacOS/$a)"; done
