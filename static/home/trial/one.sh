#!/bin/sh
# trial/one.sh VARIANT TASK N OUT: one run, with the Claude Code in PATH. Runs in static/home. COSMIC names the cosmic.
set -u
work=$(mktemp -d "${TRIAL_TMP:-/tmp}/trial-XXXXXX"); mkdir -p "$4" "$work/claude" ${TRIAL_TMP:-/tmp}/trial-path
for c in sh uname id stat mkdir rm sha256sum chmod ln mv dd tail head cat mktemp wc sort tr sleep grep sed cut ls env tee seq tac base64 basename dirname; do ln -sfn "$(command -v /usr/bin/$c || command -v /bin/$c)" ${TRIAL_TMP:-/tmp}/trial-path/$c; done
(cd "$work/claude" && exec "$COSMIC" machine --listen "$work/computer.sock") >/dev/null 2>"$work/machine.err" & machine=$!
until [ -S "$work/computer.sock" ]; do sleep 0.1; done
export SOCKET=$work/computer.sock DESK_PATH=${TRIAL_TMP:-/tmp}/trial-path COSMIC_TREE=. COSMIC_TEST_SANDBOX=0 USE_ROOT=../.. DESK_CACHE=${DESK_CACHE:-${TRIAL_TMP:-/tmp}/trial-cache} TMPDIR=$work
timeout 280 "$COSMIC" trial/run.tl "$1" "$2" "$3" "$4" 2>"$4/$1-$2-$3.err" || echo "FAILED $1 $2 $3: $(head -c 300 "$4/$1-$2-$3.err")"
kill $machine; wait $machine 2>/dev/null; rm -rf "$work"
