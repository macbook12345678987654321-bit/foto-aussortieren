#!/bin/bash
# Baut die Mac-App. Braucht nur Apples Befehlszeilenwerkzeuge (xcode-select --install).
#   mac/bauen.sh        baut mac/bau/Fotos aussortieren.app
#   mac/bauen.sh test   prüft Regeln und Ablauf mit erfundenen Fotos
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p bau
if [ "${1:-}" = test ]; then
  swiftc -swift-version 5 -parse-as-library -target "$(uname -m)-apple-macos13.0" -O Quellen/Kern.swift Quellen/Vergleich.swift Quellen/Motive.swift Quellen/Mediathek.swift Quellen/Modell.swift Test.swift -o bau/test
  exec bau/test "${@:2}"
fi
if [ "${1:-}" = echttest ]; then
  t=bau/Echttest.app; rm -rf "$t"; mkdir -p "$t/Contents/MacOS"
  swiftc -swift-version 5 -parse-as-library -target "$(uname -m)-apple-macos13.0" Quellen/Kern.swift Quellen/Vergleich.swift Quellen/Motive.swift Quellen/Mediathek.swift Quellen/Modell.swift Echttest.swift -o "$t/Contents/MacOS/FotosAussortieren"
  sed 's/io.github.foto-aussortieren/io.github.foto-aussortieren.test/' Info.plist > "$t/Contents/Info.plist"
  codesign --force --sign - "$t"; exit
fi
app="bau/Fotos aussortieren.app"
rm -rf "$app"; mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
for a in arm64 x86_64; do swiftc -O -swift-version 5 -parse-as-library -target "$a-apple-macos13.0" Quellen/*.swift -o "bau/$a" & pids+=($!); done
for p in "${pids[@]}"; do wait "$p"; done
lipo -create bau/arm64 bau/x86_64 -output "$app/Contents/MacOS/FotosAussortieren"
cp Info.plist "$app/Contents/Info.plist"
rm -rf bau/AppIcon.iconset; mkdir bau/AppIcon.iconset
for s in 16 32 128 256 512; do sips -z $s $s ../icons/icon-512.png --out "bau/AppIcon.iconset/icon_${s}x${s}.png" >/dev/null; done
iconutil -c icns bau/AppIcon.iconset -o "$app/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$app"
echo "Fertig: mac/$app"
