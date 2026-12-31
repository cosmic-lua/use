# Runs a command on the computer of cmd/try, out of files alone: `sh oncomputer.sh uname -a`. For the trial.
{ read id; echo "exec $*" >&0; cat /n/cmd/$id/data; } <> /n/cmd/clone
