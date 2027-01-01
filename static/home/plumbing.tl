-- What opens when you press a word, a link or a selection, and what `plumb WORDS` opens. The first rule that fits a text sends it to a port:
--   `match`   a regular expression (cosmic.regex). It must match the whole text. After a click, it takes its part of what stands between two spaces: in
--             `{url="https://example.com"}`, a click on the address gives the address. A rule without `match` takes all, without punctuation around it
--   `is`      "file", if the text must name a file, or "docs", if it must be a name that cosmic documents, such as Fs.read. Its page then opens
--   `to`      "edit" shows a file or a window, "web" opens a tab of the browser, "run" runs a line of the shell, and a program of yours can read a port
--             with another name, such as /mnt/plumb/image
--   `data`    the text that goes to the port, with %1 for the first part of the match in brackets. Without it, the text stays as it is
-- /mnt/plumb/README tells more.
--
-- This file can hold only one table of values. cosmic reads it and never runs it.

local Plumb = require("lib.plumb")

local plumbing: {Plumb.Rule} = {
  -- An address in a text or in code ends before a quote, and before a bracket that has no partner in it. An apostrophe in a word stays, as in /it's.
  { match = "(?:https?://|mailto:)(?:[^\\s\"'`<>()\\[\\]{}]|'\\w|\\((?:[^\\s\"'`<>()]|'\\w)*\\)|\\[(?:[^\\s\"'`<>\\[\\]]|'\\w)*\\]|\\{(?:[^\\s\"'`<>{}]|'\\w)*\\})*(?:[^\\s\"'`<>()\\[\\]{}.,:;!?*]|'\\w|\\((?:[^\\s\"'`<>()]|'\\w)*\\)|\\[(?:[^\\s\"'`<>\\[\\]]|'\\w)*\\]|\\{(?:[^\\s\"'`<>{}]|'\\w)*\\})", to = "web" },
  { match = "^(?:https?://|mailto:).+", to = "web" },
  -- A pull request number, such as #7056.
  { match = "(?:^|[(\\[<\"'`*,])#([0-9]+)\\b", to = "web", data = "https://github.com/cosmic-lua/cosmic/pull/%1" },
  { is = "file", to = "edit" },
  -- A file in code or in a link, such as a.md in [the plan](a.md).
  { match = "[^\\s\"'`<>()\\[\\]{}=,;|]*[^\\s\"'`<>()\\[\\]{}=,;|.][^\\s\"'`<>()\\[\\]{}=,;|]*", is = "file", to = "edit" },
  { match = "\\w+(?:\\.\\w+)*", is = "docs", to = "edit" },
  { to = "edit" },
}

return plumbing
