--- What a program in Teal does with the windows. Everything here is a read or a write of a file below /mnt/acme, whose `README` lists them, so any other program can
--- do the same. A path is one below that folder, such as `k3f9a2xq/body`.
---
---     local Win = require("lib.win")
---     assert(Win.write(Win.own .. "/body", "# Hello\n\n[Go](!go)\n"))
---     for event in Win.events() do
---       if event["kind"] == "press" then print(event["text"]) end
---     end

local Clock = require("cosmic.clock")
local Env = require("cosmic.env")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Help = require("lib.help")
local Json = require("cosmic.json")
local Proc = require("cosmic.proc")
local Stream = require("cosmic.stream")
local String = require("cosmic.string")
local sys = require("cosmic.sys")

local record Win
  --- A window in the list of all windows.
  record Row
    id: string
    name: string
    --- Its column and its letter there, such as `3b`, or "" if it is hidden.
    place: string
    --- `waits`, `works`, `done`, `failed`, `idle` or "", and the words of its program.
    state: string
    says: string
    changed: boolean
    --- Whether its program runs, and the line that started it.
    runs: boolean
    ran: string
    --- Whether it shows its text as a page.
    rendered: boolean
  end
  type Event = {string: Json.Value}

  --- The folder of the files, and the files of the screen of the person.
  AT: string
  SCREEN: string
  --- The id of the window that shows this program, or "".
  own: string
  read: function(path: string): (string) | (nil, Failure)
  --- Replaces the text of a file, or runs the lines of a `ctl`.
  write: function(path: string, text: string): (true) | (nil, Failure)
  --- Adds to the end of a text.
  add: function(path: string, text: string): (true) | (nil, Failure)
  --- Runs lines of the `ctl` of the window `id`. If that fails, prints why and ends the program with the status 1.
  does: function(id: string, lines: string)
  --- Returns the windows: those of each column, then the hidden ones.
  all: function(): ({Row}) | (nil, Failure)
  --- Returns the window with this id, name or file. A name is one in the present folder. Returns nil if there is none.
  find: function(name: string): Row?
  --- Returns the id of the window where the person ran the line of this program, or of the column for the tag of a column. It is `own` for a program that
  --- a shell or an agent runs in its window, and `page` for the tag of the page.
  from: function(): string
  --- Runs a line of `ctl`, or a word of the tags such as `Del`, in a window, a column or `page` as an act of the person: it can use what is selected there, and it can move the view. If that
  --- fails, prints why and ends the program with the status 1.
  acts: function(id: string, line: string)
  --- Does the same, and returns the failure.
  act: function(id: string, line: string): (true) | (nil, Failure)
  --- Runs a line of the shell in a new window and returns the id of that window at once. The window stays hidden until the program prints something.
  --- It appears in `column`, the name or the number of a column, if given. What the shell that started this program has bound is bound there too.
  run: function(line: string, column?: string): (string) | (nil, Failure)
  --- Does the same in the folder of the window `from`.
  start: function(line: string, from: string, column?: string): (string) | (nil, Failure)
  --- Makes a column at the end, and returns its name: `name`, or with a number after it if there is one with that name.
  column: function(name: string): string
  --- Makes an empty window with this name. Returns its id.
  make: function(name: string): (string) | (nil, Failure)
  --- The window whose `ctl` opens another one: that of this program, or the last one of the list if it has none, such as a program of an agent outside.
  opener: function(): string
  --- Opens a file or an address, such as `plan.md:5`, and returns the id of its window.
  open: function(address: string): (string) | (nil, Failure)
  --- Shows `words` after the bar of the tag of a window, as if the person typed them there. They do not run. If `slowly` is true, the letters appear one
  --- after the other.
  type: function(id: string, words: string, slowly?: boolean): (true) | (nil, Failure)
  --- Sends a text to the program of a window, such as an agent. The first line says who writes, so that the other one can answer in the same way.
  say: function(id: string, words: string): (true) | (nil, Failure)
  --- Waits until the program of a window ends or does not work any more. Returns its state and its words, such as `waits needs a key`.
  wait: function(id: string): (string) | (nil, Failure)
  --- Returns the events of the window of this program: `press`, with the word, the values of the forms and the `draft` in its field, and what else happens there. A program that
  --- wants the lines that the person types in the tag too sets `lines`. Otherwise they do what they do in any window.
  events: function(lines?: boolean): function(): Event?
  --- Says how this program goes on in its window after the page loads again, and with the next text after a failure: in `folder`, or the present one, with
  --- `words`, or those that it has (/prog/README). They must go on with what it has done, and not do it again. Does nothing in a program that an agent runs.
  resumes: function(words?: {string}, folder?: string)
  --- Returns the texts that the person and other programs send to the program of this window. The program first writes `fieldon` to `consctl`.
  texts: function(): function(): string?
  --- Returns the name and the id of the window that sent `text`, and the text after that line. Returns nil if the person sent it.
  sender: function(text: string): (string, string, string) | (nil)
  --- Returns the full path of `name` in `folder`, or in the present folder.
  path: function(name: string, folder?: string): string
  --- Returns the events of all windows: `new`, `del`, `put`, `focus`, `state`, `move`, `undo` and `redo` as `op`.
  every: function(): function(): Event?
end

Win.AT = "/mnt/acme"
Win.SCREEN = "screens/main"
Win.own = Env.get("winid") or ""

Help.answer()

-- An app starts in /use, because its modules are there ([`Own.app`]). It then changes to the folder where the person ran it.
local started = Env.get("FROM") or ""
if started ~= "" and Help.app() ~= nil then
  assert(sys.chdir(started))
end

--- Ends the program with an error.
local function fails(why: Failure | string): never
  local _, _ = Fs.stderr:write(tostring(why) .. "\n")
  Proc.exit(1)
end

function Win.read(path: string): (string) | (nil, Failure)
  return Fs.read(Win.AT .. "/" .. path)
end

--- Writes with an open file, so that the refusal of the server reaches the caller also when it comes at the end.
local function put(path: string, text: string, flags: integer): (true) | (nil, Failure)
  local fd, why, errno = sys.open(Win.AT .. "/" .. path, sys.O_WRONLY | flags)
  if fd == nil then return nil, Failure.of_errno(errno, why, path) end
  local at = 1
  local fault: Failure? = nil
  while at <= #text do
    local count, unsent, code = sys.write(fd, text:sub(at, at + 65535))
    if count == nil then
      fault = Failure.of_errno(code, unsent)
      break
    end
    at = at + count
  end
  local closed, unclosed, code = sys.close(fd)
  if fault ~= nil then return nil, fault end
  if not closed then return nil, Failure.of_errno(code, unclosed) end
  return true
end

function Win.write(path: string, text: string): (true) | (nil, Failure)
  return put(path, text, sys.O_TRUNC)
end

function Win.add(path: string, text: string): (true) | (nil, Failure)
  return put(path, text, sys.O_APPEND)
end

function Win.does(id: string, lines: string)
  local ok, why = Win.write(id .. "/ctl", lines)
  if ok == nil then fails(why) end
end

--- Decodes a line of JSON. Returns an empty object if the line is not an object.
local function object(line: string): Win.Event
  local got, _ = Json.decode_object(line)
  return got or {}
end

--- Returns the text of the field `name`, or "".
local function text(one: Win.Event, name: string): string
  return Json.string_of(one[name]) or ""
end

function Win.all(): ({Win.Row}) | (nil, Failure)
  local index, why = Win.read("index")
  if index == nil then return nil, why end
  local out: mut {Win.Row} = {}
  for line in String.lines(String.trim(index)) do
    local one = object(line)
    out[#out + 1] = { id = text(one, "id"), name = text(one, "name"), place = text(one, "place"), state = text(one, "state"), says = text(one, "says"), changed = one["changed"] == true, runs = one["runs"] == true, ran = text(one, "ran"), rendered = one["rendered"] == true }
  end
  return out
end

--- Returns the path that `name` means in the folder `folder`.
local function path_of(name: string, folder: string): string
  local home = Env.get("HOME") or "/machine"
  if name == "~" or String.starts_with(name, "~/") then name = home .. name:sub(2) end
  local out: mut {string} = {}
  for part in (if String.starts_with(name, "/") then name else folder .. "/" .. name end):gmatch("[^/]+") do
    if part == ".." then
      table.remove(out)
    elseif part ~= "." then
      out[#out + 1] = part
    end
  end
  return "/" .. table.concat(out, "/")
end

function Win.find(name: string): Win.Row?
  local all, _ = Win.all()
  local rows: {Win.Row} = all or {}
  for _, one in ipairs(rows) do
    if one.id == name then return one end
  end
  -- A name in a tag without a folder is one in the home folder.
  local home = Env.get("HOME") or "/machine"
  local bare = Fs.basename(name) == name and name:sub(1, 1) == "+"
  local path = path_of(name, assert(sys.getcwd()))
  for _, one in ipairs(rows) do
    if one.name ~= "" and path_of(one.name, home) == path then return one end
  end
  -- `+Claude` is enough for the only one with that name.
  for _, one in ipairs(rows) do
    if bare and Fs.basename(one.name) == name then return one end
  end
  return nil
end

function Win.from(): string
  local from = Env.get("FROMID") or ""
  return if from ~= "" then from else "page" end
end

function Win.act(id: string, line: string): (true) | (nil, Failure)
  -- Each line of `ctl` is a command.
  return Win.write(Win.SCREEN .. "/ctl", "do " .. id .. " " .. line:gsub("[\r\n]+", " ") .. "\n")
end

function Win.acts(id: string, line: string)
  local ok, why = Win.act(id, line)
  if ok == nil then fails(why) end
end

--- Writes `lines` to `new/ctl`, and returns the id of the window that this made.
local function made(lines: string): (string) | (nil, Failure)
  local fd, why, errno = sys.open(Win.AT .. "/new/ctl", sys.O_RDWR)
  if fd == nil then return nil, Failure.of_errno(errno, why, "new/ctl") end
  local sent, unsent, code = sys.write(fd, lines)
  local id, _ = sys.read(fd, 64)
  local closed, unclosed, late = sys.close(fd)
  if sent == nil then return nil, Failure.of_errno(code, unsent) end
  if not closed then return nil, Failure.of_errno(late, unclosed) end
  return String.trim(id or "")
end

function Win.run(line: string, column?: string): (string) | (nil, Failure)
  return Win.start(line, Win.own, column)
end

function Win.start(line: string, from: string, column?: string): (string) | (nil, Failure)
  local binds = Env.get("BINDS") or ""
  return made((if from ~= "" then "from " .. from .. "\n" else "" end) .. (if binds ~= "" then "binds " .. binds .. "\n" else "" end) .. (if column ~= nil then "column " .. column .. "\n" else "" end) .. "run " .. line:gsub("\n", " ") .. "\n")
end

function Win.make(name: string): (string) | (nil, Failure)
  return made((if Win.own ~= "" then "from " .. Win.own .. "\n" else "" end) .. "name " .. name:gsub("\n", " ") .. "\n")
end

function Win.column(name: string): string
  local count, free = 1, name
  while Fs.lstat(Win.AT .. "/columns/" .. free) ~= nil do
    count = count + 1
    free = name .. "-" .. tostring(count)
  end
  assert(Fs.mkdirs(Win.AT .. "/columns/" .. free))
  return free
end

function Win.opener(): string
  if Win.own ~= "" then return Win.own end
  local all, _ = Win.all()
  local rows: {Win.Row} = all or {}
  local last = rows[#rows]
  return if last ~= nil then last.id else Win.SCREEN end
end

function Win.open(address: string): (string) | (nil, Failure)
  -- Each line of `ctl` is a command, and another name would be another file.
  if address:find("\n", 1, true) ~= nil then
    return nil, Failure.new("no window can have a name with a line break", address)
  end
  local ok, why = Win.write(Win.opener() .. "/ctl", "open " .. address .. "\n")
  if ok == nil then return nil, why end
  -- The name itself can contain colons.
  local its = Win.find(address) or Win.find((address:gsub(":%d[%d,]*.*$", "")))
  if its == nil then return nil, Failure.new(address .. ": its window has closed") end
  return its.id
end

function Win.type(id: string, words: string, slowly?: boolean): (true) | (nil, Failure)
  -- Each line of `ctl` is a command, and a tag has only one line.
  local typed = words:gsub("[\r\n]+", " ")
  local length = utf8.len(typed)
  if slowly == true and length ~= nil then
    for n = 1, length - 1 do
      local ok, why = Win.write(id .. "/ctl", "line " .. typed:sub(1, assert(utf8.offset(typed, n + 1)) - 1))
      if ok == nil then return nil, why end
      assert(Clock.sleep(Clock.ms(45)))
    end
  end
  return Win.write(id .. "/ctl", "line " .. typed)
end

function Win.say(id: string, words: string): (true) | (nil, Failure)
  local own = Win.own
  local ctl, _ = Win.read(own .. "/ctl")
  local name = text(object(ctl or ""), "name")
  local first = if own == "" then "" else "From " .. (if name:find("^%S+$") ~= nil then name else own end) .. " (window " .. own .. "):\n" end
  return Win.add(id .. "/body", first .. words .. (if String.ends_with(words, "\n") then "" else "\n" end))
end

--- Returns the lines of JSON of the file `path`, each as an object, until it ends.
local function follow(path: string): function(): Win.Event?
  local file = assert(Stream.open(Win.AT .. "/" .. path))
  local each = Stream.lines(file, 64 << 20):each()
  return function(): Win.Event?
    local line = each()
    if line == nil then
      local _, _ = file:close()
      return nil
    end
    return object(line)
  end
end

function Win.events(lines?: boolean): function(): Win.Event?
  local each = follow(Win.own .. "/event")
  return function(): Win.Event?
    while true do
      local event = each()
      if event == nil or event["kind"] ~= "line" or lines == true then return event end
      local _, _ = Win.write(Win.own .. "/event", assert(Json.encode(event)) .. "\n")
    end
  end
end

function Win.resumes(words?: {string}, folder?: string)
  if (Env.get("COSMIC_RESUME") or "") == "" then return end
  local program = arg[0] or ""
  local app = program:match("^/.*/apps/([^/]+)/main%.tl$")
  local argv: mut {string} = if app ~= nil then { app } else { "cosmic", program } end
  for _, word in ipairs(words or arg) do
    argv[#argv + 1] = word
  end
  -- The line can have bound something before this program, and the record has no place for that. An empty one takes back what an earlier program said.
  local _, _ = Win.write(Win.own .. "/ctl", "binds " .. (Env.get("BINDS") or ""))
  local line, why = Json.encode({ dir = folder or assert(sys.getcwd()), argv = argv })
  if line ~= nil then
    local ok, unwritten = Fs.write("/prog/self/resume", line .. "\n")
    if ok ~= nil then return end
    why = unwritten
  end
  local _, _ = Win.write(Win.own .. "/errors", "This program cannot go on after the page loads again: " .. tostring(why) .. "\n")
end

function Win.texts(): function(): string?
  local file = assert(Fs.open_read(Win.AT .. "/" .. Win.own .. "/cons"))
  return function(): string?
    local parts: mut {string} = {}
    while true do
      local data = file:read(65536)
      if data == nil then
        local _, _ = file:close()
        return nil
      end
      if data ~= false then
        parts[#parts + 1] = data
      elseif #parts > 0 then
        return table.concat(parts)
      end
    end
  end
end

function Win.sender(said: string): (string, string, string) | (nil)
  local name, id, rest = said:match("^From (%S+) %(window (%w+)%):\n(.*)$")
  if name == nil or id == nil or rest == nil then return nil end
  return name, id, rest
end

function Win.path(name: string, folder?: string): string
  return path_of(name, folder or assert(sys.getcwd()))
end

function Win.every(): function(): Win.Event? return follow("event") end

function Win.wait(id: string): (string) | (nil, Failure)
  -- Follow the windows before the first look, so that no change is missed.
  local file, unopened = Stream.open(Win.AT .. "/event")
  if file == nil then return nil, unopened end
  local each = Stream.lines(file, 64 << 20):each()
  while true do
    local ctl, _ = Win.read(id .. "/ctl")
    local its = object(ctl or "")
    if text(its, "state") ~= "works" and (its["runs"] ~= true or text(its, "state") ~= "") then
      local _, _ = file:close()
      return String.trim(text(its, "state") .. " " .. text(its, "says"))
    end
    repeat
      local line = each()
      if line == nil then return nil, Failure.new("the windows are gone") end
      local event = object(line)
    until event["id"] == id and (event["op"] == "state" or event["op"] == "del")
  end
end

return Win
