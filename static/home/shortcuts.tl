-- The line that each key runs. A key does the same as the line when you type it after the bar of a tag and press Enter.
-- The line can be any command (/use/guide/commands.md), such as `Put` or `Column 2`, or a line of the shell.
-- If the cursor is in a tag, All, Undo and Redo apply to the text of the tag.
-- Cmd also means Ctrl, except on a Mac: there Ctrl+A, Ctrl+E, Ctrl+K and similar keys work as in a shell.
-- Alt means Option. The other names are Shift, Up, Down, Left, Right, Enter, Escape, Tab, Space and F1 to F12.
-- The browser reserves some keys, such as Cmd+T and Cmd+W. Cmd+N is free only in the installed app.
--
-- A file ~/shortcuts.tl needs only the keys that differ: the others stay as they are here. `["Cmd+K"] = "",` leaves a key to the browser.
--
-- This file can hold only one table of values. cosmic reads it and never runs it.
local shortcuts: {string: string} = {
  ["Cmd+Enter"] = "Run",
  ["Cmd+Shift+Enter"] = "Now",
  ["Cmd+Alt+M"] = "Comment",
  ["Cmd+Z"] = "Undo",
  ["Cmd+Shift+Z"] = "Redo",
  ["Cmd+A"] = "All",
  ["Alt+Up"] = "More",
  ["Alt+Down"] = "Less",
  ["Cmd+F"] = "Look",
  ["Cmd+G"] = "Next",
  ["Cmd+Shift+G"] = "Previous",
  ["Cmd+K"] = "Bar",
  ["Cmd+P"] = "Go",
  ["Cmd+Shift+P"] = "Do",
  ["Cmd+N"] = "New",
  ["Cmd+1"] = "Column 1",
  ["Cmd+2"] = "Column 2",
  ["Cmd+3"] = "Column 3",
  ["Cmd+4"] = "Column 4",
  ["Cmd+5"] = "Column 5",
  ["Cmd+6"] = "Column 6",
  ["Cmd+7"] = "Column 7",
  ["Cmd+8"] = "Column 8",
  ["Cmd+9"] = "Column 9",
  ["Cmd+,"] = "Left",
  ["Cmd+."] = "Right",
  -- ["Cmd+S"] = "Put",
}

return shortcuts
