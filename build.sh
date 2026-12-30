#!/bin/zsh
# Builds Karecik.app.
#
#   ./build.sh                 release build into dist/
#   ./build.sh --install       also copy it to /Applications if it is there, else ~/Applications
#   ./build.sh --open          install, quit the running copy, open the new one
#   ./build.sh --debug         debug configuration
#   ./build.sh --arm64         for Apple silicon only (--x86_64 for Intel)
#   ./build.sh --universal     arm64 + x86_64
#
# macOS ties the Screen Recording permission to the signature, so a stable one saves
# you from granting it again after every build. In order of preference:
#   SIGN_IDENTITY              any certificate you name, or - for ad hoc
#   the release certificate    if tools/make_certificate.sh made one on this Mac
#   "Apple Development"        the first one in your keychain
#   ad hoc                     otherwise
set -euo pipefail
cd "${0:A:h}"
name=Karecik
version=$(<VERSION)
config=release; install=0; open=0; arch=()
for arg in "$@"; do case $arg in
  --debug) config=debug ;;
  --install) install=1 ;;
  --open) install=1; open=1 ;;
  --arm64|--x86_64) arch=(--arch ${arg#--}) ;;
  --universal) arch=(--arch arm64 --arch x86_64) ;;
  *) echo "unknown option $arg"; exit 2 ;;
esac; done

swift build -c $config --product $name $arch
bin="$(swift build -c $config $arch --show-bin-path)/$name"

app="dist/$name.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin" "$app/Contents/MacOS/$name"
# Debug symbols carry the paths of whoever built it.
[[ $config == release ]] && strip -Sx "$app/Contents/MacOS/$name"
sed -e "s/__VERSION__/$version/" -e "s/__BUILD__/$(date +%Y%m%d%H%M)/" Info.plist.in > "$app/Contents/Info.plist"
if [[ ! -f Resources/Assets.car || -n "$(find Icon -newer Resources/Assets.car | head -1)" ]]; then tools/make_icon.sh; fi
cp -XR Resources/ "$app/Contents/Resources/"
xattr -cr "$app"

signing="${SIGNING_FOLDER:-$HOME/Library/Application Support/Karecik Signing}"
keychain="$signing/signing.keychain-db"
identity="${SIGN_IDENTITY:-}"; from=()
if [[ -z "$identity" && -f "$keychain" ]]; then
  security unlock-keychain -p "$(<"$signing/password")" "$keychain"
  identity=$(security find-identity -p codesigning "$keychain" | grep -m1 -oE '[0-9A-F]{40}')
  from=(--keychain "$keychain")
elif [[ -z "$identity" ]]; then
  identity=$(security find-identity -v -p codesigning 2>/dev/null | grep -m1 -o '"Apple Development: [^"]*"' | tr -d '"' || true)
fi
codesign --force --options runtime --entitlements Karecik.entitlements $from --sign "${identity:--}" "$app"
echo "built $app $version"

if (( install )); then
  (( open )) && { osascript -e "quit app \"$name\"" >/dev/null 2>&1 || true; sleep 0.5; }
  # Over the copy that is already there, so there is never a second one.
  folder=~/Applications; [[ -d /Applications/$name.app ]] && folder=/Applications
  mkdir -p $folder
  rm -rf $folder/$name.app
  ditto "$app" $folder/$name.app
  echo "installed $folder/$name.app"
  (( open )) && open $folder/$name.app
fi
exit 0
