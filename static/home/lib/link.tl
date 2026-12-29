--- Reads and changes the windows from a program. It connects to the port of apps/windows/main.tl, which the variable `WINDOWS` holds.

local Clock = require("cosmic.clock")
local Env = require("cosmic.env")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Net = require("cosmic.net")
local Proc = require("cosmic.proc")
local Stream = require("cosmic.stream")
local sys = require("cosmic.sys")

local Words = require("lib.words")

local record Link
  --- The id of the window that shows this program, or "".
  own: string
  --- The id of the window where the person ran the line of this program, or of the column for the tag of a column or the page. It is `own` if they ran it in the window of the program.
  from: string
  read: function(path: string): (string) | (nil, Failure)
  --- Reads a file and empties it in one step.
  take: function(path: string): (string) | (nil, Failure)
  --- Writes to a file. Returns the id of the window that a command of `ctl` opened or started, such as `open plan.md`, or of the column that `newcol`
  --- made. Returns "" for any other write. `plumb` opens a window later,
  --- so it returns "" too.
  write: function(path: string, data: string): (string) | (nil, Failure)
  --- Runs a line of `ctl` for `id`: a window, a column or "page". If that fails, prints why and ends the program with the status 1.
  does: function(id: string, line: string)
  --- Does the word `name` of the tags (lib/words.tl) with the words of this program, for the window, the column or the page where the line ran.
  word: function(name: string)
  --- Runs a line of the shell in a new window and returns the id of that window at once. The window stays hidden until the program prints something
  --- or someone writes to the window, and all its files work before that. It appears in `column`, the number or the id of a column, if given.
  run: function(line: string, column?: integer | string): (string) | (nil, Failure)
  --- Shows `words` after the bar of the tag of the window `name`, as if the person typed them there. They do not run: write `run WORDS` to `ctl` for
  --- this. If `slowly` is true, the letters appear one after the other, and the call returns after the last one.
  type: function(name: string, words: string, slowly?: boolean): (true) | (nil, Failure)
  --- Sends `words` to the program of the window `name`, such as an agent, and does not wait for an answer.
  say: function(name: string, words: string): (true) | (nil, Failure)
  --- Sends `words` to the program of the window `name` and returns its answer.
  ask: function(name: string, words: string): (string) | (nil, Failure)
  --- Answers the request `ask`, which came with a line for this window.
  answer: function(ask: string, words: string): (true) | (nil, Failure)
  --- Returns what the program of the window `name` reported last (lib/state.tl). The state is "" if it reported nothing.
  state: function(name: string): ({state: string, msg: string}) | (nil, Failure)
  --- Waits until the program of the window `name` ends or reports another state than `working`. Returns the state, such as `idle` or
  --- `blocked: needs a key`, or "" if there is none.
  wait: function(name: string): (string) | (nil, Failure)
  --- Returns an iterator over the events of the window `id`.
  follow: function(id: string): (function(): {string: Json.Value}?) | (nil, Failure)
end

Link.own, Link.from = Env.get("WINDOWID") or "", Env.get("FROMID") or ""

-- An app starts in its own folder, because its modules are there. It then changes to the folder where the person ran it.
local from = Env.get("FROM") or ""
if arg[0] == "main.tl" and from ~= "" then assert(sys.chdir(from)) end

--- Decodes a line of JSON. Returns an empty object if the line is not an object.
local function object(line: string): {string: Json.Value}
  local got, _ = Json.decode_object(line)
  return got or {}
end

--- Sends one request. Returns the answer, the connection and the lines that follow, and the id of a window that the request started.
local function call(what: {string: Json.Value}): (string, Net.Conn, Stream.Lines, string) | (nil, Failure)
  local port = math.tointeger(tonumber(Env.get("WINDOWS") or ""))
  if port == nil then
    return nil, Failure.new("there are no windows here: run this program from a window of the page")
  end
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

function Link.write(path: string, data: string): (string) | (nil, Failure)
  local done, conn, _, began = call({ write = path, data = data })
  if done == nil then return nil, conn end
  local _, _ = conn:close()
  return began
end

function Link.does(id: string, line: string)
  local ok, why = Link.write(id .. "/ctl", line)
  if ok ~= nil then return end
  local _, _ = Fs.stderr:write(tostring(why) .. "\n")
  Proc.exit(1)
end

function Link.word(name: string)
  local line = table.concat({ name, table.unpack(arg) }, " ")
  local word = Words.of(line)
  if word == nil then
    local _, _ = Fs.stderr:write(if #arg > 0 then name .. " takes no other words\n" else name .. " needs a number, such as " .. name .. " 3\n" end)
    Proc.exit(1)
  end
  Link.does(if word.page then "page" else Link.from end, word.does)
end

function Link.run(line: string, column?: integer | string): (string) | (nil, Failure)
  return Link.write(Link.own .. "/ctl", (if column ~= nil then "start-in " .. tostring(column) .. " " else "start " end) .. line)
end

function Link.type(name: string, words: string, slowly?: boolean): (true) | (nil, Failure)
  -- Each line of `ctl` is a command, and a tag has only one line.
  local typed = words:gsub("[\r\n]+", " ")
  local length = utf8.len(typed)
  if slowly == true and length ~= nil then
    for n = 1, length - 1 do
      local ok, why = Link.write(name .. "/ctl", "line " .. typed:sub(1, assert(utf8.offset(typed, n + 1)) - 1))
      if ok == nil then return nil, why end
      assert(Clock.sleep(Clock.ms(45)))
    end
  end
  local ok, why = Link.write(name .. "/ctl", "line " .. typed)
  if ok == nil then return nil, why end
  return true
end

function Link.say(name: string, words: string): (true) | (nil, Failure)
  local ok, why = Link.write(name .. "/say", words)
  if ok == nil then return nil, why end
  return true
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
  -- Follow the window before the question is sent, so that the answer cannot be missed.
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
  return nil, Failure.new(name .. ": the program ended without an answer")
end

function Link.state(name: string): ({state: string, msg: string}) | (nil, Failure)
  local all, why = Link.read(name .. "/state")
  if all == nil then return nil, why end
  local records = assert(Json.decode_array(all))
  if #records == 0 then return { state = "", msg = "" } end
  local first = Json.object_of(records[1]!) or {}
  return { state = Json.string_of(first["state"]) or "", msg = Json.string_of(first["msg"]) or "" }
end

function Link.wait(name: string): (string) | (nil, Failure)
  local followed, conn, lines = call({ follow = name })
  if followed == nil then return nil, conn end
  local each = lines:each()
  while true do
    local now, why = Link.state(name)
    if now == nil then return nil, why end
    local state = now.state
    local status = state .. (if now.msg ~= "" then ": " .. now.msg else "" end)
    local ctl, _ = Link.read(name .. "/ctl")
    if object(ctl or "")["running"] ~= true or (state ~= "" and state ~= "working") then
      local _, _ = conn:close()
      return status
    end
    local kind = ""
    repeat
      local line = each()
      if line == nil then return status end
      kind = Json.string_of(object(line)["kind"]) or ""
    until kind == "state" or kind == "ended"
  end
end

return Link
