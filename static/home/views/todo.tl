--- Draws a list of steps, such as the task of an agent (lib/todo.tl). A click on a mark sets the step to done or back to waiting.

local Parts = require("lib.parts")
local Todo = require("lib.todo")

return function(text: string): Parts.Node
  local kids: mut {Parts.Node} = {}
  for i, one in ipairs(Todo.steps(text)) do
    -- The whole line is replaced, so that a click never changes another step that is now at the same place.
    local rest = (if one.mark == "" then " " else "" end) .. one.rest
    kids[i] = { kind = "step", name = one.text, text = one.text, at = one.at, value = one.state, on = one.state == "done", from = one.from, was = one.mark .. one.rest, becomes = { "[ ]" .. rest, "[x]" .. rest } }
  end
  return { kind = "column", kids = kids }
end
