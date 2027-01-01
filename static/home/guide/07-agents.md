# 7. an agent

An agent is a program that gives your words to a model, and does the work that the model decides on. It can read and change your files and windows, run commands, and write programs. It does this without asking first. You can undo its changes to texts in windows. You cannot undo what its commands do, such as deleting a file.

## start one

You need a key of a company that has models: Anthropic, Google, OpenAI or OpenRouter. With Claude Code on your computer you need none: see below.

1. Open [practice/plan.md](~/practice/plan.md). An agent works in the folder of the window that starts it.
2. Type `Agent` after the bar of its tag and press Enter. The window `practice/+Agent` opens and lists the models.
3. Click a model. For a model of OpenRouter, type its name after the bar of the tag of the agent.
4. A field for the key appears in the body of the window. Type your key there and press Enter.

If the agent says that a request failed, its message gives the reason, such as an account without credit. `Key` and `Model` in its tag let you choose again.

The key is stored outside the reach of programs. An agent can use the key, but it cannot read it or send it to another place.

`Gemini`, `GPT` and `OpenRouter` start an agent of that company, and `Agent anthropic` one of Anthropic. You can add a model and an effort, such as `Gemini neon high`.

## use Claude Code

If your computer has Claude Code, it can be the agent. Then you need no key here, because it uses its own sign-in. Type `Claude`, or `Claude opus high`.

For this, run `cosmic machine --page 8100` in a terminal on your own computer. It works on the page whose address it prints, and in the app for the Mac: `Claude` says there how to sign in. Another program can give the page only Claude Code, at the socket `/run/claude.sock`. If it answers at another path, write that path as `claude_socket` in [settings.tl](/use/settings.tl). Both kinds of agent have the same tools: they work in this machine and not on the files of your computer. The first line of the window says which one answers:

- `claude-opus-5-6 answers here by the API of Anthropic`: the agent of cosmic, with your key.
- `claude/opus answers here by Claude Code`: Claude Code on your computer.

## give it work

Type in the field at the bottom of the agent's window. Enter begins a new line there. Click `Send`, or press Cmd+Enter (Ctrl+Enter if you have no Mac). Try these messages, one after the other:

- `Which of the things to bring does a cat like?`
- `Add a section about the weather to the plan.`

A busy agent reads your message at its next step. Cmd+Shift+Enter interrupts the agent, and it continues with your text. For one line, you can also type after the bar of the tag and press Enter.

The page highlights what the agent changes. `Undo` in the tag of the plan reverses the last change, and each further click the change before it. The agent sees that you did this.

Now make two comments on the plan, as in [Comments](06-comments.md). Then click `Comments` in the tag of the agent. The agent does what each comment asks, answers it, and closes it. If it has a question, it leaves the comment open for your answer.

An agent works on comments only when you say so. `Comments` gives it those on all open windows, but not those on the transcript of another agent. To choose, type a folder or a text after the word: `Comments practice/` gives it those on all files of that folder.

## see what it does

The body of its window is the transcript. The actions of the agent are one line there. Click the line to see each action. For a longer task, the agent also shows a list of its steps: `○` waits, `▸` is in progress, `✓` is done and `?` needs you. Click a sign to set a step to done, or back. The agent sees your change.

You can select words in the transcript and comment on them too. The next `Comments` gives them to this agent.

The box with the letter, at the left of the tag, shows the state. Its lower edge is a dashed line while the agent works, and a full line when an answer is ready. The box is filled when the agent needs you. The right side of the tag shows the step of the agent's list and how long it works.

- `Stop` ends the current step. If the agent is idle, `Stop` ends the agent.
- `Comments` gives the open comments to the agent.
- `Model`, `Effort` and `Key` change what you chose at the start. `Effort` is how much the model thinks before it answers.

## find it again

The machine stores the conversation of each window as a session in the database of `cosmic agent`, also after you close the window. The id of the session is the id of the window. The database has your words, the answers, and each command with the output that the model received. This is so for every company, and for Claude Code. Type these lines after the bar of the tag of `plan.md`:

- `cosmic agent sessions` lists the sessions of this folder, with their ids, such as `k3x9a7bq`.
- `cosmic agent show --session k3x9a7bq --full` shows session `k3x9a7bq`.
- `cosmic sql ~/.local/share/cosmic/agent/sessions.db "SELECT id, cwd, model FROM sessions"` lists the sessions of all folders.

You can also ask an agent, such as `What did I ask about the weather last week?`. To delete all sessions, close the agents and run `rm ~/.local/share/cosmic/agent/sessions.db*`.

## change how it works

The file [agent.md](/use/agent.md) has the instructions that each new agent gets. To add your own preferences, run `cp /original/agent.md ~` and change [your copy](<!~/agent.md>).

Next: [Several agents](08-several-agents.md)
