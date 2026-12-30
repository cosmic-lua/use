# 8. several agents

## write longer messages

The tag is good for one line. For more, use `Say`:

1. Type `Say` after the bar of the tag of the agent and press Enter. The window `+Say` opens below the agent.
2. Write your message there. Enter begins a new line, and the text scrolls.
3. Press Cmd+Enter, or click `Send`. The agent gets the text, and the window is empty for the next one. `Undo` brings the text back.

If you select words, `Send` sends only those.

`Comments` in the tag of `+Say` puts the open comments into the text. Change them as you like, then send them. Nothing goes to the agent before that.

A busy agent reads your message at its next step. `Now`, or Cmd+Shift+Enter, interrupts the agent, and it continues with your text.

The name after the bar of `+Say` is the agent that gets the text. To write to another one, change the name there. Tab completes it, and an id works too. The right side of the tag shows who gets the text. Without a name there, `Send` sends nothing.

There is one window `+Say`. If you run `Say` again, you go to it, and its text and its agent stay. If you closed that agent, `+Say` gets another one. If no `+Say` is open, `Say +Agent2` in the tag of a file or the page opens it for that agent.

Any text without a file can go to an agent in the same way. Type a name that starts with a plus, such as `+Plan`, after the bar of a tag and press Enter. If you name no agent after the bar of `+Plan`, `Send` goes to the agent that you wrote to last.

[Comments](06-comments.md) do not belong to one agent. Each agent can work on them: click `Comments` in its tag, or give each agent another folder, such as `Comments practice/`. Each answer has the name of the agent that wrote it.

## start more agents

Run `Agent` again. Each agent has its own window, such as `+Agent2`, and all of them can work at the same time.

Agents can start other agents, send them messages and wait for them. So you can talk to one agent and let it share the work. Send it this message as it is, and the agent opens the column and the windows:

> Start two agents in column 3. One finds what the weather is like in spring, the other proposes three museums. Wait for both, then write a short plan for the trip.

The first agent usually starts others of its own kind. To get other ones, name them in the message, such as `Claude` or `Gemini neon`.

The new agents stay in a column that waits. Your view does not change. The number of that column at the top right shows how they do:

- A filled number means that an agent needs you.
- A dashed line below means that an agent works.
- A wave below means that something failed.
- A full line below means that an agent is done.

Move the mouse over the number to read it in words.

The wave and the full line go away when you have seen the window.

Click the number to look at them. You can read each transcript and write to each agent.

To see how agents do this, read [windows as files](win.md). Your own programs can do the same.

Next: [Programs](09-programs.md)
