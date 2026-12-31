#!/bin/sh
# trial/all.sh OUT JOBS FIRST LAST: the runs FIRST to LAST of each task with each text, JOBS at the same time. A run that has its result is not done again.
set -u
out=$1 jobs=$2 first=$3 last=$4
for n in $(seq "$first" "$last"); do
  for task in unsaved show changed far place close shell ask years selection copy sort longest move build insert; do
    for arm in ${ARMS:-tools files acme4}; do
      [ -s "$out/$arm-$task-$n.json" ] || echo "$arm $task $n $out"
    done
  done
done | xargs -P "$jobs" -L 1 trial/one.sh
