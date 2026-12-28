--- What a program did, a line of Markdown each, as an agent writes it. It shows as one line that says how much, and opens for all.

local Parts = require("lib.parts")
local String = require("cosmic.string")

--- What several lines that begin with the same word are called.
local MANY <const>: {string: string} = { ran = "commands", read = "texts", changed = "places", wrote = "files", showed = "places" }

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
    if String.starts_with(line, "it did not work") then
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
  -- One line opens only where it may not fit in the window.
  if #kids <= 1 then
    return { kind = "fold", text = last, kids = if #last > 50 then kids else nil end }
  end
  local out: mut {string} = {}
  for _, word in ipairs(order) do
    local count = counts[word] or 0
    out[#out + 1] = if count == 1 then first[word] or "" else word .. " " .. tostring(count) .. " " .. (MANY[word] or "times") end
  end
  if failed > 0 then out[#out + 1] = tostring(failed) .. " did not work" end
  return { kind = "fold", text = table.concat(out, ", "), value = last, kids = kids }
end
