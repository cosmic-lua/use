--- Draws a list of steps, such as the task of an agent (lib/todo.tl). A click on a mark sets the step to done or back to waiting.

local Parts = require("lib.parts")
local Todo = require("lib.todo")

return function(text: string): Parts.Node
  local kids: mut {Parts.Node} = {}
  for i, one in ipairs(Todo.steps(text)) do
    local space = if one.mark == "" then " " else "" end
    kids[i] = { kind = "step", text = one.text, value = one.state, on = one.state == "done", from = one.from, was = one.mark, becomes = { "[ ]" .. space, "[x]" .. space } }
  end
  return { kind = "column", kids = kids }
end
