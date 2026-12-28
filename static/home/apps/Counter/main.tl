--- An example of a program that draws its own window: run `Counter` in a tag. It writes Markdown to its body and receives each press on a button as
--- an event, with the values of the form.

local Json = require("cosmic.json")
local Link = require("lib.link")

local own = Link.own

local function draw(count: integer, step: string)
  local steps: mut {string} = {}
  for i, one in ipairs({ "1", "2", "5" }) do
    steps[i] = (if one == step then "(x) " else "( ) " end) .. one
  end
  assert(Link.write(own .. "/body", "# Count: " .. tostring(count) .. "\n\n```meter\nof 20 " .. tostring(count) .. "/20\n```\n\n```form\nstep: " .. table.concat(steps, " ") .. "\n```\n\n[Less](!less) [More](!more)\n"))
end

local count = 0
local events = assert(Link.follow(own))
assert(Link.write(own .. "/ctl", "view"))
draw(count, "1")
for event in events do
  if event["kind"] == "press" then
    local values = Json.object_of(event["values"])
    local step = if values ~= nil then Json.string_of(values["step"]) or "1" else "1" end
    local by = math.tointeger(tonumber(step)) or 1
    if event["text"] == "more" then
      count = count + by
    elseif event["text"] == "less" then
      count = math.max(0, count - by)
    end
    draw(count, step)
  end
end
