#!/bin/zsh
# Prints the changelog section of the version in VERSION. Fails when it is missing or, given a tag, when the tag differs.
#   tools/release-notes.sh [v1.0.0]
set -euo pipefail
cd "${0:A:h:h}"
version=$(<VERSION)
[[ -z "${1:-}" || "$1" == "v$version" ]] || { echo "tag $1 does not match VERSION $version" >&2; exit 1; }
notes=$(awk -v head="## [$version]" 'index($0, "## [") == 1 { on = index($0, head) == 1; next } /^\[.*\]: / { on = 0 } on' CHANGELOG.md)
[[ -n "${notes//[[:space:]]/}" ]] || { echo "CHANGELOG.md has no notes for $version" >&2; exit 1; }
print -r -- "$notes"
