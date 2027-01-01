--- The plumber as files, at /mnt/plumb, as plumber(4) of Plan 9 has it. A program writes a text to `send`, the rules (plumbing.tl) say what the text means, and the
--- program that reads the port which they name gets it. The file `README` there lists the files. The windows read `edit`, `web` and `run`.

local Clock = require("cosmic.clock")
local Data = require("lib.data")
local Directory = require("cosmic.directory")
local Docs = require("lib.docs")
local Env = require("cosmic.env")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Own = require("lib.own")
local Poll = require("cosmic.poll")
local Regex = require("cosmic.regex")
local Service = require("cosmic.service")
local Shape = require("cosmic.shape")
local Stream = require("cosmic.stream")
local String = require("cosmic.string")
local Units = require("lib.units")
local sys = require("cosmic.sys")

--- The file `README`, which lists the files.
local README <const> = [[
Opens things by name: write a text to `send`, and the program for that kind of text shows it. A press on a word or a link does the same.

```sh
cd /mnt/plumb
echo '{"data": "plan.md:5", "wdir": "/home"}' > send
plumb plan.md:5                                        # does this for a name in the present folder
echo '{"data": "make test", "dst": "run"}' > send      # goes to the port `run`, whatever the rules say
cat rules
cat image                                              # waits for texts that a rule sends to `image`
```

## the files

- `send` takes one text as JSON. The write fails if the text goes nowhere: no rule fits, or no program reads the port.
- `rules` is your file [plumbing.tl](/use/plumbing.tl), which says what goes where. A write puts the new rules into `~/plumbing.tl`, or fails and names the line with the error.
- Each other file is a port. A read waits for the next text, which is a line of JSON, and all programs that read a port get it. A name with a small letter at its start is a port as soon as a program reads it. The listing has those of the rules.

## the ports of the windows

- `edit` shows a file, a folder or a window, such as `plan.md:5,7` or `+Errors`.
- `web` opens a tab of the browser.
- `run` runs a line of the shell.

## the fields

- `data` is the text.
- `click`, after a click, is the number of bytes of `data` before it. `data` is then all that stands between two spaces, such as `[see](a.md:5)`. A rule takes its part around the click, and the reader gets only that part.
- `wdir` is the folder to which a name in the text is relative.
- `src` is the id of the window that it comes from. A file opens beside it.
- `dst` is the port. If you write it, no rule is asked.
- `quiet`, if it is true, opens a window without a move of the view to it.

The reader of a port gets all fields, also those that only the two programs know.
]]

local record Plumb
  --- A rule of plumbing.tl, which describes the fields.
  record Rule
    match?: string
    is?: string
    to: string
    data?: string
  end
  --- A rule that is ready to use.
  record Ready
    rule: Rule
    --- The pattern, for a part of a text and for a whole text.
    some?: Regex.Pattern
    whole?: Regex.Pattern
  end
  --- The result of reading the rules.
  record Read
    rules: {Ready}
    --- The errors, each with its line.
    faults: {string}
  end
  type Message = {string: Json.Value}

  --- The folder of the files.
  AT: string
end

Plumb.AT = "/mnt/plumb"

local NAME <const> = "plumbing.tl"
local RULE <const> = Shape.record_of("Plumb.Rule"):strict()
local RULES <const> = Shape.list(RULE.spec)
--- How long after its start the service waits for the first program that reads a port, and how long a program waits for the service as the machine starts.
local READER_MOST <const>, SERVICE_MOST <const> = Clock.seconds(5), Clock.seconds(10)
--- The files that are no ports.
local OTHERS <const>: {string: boolean} = { rules = true, send = true }

--- Returns whether `name` can be a port.
local function is_port(name: string): boolean
  return name:find("^%l[%w_-]*$") ~= nil and OTHERS[name] ~= true
end

--- Returns the part of `data` that `ready` takes, and the match. With `click`, this is the match of the pattern at the byte after `click`, or at its edge.
--- Without `click`, the pattern must match all of `data`. Returns nil if it does not fit.
local function part_of(ready: Plumb.Ready, data: string, click?: integer): (string, Regex.Match?) | (nil)
  local some, whole = ready.some, ready.whole
  if some == nil or whole == nil then return Plumb.part(data, click), nil end
  if click == nil then
    local its = whole:find(data)
    if its == nil then return nil end
    return data, its
  end
  for its in some:find_all(data) do
    if its.start > click + 1 then break end
    if its.text ~= "" and its.stop >= click then return its.text, its end
  end
  return nil
end

--- Reads the rules from `text`.
function Plumb.read(text: string): Plumb.Read
  local file = Data.file(NAME, text, RULES)
  local rules: {Plumb.Rule} = if #file.faults == 0 then assert(Shape.into(Data.read(text).value, RULES)) else {} end
  local ready: mut {Plumb.Ready} = {}
  for i, rule in ipairs(rules) do
    local at = tostring(i) .. "."
    if not is_port(rule.to) then
      file:fault(at .. "to", "write the name of a port, such as edit")
    end
    if rule.is ~= nil and rule.is ~= "file" and rule.is ~= "docs" then
      file:fault(at .. "is", "write file or docs")
    end
    local pattern = rule.match
    if pattern ~= nil then
      local some, why = Regex.compile(pattern)
      local whole, _ = Regex.compile("\\A(?:" .. pattern .. ")\\z")
      if some == nil or whole == nil then file:fault(at .. "match", tostring(why)) end
      ready[#ready + 1] = { rule = rule, some = some, whole = whole }
    else
      ready[#ready + 1] = { rule = rule }
    end
  end
  return { rules = if #file.faults == 0 then ready else {} end, faults = file:sorted() }
end

--- Returns the part of `data` at `click` for a rule without a pattern: all of it, without the punctuation around it. Without `click`, returns `data`.
function Plumb.part(data: string, click?: integer): string
  return if click == nil then data else Units.name(data, click + 1) end
end

--- Returns the port to which `rules` send the text `data`, and the text for it. Returns nil if no rule fits. `click` is the number of bytes before the click,
--- if there was one. `is_file` says whether a text names a file, and `docs` returns the address of the page about it.
function Plumb.meant(rules: {Plumb.Ready}, data: string, click: integer?, is_file: function(text: string): boolean, docs: function(text: string): string?): (string, string) | (nil)
  for _, ready in ipairs(rules) do
    local rule = ready.rule
    local part, match = part_of(ready, data, click)
    if part == nil then continue end
    if rule.is == "file" and not is_file(part) then continue end
    local its = part
    if rule.is == "docs" then
      local address = docs(part)
      if address == nil then continue end
      its = address
    end
    local becomes = rule.data
    if becomes ~= nil then
      its = becomes:gsub("%%(%d)", function(digit: string): string
        local n = math.tointeger(tonumber(digit)) or 0
        if n == 0 then return part end
        if match == nil or n > (ready.some!).group_count then return "" end
        return match:group(n) or ""
      end)
    end
    return rule.to, its
  end
  return nil
end

--- The addresses of the names that cosmic documents, once the page has written them.
local addresses: mut {string: string} = {}
local known = false

--- Returns the address of the documentation of `name`: a name with a dot, such as [`Fs.read`] or [`cosmic.fs`], or the code of an error.
local function documented(name: string): string?
  if name:find("^[%w_]+%.[%w_.]+$") == nil and name:find("^%l+_[%l_]+$") == nil then return nil end
  if not known then
    for _, one in ipairs(Docs.names() or {}) do
      known = true
      addresses[one.name] = one.address
    end
  end
  local address = addresses[name]
  if address == nil or address == "" or (name:find(".", 1, true) == nil and address:find("/errors/", 1, true) == nil) then
    return nil
  end
  return address
end

--- Returns the full path of the file that `data` names in the folder `wdir`. It can have lines at its end, as in `plan.md:5,7`.
local function path_of(data: string, wdir: string): string
  local path = if String.starts_with(data, "/") then data elseif data == "~" or String.starts_with(data, "~/") then Own.HOME .. data:sub(2) else wdir .. "/" .. data end
  return if Fs.stat(path) == nil then path:gsub(":%d[%d,:]*$", "") else path end
end

--- A program that reads a port, and the lines that it has not read yet.
local record Reader
  mut lines: string
  grown: Poll.Notifier
end

--- Returns the files of the service, in a task of [`Poll.run`].
function Plumb.service(): Service.At
  local ports: mut {string: mut {Reader}} = {}
  local late <const> = Clock.monotonic_ns() + READER_MOST
  local read_text, rules: string?, {Plumb.Ready} = nil, {}

  --- Returns the rules of now. With an error in the person's file, which the windows tell, they are those that came with cosmic.
  local function current(): {Plumb.Ready}
    local text = Own.text(NAME)
    if text ~= read_text then
      local its = Plumb.read(text)
      read_text, rules = text, if #its.faults == 0 then its.rules else Plumb.read(Own.original(NAME)).rules end
    end
    return rules
  end

  --- Takes the text that a program wrote to `send`.
  local function sent(text: string): (true) | (nil, Failure)
    local message, wrong = Json.decode_object(text)
    if message == nil then return nil, wrong end
    local data = Json.string_of(message["data"])
    if data == nil or data == "" then
      return nil, Failure.new('data: write the text, such as {"data": "plan.md:5", "wdir": "/home"}')
    end
    local wdir, click = Json.string_of(message["wdir"]) or Own.HOME, Json.integer_of(message["click"])
    if message["click"] ~= nil and (click == nil or click < 0 or click > #data) then
      return nil, Failure.new("click: write the number of bytes of data before the click")
    end
    local took = false
    local port, its = Json.string_of(message["dst"]), data
    if port == nil then
      local to, becomes = Plumb.meant(current(), data, click, function(part: string): boolean
        return Fs.stat(path_of(part, wdir)) ~= nil
      end, documented)
      if to == nil then return nil, Failure.new("no rule of /mnt/plumb/rules fits " .. data) end
      port, its = to, becomes
      took = true
    end
    local out: mut {string: Json.Value} = {}
    for name, value in pairs(message) do
      if name ~= "click" or not took then out[name] = value end
    end
    out["data"], out["wdir"], out["dst"] = its, wdir, port
    local line = assert(Json.encode(out)) .. "\n"
    while #(ports[port!] or {}) == 0 do
      if Clock.monotonic_ns() > late then
        return nil, Failure.new("no program reads /mnt/plumb/" .. port!)
      end
      local ok, why = Clock.sleep(Clock.ms(20))
      if ok == nil then return nil, why end
    end
    for _, reader in ipairs(ports[port!]!) do
      reader.lines = reader.lines .. line
      reader.grown:notify_all()
    end
    return true
  end

  --- Returns the file of the port `name`. A read at the offset of the last one gives the same again, because that one was cancelled as its reply came.
  local function port_of(name: string): Service.At
    return Service.file({ mode = 0x124, open = function(how: Directory.How): (Directory.Open) | (nil, Failure)
      if how.writes then return nil, Failure.new("write to /mnt/plumb/send") end
      local reader: Reader = { lines = "", grown = Poll.notifier() }
      local all: mut {Reader} = ports[name] or {}
      ports[name] = all
      all[#all + 1] = reader
      local gave, gave_at = "", -1
      return {
        read = function(at: integer, count: integer): (string) | (nil, Failure)
          if at == gave_at then reader.lines = gave .. reader.lines end
          gave, gave_at = "", -1
          while reader.lines == "" do
            local woken, why = reader.grown:wait()
            if woken == nil then return nil, why end
          end
          gave, gave_at = reader.lines:sub(1, count), at
          reader.lines = reader.lines:sub(count + 1)
          return gave
        end,
        close = function(_: boolean): true
          for i, one in ipairs(all) do
            if one == reader then
              table.remove(all, i)
              break
            end
          end
          return true
        end,
      }
    end })
  end

  return Service.folder({
    README = Service.readme(README),
    rules = Service.file({
      read = function(): string return Own.text(NAME) end,
      write = function(text: string): (true) | (nil, Failure)
        local fault = Plumb.read(text).faults[1]
        if fault ~= nil then return nil, Failure.new(fault) end
        return Fs.write(Own.HOME .. "/" .. NAME, text)
      end,
    }),
    send = Service.file({ mode = 0x80, open = function(_: Directory.How): Directory.Open
      local pieces: mut {string} = {}
      return {
        write = function(data: string): true
          pieces[#pieces + 1] = data
          return true
        end,
        close = function(whole: boolean): (true) | (nil, Failure)
          if not whole or #pieces == 0 then return true end
          return sent(table.concat(pieces))
        end,
      }
    end }),
  }, {
    names = function(): {string}
      local has: mut {string: boolean} = {}
      for _, one in ipairs(current()) do
        has[one.rule.to] = true
      end
      for name, all in pairs(ports) do
        if #all > 0 then has[name] = true end
      end
      local out: mut {string} = {}
      for name in pairs(has) do
        out[#out + 1] = name
      end
      table.sort(out)
      return out
    end,
    find = function(name: string): Service.At?
      return if is_port(name) then port_of(name) else nil end
    end,
  })
end

--- Sends `message`, which has at least `data`. Returns nil and why if it goes nowhere. If the service does not listen yet, as when the machine starts, waits
--- for it for at most `patience`, 10 seconds if nil.
function Plumb.send(message: Plumb.Message, patience?: integer): (true) | (nil, Failure)
  local text, bad = Json.encode(message)
  if text == nil then return nil, bad end
  local late = Clock.monotonic_ns() + (patience or SERVICE_MOST)
  while true do
    -- Before the service listens, each try to connect would be an error in the console of a browser.
    local socket = Service.socket("plumb")
    local why: Failure? = Failure.new(Plumb.AT .. ": its service does not run")
    if socket ~= nil and Fs.stat(socket) ~= nil then
      local fd, unopened, errno = sys.open(Plumb.AT .. "/send", sys.O_WRONLY)
      if fd ~= nil then
        local wrote, unsent, code = sys.write(fd, text)
        local closed, unclosed, last = sys.close(fd)
        if wrote == nil then return nil, Failure.of_errno(code, unsent) end
        if not closed then return nil, Failure.of_errno(last, unclosed) end
        return true
      end
      why = Failure.of_errno(errno, unopened, Plumb.AT)
    end
    if Clock.monotonic_ns() >= late then return nil, why end
    local ok, ended = Clock.sleep(Clock.ms(20))
    if ok == nil then return nil, ended end
  end
end

--- Does what a press on `data` does, for this program: a file opens beside the window `from`, or else beside the one where the person ran the program.
function Plumb.open(data: string, from?: string): (true) | (nil, Failure)
  local message: mut {string: Json.Value} = { data = data, wdir = assert(sys.getcwd()) }
  local src = from or Env.get("FROMID")
  if src ~= nil then message["src"] = src end
  return Plumb.send(message)
end

--- Calls `told` with each message for the port `name`, until this task is cancelled. Opens the port again after the service was away.
function Plumb.follow(name: string, told: function(message: Plumb.Message))
  local rest = Clock.ms(50)
  repeat
    rest = math.min(rest * 2, Clock.seconds(1))
    local socket = Service.socket("plumb")
    local file = if socket ~= nil and Fs.stat(socket) ~= nil then Stream.open(Plumb.AT .. "/" .. name) else nil end
    if file ~= nil then
      rest = Clock.ms(50)
      for line in Stream.lines(file, 64 << 20):each() do
        local message, _ = Json.decode_object(line)
        if message ~= nil then told(message) end
      end
      local _, _ = file:close()
    end
  until Clock.sleep(rest) == nil
end

return Plumb
