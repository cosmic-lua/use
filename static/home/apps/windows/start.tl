--- The windows of files: what opens, reads, stores and closes one, and finds it by its name.

local Acts = require("lib.acts")
local Acme = require("lib.acme")
local Bytes = require("lib.bytes")
local Codec = require("cosmic.codec")
local Consoles = require("apps.windows.consoles")
local Docs = require("lib.docs")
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
local Sheet = require("lib.sheet")
local Pictures = require("lib.pictures")
local Snarf = require("lib.snarf")
local String = require("cosmic.string")
local Texts = require("apps.windows.texts")
local sys = require("cosmic.sys")

local type Part = Model.Part
local HOME <const> = Model.HOME
local parts <const> = Model.parts
local going <const> = Model.going
local MOST <const> = Model.MOST
local sizes <const> = Layout.sizes
local places <const> = Layout.places
local trail <const> = Layout.trail

--- What opens, stores and closes a window.
local record Start
end

--- The folder with what the programs of the windows say of how they go on, by the id of the window ([`cosmic.proc.srv`]).
local RESUMES <const> = "/prog/resume/"

--- Forgets how the program of the window `id` goes on, because it has ended for good.
function Start.forget(id: string)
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
function Start.called_so(name: string, folder: string): Part?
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
  local window = Start.called_so("+Errors", folder) or
    Layout.new_window(Layout.output_column(from), Start.short(folder .. "/+Errors") .. " | ", from)
  Layout.appear(window)
  Consoles.add_output(window, text .. "\n")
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
    Texts.remember(window, data, false)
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
    Texts.stated(window)
  end
  if data ~= window.body then
    Texts.set_body(window, data, nil, if other or window.body == "" then Layout.begins_with(window) else nil end)
  elseif Model.is_picture(window) then
    Texts.drawn(window)
  end
  if other then
    Texts.stated(window)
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
  going.retag(window, folder .. free .. " " .. (rest:gsub("^%s+", "")), "person")
  return true
end

function Start.put(window: Part, _: string, who: Acts.Who): (true) | (nil, Failure)
  local name = Model.name_of(window)
  -- The tag of a window that `New` opened in a folder begins with that folder.
  if who == "person" and (name == "" or (window.blank == true and String.ends_with(name, "/"))) and gives_name(window, name) then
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
  Texts.stated(window)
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
  if window.sections ~= nil then out["closed"] = Json.array(Texts.outline_of(window).closed) end
  return assert(Json.encode(out))
end

function Start.close(window: Part)
  local was = going.recently == window.id
  local forgets = window.running ~= nil or window.resumes ~= nil
  Start.stop(window)
  Start.happened(window, { kind = "ended" })
  Consoles.ends(window, false)
  if window.waits == nil then Layout.take(assert(Layout.column_of(window).windows), window) end
  parts[window.id], sizes.windows[window.id] = nil, nil
  if forgets then Poll.spawn(function() Start.forget(window.id) end) end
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

--- Closes a window for `Del`. An agent works on without its window, but only the window can tell the person how that ends. So the window of a program that
--- works, such as an agent, only leaves the page, and closes at the end of its answer. If it fails or needs the person before that, the window comes back and
--- stays. A second `Del`, such as in the window of List, closes it at once, and so does a program that closes a window.
function Start.del(window: Part, who: Acts.Who)
  local now = window.report
  if who == "person" and window.input == true and window.running ~= nil and window.away ~= true and now ~= nil and now.state == "works" then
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
  if Model.is_output(path) then return Start.called_so(path, HOME) end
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
  return Model.kind_of(name) == "markdown" or Model.is_output(name)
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
  Texts.caught_up(window)
  Texts.outline_open(window, at - 1)
  Model.tell({ kind = "light", id = window.id, from = Lines.units(window.body, at - 1), to = Lines.units(window.body, at - 1 + bytes) })
end

--- Shows a window and the part of it that `lines`, such as `5` or `5,7`, and `fragment` identify.
local function show(window: Part, lines: string, fragment: string, who: Acts.Who)
  if lines == "" and fragment == "" then
    Model.focus(window, who)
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
    elseif who == "person" then
      Start.trouble(window, Model.name_of(window) .. (if lines ~= "" then ":" .. lines else "" end) .. ": the text no longer contains the words of that address")
    end
  end
  Texts.caught_up(window)
  Texts.outline_open(window, from - 1)
  Model.tell({ kind = "show", id = window.id, from = Lines.units(body, from - 1), to = Lines.units(body, to), jump = who == "person" })
end

--- Opens `address` in a window beside `from`, or shows the window that already has it. An address is a name, a name with lines such as `home.md:5,7`,
--- or either with a fragment. If `begin` is true, the file can be missing.
function Start.open(from: Part, address: string, who: Acts.Who, begin?: boolean): (true) | (nil, Failure)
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
    local ready, why = Docs.ready()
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
    if (begin == true or who == "program") and not Model.prints(shown) and not shown.changed then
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
    show(shown, lines, fragment, who)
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
  Texts.stated(window)
  Texts.set_body(window, data or "", nil, Layout.begins_with(window))
  show(window, lines, fragment, who)
  going.begun = window.id
  return true
end

--- Opens a window for each file in `names`, including files that do not exist yet. If there are no names, opens an empty window in the folder of `from`,
--- whose tag starts with that folder.
---
--- `names` can also be JSON: the `names`, and the `folder` to which they belong, because a shell can be in another folder than its window.
function Start.begin(from: Part, names: string, who: Acts.Who): (true) | (nil, Failure)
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
    Model.focus(window, who)
    going.begun = window.id
    return true
  end
  for _, name in ipairs(all) do
    local ok, why = Start.open(from, (name:gsub("^%./", "")), who, true)
    if ok == nil then return nil, why end
  end
  return true
end

--- Stores a file that the person pasted or dropped, in the folder of a window, and opens it in a new window or names it in the next message for an agent. `text` is JSON with the `name`, the `data`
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
  -- An agent or another program that takes messages gets the name of an image in the next one, which the person can still change.
  if from.input == true and from.windows == nil and Model.kind_of(path) == "image" then
    local draft = (from.draft or ""):gsub("([^%s])$", "%1 ") .. path .. " "
    from.draft = draft
    Model.tell({ kind = "draft", id = from.id, text = draft })
    return true
  end
  local ok, unopened = Start.open(from, path, "person")
  if ok == nil then
    Start.trouble(from, "The file is stored, but the page cannot show it. " .. tostring(unopened))
    return nil, unopened
  end
  return true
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

return Start
