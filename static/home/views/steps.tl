--- Shows the actions of a program, such as an agent. Each line of the block is one action, in Markdown. The block shows as one summary line, which
--- opens to show each action.

local Parts = require("lib.parts")
local String = require("cosmic.string")

--- The noun for several lines that start with the same word.
local MANY <const>: {string: string} = { ran = "commands", read = "texts", changed = "places", wrote = "files", showed = "places", answered = "comments", closed = "comments" }

return function(text: string): Parts.Node
  local kids: mut {Parts.Node} = {}
  local order: mut {string} = {}
  local counts: mut {string: integer} = {}
  local first: mut {string: string} = {}
  local last, failed = "", 0
  for line in String.lines(text) do
    if String.trim(line) == "" then continue end
    last = line
    kids[#kids + 1] = { kind = "words", text = line }
    if String.starts_with(line, "failed: ") then
      failed = failed + 1
      continue
    end
    local word = line:match("^%S+") or ""
    if counts[word] == nil then
      order[#order + 1] = word
      first[word] = line
    end
    counts[word] = (counts[word] or 0) + 1
  end
  -- A single line opens only if it might not fit in the window.
  if #kids <= 1 then
    return { kind = "fold", text = last, kids = if #last > 50 then kids else nil end }
  end
  local out: mut {string} = {}
  for _, word in ipairs(order) do
    local count = counts[word] or 0
    out[#out + 1] = if count == 1 then first[word] or "" else word .. " " .. tostring(count) .. " " .. (MANY[word] or "times") end
  end
  if failed > 0 then out[#out + 1] = tostring(failed) .. " failed" end
  return { kind = "fold", text = table.concat(out, ", "), value = last, kids = kids }
end
