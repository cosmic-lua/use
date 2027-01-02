# 7. an agent

An agent is a program that gives your words to a model, and does the work that the model decides on. It can read and change your files and windows, run commands, and write programs. It does this without asking first. You can undo its changes to texts in windows. You cannot undo what its commands do, such as deleting a file.

## start one

You need a key of a company that has models: Anthropic, Google, OpenAI or OpenRouter. With Claude Code on your computer you need none: see below.

1. Open [practice/plan.md](~/practice/plan.md). An agent works in the folder of the window that starts it.
2. Type `Agent` after the bar of its tag and press Enter. The window `practice/+Agent` opens and lists the models.
3. Click a model. For a model of OpenRouter, type its name in the field at the bottom of the window and press `Send`.
4. A field for the key appears in the body of the window. Type your key there and press Enter.

If the agent says that a request failed, its message gives the reason, such as an account without credit. `Key` and `Model` in its tag let you choose again.

The key is stored outside the reach of programs. An agent can use the key, but it cannot read it or send it to another place.

`Gemini`, `GPT` and `OpenRouter` start an agent of that company, and `Agent anthropic` one of Anthropic. You can add a model and an effort, such as `Gemini neon high`. `Agent neon high` does the same.

## use Claude Code

If your computer has Claude Code, it can be the agent. Then you need no key here, because it uses its own sign-in. Type `Claude`, or `Claude opus high`.

For this, start two programs on your own computer, each in its own terminal, and open the address that the second one prints:

```
cosmic serve agent
cosmic machine --page 8100 --service agent
```

Both kinds of agent have the same tools: they work in this machine and not on the files of your computer. The first line of the window says which one answers:

- `opus answers here by the API of Anthropic`: the agent of cosmic, with your key.
- `claude/opus answers at your computer`: Claude Code on your computer.

Your computer keeps the conversations with Claude Code, in `/n/agent` here. `Agents` lists them below those of this page.

Claude Code works on if you close the page. Only a command that it runs in this machine then fails. The window shows later what it did, at the latest with your next message. An agent with your key stops with the page.

## have the same agents on all your machines

One computer of your [tailnet](12-connections.md) can serve the conversations for all your machines. Run this there. It joins the tailnet as a machine of its own with the name `agent`, and prints where you sign it in the first time, and its address. If the tailnet has another machine with that name, the address has a name such as `agent-1`:

```sh
cosmic serve agent --hostname agent
```

If it says that there is no such option, the `cosmic` there is older than this option: install a newer release. Claude Code answers too if that computer has it. Then add this line to your script [namespace](/use/namespace), as in [Connections](12-connections.md), on each machine, and load the page again:

```sh
mount -l tcp://agent:564 /mnt/agent
```

`Agents` and `Agent` now work with those conversations, and this page serves none of its own. The agents use the keys and the Claude Code of the computer that serves, and this page needs none. If you close the window, the agent works on, and the next window shows what it did, on any machine.

An agent that you begin here works with the files of the computer that serves, and while a window here shows it, also with this page. A program there runs for it only if that computer serves with `--commands`.

## give it work

Type in the field at the bottom of the agent's window. Press Enter or click `Send`. Shift+Enter begins a new line. On a phone or a tablet, Enter begins a new line. If you prefer that everywhere, write `enter = "line"` in [settings.tl](/use/settings.tl), and Cmd+Enter then sends. Try these messages, one after the other:

- `Which of the things to bring does a cat like?`
- `Add a section about the weather to the plan.`

A busy agent with your key reads your message at its next step, and Claude Code after its answer. Cmd+Shift+Enter interrupts the agent, and it continues with your text. For one line, you can also type after the bar of the tag and press Enter.

The page highlights what the agent changes. `Undo` in the tag of the plan reverses the last change, and each further click the change before it.

Now make two comments on the plan, as in [Comments](06-comments.md). Then click `Work` in the tag of the agent. The agent does what each comment asks, answers it, and closes it. If it has a question, it leaves the comment open for your answer.

An agent works on comments only when you say so. `Work` gives it those on all open windows, but not those on the transcript of another agent. To choose, type a folder or a text after the word: `Work practice/` gives it those on all files of that folder.

## see what it does

The body of its window is the transcript. What the agent did between two texts is one line there, such as `3 actions, 1 failed`, with the time that it took. Click the line to see each action. Before an action, `✓` is done, `✗` has failed, with the reason below it, and `●` is in progress. Click that sign to see the program and its whole output in the window `+Output`.

For a longer task, the agent writes a list of steps, and its actions are below their step: `○` waits, `●` is in progress, `✓` is done and `?` needs you. The step of now is also above the field for your message. At the end, the list is one line, such as `3 steps done`. Only the agent changes the list: if you want other steps, tell it.

The last line of each answer says when it ended and how long it took. Click the time to see the date.

If you paste or drop an image in the window of an agent, its name goes into your next message, and the agent can look at it. It can also look at a window or at the page, for example after it changed an app: ask it to.

You can select words in the transcript and comment on them too. The next `Work` gives them to this agent.

The box with the letter, at the left of the tag, shows the state. It is gray while the agent works, blue when an answer is ready, and orange when the agent needs you. The right side of the tag shows how many steps are done and how long the agent works, such as `2/3 54s`. If it does not work, that place shows how full its context is, from 10% on. Click it to see that after each answer, with the tokens and the price. You can also type `Context` in any tag, with the id of a conversation.

- `Del` takes the window away. If the agent is working, it goes on with its tools and the window only leaves the page: `List` shows it until the answer is there. If the agent needs you or fails, the window comes back. Another `Del` in `List` closes it at once, and the agent still works on: `Agents` shows its conversation again.
- `Stop` ends the answer, and the messages that wait get none. If the agent is idle, `Stop` ends the program of the window. The conversation stays.
- `Work` gives the open comments to the agent.
- `Model`, `Effort` and `Key` change what you chose at the start. `Effort` is how much the model thinks before it answers.

## find it again

The machine stores each conversation, also after you close the window. The first line of the window has its id, such as `k3x9a7bq`:

- `Agents` lists all conversations. Click one to show it.
- `Agent k3x9a7bq` shows the conversation in a window again. Two windows can show the same one.
- `Agents list` prints those of this page for a script. The folder `/mnt/agent/k3x9a7bq` has one as files.
- `echo archive > /mnt/agent/k3x9a7bq/ctl` takes one out of the list, and `rm -r /mnt/agent/k3x9a7bq` deletes it.

Each one is also a session in the database of `cosmic agent`, with the same id. The database has your words, the answers, and each command with the output that the model received. This is so for every company. If another computer serves the conversations, its database has them. Your computer has those with Claude Code: its folder here is `/n/agent`, and the lines below show them in a terminal there. Type these lines after the bar of the tag of `plan.md`:

- `cosmic agent sessions` lists the sessions of this folder, with their ids, such as `k3x9a7bq`.
- `cosmic agent show --session k3x9a7bq --full` shows session `k3x9a7bq`.
- `cosmic sql ~/.local/share/cosmic/agent/sessions.db "SELECT id, cwd, model FROM sessions"` lists the sessions of all folders.

You can also ask an agent, such as `What did I ask about the weather last week?`.

## change how it works

The file [agent.md](/use/agent.md) has the first text that each new agent gets, also Claude Code. To add your own preferences, run `cp /use/original/agent.md ~` and change [your copy](<!~/agent.md>). Keep the file below 3,500 characters, because Claude Code reads only the start of a longer one. For longer preferences, write a file of their own and name it there. The pages for details, such as [agent-apps.md](agent-apps.md), are beside this one, and an agent reads them when it needs them.

Next: [Several agents](08-several-agents.md)
