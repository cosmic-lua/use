--- The plumber as files, at /mnt/plumb, as plumber(4) of Plan 9 has it. A program writes a text to `send`, the rules (plumbing.tl) say what the text means, and the
--- program that reads the port which they name gets it. The file `README` there lists the files. The windows read `edit`, `web` and `run`.
--- Here are the rules and what a program calls. The service of the files is lib/plumb_service.tl.

local Clock = require("cosmic.clock")
local Data = require("lib.data")
local Env = require("cosmic.env")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Own = require("lib.own")
local Regex = require("cosmic.regex")
local Service = require("cosmic.service")
local Shape = require("cosmic.shape")
local Stream = require("cosmic.stream")
local String = require("cosmic.string")
local Units = require("lib.units")
local sys = require("cosmic.sys")

local record Plumb
  --- A rule of plumbing.tl, which describes the fields.
  record Rule
    match?: string
    is?: string
    from?: string
    wdir?: string
    to?: string
    data?: string
    start?: {string}
    rules?: {Rule}
  end
  --- A rule as the file has it: `rules` is there the name of a module.
  record Written
    match?: string
    is?: string
    from?: string
    wdir?: string
    to?: string
    data?: string
    start?: {string}
    rules?: string
  end
  --- A rule that is ready to use.
  record Ready
    rule: Written
    --- The pattern, for a part of a text and for a whole text.
    some?: Regex.Pattern
    whole?: Regex.Pattern
    from?: Regex.Pattern
    wdir?: Regex.Pattern
  end
  --- The file that a text names, and its lines and words, such as `5,7`.
  record Place
    file: string
    addr: string
  end
  --- What a rule makes of a text.
  record Meant
    to?: string
    data: string
    place?: Place
    start?: {string}
  end
  --- What a text is about, as far as a rule asks.
  record Looks
    file: function(text: string): Place?
    window: function(text: string): boolean
    docs: function(text: string): string?
  end
  --- The result of reading the rules.
  record Read
    rules: {Ready}
    --- The errors, each with its line.
    faults: {string}
    --- The text of plumbing.tl.
    text: string
    --- The text of each file that it takes in, by its path.
    texts: {string: string}
  end
  type Message = {string: Json.Value}

  --- The folder of the files.
  AT: string
  --- The file of the rules.
  NAME: string
  --- What the service says if no rule fits. It comes first, because the end of a long error is cut on its way to the program.
  UNFIT: string
end

Plumb.AT = "/mnt/plumb"
Plumb.NAME = "plumbing.tl"
Plumb.UNFIT = "No file or window has this name, and no rule of /mnt/plumb/rules fits: "

local RULE <const> = Shape.record_of("Plumb.Written"):strict()
local RULES <const> = Shape.list(RULE.spec)
--- How long a program waits for the service as the machine starts.
local SERVICE_MOST <const> = Clock.seconds(10)
--- The files that are no ports.
local OTHERS <const>: {string: boolean} = { rules = true, send = true }

--- Returns true if a text went nowhere because no rule fits.
function Plumb.unfit(why: Failure): boolean
  return tostring(why):find(Plumb.UNFIT, 1, true) ~= nil
end

--- Returns whether `name` can be a port.
function Plumb.is_port(name: string): boolean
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

--- Returns the pattern `source` for a whole text, or why it is none.
local function all_of(source: string): (Regex.Pattern) | (nil, Failure)
  local some, why = Regex.compile(source)
  if some == nil then return nil, why end
  return Regex.compile("\\A(?:" .. source .. ")\\z")
end

--- Reads the rules from `text`, the content of the file `name`, which others took in by `require`. `texts` gets the text of each file that it takes in.
local function read_rules(name: string, text: string, others: {string}, texts: mut {string: string}): (mut {Plumb.Ready}, {string})
  local file = Data.file(name, text, RULES, "rules")
  local ready: mut {Plumb.Ready} = {}
  if #file.faults > 0 then return ready, file:sorted() end
  for i, rule in ipairs(assert(Shape.into(Data.read(text, "rules").value, RULES))) do
    local at = tostring(i) .. "."
    local rules = rule.rules
    if rules ~= nil then
      for path in pairs(file.lines) do
        local field = path:match("^" .. tostring(i) .. "%.(%a+)$")
        if field ~= nil and field ~= "rules" then
          file:fault(at .. field, "a rule with `rules` can have no other field")
        end
      end
      if rules:find("^use%.") ~= nil then
        file:fault(at .. "rules", "write `require(\"original." .. rules:sub(5) .. "\")` in place of `require(\"" .. rules .. "\")`")
        continue
      end
      -- `require("original.plumbing")` names /use/original/plumbing.tl, and another name is a file in the home folder.
      local came = rules:match("^original%.(.+)$")
      local its = (came or rules):gsub("%.", "/") .. ".tl"
      local path = (if came ~= nil then Own.CAME .. "/original" else Own.HOME end) .. "/" .. its
      local more, missing = Fs.read(path)
      texts[path] = more or ""
      if more == nil then
        file:fault(at .. "rules", tostring(missing))
      elseif table.concat(others, "\n"):find(path, 1, true) ~= nil or #others > 8 then
        file:fault(at .. "rules", its .. " takes in itself")
      else
        local theirs, faults = read_rules(its, more, { path, table.unpack(others) }, texts)
        if faults[1] ~= nil then file:fault(at .. "rules", faults[1]!) end
        table.move(theirs, 1, #theirs, #ready + 1, ready)
      end
      continue
    end
    local to, start = rule.to, rule.start
    if to == nil and start == nil then
      file:fault(at .. "to", "a rule needs `to` or `start`")
    elseif to ~= nil and not Plumb.is_port(to) then
      file:fault(at .. "to", "write the name of a port, such as edit")
    end
    if start ~= nil and (start[1] or "") == "" then
      file:fault(at .. "start", "write the program and its words, such as { \"view\", \"%file\" }")
    end
    if rule.is ~= nil and rule.is ~= "file" and rule.is ~= "window" and rule.is ~= "docs" then
      file:fault(at .. "is", "write file, window or docs")
    end
    --- Returns the pattern in the field `field`.
    local function pattern(field: string, source: string?): Regex.Pattern?
      if source == nil then return nil end
      local its, why = all_of(source)
      if its == nil then file:fault(at .. field, tostring(why)) end
      return its
    end
    local whole = pattern("match", rule.match)
    local one: Plumb.Ready = { rule = rule, whole = whole, some = if whole ~= nil then assert(Regex.compile(rule.match!)) else nil end,
      from = pattern("from", rule.from), wdir = pattern("wdir", rule.wdir) }
    ready[#ready + 1] = one
  end
  return if #file.faults == 0 then ready else {} end, file:sorted()
end

--- Reads the rules from `text`.
function Plumb.read(text: string): Plumb.Read
  local texts: mut {string: string} = {}
  local rules, faults = read_rules(Plumb.NAME, text, { Own.HOME .. "/" .. Plumb.NAME }, texts)
  return { rules = rules, faults = faults, text = text, texts = texts }
end

--- Reads the rules of the person. Returns `was`, the result of the last read, if no file of it has changed.
function Plumb.again(was?: Plumb.Read): Plumb.Read
  local text = Own.text(Plumb.NAME)
  if was == nil or was.text ~= text then return Plumb.read(text) end
  for path, old in pairs(was.texts) do
    local now, _ = Fs.read(path)
    if (now or "") ~= old then return Plumb.read(text) end
  end
  return was
end

--- Returns the part of `data` at `click` for a rule without a pattern: all of it, without the punctuation around it. Without `click`, returns `data`.
function Plumb.part(data: string, click?: integer): string
  return if click == nil then data else Units.name(data, click + 1) end
end

--- Returns what `rules` make of `message`, or nil if no rule fits. Its `click` is the number of bytes of `data` before the click, if there was one.
function Plumb.meant(rules: {Plumb.Ready}, message: Plumb.Message, looks: Plumb.Looks): Plumb.Meant?
  local data, click = Json.string_of(message["data"]) or "", Json.integer_of(message["click"])
  for _, ready in ipairs(rules) do
    local rule = ready.rule
    if ready.from ~= nil and not ready.from!:test(Json.string_of(message["from"]) or "") then
      continue
    end
    if ready.wdir ~= nil and not ready.wdir!:test(Json.string_of(message["wdir"]) or "") then
      continue
    end
    local part, match = part_of(ready, data, click)
    if part == nil then continue end
    local its, place: string, Plumb.Place? = part, nil
    if rule.is == "file" then
      place = looks.file(part)
      if place == nil then continue end
    elseif rule.is == "window" then
      if not looks.window(part) then continue end
    elseif rule.is == "docs" then
      local address = looks.docs(part)
      if address == nil then continue end
      its = address
    end
    --- Returns `text` with the parts of the match in it.
    local function filled(text: string): string
      return (text:gsub("%%([%dfa])(%a*)", function(first: string, rest: string): string?
        local n = math.tointeger(tonumber(first))
        if n == 0 then return part .. rest end
        if n ~= nil then
          return (if match == nil or n > (ready.some!).group_count then "" else match:group(n) or "" end) .. rest
        end
        local word = first .. rest
        if String.starts_with(word, "file") then
          return (if place ~= nil then place.file else "" end) .. word:sub(5)
        end
        if String.starts_with(word, "addr") then
          return (if place ~= nil then place.addr else "" end) .. word:sub(5)
        end
        return nil
      end))
    end
    local words: mut {string}? = nil
    if rule.start ~= nil then
      words = {}
      for _, word in ipairs(rule.start!) do
        table.insert(words!, filled(word))
      end
    end
    return { to = rule.to, data = if rule.data ~= nil then filled(rule.data!) else its end, place = place, start = words }
  end
  return nil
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
  if src ~= nil and src ~= "" then
    message["src"] = src
    local its, _ = Fs.read("/mnt/acme/" .. src .. "/ctl")
    local row, _ = Json.decode_object(its or "")
    local name = if row ~= nil then Json.string_of(row["name"]) else nil end
    if name ~= nil then message["from"] = name end
  end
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
