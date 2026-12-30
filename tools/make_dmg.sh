#!/bin/zsh
# Packs dist/Karecik.app into dist/Karecik.dmg, for Apple silicon and Intel. First run:
#   SIGN_IDENTITY=- ./build.sh --universal
set -euo pipefail
cd "${0:A:h:h}"
binary=dist/Karecik.app/Contents/MacOS/Karecik
[[ "$(lipo -archs $binary)" == *x86_64*arm64* ]] || { echo "not universal: build with --universal"; exit 1; }
if grep -aq "$HOME" $binary; then echo "the binary contains paths from this Mac"; exit 1; fi
if codesign -dvv dist/Karecik.app 2>&1 | grep -q "Apple Development"; then
  echo "signed with a personal development certificate: build with SIGN_IDENTITY=-"; exit 1
fi

work=$(mktemp -d)
trap 'hdiutil detach -quiet "$work/volume" 2>/dev/null || true; rm -rf "$work"' EXIT

swift tools/dmg/background.swift "$work/background.tiff"
clang -w -framework CoreServices -o "$work/alias" tools/dmg/alias.c

hdiutil create -quiet -size 80m -fs HFS+ -volname Karecik "$work/draft.dmg"
hdiutil attach -quiet -nobrowse -noautoopen -mountpoint "$work/volume" "$work/draft.dmg"
ditto dist/Karecik.app "$work/volume/Karecik.app"
ln -s /Applications "$work/volume/Applications"
mkdir "$work/volume/.background"
cp "$work/background.tiff" "$work/volume/.background/"
"$work/alias" "$work/volume" "$work/volume/.background/background.tiff" > "$work/alias.bin"
python3 -I tools/dmg/layout.py "$work/volume/.DS_Store" "$work/alias.bin"
hdiutil detach -quiet "$work/volume"
hdiutil convert -quiet -format ULFO -ov -o dist/Karecik.dmg "$work/draft.dmg"
echo "packed dist/Karecik.dmg"
