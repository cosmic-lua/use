# 8. several agents

## write longer messages

The tag is good for one line. For more, open a text that has no file:

1. Replace the line after the bar of the tag of `practice/plan.md` with `+Plan` and press Enter. Any name that starts with a plus works.
2. Write your message in the window.
3. Click `Send`, or press Cmd+Enter. The agent gets the text, and the window is empty for the next one. `Undo` brings the text back.

If you select words, `Send` sends only those.

A busy agent reads your message at its next step. `Now`, or Cmd+Shift+Enter, interrupts the agent, and it continues with your text.

The right side of the tag shows which agent gets the text. It is the agent that you wrote to last. To choose another one, write its name after the bar.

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
