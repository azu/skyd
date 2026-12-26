#!/bin/bash
# No access to real keys, installed apps, or the live build.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp"/{bin,Resources,dist/Skyd.app,Applications/Skyd.app}
cp bin/build "$tmp/bin"
mkdir -p "$tmp/scripts" "$tmp/.build/artifacts/sparkle/Sparkle/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework"
cp scripts/{sparkle-path,sign-app}.sh "$tmp/scripts/"
cp -R Resources/Info.plist Resources/*.lproj "$tmp/Resources/"
cd "$tmp"
export HOME="$tmp" PATH="$tmp/bin:$PATH"
unset SKYD_SIGN_IDENTITY
echo original > dist/Skyd.app/marker
echo original > Applications/Skyd.app/marker
cat > bin/security <<'MOCK'
#!/bin/bash
echo "0 valid identities found"
MOCK
cat > bin/swift <<'MOCK'
#!/bin/bash
echo "$PWD"
MOCK
cat > bin/codesign <<'MOCK'
#!/bin/bash
case "$1" in
  --force) [[ "$SKYD_SIGN_IDENTITY" != broken ]] || exit 1 ;;
  -d)
    case "$3" in
      */.skyd.*/*) echo 'designated => identifier "new"' ;;
      *) echo 'designated => identifier "old"' ;;
    esac ;;
esac
MOCK
chmod +x bin/{security,swift,codesign}
touch Skyd
for mode in build install; do
    if bin/build "$mode" 2>log; then exit 1; fi
    grep -q '固定の署名 ID' log
    if SKYD_SIGN_IDENTITY=- bin/build "$mode" 2>log; then exit 1; fi
    if SKYD_SIGN_IDENTITY=broken bin/build "$mode" 2>log; then exit 1; fi
    if SKYD_SIGN_IDENTITY=new bin/build "$mode" 2>log; then exit 1; fi
    grep -q '署名要件が異なる' log
    grep -q original dist/Skyd.app/marker
    grep -q original Applications/Skyd.app/marker
done
echo 'Signing failure and identity-change guards passed'
