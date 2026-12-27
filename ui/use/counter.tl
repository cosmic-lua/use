--- A window that a program draws: `cosmic /use/counter.tl` from a tag. It writes Markdown to its body, and each press on a button comes to it as an event.

local Json = require("cosmic.json")
local Link = require("link")

local own = Link.own

local function draw(count: integer)
  assert(Link.write(own .. "/body", "# Count: " .. tostring(count) .. "\n\n`" .. ("#"):rep(count) .. " `\n\n[Less](!less) [More](!more)\n"))
end

local count = 0
local events = assert(Link.follow(own))
assert(Link.write(own .. "/ctl", "view"))
draw(count)
for event in events do
  local text = Json.string_of(event["text"])
  if text == "more" then
    count = count + 1
  elseif text == "less" then
    count = math.max(0, count - 1)
  end
  if text ~= nil then draw(count) end
end
