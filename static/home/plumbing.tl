-- What opens when you press a word, a link or a selection, and what `plumb WORDS` opens. The first rule that fits a text sends it to a port:
--   `match`   a pattern of Lua that the text has. A rule without it fits each text
--   `is`      "file", if the text must name a file, or "docs", if it must be a name that cosmic documents, such as Fs.read. Its page then opens
--   `to`      "edit" shows a file or a window, "web" opens a tab of the browser, "run" runs a line of the shell, and a program of yours can read a port
--             with another name, such as /mnt/plumb/image
--   `data`    the text that goes to the port, with %1 for the first part of the match in brackets. Without it, the text stays as it is
-- /mnt/plumb/README tells more.
--
-- This file can hold only one table of values. cosmic reads it and never runs it.

local Plumb = require("lib.plumb")

local plumbing: {Plumb.Rule} = {
  { match = "^https?://", to = "web" },
  { match = "^mailto:", to = "web" },
  -- A pull request number, such as #7056.
  { match = "^#(%d+)$", to = "web", data = "https://github.com/cosmic-lua/cosmic/pull/%1" },
  { is = "file", to = "edit" },
  { match = "^%S+$", is = "docs", to = "edit" },
  { to = "edit" },
}

return plumbing
