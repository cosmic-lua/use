--- The help of an app, which `NAME --help` prints: the comment at the start of its program. So an app of the person has it too. lib/win.tl and lib/app.tl
--- print it for each app that requires them.

local Fs = require("cosmic.fs")
local Proc = require("cosmic.proc")
local String = require("cosmic.string")

local record Help
  --- Returns the name of the app that runs here, or nil if this program is no app.
  app: function(): string?
  --- Prints the help and ends the program, if this is an app and `--help` is its only word.
  answer: function()
  --- Returns the lines at the start of `source` that begin with `---`, without these signs. The lines of a paragraph become one, because a window breaks
  --- it where it has to. An example, which begins with four spaces, and an item of a list stay lines of their own. Returns nil if there is no such comment.
  of: function(source: string): string?
end

function Help.of(source: string): string?
  local out: mut {string} = {}
  local joins = false
  for line in String.lines(source) do
    local text = line:match("^%-%-%- ?(.*)$")
    if text == nil then break end
    local example = String.starts_with(text, "    ")
    local goes_on = joins and text ~= "" and not example and not String.starts_with(text, "- ")
    if #out > 0 then out[#out + 1] = if goes_on then " " else "\n" end end
    out[#out + 1] = if goes_on then String.trim(text) else text end
    joins = text ~= "" and not example
  end
  return if #out > 0 then table.concat(out) .. "\n" else nil end
end

--- Returns the name of the app whose words are `words`. A program that an agent writes in its conversation has no `arg`, which the checker does not know.
local function named(words: {string}?): string?
  return if words == nil then nil else (words[0] or ""):match("^/.*/apps/([^/]+)/main%.tl$") end
end

function Help.app(): string? return named(arg) end

function Help.answer()
  local app = Help.app()
  if app == nil or #arg ~= 1 or arg[1] ~= "--help" then return end
  local path = arg[0]!
  local help = Help.of(assert(Fs.read(path))) or (app .. " has no help. Its author can write it as a comment at the start of " .. path .. ", with `---` before each line.\n")
  assert(Fs.stdout:write(help))
  Proc.exit(0)
end

return Help
