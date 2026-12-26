#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
updates="${1:?Updates directory required}"
key_file="${2:?Private key file required}"
version="$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)"
sparkle_bin="$(bash scripts/sparkle-path.sh bin)"
"$sparkle_bin/generate_appcast" --ed-key-file "$key_file" \
    --download-url-prefix "https://github.com/azu/skyd/releases/download/v$version/" \
    --maximum-deltas 0 "$updates"
bash scripts/test-update-signatures.sh "$updates" "$key_file" "$version"
