--- Reads and changes the windows from a program, by the port of windows.tl that `WINDOWS` names.

local Clock = require("cosmic.clock")
local Env = require("cosmic.env")
local Failure = require("cosmic.failure")
local Json = require("cosmic.json")
local Net = require("cosmic.net")
local Stream = require("cosmic.stream")
local sys = require("cosmic.sys")

local record Link
  --- The window that shows this program, or "".
  own: string
  read: function(path: string): (string) | (nil, Failure)
  --- Reads a file and leaves it empty, in one step.
  take: function(path: string): (string) | (nil, Failure)
  write: function(path: string, data: string): (true) | (nil, Failure)
  --- Runs a line of the shell in a window of its own: the id of that.
  run: function(line: string): (string) | (nil, Failure)
  --- Says `words` to the program of the window `name`, such as an agent, and does not wait.
  say: function(name: string, words: string): (true) | (nil, Failure)
  --- Says `words` there and waits for what that program answers.
  ask: function(name: string, words: string): (string) | (nil, Failure)
  --- Answers the event `ask` that came with a line for this window.
  answer: function(ask: string, words: string): (true) | (nil, Failure)
  --- Waits until the program there ends, or until its status is another one than `working`: that status.
  wait: function(name: string): (string) | (nil, Failure)
  --- Each thing that happens in the window `id`.
  follow: function(id: string): (function(): {string: Json.Value}?) | (nil, Failure)
end

Link.own = Env.get("WINDOWID") or ""

-- An app starts in its own folder, where its modules are, and works in the folder where the person ran it.
local from = Env.get("FROM") or ""
if arg[0] == "main.tl" and from ~= "" then assert(sys.chdir(from)) end

--- The object in a line, empty where it is none.
local function object(line: string): {string: Json.Value}
  local got, _ = Json.decode_object(line)
  return got or {}
end

--- Sends one call: what it gave, and the lines that come after.
local function call(what: {string: Json.Value}): (string, Net.Conn, Stream.Lines, string) | (nil, Failure)
  local port = math.tointeger(tonumber(Env.get("WINDOWS") or ""))
  if port == nil then return nil, Failure.new("no windows here") end
  local conn, why = Net.connect(Net.tcp("127.0.0.1", port))
  if conn == nil then return nil, why end
  local whole: mut {string: Json.Value} = { from = Link.own }
  for name, value in pairs(what) do
    whole[name] = value
  end
  local sent, unsent = conn:write(assert(Json.encode(whole)) .. "\n")
  if sent == nil then return nil, unsent end
  local lines = Stream.lines(conn, 64 << 20)
  local got, bad = Json.decode_object(lines:each()() or "")
  if got == nil then return nil, bad end
  local refused = Json.string_of(got["error"])
  if refused ~= nil then return nil, Failure.new(refused) end
  return Json.string_of(got["data"]) or "", conn, lines, Json.string_of(got["began"]) or ""
end

function Link.read(path: string): (string) | (nil, Failure)
  local data, conn = call({ read = path })
  if data == nil then return nil, conn end
  local _, _ = conn:close()
  return data
end

function Link.take(path: string): (string) | (nil, Failure)
  local data, conn = call({ read = path, take = true })
  if data == nil then return nil, conn end
  local _, _ = conn:close()
  return data
end

function Link.write(path: string, data: string): (true) | (nil, Failure)
  local done, conn = call({ write = path, data = data })
  if done == nil then return nil, conn end
  local _, _ = conn:close()
  return true
end

function Link.run(line: string): (string) | (nil, Failure)
  local done, conn, _, began = call({ write = Link.own .. "/ctl", data = "start " .. line })
  if done == nil then return nil, conn end
  local _, _ = conn:close()
  return began
end

function Link.say(name: string, words: string): (true) | (nil, Failure)
  return Link.write(name .. "/say", words)
end

function Link.answer(ask: string, words: string): (true) | (nil, Failure)
  local done, conn = call({ write = Link.own .. "/answer", data = words, ask = ask })
  if done == nil then return nil, conn end
  local _, _ = conn:close()
  return true
end

function Link.follow(id: string): (function(): {string: Json.Value}?) | (nil, Failure)
  local done, why, lines = call({ follow = id })
  if done == nil then return nil, why end
  local each = lines:each()
  return function(): {string: Json.Value}?
    local line = each()
    if line == nil then return nil end
    local event, _ = Json.decode_object(line)
    return event or {}
  end
end

function Link.ask(name: string, words: string): (string) | (nil, Failure)
  local ask <const> = Link.own .. "-" .. tostring(Clock.now_ns())
  -- It follows first, so the answer cannot come too early.
  local followed, conn, lines = call({ follow = name })
  if followed == nil then return nil, conn end
  local done, other = call({ write = name .. "/say", data = words, ask = ask })
  if done == nil then return nil, other end
  local _, _ = other:close()
  for line in lines:each() do
    local event = object(line)
    if event["kind"] == "answer" and event["ask"] == ask then
      local _, _ = conn:close()
      return Json.string_of(event["text"]) or ""
    elseif event["kind"] == "ended" then
      break
    end
  end
  local _, _ = conn:close()
  return nil, Failure.new(name .. ": its program ended and gave no answer")
end

function Link.wait(name: string): (string) | (nil, Failure)
  local followed, conn, lines = call({ follow = name })
  if followed == nil then return nil, conn end
  local each = lines:each()
  while true do
    local status, why = Link.read(name .. "/status")
    if status == nil then return nil, why end
    local ctl, _ = Link.read(name .. "/ctl")
    if object(ctl or "")["running"] ~= true or (status ~= "" and status:match("^working") == nil) then
      local _, _ = conn:close()
      return status
    end
    local kind = ""
    repeat
      local line = each()
      if line == nil then return status end
      kind = Json.string_of(object(line)["kind"]) or ""
    until kind == "status" or kind == "ended"
  end
end

return Link
