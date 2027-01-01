# 4. selecting and finding

Most work here starts with a selection. You select words to comment on them, to change them, or to show them to an agent.

## select

Each extra click selects more:

- Two clicks select a word, or a whole name such as [`practice/plan.md`].
- Three clicks select a sentence. In code they select a line.
- Four clicks select a paragraph. In code they select a statement, such as a whole function.
- Each further click selects the next larger part: a list, a section, the whole text.

These keys help too:

- Keep the button down after two or more clicks and move the mouse, to select more words, sentences or paragraphs.
- Shift and a click extend the selection to the word, sentence or paragraph that you click.
- Option+Up selects the next larger part, and Option+Down goes back.
- Cmd+A selects the whole text of the window, and no other window.

Two clicks on a bracket or a quotation mark select the text between the pair.

To remove a selection, click anywhere in the text.

## find

Type `Look` and the words after the bar of a tag, or press Cmd+F, which writes `Look` for you. The page highlights all matches and counts them at the right of the tag.

- Enter or Cmd+G goes to the next match. Shift+Enter or Cmd+Shift+G goes to the previous one.
- Without a search, Cmd+G and Cmd+Shift+G go to the next and the previous place that has the selected text.
- Escape ends the search. The match stays selected.
- A capital letter makes the search exact. Without one, the search ignores case.
- In the tag of an agent, a line that you type is a message. Press Cmd+F there to search.

## cut and paste with the mouse

Keys do the work of the other buttons of a mouse, as in Acme. Select words and keep the button down. Then press a key:

- Option cuts the words.
- Cmd pastes over them. The browser can ask you first if the page may read the clipboard.
- Option and then Cmd puts the words back, so this copies them.

A rendered text does not change. There, Option copies the words.

## jump and return

- Click a link to go to its file. Click `Back` at the top of the page, or the Back button of the browser, to return.
- Hold Cmd and click any word to follow it. The name of a file opens the file. Any other word selects the next place in the text that has the word. Click again without moving the mouse to go on. In the Mac app, the pointer goes to that place. Option, Shift and a click do the same.
- Hold Option and click any word to run it, such as `pwd`. If you click a selection, all of it runs. Option and a drag run the words of the drag.
- An address such as `~/practice/plan.md:5` is a link to line 5 of a file. You can write one in any text. In the output of a program, a line that starts with one, such as a line of `grep -n`, leads there from each of its words.

## change text with commands

A line that starts with one of these signs works on the text of the window. If you select words first, it works only on them.

- `|sort` gives the text to `sort` and replaces it with the output.
- `<date` puts the output of `date` at the cursor, or in place of the selected words.
- `>wc` gives the text to `wc` and shows the output in a new window.

Try it with the plan. Click `Source`, select the four lines of the list below `Bring`, and replace the line after the bar of its tag with `|sort`. The tag then ends with `| |sort`. Press Enter. `Undo` reverses it.

`Edit` changes the text without the shell:

- `Edit s/old/new/g` replaces each `old` with `new`. Without `g`, it replaces only the first one.
- `Edit 5,8d` deletes the lines 5 to 8.
- `Edit ,s/old/new/g` uses the whole text, even if you selected words.

[lib/edit.tl](/use/lib/edit.tl) lists all commands of `Edit`.

## try it

1. Open [practice/plan.md](~/practice/plan.md), press Cmd+F and type `a`. Press Enter a few times, then Escape.
2. Click a word in the first sentence of this page two times, then a third and a fourth time. The word, the sentence and the paragraph are selected.
3. Follow this address, then click `Back` in the line at the top of the page: ~/practice/plan.md:7

Next: [Columns](05-columns.md)

[`practice/plan.md`]: ../practice/plan.md
