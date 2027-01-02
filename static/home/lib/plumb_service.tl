--- The service of the files at /mnt/plumb (lib/plumb.tl). It gives a text that a program writes to `send` to the programs that read its port.

local Clock = require("cosmic.clock")
local Directory = require("cosmic.directory")
local Docs = require("lib.docs")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Lines = require("lib.lines")
local Own = require("lib.own")
local Plumb = require("lib.plumb")
local Poll = require("cosmic.poll")
local Service = require("cosmic.service")
local String = require("cosmic.string")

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

--- How long a text waits for the program that a rule started.
local START_MOST <const> = Clock.seconds(10)
--- How long after its start the service waits for the first program that reads a port.
local READER_MOST <const> = Clock.seconds(5)
--- How many bytes of a text an error shows.
local SHOWN_MOST <const> = 200

local record PlumbService end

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
function PlumbService.files(): Service.At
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
    return if #now.faults == 0 then now.rules else Plumb.read(Own.original(Plumb.NAME)).rules end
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
        return nil, Failure.new(Plumb.UNFIT .. name:sub(1, assert(utf8.offset(name, 0, SHOWN_MOST)) - 1) .. "…")
      end
      return nil, Failure.new(Plumb.UNFIT .. name .. ". To create a file, run the line: New " .. name)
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
      read = function(): string return Own.text(Plumb.NAME) end,
      write = function(text: string): (true) | (nil, Failure)
        local fault = Plumb.read(text).faults[1]
        if fault ~= nil then return nil, Failure.new(fault) end
        return Fs.write(Own.HOME .. "/" .. Plumb.NAME, text)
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
      return if Plumb.is_port(name) then port_of(name) else nil end
    end,
  })
end

return PlumbService
