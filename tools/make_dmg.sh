#!/bin/zsh
# Builds Karecik for both kinds of Mac and packs each into its own disk image:
#   dist/Karecik-AppleSilicon.dmg and dist/Karecik-Intel.dmg
# Signed with the certificate from tools/make_certificate.sh, or ad hoc without one.
set -euo pipefail
cd "${0:A:h:h}"
[[ -f "${SIGNING_FOLDER:-$HOME/Library/Application Support/Karecik Signing}/signing.keychain-db" ]] || export SIGN_IDENTITY="${SIGN_IDENTITY:--}"

work=$(mktemp -d)
trap 'hdiutil detach -quiet "$work/volume" 2>/dev/null || true; rm -rf "$work"' EXIT

swift tools/dmg/background.swift "$work/background.tiff"
clang -w -framework CoreServices -o "$work/alias" tools/dmg/alias.c

pack() {
  local arch=$1 image=dist/$2 binary=dist/Karecik.app/Contents/MacOS/Karecik
  ./build.sh --$arch
  [[ "$(lipo -archs $binary)" == $arch ]] || { echo "expected $arch"; exit 1; }
  if grep -aq "$HOME" $binary; then echo "the binary contains paths from this Mac"; exit 1; fi
  if codesign -dvv dist/Karecik.app 2>&1 | grep -q "Apple Development"; then echo "signed with a personal certificate"; exit 1; fi

  hdiutil create -quiet -size 80m -fs HFS+ -volname Karecik "$work/$arch.dmg"
  hdiutil attach -quiet -nobrowse -noautoopen -mountpoint "$work/volume" "$work/$arch.dmg"
  ditto dist/Karecik.app "$work/volume/Karecik.app"
  ln -s /Applications "$work/volume/Applications"
  mkdir "$work/volume/.background"
  cp "$work/background.tiff" "$work/volume/.background/"
  "$work/alias" "$work/volume" "$work/volume/.background/background.tiff" > "$work/alias.bin"
  python3 -I tools/dmg/layout.py "$work/volume/.DS_Store" "$work/alias.bin"
  hdiutil detach -quiet "$work/volume"
  hdiutil convert -quiet -format ULFO -ov -o "$image" "$work/$arch.dmg"
  echo "packed $image"
}

pack arm64 Karecik-AppleSilicon.dmg
pack x86_64 Karecik-Intel.dmg
