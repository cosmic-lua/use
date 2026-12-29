-- The action of each key: a command as in a tag, a line of the shell, or one of these:
--   Run    copies the selection to +Notes for a comment, and returns from there on the next press.
--          Without a selection, it sends the text if the tag contains Send, runs the line at the
--          cursor in a text that you edit, or goes to +Notes
--   Now    sends as Send does, and interrupts the agent
--   Shell  runs the selection, or the line at the cursor, in a text that you edit
--   More   selects the next larger unit, and Less returns to the previous one
--   All    selects the whole text of the window
--   Find   writes Look in the tag and shows all matches of the words that you type after it
--   Look   selects the next occurrence of the selection
--   Column N goes to the column with that number, and Left and Right show the next column on that side
--   Bar    goes to the line after the bar of the tag, and returns to the text on the next press or with Escape
--   Back   returns to the position before a jump
-- Cmd also means Ctrl, except on a Mac: there Ctrl+A, Ctrl+E, Ctrl+K and similar keys work as in a shell.
-- Alt means Option. The other names are Shift, Up, Down, Left, Right, Enter, Escape, Tab, Space and F1 to F12.
-- The browser reserves some keys, such as Cmd+T and Cmd+W. Cmd+N is free only in the installed app.
--
-- This file can hold only one table of values. cosmic reads it and never runs it.
local shortcuts: {string: string} = {
  ["Cmd+Enter"] = "Run",
  ["Cmd+Shift+Enter"] = "Now",
  ["Alt+Enter"] = "Shell",
  ["Cmd+Z"] = "Undo",
  ["Cmd+Shift+Z"] = "Redo",
  ["Cmd+A"] = "All",
  ["Alt+Up"] = "More",
  ["Alt+Down"] = "Less",
  ["Cmd+F"] = "Find",
  ["Cmd+G"] = "Look",
  ["Cmd+K"] = "Bar",
  ["Cmd+N"] = "New",
  ["Alt+Space"] = "Talk",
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
