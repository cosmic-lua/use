# The commands that each line of the shell has. Add your own, or change these: the next line that runs has them.
# A word in a tag runs one too.

win() { cosmic /use/win.tl "$@"; }

# Agents. Agent asks which model it is to be. After a name can stand a model, and how hard it is to think: Claude opus high.
Agent() { cosmic /use/agent.tl any "$@"; }
Claude() { cosmic /use/agent.tl anthropic "$@"; }
Gemini() { cosmic /use/agent.tl gemini "$@"; }
GPT() { cosmic /use/agent.tl openai "$@"; }
OpenRouter() { cosmic /use/agent.tl openrouter "$@"; }

# A script has these commands too. COMMANDS is the name of this file.
sh() {
  case "$1" in
    -*|"") cosmic sh "$@" ;;
    */*) cosmic sh -c '. "$COMMANDS"; . "$0"' "$@" ;;
    *) cosmic sh -c '. "$COMMANDS"; . "./$0"' "$@" ;;
  esac
}
