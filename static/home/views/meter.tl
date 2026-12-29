--- Draws a meter for each line that has a label and an amount, such as `Upload 0.4`, `Upload 40%` or `Upload 2/5`.

local Parts = require("lib.parts")
local String = require("cosmic.string")

return function(text: string): Parts.Node
  local kids: mut {Parts.Node} = {}
  local at = 1
  for line in String.lines(text) do
    local name, there, amount, rest = line:match("^(.-)%s*()([%d.]+)([%%/%d.]*)%s*$")
    if name ~= nil and there ~= nil and amount ~= nil and rest ~= nil then
      local whole = if rest == "%" then 100 else tonumber(rest:match("^/([%d.]+)$") or "1") or 1 end
      kids[#kids + 1] = { kind = "meter", text = name, at = at, value = amount .. rest, ats = { at + there - 1 }, part = if whole > 0 then (tonumber(amount) or 0) / whole else 0 end }
    elseif String.trim(line) ~= "" then
      kids[#kids + 1] = { kind = "text", text = line, at = at }
    end
    at = at + #line + 1
  end
  return { kind = "column", kids = kids }
end
