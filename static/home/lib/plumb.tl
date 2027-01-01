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
local Lines = require("lib.lines")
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
echo '{"data": "plan.md:5", "wdir": "/machine"}' > send
plumb plan.md:5                                        # does this for a name in the present folder
echo '{"data": "make test", "dst": "run"}' > send      # goes to the port `run`, whatever the rules say
cat rules
cat image                                              # waits for texts that a rule sends to `image`
```

## the files

- `send` takes a text as JSON on one line, and can take many lines. The write fails if a text goes nowhere: no rule fits, or no program reads the port and the rule starts none. The other lines of that write still go to their ports, and the error is that of the first line that fails.
- `rules` is your file [plumbing.tl](/use/plumbing.tl), which says what goes where. A write puts the new rules into `~/plumbing.tl`, or fails and names the line with the error.
- Each other file is a port. A read waits for the next text, which is a line of JSON, and all programs that read a port get it. Go on with reads for as long as your program runs, because a text is lost if it comes while the port is open and nobody reads on. A name with a small letter at its start is a port as soon as a program reads it. The listing has those of the rules.

## the ports of the windows

- `edit` shows a file, a folder or a window, such as `plan.md:5,7` or `+Errors`.
- `web` opens a tab of the browser.
- `run` runs a line of the shell.

## the fields

- `data` is the text.
- `click`, after a click, is the number of bytes of `data` before it. `data` is then all that stands between two spaces, such as `[see](a.md:5)`. A rule takes its part around the click, and the reader gets only that part.
- `wdir` is the folder to which a name in the text is relative.
- `src` is the id of the window that it comes from. A file opens beside it.
- `from` is the name of that window.
- `file` and `addr`, which the reader of a port gets if the rule is for files, are the full path of the file and its lines, such as `5,7`.
- `dst` is the port. If you write it, no rule is asked.
- `quiet`, if it is true, opens a window without a move of the view to it.

The reader of a port gets all fields, also those that only the two programs know.
]]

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
end

Plumb.AT = "/mnt/plumb"

local NAME <const> = "plumbing.tl"
local RULE <const> = Shape.record_of("Plumb.Written"):strict()
local RULES <const> = Shape.list(RULE.spec)
--- How long a text waits for the program that a rule started.
local START_MOST <const> = Clock.seconds(10)
--- How long after its start the service waits for the first program that reads a port, and how long a program waits for the service as the machine starts.
local READER_MOST <const>, SERVICE_MOST <const> = Clock.seconds(5), Clock.seconds(10)
--- The files that are no ports.
local OTHERS <const>: {string: boolean} = { rules = true, send = true }

--- What the service says if no rule fits. It comes first, because the end of a long error is cut on its way to the program.
local UNFIT <const> = "No file or window has this name, and no rule of /mnt/plumb/rules fits: "
--- How many bytes of a text an error shows.
local SHOWN_MOST <const> = 200

--- Returns true if a text went nowhere because no rule fits.
function Plumb.unfit(why: Failure): boolean
  return tostring(why):find(UNFIT, 1, true) ~= nil
end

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
    elseif to ~= nil and not is_port(to) then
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
  local rules, faults = read_rules(NAME, text, { Own.HOME .. "/" .. NAME }, texts)
  return { rules = rules, faults = faults, text = text, texts = texts }
end

--- Reads the rules of the person. Returns `was`, the result of the last read, if no file of it has changed.
function Plumb.again(was?: Plumb.Read): Plumb.Read
  local text = Own.text(NAME)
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

--- Returns the full path of `name` in the folder `wdir`.
local function path_of(name: string, wdir: string): string
  return if String.starts_with(name, "/") then name elseif name == "~" or String.starts_with(name, "~/") then Own.HOME .. name:sub(2) else Lines.path(wdir .. "/" .. name) end
end

--- Returns the place that `data` names, such as `plan.md:5,7`, if `exists` says that there is such a path.
local function place_of(data: string, wdir: string, exists: function(path: string): boolean): Plumb.Place?
  -- The name itself can contain colons.
  if exists(path_of(data, wdir)) then return { file = path_of(data, wdir), addr = "" } end
  local head, fragment = data:match("^(.-)(#:~:text=.+)$")
  local all = head or data
  local name, lines = all:match("^(.+):(%d[%d,]*)$")
  if name == nil or not exists(path_of(name, wdir)) then
    -- A program can print more after the line, such as a column.
    local found = Lines.address(all, function(one: string): boolean
      return exists(path_of(one, wdir))
    end)
    name, lines = (found or ""):match("^(.+):(%d+)$")
    if name == nil then name, lines = all, "" end
  end
  local path = path_of(name!, wdir)
  if not exists(path) then return nil end
  return { file = path, addr = (lines or "") .. (fragment or "") }
end

--- Returns true if a window has the name or the id `data`.
local function shows(data: string, wdir: string): boolean
  local rows, _ = Fs.read("/mnt/acme/index")
  local names: mut {string: boolean} = {}
  for line in String.lines(rows or "") do
    local row, _ = Json.decode_object(line)
    if row == nil then continue end
    local id, name = Json.string_of(row["id"]), Json.string_of(row["name"])
    if id ~= nil and id == data then return true end
    if name ~= nil and name ~= "" then
      names[path_of(name, Own.HOME)] = true
      -- `+Claude` is enough for the window `proj/+Claude`.
      if data:sub(1, 1) == "+" and Fs.basename(name) == data:gsub(":%d[%d,]*$", "") then
        return true
      end
    end
  end
  return place_of(data, wdir, function(path: string): boolean return names[path] == true end) ~= nil
end

--- Returns `words` as a line of the shell, which gives each word as it is to the program.
local function line_of(words: {string}): string
  local out: mut {string} = {}
  for _, word in ipairs(words) do
    out[#out + 1] = if word:find("^[%w_./:@%%+,-]+$") ~= nil then word else "'" .. word:gsub("'", "'\\''") .. "'" end
  end
  return table.concat(out, " ")
end

--- A text that waits for the program that a rule started.
local record Held
  line: string
  late: integer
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
  --- The texts for programs that are on their way, and until when a program that was started can still come.
  local held: mut {string: mut {Held}} = {}
  local begun: mut {string: integer} = {}
  local read: Plumb.Read? = nil

  --- Returns the rules of now. With an error in the person's file, which the windows tell, they are those that came with cosmic.
  local function current(): {Plumb.Ready}
    local now = Plumb.again(read)
    read = now
    return if #now.faults == 0 then now.rules else Plumb.read(Own.original(NAME)).rules end
  end

  --- Gives `line` to all programs that read `port`. Returns false if there is none.
  local function gives(port: string, line: string): boolean
    local all = ports[port] or {}
    for _, reader in ipairs(all) do
      reader.lines = reader.lines .. line
      reader.grown:notify_all()
    end
    return #all > 0
  end

  --- Gives `line` to the port. As the service starts, waits for the first program that reads it.
  local function given(port: string, line: string): (true) | (nil, Failure)
    while not gives(port, line) do
      if Clock.monotonic_ns() > late then
        return nil, Failure.new("no program reads /mnt/plumb/" .. port)
      end
      local ok, why = Clock.sleep(Clock.ms(20))
      if ok == nil then return nil, why end
    end
    return true
  end

  --- Takes the text that a program wrote to `send`.
  local function sent(text: string): (true) | (nil, Failure)
    local message, wrong = Json.decode_object(text)
    if message == nil then return nil, wrong end
    local data = Json.string_of(message["data"])
    if data == nil or data == "" then
      return nil, Failure.new('data: write the text, such as {"data": "plan.md:5", "wdir": "/machine"}')
    end
    local wdir, click = Json.string_of(message["wdir"]) or Own.HOME, Json.integer_of(message["click"])
    if message["click"] ~= nil and (click == nil or click < 0 or click > #data) then
      return nil, Failure.new("click: write the number of bytes of data before the click")
    end
    local out: mut {string: Json.Value} = {}
    for name, value in pairs(message) do
      out[name] = value
    end
    out["wdir"] = wdir
    local port = Json.string_of(message["dst"])
    if port ~= nil then return given(port, assert(Json.encode(out)) .. "\n") end
    local meant = Plumb.meant(current(), out, {
      file = function(part: string): Plumb.Place?
        return place_of(part, wdir, function(path: string): boolean
          -- The windows write the documentation when they show its first page.
          return Fs.stat(path) ~= nil or (Docs.holds(path) and not Docs.written())
        end)
      end,
      window = function(part: string): boolean return shows(part, wdir) end,
      docs = documented,
    })
    if meant == nil then
      local name = Plumb.part(data, click)
      if #name > SHOWN_MOST then
        return nil, Failure.new(UNFIT .. name:sub(1, assert(utf8.offset(name, 0, SHOWN_MOST)) - 1) .. "…")
      end
      return nil, Failure.new(UNFIT .. name .. ". To create a file, run the line: New " .. name)
    end
    local kept: mut {string: Json.Value} = {}
    for name, value in pairs(out) do
      if name ~= "click" then kept[name] = value end
    end
    kept["data"] = meant.data
    if meant.place ~= nil then
      kept["file"], kept["addr"] = meant.place!.file, meant.place!.addr
    end
    local to, start = meant.to, meant.start
    if to ~= nil then kept["dst"] = to end
    local line = assert(Json.encode(kept)) .. "\n"
    if start == nil then return given(to!, line) end
    if to ~= nil and gives(to, line) then return true end
    local now = Clock.monotonic_ns()
    local mine: Held = { line = line, late = now + START_MOST }
    if to ~= nil then
      local waits: mut {Held} = {}
      for _, one in ipairs(held[to] or {}) do
        if one.late > now then waits[#waits + 1] = one end
      end
      waits[#waits + 1] = mine
      held[to] = waits
      -- The program that a text before started is on its way.
      if (begun[to] or 0) > now then return true end
      begun[to] = now + START_MOST
    end
    kept["data"], kept["dst"] = line_of(start), "run"
    local ok, why = given("run", assert(Json.encode(kept)) .. "\n")
    if ok ~= nil then return true end
    if to ~= nil then
      begun[to] = nil
      for i, one in ipairs(held[to] or {}) do
        if one == mine then
          table.remove(held[to]!, i)
          break
        end
      end
    end
    return nil, why
  end

  --- Returns the file of the port `name`. A read at the offset of the last one gives the same again, because that one was cancelled as its reply came.
  local function port_of(name: string): Service.At
    return Service.file({ mode = 0x124, open = function(how: Directory.How): (Directory.Open) | (nil, Failure)
      if how.writes then return nil, Failure.new("write to /mnt/plumb/send") end
      local reader: Reader = { lines = "", grown = Poll.notifier() }
      local all: mut {Reader} = ports[name] or {}
      ports[name] = all
      all[#all + 1] = reader
      for _, one in ipairs(held[name] or {}) do
        if one.late > Clock.monotonic_ns() then reader.lines = reader.lines .. one.line end
      end
      held[name], begun[name] = nil, nil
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
      local rest = ""
      return {
        -- Each line is a text. The write fails if one goes nowhere, but not before all others are on their way.
        write = function(data: string): (true) | (nil, Failure)
          rest = rest .. data
          local first: Failure? = nil
          while true do
            local line, after = rest:match("^([^\n]*)\n()")
            if line == nil then
              if first == nil then return true end
              -- After a write that fails, `close` sends nothing more. So the last line goes now if all of it is here.
              if Json.decode_object(rest) ~= nil then
                local _, _ = sent(rest)
                rest = ""
              end
              return nil, first
            end
            rest = rest:sub(math.tointeger(after)!)
            if String.trim(line) ~= "" then
              local ok, why = sent(line)
              if ok == nil and first == nil then first = why end
            end
          end
        end,
        close = function(whole: boolean): (true) | (nil, Failure)
          if not whole or String.trim(rest) == "" then return true end
          return sent(rest)
        end,
      }
    end }),
  }, {
    names = function(): {string}
      local has: mut {string: boolean} = {}
      for _, one in ipairs(current()) do
        if one.rule.to ~= nil then has[one.rule.to!] = true end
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
