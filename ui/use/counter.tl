--- A window that a program draws: `cosmic /use/counter.tl` from a tag. It writes Markdown to its body, and each press on a button comes to it as an event.

local Child = require("cosmic.child")
local Json = require("cosmic.json")
local Proc = require("cosmic.proc")
local Stream = require("cosmic.stream")

local function win(...: string): Child.Handle
  return assert(Child.start({ assert(Proc.executable()), "/use/win.tl", ... }, { stdin = "null", stdout = "stream", timeout_ns = Child.FOREVER }))
end

local function draw(count: integer)
  local bar = ("#"):rep(count)
  assert(win("write", "body", "# Count: " .. tostring(count) .. "\n\n`" .. bar .. " `\n\n[Less](!less) [More](!more)\n"):wait())
end

local count = 0
local events = win("follow")
assert(win("write", "ctl", "view"):wait())
draw(count)
for line in Stream.lines(assert(events.stdout_stream)):each() do
  local event, _ = Json.decode_object(line)
  local text = if event ~= nil then Json.string_of(event["text"]) else nil end
  if text == "more" then
    count = count + 1
  elseif text == "less" then
    count = math.max(0, count - 1)
  end
  if text ~= nil then draw(count) end
end
