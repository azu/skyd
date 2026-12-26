#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export PATH="$tmp:$PATH" LOG="$tmp/log"
cat > "$tmp/ssh" <<'MOCK'
#!/bin/bash
echo "$*" >>"$LOG"
exit "${MOCK_EXIT:-0}"
MOCK
printf '#!/bin/bash\nexit 0\n' > "$tmp/sleep"
chmod +x "$tmp/ssh" "$tmp/sleep"
for action in on off status; do
    ./bin/skyd-remote mini "$action"
    tail -1 "$LOG" | grep -q "Skyd\" $action$"
done
[[ $(grep -c caffeinate "$LOG") == 1 ]]
: > "$LOG"
if MOCK_EXIT=255 ./bin/skyd-remote mini on 2>/dev/null; then exit 1; fi
[[ $(wc -l < "$LOG") == 5 ]]
: > "$LOG"
if MOCK_EXIT=1 ./bin/skyd-remote mini on; then exit 1; fi
[[ $(wc -l < "$LOG") == 1 ]]
if ./bin/skyd-remote mini on invalid 2>/dev/null; then exit 1; fi
if ./bin/skyd-remote -bad status 2>/dev/null; then exit 1; fi
if ./bin/skyd-remote mini invalid 2>/dev/null; then exit 1; fi
echo "remote command and retry checks passed"
