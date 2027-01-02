#!/bin/sh
# trial/all.sh OUT JOBS FIRST LAST [VARIANT...]: the runs FIRST to LAST of each task with each variant, JOBS at the same time. A run that has its result is not
# done again.
set -u
out=$1 jobs=$2 first=$3 last=$4; shift 4
[ $# -gt 0 ] || set -- now run both
for n in $(seq "$first" "$last"); do
  for task in ${TASKS:-edit unsaved rename sales comments app search users windows steps this start wait places state columns fix docs git large move logs diff stop}; do
    for variant in "$@"; do
      [ -s "$out/$variant-$task-$n.json" ] || echo "$variant $task $n $out"
    done
  done
done | xargs -P "$jobs" -L 1 trial/one.sh
