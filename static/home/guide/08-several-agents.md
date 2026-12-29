# 8. several agents

## write longer messages

The tag is good for one line. For more, open a text that has no file:

1. Replace the line after the bar of the tag of `practice/plan.md` with `+Plan` and press Enter. Any name that starts with a plus works.
2. Write your message in the window.
3. Click `Send`, or press Cmd+Enter. The agent gets the text, and the window is empty for the next one. `Undo` brings the text back.

If you select words, `Send` sends only those.

A busy agent reads your message at its next step. `Now`, or Cmd+Shift+Enter, interrupts the agent, and it continues with your text.

The right side of the tag shows which agent gets the text. It is the agent that you wrote to last. To choose another one, write its name after the bar.

You can send notes in the same way: `+Notes` has `Send` and `Now` too. Type `watch +Notes` to an agent, and it reads each new note when you add it.

## start more agents

Run `Agent` again. Each agent has its own window, such as `+Agent2`, and all of them can work at the same time.

Agents can start other agents, send them messages and wait for them. So you can talk to one agent and let it share the work. Send it this message as it is, and the agent opens the column and the windows:

> Start two agents in column 3. One finds what the weather is like in spring, the other proposes three museums. Wait for both, then write a short plan for the trip.

The first agent chooses the program for the others, often `Claude`. If you have no key of Anthropic, name your company and model in the message.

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
