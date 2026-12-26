#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
umask 077
mkdir -p .release-signing config
for path in config/update-signing.json .release-signing/sparkle-{private,public}-key; do
    if [[ -e "$path" ]]; then echo "Refusing to replace existing update signing material" >&2; exit 1; fi
done
swift scripts/create-update-key.swift .release-signing/sparkle-private-key .release-signing/sparkle-public-key
python3 - <<'PY'
import json, pathlib
public = pathlib.Path(".release-signing/sparkle-public-key").read_text().strip()
with open("config/update-signing.json", "x") as config:
    json.dump({"sparklePublicKey": public}, config, indent=2)
    config.write("\n")
PY
chmod 644 config/update-signing.json
