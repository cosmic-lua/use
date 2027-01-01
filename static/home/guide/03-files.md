# 3. files

Your files are in the home folder, [~/](~/). They stay in this browser. A window shows one file, and its tag starts with the name of the file.

## try it

1. Open [practice/plan.md](~/practice/plan.md). You can change it as you like. The guide uses it in several parts.
2. Click `Source` in its tag. A Markdown file opens as rendered text, and `Source` shows its source.
3. Correct the word `teh` near the end. `Put` and `Undo` light up in the tag.
4. Click `Put` or press Cmd+S to save the file, then `View` to see it rendered.
5. Move the pointer over the text, and click the sign after the words of a heading. The section collapses, and a second click opens it. The file does not change. With Option, the click is for all headings of that level.

## open and make files

- Click a link to a file or a folder. A folder opens as a list of its files, each with its size, the time of its last change and a link. For a folder in the list, the number of its files is in place of the size. A click on a time shows it in full.
- Click `size`, `changed` or `name` at the top of such a list to sort by it. A second click turns the order around.
- Type `*.md` after the bar to list only the names that end in `.md`. A `*` stands for any text, also in a name with a folder, such as `/use/guide/*win*`.
- Press Cmd+P and type a few letters of a name, such as `plan`. A list shows the windows and files that fit. Up and Down choose, and Enter goes there. `Go plan` in any tag does the same, and `plan:5` goes to line 5.
- Type the name of a file after the bar of a tag and press Enter. A number after the name, such as in `~/home.md:5`, is a line of the file.
- Type `New list.md` to make a file. An empty window opens, and `Put` makes the file. If the file exists, `New` opens it.
- Click `New` without a name to open an empty window in the same folder. Its tag starts with the folder. Write the name of the file after it, or click `Put`: the first words of the text become the name, and a second `Put` stores the file.
- If a file has a byte that is not text, as a damaged log can, the window shows a box for it. `Put` saves that byte as it was.
- `Get` loads the file again, for example after a program changed it.

A window works in the folder of its file, and a name that you type begins there. If you type `New list.md` in the tag of `practice/plan.md`, you get `practice/list.md`. A name that begins with `~/` begins in the home folder, in every window.

The programs and the guide are in [/use](/use/), and not in the home folder. Each start restores that folder, so keep your files in the home folder. [Your page](11-your-page.md) says how to change a program.

To delete a file, type `rm list.md`. It prints nothing if it worked. `Del` closes only the window, and the file stays.

## earlier texts

The folder [/n/dump](/n/dump/) has all your files as they were at the start of each day, or when you first opened the page on that day. A file there has its whole path: on 31 December, `~/practice/plan.md` was `/n/dump/2026/1231/machine/practice/plan.md`. A comment or a drawing also keeps the saved text that it is on, in a folder such as `12311`. You cannot change these files, but you can copy them:

```sh
cp /n/dump/2026/1231/machine/practice/plan.md ~/practice/plan.md
```

So a file that you delete or change is still there. To delete it for good, also remove the days that have it: `rm -r /n/dump/2026/1231`. Their space is then free for new files. Only the files in `~/.cache`, such as the history of the clipboard, are never there.

## run lines from a text

You can keep commands in a file and run them from there:

- Cmd+Enter runs the selected text, which can have several lines.
- In a text that you edit, Cmd+Enter without a selection runs the line at the cursor.

## tables

To make a table in a Markdown text, write its heading, a line of dashes and its rows:

```
| what | who | cost |
| :--- | --- | --- |
| tickets | Ana | 120 |
| a map | Ben | 9 |
```

The text in a column is at the right. With `:---` it is at the left, and with `:---:` in the middle.

## images

Paste an image, or drop a file on a window. The page stores the file in the folder of that window and opens it in a new window.

To show an image in a Markdown text, write `![a plan](plan.png)`.

An SVG image is text too. `Source` shows its source, and `View` shows the image, also before you save it.

A file that ends with `.diff` or `.patch` shows each changed file with its added and removed lines. `Source` shows its source.

Next: [Selecting and finding](04-selecting.md)
