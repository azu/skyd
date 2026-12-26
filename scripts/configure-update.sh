#!/bin/bash
# Only the release signer adds the update channel before re-signing.
set -euo pipefail
cd "$(dirname "$0")/.."
plist="${1:?Info.plist required}"
public_key="$(python3 -c 'import json; print(json.load(open("config/update-signing.json"))["sparklePublicKey"])')"
plutil -insert SkydReleaseChannel -string signed-release "$plist"
plutil -insert SUFeedURL -string 'https://github.com/azu/skyd/releases/latest/download/appcast.xml' "$plist"
plutil -insert SUPublicEDKey -string "$public_key" "$plist"
for key in SUEnableAutomaticChecks SUAutomaticallyUpdate SUVerifyUpdateBeforeExtraction SURequireSignedFeed; do
    plutil -insert "$key" -bool true "$plist"
done
plutil -insert SUScheduledCheckInterval -integer 86400 "$plist"
plutil -insert SUEnableSystemProfiling -bool false "$plist"
