--- An example of a program that draws its own window: run `Counter` in a tag. It writes Markdown to its body and receives each press on a button as
--- an event, with the values of the form. The words of `Counter 7 2` are the count and the step. After each press it says how it goes on with them, so it does
--- that when the page loads again.

local Json = require("cosmic.json")
local Win = require("lib.win")

local own = Win.own

local function draw(count: integer, step: string)
  Win.resumes({ tostring(count), step })
  local steps: mut {string} = {}
  for i, one in ipairs({ "1", "2", "5" }) do
    steps[i] = (if one == step then "(x) " else "( ) " end) .. one
  end
  assert(Win.write(own .. "/body", "# Count: " .. tostring(count) .. "\n\n```meter\nof 20 " .. tostring(count) .. "/20\n```\n\n```form\nstep: " .. table.concat(steps, " ") .. "\n```\n\n[Less](!less) [More](!more)\n"))
end

local count = math.tointeger(tonumber(arg[1] or "")) or 0
local events = Win.events()
assert(Win.write(own .. "/ctl", "view"))
local step = arg[2] or "1"
draw(count, step)
for event in events do
  if event["kind"] == "press" then
    local values = Json.object_of(event["values"])
    -- Until the page has drawn the form, a press has no values.
    if values ~= nil then step = Json.string_of(values["step"]) or step end
    local by = math.tointeger(tonumber(step)) or 1
    if event["text"] == "more" then
      count = count + by
    elseif event["text"] == "less" then
      count = math.max(0, count - by)
    end
    draw(count, step)
  end
end
