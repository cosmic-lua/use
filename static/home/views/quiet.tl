--- Draws lines that stand back, such as the time of an answer: small gray words on one baseline. A link in them that runs a command looks like a link.

local Parts = require("lib.parts")
local String = require("cosmic.string")

return function(text: string): Parts.Node
  local kids: mut {Parts.Node} = {}
  local at = 1
  for line in String.lines(text) do
    if String.trim(line) ~= "" then kids[#kids + 1] = { kind = "quiet", text = line, at = at } end
    at = at + #line + 1
  end
  return if #kids == 1 then kids[1]! else { kind = "column", kids = kids } end
end
