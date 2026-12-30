#!/bin/zsh
# Karecik promises: no connection unless the user turns on upload. Networking APIs may
# therefore appear only in the upload files.
set -euo pipefail
cd "${0:A:h}/.."
hits=$(grep -rnE 'URLSession|NWConnection|CFSocket|import Network|WKWebView' Sources --include='*.swift' | grep -vE '/[A-Za-z]*Upload[A-Za-z]*(/|\.swift)' || true)
[[ -z "$hits" ]] && { echo "ok: networking only in upload code"; exit 0; }
echo "networking outside upload code:"; echo "$hits"; exit 1
