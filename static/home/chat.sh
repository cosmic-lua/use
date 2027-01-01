# A conversation with an agent in this window, out of files alone: /mnt/acme has what the person types, and /mnt/agent has the agent. For the trial.
#
#     sh /use/chat.sh                  begins one with Claude Code of the computer
#     sh /use/chat.sh claude/haiku     does the same with a model
#     sh /use/chat.sh echo             does the same with a service that only says your words again
#     sh /use/chat.sh claude 'tools none'   sets more than the model
#     sh /use/chat.sh ID               goes on with one of /mnt/agent/index
#
# Enter breaks the line, and Send in the tag sends the text.
cd /mnt/acme/$winid
if [ -d "/mnt/agent/${1:-claude}" ]; then
  id=$1
  cat /mnt/agent/$id/body > cons
else
  exec 3<> /mnt/agent/new/ctl
  read name id <&3
  printf 'model %s\n%s\n' "${1:-claude}" "$2" >&3
  exec 3>&-
  echo "conversation $id" > cons
fi
echo holdon > consctl
while text=$(cat cons); do
  printf '%s' "$text" > /mnt/agent/$id/cons
  cat /mnt/agent/$id/cons > cons 2>&1
  echo > cons
done
