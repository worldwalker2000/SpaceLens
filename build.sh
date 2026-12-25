#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
target="$(uname -m)-apple-macosx14.0"
plutil -lint Info.plist
app="Space Lens.app/Contents"
mkdir -p "$app/MacOS" "$app/Resources" .build/cache
cp Tools/App.icns "$app/Resources/"
swiftc -target "$target" -O -module-cache-path .build/cache Sources/*.swift -o .build/SpaceLens
mv .build/SpaceLens "$app/MacOS/SpaceLens"
cp Info.plist "$app/"
codesign --force --sign - "Space Lens.app"
codesign --verify --strict "Space Lens.app"
