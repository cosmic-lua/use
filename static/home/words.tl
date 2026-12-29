-- Corrections for `Talk`: the words that speech recognition writes, and the text that you want. An entry can also set only the capital letters of a
-- word. `Talk` already knows the names of files, windows and commands on the page.
--
-- This file can hold only one table of values. cosmic reads it and never runs it.
local words: {string: string} = {
  ["get status"] = "git status",
  ["get commit"] = "git commit",
  ["get diff"] = "git diff",
  ["get log"] = "git log",
  ["get push"] = "git push",
  ["get pull"] = "git pull",
  ["get hub"] = "GitHub",
  teal = "Teal",
  cosmic = "cosmic",
  jason = "JSON",
  ["mark down"] = "Markdown",
}

return words
