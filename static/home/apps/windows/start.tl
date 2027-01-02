--- The files of the windows, and the programs that run in them.

local Acme = require("lib.acme")
local Bytes = require("lib.bytes")
local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Codec = require("cosmic.codec")
local Docs = require("lib.docs")
local Env = require("cosmic.env")
local Failure = require("cosmic.failure")
local Folder = require("lib.folder")
local Fragment = require("lib.fragment")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Layout = require("apps.windows.layout")
local Lines = require("lib.lines")
local Model = require("apps.windows.model")
local Own = require("lib.own")
local Poll = require("cosmic.poll")
local Proc = require("cosmic.proc")
local Sheet = require("lib.sheet")
local Pictures = require("lib.pictures")
local Snarf = require("lib.snarf")
local Speed = require("lib.speed")
local State = require("lib.state")
local String = require("cosmic.string")
local Units = require("lib.units")
local Words = require("lib.words")
local sys = require("cosmic.sys")

local type Part = Model.Part
local HOME <const> = Model.HOME
local parts <const> = Model.parts
local going <const> = Model.going
local MOST <const> = Model.MOST
local sizes <const> = Layout.sizes
local places <const> = Layout.places
local trail <const> = Layout.trail

--- What opens, stores and closes a window, and starts a program for it.
local record Start
end

--- The folder with what the programs of the windows say of how they go on, by the id of the window ([`cosmic.proc.srv`]).
local RESUMES <const> = "/prog/resume/"

--- Forgets how the program of the window `id` goes on, because it has ended for good.
local function forget(id: string)
  local _, _ = Fs.write(RESUMES .. id, "")
end

--- Returns the folder of a window, which its name implies, as in Acme. Commands run in that folder, and relative names start there.
function Start.folder_of(part: Part): string
  local name = Model.name_of(part)
  if name == "" then return HOME end
  local path = Model.place(name)
  if String.ends_with(path, "/") and path ~= "/" then return (path:gsub("/+$", "")) end
  return Fs.dirname(path)
end

--- Returns the form of `path` for a tag, with `~` for the home folder.
function Start.short(path: string): string
  return if String.starts_with(path, HOME .. "/") and path ~= HOME .. "/" then path:sub(#HOME + 2) else path end
end

--- Returns the form of `path` that a window in the folder `from` uses.
function Start.seen_from(path: string, from: string): string
  return if String.starts_with(path, from .. "/") and path ~= from .. "/" then path:sub(#from + 2) else path end
end

--- Finds the window `name`, such as `+ls`, of the folder `folder`. The search ignores case. If several windows have the name, the one whose program
--- runs or takes lines is first.
local function called_so(name: string, folder: string): Part?
  local path = Model.place(name, folder .. "/"):lower()
  local found: Part? = nil
  for _, one in pairs(parts) do
    if one.windows == nil and Model.prints(one) and Model.place(Model.name_of(one)):lower() == path then
      if one.input == true or one.console ~= nil or one.running ~= nil then
        return one
      end
      found = one
    end
  end
  return found
end

--- Adds an error message to the window `+Errors` of the folder that `from` works in.
function Start.trouble(from: Part, text: string)
  local folder = Start.folder_of(from)
  local window = called_so("+Errors", folder) or
    Layout.new_window(Layout.output_column(from), Start.short(folder .. "/+Errors") .. " | ", from)
  Layout.appear(window)
  Model.add_output(window, text .. "\n")
end

--- Returns the content of a file, or the entries of a folder, sorted by `order` (lib/folder.tl).
function Start.got(name: string, order?: string): (string) | (nil, Failure)
  local path = Model.place(name)
  if Folder.is(path) then return Folder.text(path, order) end
  local there, why = Fs.status(path)
  if there == nil then return nil, why end
  if there.is_dir then return Folder.text(path .. "/", order) end
  if Acme.waits(path) or Snarf.waits(path) or Pictures.waits(path) then
    return nil, Failure.new(name .. ": a window cannot show this file. Read it with a command, such as cat")
  end
  local data, unread = Fs.read(path)
  if data == nil then return nil, unread end
  if Model.kind_of(path) == "image" and utf8.len(data) == nil then
    return "![" .. Fs.basename(path) .. "](<" .. Fs.basename(path) .. ">)\n"
  end
  local text = Bytes.text(data)
  if text == nil then return nil, Failure.new(name .. ": the file is not text") end
  return text
end

function going.holds(window: Part, name: string)
  window.holds, window.rendered, window.asks, window.sections = name, Model.kind_of(name) ~= "", nil, nil
end

function Start.get(window: Part): (true) | (nil, Failure)
  local name = Model.name_of(window)
  if name == "" then
    return nil, Failure.new("Get: the tag contains no file name. Type one at its start")
  end
  local there, _ = Fs.status(Model.place(name))
  if there ~= nil and there.is_dir and not String.ends_with(name, "/") then
    window.tag = name .. "/" .. (window.tag:match("^%s*%S+(.*)$") or " | ")
    Model.tagged(window)
    name = name .. "/"
  end
  local data, why = Start.got(name, window.order)
  if data == nil then return nil, why end
  local lists = going.lists(name)
  local was = window.holds
  local other = was == nil or Model.place(was) ~= Model.place(name)
  -- Record the old text, so that the person can undo the loss of unsaved changes. A list has none, unless the window had a text before it.
  if not lists or (other and was ~= nil) or window.changed or window.blank == true or #(window.steps or {}) > 0 then
    Model.remember(window, data, false)
  else
    window.undone = nil
  end
  window.changed, window.blank = false, nil
  if other then
    if was ~= nil then
      local steps = window.steps or {}
      -- Two files can have the same text.
      if data == window.body then
        steps[#steps + 1] = { at = 1, was = "", now = "", typed = 0 }
        window.undone = nil
      end
      window.steps = steps
      local step = steps[#steps]!
      step.from, step.to = was, name
    end
    going.holds(window, name)
    -- The words that come and go, such as `Undo`, can be missing in a tag that a program wrote. `offer` adds them again.
    local left = Model.left_of(window.tag) .. " "
    local words: mut {string} = {}
    for _, word in ipairs(String.split(window.offered, " ")) do
      if Model.index_of({ "Stop", "Undo", "Redo", "Put" }, word) == nil or left:find(" " .. word .. " ", 1, true) ~= nil then
        words[#words + 1] = word
      end
    end
    window.offered = table.concat(words, " ")
  end
  window.holds = name
  -- The name in the tag can have changed from that of a file.
  if lists and not window.rendered then
    window.rendered = true
    Model.stated(window)
  end
  if data ~= window.body then
    Model.set_body(window, data, nil, if other or window.body == "" then Layout.begins_with(window) else nil end)
  elseif Model.is_picture(window) then
    Model.drawn(window)
  end
  if other then
    Model.stated(window)
    Model.tell({ kind = "top", id = window.id })
  end
  Model.offer(window)
  going.log(window, "get")
  return true
end

--- Returns a name for a text: the words of its first line that has some, such as `some-words.md`. Returns "" if the text has no words.
function Start.named(text: string): string
  for line in text:gmatch("[^\n]+") do
    -- The signs of typography are no letters, and the bytes of all other letters stay.
    local words = line:gsub("\u{a0}", " "):gsub("'", ""):gsub("\u{2019}", ""):gsub("\xe2[\x80\x81].", " "):gsub("[^%w\x80-\xff]+", "-"):gsub("^%-+", "")
    local out = ""
    for word in words:gmatch("[^-]+") do
      if out ~= "" and #out + #word > 40 then break end
      out = out .. (if out ~= "" then "-" else "" end) .. word:lower()
    end
    if out ~= "" and #out <= 120 then return out .. ".md" end
  end
  return ""
end

--- Writes a name in the tag of a window without one, and a second `Put` stores the text there. Returns false if the text has no words.
local function gives_name(window: Part, folder: string): boolean
  local name = Start.named(window.body)
  if name == "" then return false end
  local first, free, count = name:sub(1, -4), name, 1
  while Fs.lstat(Model.place(folder .. free)) ~= nil or Start.window_of(folder .. free) ~= nil do
    count = count + 1
    free = first .. "-" .. tostring(count) .. ".md"
  end
  local rest = if folder ~= "" then window.tag:gsub("^%s*%S+", "", 1) else window.tag end
  going.retag(window, folder .. free .. " " .. (rest:gsub("^%s+", "")))
  return true
end

function Start.put(window: Part): (true) | (nil, Failure)
  local name = Model.name_of(window)
  -- The tag of a window that `New` opened in a folder begins with that folder.
  if Model.by_person and (name == "" or (window.blank == true and String.ends_with(name, "/"))) and gives_name(window, name) then
    return true
  end
  if name == "" then
    return nil, Failure.new("Put: the tag contains no file name. Type one at its start")
  end
  if Model.is_picture(window) then
    return nil, Failure.new("Put: the window shows the image " .. name .. ", and its text is not the image. Change the name to one that ends in .md")
  end
  if going.lists(name) then
    return nil, Failure.new("Put: " .. name .. " lists a folder. Write the name of the file after it in the tag")
  end
  local path = Model.place(name)
  local made, why = Fs.mkdirs(Fs.dirname(path))
  if made == nil then return nil, why end
  local ok, unwritten = Fs.write(path, Bytes.data(window.body))
  if ok == nil then return nil, unwritten end
  window.changed, window.blank, window.holds = false, nil, name
  Model.stated(window)
  going.log(window, "put")
  return true
end

function Start.stop(window: Part)
  local handle = window.running
  if handle ~= nil then local _, _ = sys.kill(-handle.pid, sys.SIGINT) end
end

going.log = function(window: Part?, op: string, more?: {{Json.Value}})
  if going.files == nil then return end
  going.files!.log(if window ~= nil then window.id else "" end, op, if window ~= nil then Model.name_of(window) else "" end, more)
end

--- Returns whether a line of `ctl` needs its window on the page.
going.opens = function(line: string): boolean
  local word = line:match("^%S+") or ""
  return word ~= "plumb" and word ~= "open" and word:find("^start") == nil and word ~= "hide" and word ~= "leaves" and word ~= "binds" and word ~= "del"
end

--- Tells the readers of the file `event` of all windows what others can need of an event of one window.
going.notes = function(window: Part, event: {string: Json.Value})
  local kind, how = event["kind"], Json.string_of(event["how"])
  if kind == "ended" then
    if parts[window.id] == window then going.log(window, "state") end
  elseif kind == "body" and (how == "undo" or how == "redo") then
    going.log(window, how, { { "was", event["was"]! }, { "now", event["now"]! } })
  end
end

--- Returns the name of the window `part` relative to the folder of the window `asker`, or its id.
function Start.called_by(part: Part, asker: string): string
  local from = parts[asker]
  if Model.name_of(part) == "" then return part.id end
  return Start.seen_from(Model.place(Model.name_of(part)), if from ~= nil then Start.folder_of(from) else HOME end)
end

--- Sends an event of a window to the programs that read its file `event`. Returns true if there is one.
function Start.happened(window: Part, event: {string: Json.Value}): boolean
  going.notes(window, event)
  local line = assert(Json.encode(event))
  local heard = false
  for _, queue in ipairs(window.followers) do
    local took, _ = queue:try_send(line)
    heard = heard or took == true
  end
  return heard
end

--- Returns the position of a window with its collapsed sections, to store it.
function Start.outline_place(window: Part): string
  local at = if window.where ~= nil then Json.decode_object(window.where!) else nil end
  local out: mut {string: Json.Value} = {}
  for name, value in pairs(at or {}) do
    out[name] = value
  end
  if window.sections ~= nil then out["closed"] = Json.array(Model.outline_of(window).closed) end
  return assert(Json.encode(out))
end

function Start.close(window: Part)
  local was = going.recently == window.id
  local forgets = window.running ~= nil or window.resumes ~= nil
  Start.stop(window)
  Start.happened(window, { kind = "ended" })
  Model.console_ends(window, false)
  if window.waits == nil then Layout.take(assert(Layout.column_of(window).windows), window) end
  parts[window.id], sizes.windows[window.id] = nil, nil
  if forgets then Poll.spawn(function() forget(window.id) end) end
  going.log(window, "del")
  if window.away == true then Layout.listed() end
  for _, one in ipairs(window.followers) do
    one:close()
  end
  local name = Model.name_of(window)
  if name ~= "" and not Model.prints(window) then places[name] = Start.outline_place(window) end
  Sheet.ended(window.id)
  Layout.laid()
  if not was then return end
  -- The previous window becomes active again, at the position that the person left.
  local came, latest = 0, 0
  for n, one in pairs(trail) do
    local to = trail[n + 1]
    if to == nil or parts[Json.string_of(one["id"]) or ""] == nil then continue end
    latest = math.max(latest, n)
    if Json.string_of(to["id"]) == window.id then came = math.max(came, n) end
  end
  local at = trail[if came > 0 then came else latest end]
  if at ~= nil and parts[Json.string_of(at["id"]) or ""] ~= nil then
    Model.tell({ kind = "place", id = Json.string_of(at["id"]) or "", data = assert(Json.encode(at)), how = "lost" })
  end
end

--- Removes a window from the page, for a program that works without one. The app List has a button that shows the window.
function Start.hide(window: Part, quiet?: boolean)
  if window.waits == nil then
    local column = Layout.column_of(window)
    Layout.take(assert(column.windows), window)
    window.waits = column.id
    Layout.laid()
  end
  window.away, window.quiet, going.unkept = true, quiet == true, true
  Layout.listed()
end

--- Closes a window for `Del`. An agent that works would lose the tools that its program has here, so its window only leaves the page, and closes at the end
--- of its answer. If it fails or needs the person before that, the window comes back and stays. A second `Del`, such as in the window of List, closes it at
--- once, and so does a program that closes a window.
function Start.del(window: Part)
  local now = window.report
  if Model.by_person and window.input == true and window.running ~= nil and window.away ~= true and now ~= nil and now.state == "works" then
    window.leaving = true
    Start.hide(window)
  else
    Start.close(window)
  end
end

--- Returns true if the window shows the output of a program that has ended, and nobody changed that output.
function Start.is_over(window: Part): boolean
  return window.windows == nil and Model.prints(window) and window.running == nil and window.resumes == nil and window.input ~= true and window.console == nil and #(window.steps or {}) == 0 and (window.ran ~= nil or Fs.basename(Model.name_of(window)) == "+Errors")
end

--- Finds a window by its id, its name or the file that it shows.
function Start.window_of(name: string, beside_name?: string): Part?
  local known = parts[name]
  if known ~= nil and known.windows == nil then return known end
  local path = Model.place(name, beside_name)
  if Fs.basename(path):sub(1, 1) == "+" then return called_so(path, HOME) end
  local found: Part? = nil
  for _, one in pairs(parts) do
    if one.windows == nil and Model.name_of(one) ~= "" and Model.place(Model.name_of(one)) == path then
      -- A window of a folder comes before one that `New` opened in it.
      if one.blank ~= true then return one end
      found = one
    end
  end
  return found
end

--- Returns true if the text `name` is Markdown.
function Start.is_markdown(name: string): boolean
  return Model.kind_of(name) == "markdown" or Fs.basename(name):sub(1, 1) == "+"
end

--- Splits an address into its name, its lines and its fragment (fragment.tl).
local function address_of(address: string): string, string, string
  local head, fragment = address:match("^(.-)(#:~:text=.+)$")
  -- A compiler error adds a column after the line, as in main.tl:12:5.
  local whole = (head or address):gsub(":$", ""):gsub("^(.+:%d+):%d+$", "%1")
  local name, lines = whole:match("^(.+):(%d[%d,]*)$")
  return name or whole, lines or "", fragment or ""
end

--- Returns `text` with the current addresses in it. The fragment of an address identifies the text if its lines have moved.
function Start.fresh(text: string, beside_name: string): string
  return (text:gsub("%[[^%]\n]*%]%(<%./([^>\n]+#:~:text=[^>\n]+)>%)", function(address: string): string
    local name, lines, fragment = address_of(address)
    local window = Start.window_of(name, beside_name)
    local file, _ = Start.got(Model.place(name, beside_name))
    local body = if window ~= nil then window.body else file or "" end
    local found = Fragment.find(body, fragment, Lines.start(body, math.tointeger(tonumber(lines:match("^%d+") or "")) or 1), Start.is_markdown(Model.place(name, beside_name)))
    if found ~= nil then lines = Lines.between(body, found.from, found.to) end
    return "[" .. name .. ":" .. lines .. "](<./" .. name .. ":" .. lines .. fragment .. ">)"
  end))
end

--- Scrolls the page to new text in a body and highlights it: `bytes` bytes from the byte `at`, or the position of a deletion.
function Start.light(window: Part, at: integer, bytes: integer)
  Model.caught_up(window)
  Model.outline_open(window, at - 1)
  Model.tell({ kind = "light", id = window.id, from = Lines.units(window.body, at - 1), to = Lines.units(window.body, at - 1 + bytes) })
end

--- Shows a window and the part of it that `lines`, such as `5` or `5,7`, and `fragment` identify.
local function show(window: Part, lines: string, fragment: string)
  if lines == "" and fragment == "" then
    Model.focus(window)
    return
  end
  local body = window.body
  local first = math.tointeger(tonumber(lines:match("^%d+") or "")) or 1
  local last = math.tointeger(tonumber(lines:match(",(%d+)") or "")) or first
  local from, to = Lines.start(body, first), 0
  to = math.max((body:find("\n", Lines.start(body, last), true) or (#body + 1)) - 1, from)
  if fragment ~= "" then
    local found = Fragment.find(body, fragment, from, Start.is_markdown(Model.name_of(window)))
    if found ~= nil then
      from, to = found.from, found.to
    elseif Model.by_person then
      Start.trouble(window, Model.name_of(window) .. (if lines ~= "" then ":" .. lines else "" end) .. ": the text no longer contains the words of that address")
    end
  end
  Model.caught_up(window)
  Model.outline_open(window, from - 1)
  Model.tell({ kind = "show", id = window.id, from = Lines.units(body, from - 1), to = Lines.units(body, to), jump = Model.by_person })
end

--- Returns the kind of text in a window, which decides what a sentence is there.
local function sort_of(window: Part): Units.Kind
  local kind = Units.kind(Model.name_of(window))
  return if window.rendered or (kind == "output" and (Model.is_free(window) or window.input == true)) then "prose" else kind end
end

--- Returns the numbers in `rest`.
function Start.numbers(rest: string): {integer}
  local out: mut {integer} = {}
  for word in rest:gmatch("%d+") do
    out[#out + 1] = math.tointeger(tonumber(word)) or 0
  end
  return out
end

--- Selects a part of a text on the page.
function Start.selects(window: Part, unit: Units.Unit)
  Model.caught_up(window)
  Model.outline_open(window, unit.from - 1)
  if Model.by_person then
    -- The next tap can come before the page has the answer.
    window.selected = { text = window.body:sub(unit.from, unit.past - 1), start = Lines.units(window.body, unit.from - 1), ["end"] = Lines.units(window.body, unit.past - 1) }
  end
  Model.tell({ kind = "select", id = window.id, from = Lines.units(window.body, unit.from - 1), to = Lines.units(window.body, unit.past - 1), mine = Model.by_person })
end

--- Stores `unit`, which COUNT clicks select, as the anchor of the next Shift-click.
local function anchored(window: Part, unit: Units.Unit, count: integer)
  window.anchor = { unit = unit, text = window.body:sub(unit.from, unit.past - 1), count = count }
end

--- `reach AT` extends the selection from the anchor to the unit of the same kind at AT, and includes that unit.
function Start.reach(window: Part, rest: string): (true) | (nil, Failure)
  local at = Start.numbers(rest)[1]
  if at == nil then
    return nil, Failure.new("reach: the position is missing. Write a line such as `reach 120`")
  end
  local body, anchor, kind = window.body, window.anchor, sort_of(window)
  local byte = Lines.byte(body, at) + 1
  local unit: Units.Unit? = nil
  -- The text can have changed since the anchor was set.
  if anchor ~= nil and body:sub(anchor.unit.from, anchor.unit.past - 1) == anchor.text then
    unit = Units.reach(body, kind, anchor.unit, byte, anchor.count, window.rendered)
  else
    local count = if anchor ~= nil then anchor.count else 2 end
    unit = Units.click(body, kind, byte, count, window.rendered)
    if unit ~= nil then anchored(window, unit, count) end
  end
  if unit == nil then return true end
  window.grown = { unit }
  Start.selects(window, unit)
  return true
end

--- `select AT COUNT [TO]` selects what COUNT clicks at AT select, extended to the same kind of unit at TO. The page gives positions in
--- UTF-16 units.
function Start.click(window: Part, rest: string): (true) | (nil, Failure)
  local all = Start.numbers(rest)
  local at, times, to = all[1], all[2], all[3]
  if at == nil then
    return nil, Failure.new("select: the position is missing. Write a line such as `select 120 2`")
  end
  local body, kind = window.body, sort_of(window)
  local unit = Units.click(body, kind, Lines.byte(body, at) + 1, times or 2, window.rendered)
  if unit == nil then return true end
  anchored(window, unit, times or 2)
  if to ~= nil then
    unit = Units.reach(body, kind, unit, Lines.byte(body, to) + 1, times or 2, window.rendered)
  end
  window.grown = { unit }
  Start.selects(window, unit)
  return true
end

--- `more START END` selects the next larger unit around the selection. `less` returns to the previous one. With `as_click`, the unit is the one that one
--- more click selects, and nothing stays selected if there is no larger one.
function Start.larger(window: Part, rest: string, as_click?: boolean): (true) | (nil, Failure)
  local all = Start.numbers(rest)
  local start, after = all[1], all[2]
  if start == nil then
    return nil, Failure.new("more: the position is missing. Write a line such as `more 120 125`")
  end
  local from, past = Lines.byte(window.body, start) + 1, Lines.byte(window.body, after or start) + 1
  local grown: mut {Units.Unit} = {}
  local last = if window.grown ~= nil then window.grown![#window.grown!] else nil end
  if last ~= nil and last.from == from and last.past == past then
    grown = { table.unpack(window.grown!) }
  else
    grown[1] = { from = from, past = past, level = 2 }
  end
  local unit = (if as_click == true then Units.wider else Units.larger end)(window.body, sort_of(window), from, past, window.rendered)
  if unit == nil then
    if as_click == true then Start.selects(window, { from = past, past = past, level = 2 }) end
    return true
  end
  grown[#grown + 1] = unit
  window.grown = grown
  anchored(window, unit, unit.level)
  Start.selects(window, unit)
  return true
end
function Start.smaller(window: Part)
  local grown = { table.unpack(window.grown or {}) }
  if #grown < 2 then return end
  table.remove(grown)
  window.grown = grown
  local unit = assert(grown[#grown])
  anchored(window, unit, unit.level)
  Start.selects(window, unit)
end

--- Opens `address` in a window beside `from`, or shows the window that already has it. An address is a name, a name with lines such as `home.md:5,7`,
--- or either with a fragment. If `begin` is true, the file can be missing.
function Start.open(from: Part, address: string, begin?: boolean): (true) | (nil, Failure)
  local name, lines, fragment = address_of(address)
  --- Returns whether `one` is the name of a file or of a window.
  local function exists(one: string): boolean
    return Fs.stat(Model.place(one, Model.name_of(from))) ~= nil or Start.window_of(one, Model.name_of(from)) ~= nil
  end
  if exists(address) then
    -- The name itself can contain colons.
    name, lines, fragment = address, "", ""
  elseif begin ~= true and not exists(name) then
    -- The address can be the start of a line that a program printed.
    local found = Lines.address(address, exists)
    if found ~= nil then name, lines, fragment = address_of(found) end
  end
  -- The folder of a program can have a space, but the name of a window cannot.
  local whole = if from.folder ~= nil and name:find("^[/~]") == nil then from.folder! .. "/" .. name else Model.place(name, Model.name_of(from)) end
  if whole:find("[%s|]") ~= nil and Fs.stat(whole) ~= nil then
    return nil, Failure.new(whole .. ": a window cannot show this file, because its name or that of its folder has a space or a |")
  end
  if Docs.holds(name) then
    local person = Model.by_person
    local ready, why = Docs.ready()
    Model.by_person = person
    if ready == nil then return nil, why end
  end
  -- A fault in a module of an app names its file relative to /use, where the app started ([`Own.app`]).
  if begin ~= true and from.ran ~= nil and (String.starts_with(name, "apps/") or String.starts_with(name, "lib/")) and not exists(name) and Fs.stat(Own.path(name)) ~= nil then
    name = Own.path(name)
  end
  -- The name of a folder ends with a slash, so that its window shows links and works in the folder.
  local there, _ = Fs.status(Model.place(name, Model.name_of(from)))
  if there ~= nil and there.is_dir and not String.ends_with(name, "/") then name = name .. "/" end
  local path = Model.place(name, Model.name_of(from))
  local shown = Start.window_of(name, Model.name_of(from))
  if shown ~= nil and not (shown.blank == true and String.ends_with(name, "/")) then
    Layout.appear(shown)
    if (begin == true or not Model.by_person) and not Model.prints(shown) and not shown.changed then
      local ok, unread = Start.get(shown)
      -- `new` also shows the window of a file that is gone.
      if ok == nil and begin ~= true then return nil, unread end
    end
    local column = Layout.column_of(shown)
    Layout.in_pixels(column)
    if shown.size - Layout.tag_height(shown) < 2 * MOST.line then
      Layout.grow(column, shown)
      Layout.laid()
    end
    show(shown, lines, fragment)
    going.begun = shown.id
    return true
  end
  local called = Start.short(path)
  local data, why = Start.got(called)
  local begins = data == nil and Fs.lstat(path) == nil and not Folder.is(path)
  if begins and begin ~= true then
    return nil, Failure.new(called .. ": there is no such file. To create it, run the line: New " .. called)
  end
  if data == nil and not begins then return nil, why end
  local window = Layout.new_window(if from.windows ~= nil then from else Layout.column_of(from) end, called .. " | ", if from.windows == nil then from else nil end)
  window.rendered = not begins and Model.kind_of(called) ~= ""
  -- The file does not exist until the first `Put`.
  window.changed, window.holds = begins, called
  Model.stated(window)
  Model.set_body(window, data or "", nil, Layout.begins_with(window))
  show(window, lines, fragment)
  going.begun = window.id
  return true
end

--- Opens a window for each file in `names`, including files that do not exist yet. If there are no names, opens an empty window in the folder of `from`,
--- whose tag starts with that folder.
---
--- `names` can also be JSON: the `names`, and the `folder` to which they belong, because a shell can be in another folder than its window.
function Start.begin(from: Part, names: string): (true) | (nil, Failure)
  local all: mut {string} = {}
  local folder = Start.folder_of(from)
  if names:sub(1, 1) == "{" then
    local what, why = Json.decode_object(names)
    if what == nil then return nil, why end
    local there = Json.string_of(what["folder"]) or ""
    -- A tag cannot name a folder with a space, so an empty window belongs to the folder of the window then.
    local moved = there ~= "" and there ~= folder and (there:find("%s") == nil or #(Json.array_of(what["names"]) or {}) > 0)
    if moved then folder = there end
    for _, value in ipairs(Json.array_of(what["names"]) or {}) do
      local name = Json.string_of(value) or ""
      if moved and name:find("^[/~]") == nil then
        name = Lines.path(folder .. "/" .. name) .. (if String.ends_with(name, "/") then "/" else "" end)
      end
      if name:find("%s") ~= nil then
        return nil, Failure.new(name .. ": the name of a window cannot have a space")
      end
      all[#all + 1] = name
    end
  else
    for name in names:gmatch("%S+") do
      all[#all + 1] = name
    end
  end
  if #all == 0 then
    local window = Layout.new_window(if from.windows ~= nil then from else Layout.column_of(from) end, (if folder == HOME then "" else Start.short((folder:gsub("/$", "")) .. "/") end) .. " | ", if from.windows == nil then from else nil end)
    window.blank = true
    Model.focus(window)
    going.begun = window.id
    return true
  end
  for _, name in ipairs(all) do
    local ok, why = Start.open(from, name:gsub("^%./", ""), true)
    if ok == nil then return nil, why end
  end
  return true
end

--- Stores a file that the person pasted or dropped, in the folder of a window, and opens it in a new window. `text` is JSON with the `name`, the `data`
--- in base64, the id of the `window`, and of a pasted file its `type`. The history of the clipboard keeps a pasted image.
function Start.dropped(text: string): (true) | (nil, Failure)
  local what, why = Json.decode_object(text)
  if what == nil then return nil, why end
  local from = parts[Json.string_of(what["window"]) or ""] or Layout.active_column()
  --- Stores the file. Returns its path.
  local function stored(): (string) | (nil, Failure)
    -- A name in a tag is one word. macOS puts a narrow space into the names of screenshots.
    local name = (Json.string_of(what["name"]) or ""):gsub("\u{202f}", "-"):gsub("\u{a0}", "-"):gsub("[%s/|:#<>]+", "-")
    if name == "" then name = "pasted" end
    if what["fault"] ~= nil then
      return nil, Failure.new(name .. ": the browser cannot read it: " .. (Json.string_of(what["fault"]) or "") .. ". Drop files, not folders")
    end
    local data, invalid = Codec.unbase64(Json.string_of(what["data"]) or "")
    if data == nil then return nil, invalid end
    local folder = Start.folder_of(from):gsub("/$", "")
    local made, unmade = Fs.mkdirs(folder .. "/")
    if made == nil then return nil, unmade end
    local first, kind = name:match("^(.+)(%.[^.]*)$")
    local path, n = folder .. "/" .. name, 1
    while Fs.lstat(path) ~= nil do
      n = n + 1
      path = folder .. "/" .. (first or name) .. "-" .. tostring(n) .. (kind or "")
    end
    local ok, unwritten = Fs.write(path, data)
    if ok == nil then return nil, unwritten end
    local type_name = Json.string_of(what["type"]) or ""
    if String.starts_with(type_name, "image/") then Snarf.kept("paste", { [type_name] = data }) end
    return path
  end
  local path, unstored = stored()
  if path == nil then
    Start.trouble(from, tostring(unstored))
    return nil, unstored
  end
  local ok, unopened = Start.open(from, path)
  if ok == nil then
    Start.trouble(from, "The file is stored, but the page cannot show it. " .. tostring(unopened))
    return nil, unopened
  end
  return true
end

--- Returns `name`, with a number if a program runs in another window with that name, or takes lines there. So each program has a different name.
local function free_name(name: string): string
  local free, count = name, 1
  while true do
    local there = called_so(free, HOME)
    if there == nil or (there.input ~= true and there.console == nil and there.running == nil) then
      return free
    end
    count = count + 1
    free = name .. tostring(count)
  end
end

--- Returns the variables of a line of the shell in the folder `cwd`, for the window `id`.
function Start.shell_env(cwd: string, id: string, from: string): mut {string: string}
  local env = Env.all()
  env["PWD"], env["winid"], env["FROMID"], env["COMMANDS"] = cwd, id, from, Own.commands()
  return env
end

--- Returns what the shell with the variables `env` runs before its line: the functions for the apps, then `binds`. The line does not run without these,
--- because it would use other files than the person wants. If `waits` is true, the shell tries each second until these work: after the page loads again, a
--- service can come later.
function Start.before(env: {string: string}, binds: string, waits?: boolean): string
  local line = Own.bound(binds)
  if line == "" then return assert(env["COMMANDS"]) end
  return assert(env["COMMANDS"]) .. (if waits == true then "(" .. line .. ") || until (" .. line .. ") 2> /dev/null; do sleep 1; done; " else "" end) ..
    "{ " .. line .. "; } || exit; "
end

--- Keeps the time in the tag of a window right while its program works.
local function clocked(window: Part)
  local now = window.report
  local since = if now ~= nil then now.since else nil end
  if since == nil then return end
  -- A task can sleep for an hour, so each work gets its own.
  local all = window.clocked or {}
  if all[since] == true then return end
  window.clocked, all[since] = all, true
  Poll.spawn(function()
    local woke = false
    while parts[window.id] == window do
      local first = window.report
      if first == nil or first.since ~= since then break end
      if woke then Model.told_status(window) end
      woke = true
      local text, left = State.worked(first, Clock.now_ns())
      if text == nil or Clock.sleep(left) == nil then break end
    end
    all[since] = nil
  end)
end

going.stated = function(window: Part)
  local first = window.report
  Model.told_status(window)
  clocked(window)
  going.log(window, "state")
  Start.happened(window, { kind = "state", state = if first ~= nil then first.state else "" end, text = if first ~= nil then State.words(first) else "" end })
end

going.reported = function(window: Part, report: State.Report)
  window.report = report
  -- A program that waits for the person needs a place on the page. So does one that failed after the person closed its window.
  if report.state == "waits" or (window.leaving == true and report.state == "failed") then
    Layout.appear(window)
  end
  if window.leaving == true and report.state ~= "works" then
    Start.close(window)
    return
  end
  going.stated(window)
end

--- Returns how the program of the window `id` goes on, or nil if it has not said so (/prog/README).
function Start.resumes(id: string): Model.Resumes?
  local text, _ = Fs.read(RESUMES .. id)
  local read, _ = Json.decode_object(text or "")
  local its = read or {}
  local folder, words = Json.string_of(its["dir"]), Json.array_of(its["argv"])
  if folder == nil or words == nil then return nil end
  local out: mut {string} = {}
  for i, one in ipairs(words) do
    local word = Json.string_of(one) or ""
    out[i] = if word:find("^[%w_./:@%%+,=-]+$") ~= nil then word else "'" .. word:gsub("'", "'\\''") .. "'" end
  end
  return { line = table.concat(out, " "), folder = folder }
end

--- Starts the program of `window` again there, as `its` says.
function Start.again(window: Part, its: Model.Resumes)
  window.resumes = nil
  -- A program that ran in a shell goes on in one.
  local inner = (window.ran or ""):match("^%S+") == "win" and not Own.has(its.line:match("^%S+") or "")
  if not inner then
    Start.shell(window, window.ran or its.line, nil, nil, nil, its)
    return
  end
  -- What the program had bound is not for the shell around it.
  local all, own = window.rebinds or "", window.binds or ""
  local more = if all == own then "" elseif own ~= "" and String.starts_with(all, own .. " && ") then all:sub(#own + 5) else all end
  -- The service of a mount can come later.
  local line = if more ~= "" then "(until { " .. Own.bound(more) .. "; } 2> /dev/null; do sleep 1; done; " .. its.line .. ")" else its.line end
  Start.shell(window, window.ran or its.line, nil, nil, nil, { line = "win", folder = its.folder, inner = line, binds = own })
end

--- Runs `line` in the shell. The output gets its own window. Up in the tag of that window brings back the line, so that the person can run it again.
---
--- `cd DIR && ls` runs `ls` in the folder DIR, so that its window belongs to that folder. With `again`, the
--- program of the window `from` starts again there by that line, and `typed` stays the line of the window. The shell first binds what
--- `going.binds` says, or else what the window `from` has bound.
function Start.shell(from: Part, typed: string, apart?: boolean, values?: {string: Json.Value}, input?: string, again?: Model.Resumes)
  local line, cwd_before = typed, from.folder or Start.folder_of(from)
  local cwd = if again ~= nil then again.folder else cwd_before end
  while again == nil do
    local to, rest = Lines.moved(line)
    if to == nil then break end
    local path = Lines.path(Model.place(to, cwd .. "/"))
    local there, _ = Fs.status(path)
    -- The shell reports a folder that is missing.
    if there == nil or not there.is_dir then break end
    line, cwd_before, cwd = rest, cwd, path
  end
  local bound = (if again ~= nil then again.binds or from.rebinds else going.binds end) or from.binds or ""
  local moves = cwd ~= (from.folder or Start.folder_of(from))
  -- A word needs no window, unless it prints something.
  local quiet = Own.word(line:match("^%S+") or "")
  local called = Start.short(((if cwd:find("[%s|]") ~= nil then Start.folder_of(from) else cwd end):gsub("/$", "")) .. "/+" .. (line:match("^[%w_.-]+") or "sh"))
  -- Reuse a window whose program has ended if it ran the same line, or a line with the same first word.
  local known: Part? = nil
  for _, one in pairs(parts) do
    if Model.name_of(one) ~= called or not Start.is_over(one) then
      continue
    end
    if one.ran == line then
      known = one
      break
    elseif apart ~= true then
      known = one
    end
  end
  local window = if again ~= nil then from
    elseif from.windows == nil and Model.prints(from) and apart ~= true and not moves and not quiet then from
    elseif known ~= nil then known
    else Layout.made_window(free_name(called) .. " | ") end
  if window ~= from and window ~= known then window.waits = from.waits or from.id end
  local was = window.ran
  --- Gives the window the name of its new line when the first output comes, if its name came from the last line. A line without output, such as one
  --- that opens a file here, leaves the name.
  local function rename()
    if window ~= from or was == nil or was == line or Model.name_of(window) == called then
      return
    end
    local old, base = "+" .. (was:match("^[%w_.-]+") or "sh"), Fs.basename(Model.name_of(window))
    if base ~= old and not (String.starts_with(base, old) and base:sub(#old + 1):find("^%d+$") ~= nil) then
      return
    end
    if "+" .. (line:match("^[%w_.-]+") or "sh") == old then return end
    local name, count = called, 1
    while called_so(name, HOME) ~= nil do
      count = count + 1
      name = called .. tostring(count)
    end
    window.tag = window.tag:gsub("^%s*%S+", (name:gsub("%%", "%%%%")), 1)
    Model.tagged(window)
  end
  if again == nil then going.ran(window, if window == from then typed else line end) end
  if window ~= from then from.output = window.id end
  if window.running ~= nil then Start.stop(window) end
  going.begun = window.id
  -- If the person ran the line and output follows soon, the page scrolls to it.
  if Model.by_person then going.spoke = Clock.monotonic_ns() end
  if Model.by_person and window ~= from then
    window.goes = Clock.monotonic_ns()
    window.led = if going.asked == going.acts then going.acts else nil end
    if window.waits == nil then Model.tell({ kind = "came", id = window.id }) end
  end
  -- A line that starts again keeps the window where the person ran it.
  window.asker = if again ~= nil then window.asker or from.id elseif from.windows == nil then from.id else "" end
  if again == nil then window.binds, window.rebinds = bound, nil end
  local env = Start.shell_env(cwd, window.id, if window.asker ~= "" then window.asker! else from.id end)
  env["COSMIC_RESUME"] = window.id
  -- A shell that starts for a line of the person shows no prompt below that line.
  if again ~= nil and again.line == "win" then
    if again.inner ~= nil then env["INNER"] = again.inner! end
    if window.cons ~= nil and #window.cons!.sent > 0 then env["TYPED"] = "1" end
  end
  if line ~= typed then env["OLDPWD"] = cwd_before end
  -- The values of the window's forms are variables of the shell.
  for name, value in pairs(values or {}) do
    local word = name:gsub("[^%w_]", "_")
    if word:find("^[%a_]") ~= nil then env[word] = tostring(value) end
  end
  -- A shell takes longer to start than most apps, so a line that is only an app and its words starts without one.
  local argv, there: mut {string}, string = { assert(Proc.executable()) }, cwd
  local runs = if again ~= nil then again.line else line end
  local plain = Own.plain(runs, Words.has(runs:match("^%S+") or ""))
  -- The folder of a new file can be missing. A word does not need it, and the shell reports it for the others.
  if plain ~= nil and (quiet or bound == "") and (quiet or Fs.stat(cwd) ~= nil) then
    local program = Own.app(plain[1]!)
    there = Own.CAME
    argv[#argv + 1] = program
    for i = 2, #plain do
      argv[#argv + 1] = plain[i]!
    end
    env["PWD"], env["OLDPWD"], env["FROM"] = there, cwd, if Fs.stat(cwd) ~= nil then cwd else "" end
  else
    argv = { argv[1]!, "sh", "-c", Start.before(env, bound, again ~= nil) .. Lines.listing(runs) }
  end
  if again == nil and (window.running ~= nil or window.resumes ~= nil) then forget(window.id) end
  window.resumes = nil
  local started = Clock.monotonic_ns()
  local handle, why = Child.start(argv,
    { cwd = there, env = env, stdin = if input == nil then "null" else nil end, input = input, stdout = "stream", stderr = "stdout", ends_with_parent = true, timeout_ns = Child.FOREVER })
  -- A program that takes lines keeps its text when it restarts, as an agent keeps its transcript.
  Model.console_ends(window, again ~= nil or window.ran == line)
  if window.ran ~= line then window.folder = nil end
  if window.console == nil then
    window.folder = if cwd:find("[%s|]") ~= nil then cwd else nil end
  end
  window.ran = line
  if window.input ~= true and window.console == nil then
    window.steps, window.undone = nil, nil
    if window.rendered or window.body == "" then
      Model.set_body(window, "")
    else
      window.old = true
    end
  end
  if handle == nil then
    Layout.appear(window)
    Model.add_output(window, tostring(why) .. "\n")
    return
  end
  going.children[handle.pid] = true
  window.running, window.rendered, window.begins = handle, false, true
  if window.report ~= nil then
    window.report = nil
    Model.told_status(window)
  end
  Model.stated(window)
  Layout.listed()
  going.log(window, "state")
  Poll.spawn(function()
    if Clock.sleep(Clock.ms(300)) ~= nil and window.running == handle and window.begins == true then
      window.begins = nil
      if parts[window.id] == window then Model.stated(window) end
      -- The old text does not stay under a program that works for longer.
      if Clock.sleep(Clock.ms(700)) ~= nil and window.running == handle and window.old == true then
        Model.set_body(window, "")
      end
    end
  end)
  -- The window of a running command stays hidden, but the person can find it in List and stop it. The window appears when the command prints or
  -- draws something.
  Poll.spawn(function()
    if Clock.sleep(Clock.seconds(1)) ~= nil and window.running == handle and window.waits ~= nil and window.away ~= true then
      Start.hide(window, true)
    end
  end)
  Poll.spawn(function()
    local out = assert(handle.stdout_stream)
    local first, came = true, false
    while true do
      local data = out:read(65536)
      if data == nil or data == false then break end
      if not came then
        came = true
        Speed.took("output", line, started, false)
      end
      if parts[window.id] ~= nil and window.running == handle then
        if first then rename() end
        first = false
        if window.away ~= true or window.quiet == true then Layout.appear(window) end
        Model.add_output(window, data)
        going.leads(window)
      end
    end
    local result = handle:wait()
    going.children[handle.pid] = nil
    -- A program that `Stop` or `Del` ended (130), or that ends with this one, has not failed.
    local status = if result ~= nil then Child.shell_status(result) else 1 end
    Speed.took("command", line, started, status ~= 0 and status ~= 130 and not going.over)
    -- What goes on after the next start of this program stays as it is.
    if going.over or window.running ~= handle then return end
    -- After a failure, and after `Stop`, a program that takes texts goes on with the next one.
    local takes = window.input == true or window.console ~= nil
    if takes and status ~= 0 then
      window.wakes = nil
      local its = Start.resumes(window.id)
      if going.over or window.running ~= handle then return end
      window.resumes = its
    else
      -- The window must not wait for this: the next line of the person can already come.
      Poll.spawn(function() forget(window.id) end)
    end
    window.running, window.asks, window.stops, window.begins = nil, nil, nil, nil
    Model.console_ends(window, window.resumes ~= nil)
    if parts[window.id] == nil then return end
    if window.old == true then Model.set_body(window, "") end
    local reported = window.report ~= nil
    -- A result stays until the person has seen it, so its window stays too.
    local left = State.is_result(window.report)
    if left then Layout.appear(window) else window.report = nil end
    if window.status ~= nil or reported then
      window.status = nil
      Model.told_status(window)
    end
    Start.happened(window, { kind = "ended" })
    if status ~= 0 and not (takes and status == 130) then
      Layout.appear(window)
      Model.add_output(window, "exit " .. tostring(status) .. "\n")
    end
    if window.waits ~= nil then
      -- The command had no output, so remove its hidden window.
      if window.resumes ~= nil then forget(window.id) end
      parts[window.id] = nil
      if window.away == true then Layout.listed() end
      going.unkept = true
      going.stir()
      return
    end
    if window ~= from and window.body == "" and status == 0 and window.input ~= true and window.console == nil and #window.followers == 0 and not left then
      -- The old output is removed, and there is no new output.
      Start.close(window)
      return
    end
    Model.stated(window)
    -- A text can have come while the program ended.
    if window.wakes == true then Model.console_wakes(window) end
  end)
end

going.starts = Start.again

return Start
