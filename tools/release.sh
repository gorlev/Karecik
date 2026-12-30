#!/bin/zsh
# Tests, builds both disk images, and drafts the GitHub release for the version in VERSION.
# Runs on the Mac that holds the release certificate, so its key never leaves that Mac.
set -euo pipefail
cd "${0:A:h:h}"
tag="v$(<VERSION)"
[[ -f "${SIGNING_FOLDER:-$HOME/Library/Application Support/Karecik Signing}/signing.keychain-db" ]] || { echo "no release certificate on this Mac"; exit 1; }
[[ -z "$(git status --porcelain)" ]] || { echo "commit your changes first"; exit 1; }
git fetch -q origin main
[[ "$(git rev-parse HEAD)" == "$(git rev-parse origin/main)" ]] || { echo "push main first"; exit 1; }
tools/release-notes.sh "$tag" > dist/notes.md
swift test
tools/make_dmg.sh
(cd dist && shasum -a 256 Karecik-*.dmg > checksums.txt)
gh release create "$tag" dist/Karecik-*.dmg dist/checksums.txt --draft --target main --title "Karecik ${tag#v}" --notes-file dist/notes.md
