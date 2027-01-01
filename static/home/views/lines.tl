--- Draws lines as `grep` prints them, one below the other, such as the list of the comments. A link in them that runs a command looks like a link.

local Parts = require("lib.parts")
local String = require("cosmic.string")

return function(text: string): Parts.Node
  local kids: mut {Parts.Node} = {}
  local at = 1
  for line in String.lines(text) do
    if String.trim(line) ~= "" then
      kids[#kids + 1] = { kind = "quiet", on = true, text = line, at = at }
    end
    at = at + #line + 1
  end
  return { kind = "column", kids = kids }
end
