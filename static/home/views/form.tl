--- Draws a form with one row for each line `name: value`. `[x]` and `[ ]` are checkboxes, and `(x) one ( ) two` is a choice.

local Parts = require("lib.parts")
local String = require("cosmic.string")

--- Returns the choice that is `written` in the text at byte `from`.
local function choice(name: string, at: integer, written: string, from: integer): Parts.Node
  local options: mut {string} = {}
  local ats: mut {integer} = {}
  local value = ""
  for mark, there, word in written:gmatch("%(([x ])%)%s*()([^(]*)") do
    local one = String.trim(word)
    options[#options + 1] = one
    ats[#ats + 1] = from + there - 1
    if mark == "x" then value = one end
  end
  local becomes: mut {string} = {}
  for i, now in ipairs(options) do
    local out: mut {string} = {}
    for k, one in ipairs(options) do
      out[k] = (if one == now then "(x) " else "( ) " end) .. one
    end
    becomes[i] = table.concat(out, " ")
  end
  return { kind = "choice", text = name, at = at, name = name, options = options, ats = ats, value = value, from = from, was = written, becomes = becomes }
end

return function(text: string): Parts.Node
  local kids: mut {Parts.Node} = {}
  local at = 1
  for line in String.lines(text) do
    local name, space, value = line:match("^%s*([^:]-)%s*:( ?)(.*)$")
    if name == nil or space == nil or value == nil then
      if String.trim(line) ~= "" then kids[#kids + 1] = { kind = "text", text = line, at = at } end
    else
      local from, start = at + #line - #value, at + #(line:match("^%s*") or "")
      if value == "[x]" or value == "[ ]" then
        kids[#kids + 1] = { kind = "check", text = name, at = start, name = name, on = value == "[x]", from = from, was = value, becomes = { "[ ]", "[x]" } }
      elseif value:match("^%([x ]%)") ~= nil then
        kids[#kids + 1] = choice(name, start, value, from)
      else
        kids[#kids + 1] = { kind = "field", text = name, at = start, name = name, from = from, was = value }
      end
    end
    at = at + #line + 1
  end
  return { kind = "column", kids = kids }
end
