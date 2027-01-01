-- What opens when you press a word, a link or a selection, and what `plumb WORDS` opens. The first rule that fits a text sends it to a port:
--   `match`   a regular expression (cosmic.regex). It must match the whole text. After a click, it takes its part of what stands between two spaces: in
--             `{url="https://example.com"}`, a click on the address gives the address. A rule without `match` takes all, without punctuation around it
--   `is`      "file", if the text must name a file, "window", if it must name a window, such as +Errors, or "docs", if it must be a name that cosmic
--             documents, such as Fs.read. Its page then opens
--   `from`    a regular expression for the name of the window of the text, such as ".*\\.log"
--   `wdir`    a regular expression for the full path of the folder of the text
--   `to`      "edit" shows a file or a window, "web" opens a tab of the browser, "run" runs a line of the shell, and a program of yours can read a port
--             with another name, such as /mnt/plumb/image
--   `data`    the text that goes to the port, with %0 for the match and %1 for its first part in brackets. With `is = "file"`, %file is the full path
--             and %addr has the lines. Without `data`, the text stays as it is
--   `start`   a program and its words, such as { "view", "%file" }. It runs if no program reads the port, and can then read the text there. No shell reads
--             the words. Without `to`, it runs for each text
--   `rules`   other rules at this place: `local work = require("work")` before the table, and `{ rules = work },` in it, take in those of ~/work.tl.
--             `require("original.plumbing")` has the rules of this file, so that yours can come before or after them
-- /mnt/plumb/README tells more.
--
-- To change them, run `cp /use/own/plumbing.tl ~`, which begins a file that takes in this one, and write your rules there. This file can hold only one table of values. cosmic reads it and never runs it.

local Plumb = require("lib.plumb")

local plumbing: {Plumb.Rule} = {
  -- An address in a text or in code ends before a quote, and before a bracket that has no partner in it. An apostrophe in a word stays, as in /it's.
  { match = "(?:https?://|mailto:)(?:[^\\s\"'`<>()\\[\\]{}]|'\\w|\\((?:[^\\s\"'`<>()]|'\\w)*\\)|\\[(?:[^\\s\"'`<>\\[\\]]|'\\w)*\\]|\\{(?:[^\\s\"'`<>{}]|'\\w)*\\})*(?:[^\\s\"'`<>()\\[\\]{}.,:;!?*]|'\\w|\\((?:[^\\s\"'`<>()]|'\\w)*\\)|\\[(?:[^\\s\"'`<>\\[\\]]|'\\w)*\\]|\\{(?:[^\\s\"'`<>{}]|'\\w)*\\})", to = "web" },
  { match = "^(?:https?://|mailto:).+", to = "web" },
  -- A pull request, such as cosmic-lua/use#266 or only #7056. In a folder of /mnt/github, a number is one of that repository.
  { match = "(?:^|[(\\[<\"'`*,])([\\w.-]+/[\\w.-]+#[0-9]+)\\b", to = "run", data = "Pulls %1" },
  { match = "(?:^|[(\\[<\"'`*,])#([0-9]+)\\b", to = "run", data = "Pulls %1" },
  { is = "file", to = "edit" },
  -- A file in code or in a link, such as `a.md` in `(a.md)`.
  { match = "[^\\s\"'`<>()\\[\\]{}=,;|]*[^\\s\"'`<>()\\[\\]{}=,;|.][^\\s\"'`<>()\\[\\]{}=,;|]*", is = "file", to = "edit" },
  { match = "\\w+(?:\\.\\w+)*", is = "docs", to = "edit" },
  { is = "window", to = "edit" },
}

return plumbing
