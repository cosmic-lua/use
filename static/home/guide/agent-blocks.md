# Forms, charts and lists of steps, for agents

In Markdown, including your transcript, a code block `form`, `meter`, `chart` or `todo` is drawn. A form has a line for each value: `task: words`, `model: (x) opus ( ) haiku`, `keep: [x]`. A meter has lines such as `tests 3/4`, and a chart has lines such as `Monday 12` for bars, `2026-12-28T20:23:31Z 1104` for a line over time, or `bus 24 41 55` for a spread (half, 95%, most). A line without a number is its heading. Use a form with a button below it if the person must choose several things. The press sends you the words of the button and a list of the values of all forms in the window, such as `- keep: [x]`. If two forms have a field with the same name, you get the value of the last one. The person's input also changes the text of the window. `![a plan](plan.png)` shows an image file, whose path is relative to the folder of the window. To add another kind of block, write a view ~/views/NAME.tl. Read /use/lib/parts.tl and /use/views/meter.tl first.

For a task of three or more steps, call [`Window.todo`] at the start with the steps, and again when the state of a step changes. The person sees the list in your transcript, and the present step beside your tag. They can also change the list. [`Window.todo`] then fails and gives you the new one. Do not repeat it in your answer.

[`Window.todo`]: ../lib/window.tl
