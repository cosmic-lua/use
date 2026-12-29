--- Sets how many columns or windows are in view: `Show 3 Columns` or `Show 3 Windows`. The windows are those of each column.

local Fs = require("cosmic.fs")
local Link = require("lib.link")
local Proc = require("cosmic.proc")

local words: {string: string} = { Column = "columns", Columns = "columns", Window = "windows", Windows = "windows" }
local what = words[arg[2] or ""]
if what == nil then
  local _, _ = Fs.stderr:write("Show: write a number, and then Columns or Windows, such as Show 3 Windows\n")
  Proc.exit(1)
end
Link.does("page", assert(what) .. " " .. assert(arg[1]))
