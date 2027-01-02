#!/bin/sh
# trial/one.sh VARIANT TASK N OUT: one run, with the Claude Code in PATH. Runs in static/home. COSMIC names the cosmic.
set -u
base=${TRIAL_TMP:-/tmp}
work=$(mktemp -d "$base/tr-XXXXXX"); mkdir -p "$4" "$work/claude" "$work/state" "$base/trial-path"
for c in sh uname id stat mkdir rm sha256sum chmod ln mv dd tail head cat mktemp wc sort tr sleep grep sed cut ls env tee seq tac base64 basename dirname; do ln -sfn "$(command -v /usr/bin/$c || command -v /bin/$c)" "$base/trial-path/$c"; done
sockets=$work/state/cosmic/srv
(cd "$work/claude" && XDG_STATE_HOME=$work/state exec "$COSMIC" serve claude) >/dev/null 2>"$work/service.err" & service=$!
n=0; until [ -S "$sockets/claude.sock" ] || [ $n -gt 100 ]; do sleep 0.1; n=$((n+1)); done
export XDG_STATE_HOME=$work/state XDG_CACHE_HOME=${TRIAL_XDG_CACHE:-$base/trial-xdg} HOME_WAS=$HOME CLAUDE_SOCKET=$sockets/claude.sock DESK_PATH=$base/trial-path COSMIC_TREE=. COSMIC_TEST_SANDBOX=0 USE_ROOT=../.. DESK_CACHE=${DESK_CACHE:-$base/trial-cache} TMPDIR=$work
here=$(pwd); mkdir -p "$4"; out=$(cd "$4" && pwd)
# The whole run is in a `cosmic machine` of its own, with a disk.
timeout 280 "$COSMIC" machine --name run sh -c "cd '$here' && exec '$COSMIC' trial/run.tl '$1' '$2' '$3' '$out'" 2>"$4/$1-$2-$3.err" || echo "FAILED $1 $2 $3: $(head -c 300 "$4/$1-$2-$3.err") $(head -c 200 "$work/service.err")"
kill $service; wait $service 2>/dev/null; rm -rf "$work"
