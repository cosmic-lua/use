--- Does a word of the tags (lib/words.tl) for a shell, a script or an agent: `word Move 3`. The word is for the window where the line ran.

local Fs = require("cosmic.fs")
local Proc = require("cosmic.proc")
local Win = require("lib.win")
local Words = require("lib.words")

local name = arg[1] or ""
local word = Words.named(name)
if word ~= nil and arg[2] == "--help" and #arg == 2 then
  assert(Fs.stdout:write((word.about or "") .. "\n"))
  Proc.exit(0)
end
local line = table.concat(arg, " ")
if Words.of(line) == nil then
  local _, _ = Fs.stderr:write(Words.wrong(name) .. "\n")
  Proc.exit(1)
end
Win.acts(Win.from(), line)
