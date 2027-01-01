--- Holds the state of the page: its columns, their windows, and the tag and body of each. The page only draws this state. Everyone changes it by the
--- same functions. The page sends the actions of the person as lines of JSON by /dev/draw (lib/screen.tl, lib/host.tl). A program uses the files below
--- /mnt/acme (lib/acme.tl).
---
--- The host names what it writes by a path: `page` or the id of a column or a window, such as `k3f9a2xq`, and then:
--- - `tag` is the tag, `body` the text of a window, and `draft` the message that the person writes in the field below it.
--- - `ctl` runs one command for each line.
--- - `status` is Markdown that shows at the right of the tag, such as a clock or a button. It is not part of the text of the tag.
--- - `sel` is the answer to the question what the person has selected, and `info` to the one how the host is ([`Host.Facts`] in lib/host.tl).
---
--- In a rendered body, the view of the same name draws a code block `form`, `meter` or `chart` (lib/views.tl). A change in a form changes the text of
--- the body.
---
--- Two commands of `ctl` are the actions of a person:
--- - `press WORDS` is a press on words in the tag or on a button in the body. Every word between the name and the bar of a tag is a command. This
---   program handles the built-in commands. The program of the window receives any other command as an event `press` if it follows `event`. Otherwise
---   the shell runs it.
--- - `run LINE` is a typed line. `start LINE` runs a line in a window of its own, and `start-in N LINE` puts that window in column N, a number or an id. The shell runs a typed line, unless the program of the window wrote `input`: that program then receives an event `line`, and
---   is restarted for it if it has ended. When the shell runs another line in the window, it replaces that program.
---
--- A program that reads the file `cons` of its window takes the lines that the person types in the text itself, as a shell does (lib/shell.tl,
--- /mnt/acme/README). The output of the program goes in before the text that the person types at the end.
---
--- The program has these modules, and each one uses only those before it:
--- - `model.tl`: the windows, their texts, tags and states, and what the host draws of them
--- - `layout.tl`: the columns, the sizes and places of the windows, and the view
--- - `start.tl`: opens, stores and closes windows, and runs programs in them
--- - `edits.tl`: presses, searches, typed text, and the edit commands
--- - `commands.tl`: the lines of `ctl`, and the commands and lists of the tags
--- - `files.tl`: what the host and other programs read and write
---
--- This file keeps the state on the disk, takes the lines of the host, and starts all of it.

local Able = require("lib.able")
local Acme = require("lib.acme")
local Channel = require("cosmic.channel")
local Clock = require("cosmic.clock")
local Commands = require("apps.windows.commands")
local Cons = require("lib.cons")
local Defer = require("cosmic.defer")
local Docs = require("lib.docs")
local Dumps = require("lib.dumps")
local Edits = require("apps.windows.edits")
local Failure = require("cosmic.failure")
local Files = require("apps.windows.files")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Kept = require("lib.kept")
local Kinds = require("lib.kinds")
local Layout = require("apps.windows.layout")
local Line = require("lib.line")
local Model = require("apps.windows.model")
local Own = require("lib.own")
local Past = require("lib.past")
local Pins = require("lib.pins")
local Plumb = require("lib.plumb")
local Poll = require("cosmic.poll")
local Proc = require("cosmic.proc")
local Settings = require("lib.settings")
local Sheet = require("lib.sheet")
local Shown = require("lib.shown")
local Pictures = require("lib.pictures")
local Snarf = require("lib.snarf")
local Speed = require("lib.speed")
local Screen = require("lib.screen")
local Served = require("lib.served")
local Start = require("apps.windows.start")
local String = require("cosmic.string")
local Theme = require("lib.theme")
local Updates = require("lib.updates")
local Words = require("lib.words")
local sys = require("cosmic.sys")

do
  -- Lua allows no more names in this file.
  local Help = require("lib.help")
  Help.answer()
end

local type Part = Model.Part
local parts <const> = Model.parts
local going <const> = Model.going
local columns <const> = Model.columns
local places <const> = Layout.places
local trail <const> = Layout.trail

--- The turn of a store. While one waits for the disk, other tasks run, and one of them can ask for the next store.
local turn <const> = Poll.lock("the page is being stored")

--- A window as it was at the start of a store: its record without the name of the file of its text, and that text.
local record Snapshot
  id: string
  record: mut {string: Json.Value}
  body?: string
end

--- Returns the lines of a history as they are now. A later line changes the table of `past` itself.
local function lines_of(past: Past.Lines?): Json.Value
  local out: mut {Json.Value} = {}
  if past ~= nil then
    for _, line in ipairs(past.lines) do
      out[#out + 1] = line
    end
  end
  return Json.array(out)
end

--- Stores the state. All of it is from one moment, because the windows can change while this waits for the disk.
local function store()
  local function places_out(): Json.Value
    local out: mut {string: Json.Value} = {}
    for name, where in pairs(places) do
      out[name] = where
    end
    return out
  end
  local function trail_out(): Json.Value
    local out: mut {string: Json.Value} = {}
    for n, one in pairs(trail) do
      out[tostring(n)] = one
    end
    return out
  end
  local _ <close> = Speed.span("keep")
  local all: mut {Json.Value} = {}
  local snapshots: mut {Snapshot} = {}
  for id, part in pairs(parts) do
    -- A program ends with the machine, so store its window only if it contains text.
    if (part.waits ~= nil and part.away ~= true) or (part.away == true and part.ran ~= nil and part.input ~= true and part.console == nil and part.running == nil) then
      continue
    end
    local body = if part.windows == nil and (part.changed or part.blank == true or Model.prints(part) or Model.name_of(part) == "") then part.body else nil end
    local record: mut {string: Json.Value} = { name = part.name or Json.null, away = part.away == true, running = part.running ~= nil, id = id, tag = part.tag, size = part.size, input = part.input == true, draft = part.draft or Json.null, console = part.console or Json.null, folder = part.folder or Json.null, entered = lines_of(part.entered), offered = part.offered, steps = Updates.stored(part.steps), undone = Updates.stored(part.undone), ran = part.ran or "", past = lines_of(part.past), asker = part.asker or Json.null, holds = part.holds or "", order = part.order or "", rendered = part.rendered, changed = part.changed, blank = part.blank == true, where = if part.sections ~= nil then Start.outline_place(part) else part.where or "" end,
      column = part.windows ~= nil,
      -- Only a record that counts in the text changes with each change of it.
      counts_in = if body ~= nil and (part.console ~= nil or #(part.steps or {}) + #(part.undone or {}) > 0) then #body else Json.null end }
    all[#all + 1] = id
    snapshots[#snapshots + 1] = { id = id, record = record, body = body }
  end
  local page = assert(Json.encode({ began = "without List", lacking = Json.array(going.lacking), tag = if going.bar.how ~= nil then String.trim(Model.left_of(Model.page_tag)) .. " | " .. going.bar.kept else Model.page_tag end, past = Json.array(going.past.lines), first = going.view.first, active = going.recently, shares = going.view:stored(), width = going.view.width, least = going.view.least, single = going.view.single, layout = assert(Json.encode_any(going.layout())), parts = Json.array(all), places = places_out(), trail = trail_out(), step = going.step, tops = going.view.tops, rows = going.view.own }))
  local files: mut {string: boolean} = { ["page.json"] = true }
  local ok, why: true?, Failure? = true, nil
  for _, one in ipairs(snapshots) do
    if one.body ~= nil then
      local file: string? = nil
      file, why = Kept.follow(one.id, one.body!)
      if file == nil then
        ok = nil
        break
      end
      one.record["text"], files[file] = file, true
    end
    files[one.id .. ".json"] = true
    ok, why = Kept.record(one.id, assert(Json.encode(one.record)))
    if ok == nil then break end
  end
  -- The page names its windows, so it comes after them, and the files of the windows that are gone go last.
  if ok ~= nil then ok, why = Kept.write("page.json", page) end
  if ok ~= nil then
    Kept.only(files)
    going.full = false
    return
  end
  going.unkept = true
  if not going.full then
    going.full = true
    Start.trouble(Layout.in_view(#columns), "The page is not stored, and its next start will show an older state: " .. tostring(why))
  end
end

--- Stores the state, after the store that is under way. The end of the program does not interrupt it.
local function keep()
  Poll.shielded(function()
    assert(turn:acquire())
    local _ <close> = Defer.new(function() turn:release() end)
    store()
  end)
end
going.keep = keep

going.dress = function(text: string): {string}
  local came = Own.original("theme.tl")
  local its = Theme.read(came, text)
  going.theme = its.theme or going.theme or Theme.read(came, came).theme
  Model.tell({ kind = "theme", theme = going.theme })
  return its.faults
end

--- Tells the page how many windows a column shows.
going.strip = function()
  Model.tell({ kind = "strip", rows = going.view.rows })
end

--- Returns the string in `value`, or nil if it is empty.
local function some(value: Json.Value?): string?
  local text = if value ~= nil then Json.string_of(value) or "" else "" end
  return if text == "" then nil else text end
end

--- The ids of the windows whose programs ran at the end of the last page, and go on with this one.
local resuming: mut {string: boolean} = {}

--- Restores the stored state. Returns false if there is none.
local function back(): boolean
  local text = Kept.page()
  local kept = if text ~= nil then Json.decode_object(text) else nil end
  if kept ~= nil then
    local view = going.view
    view.first = Json.string_of(kept["first"]) or ""
    view:restore(Json.string_of(kept["shares"]) or "{}")
    view.width, view.least, view.single = Json.number_of(kept["width"]) or 0, Json.number_of(kept["least"]) or view.least, kept["single"] == true
    for column, id in pairs(Json.object_of(kept["tops"]) or {}) do
      view.tops[column] = Json.string_of(id) or ""
    end
    for column, n in pairs(Json.object_of(kept["rows"]) or {}) do
      local rows = Json.integer_of(n)
      if rows ~= nil and rows > 0 then view.own[column] = rows end
    end
  end
  -- The page needs these before the first columns.
  going.strip()
  if kept == nil then
    local fresh_tag = Able.tag(Model.page_tag, {})
    Model.page_tag, going.lacking = fresh_tag.text, fresh_tag.lacking
    return false
  end
  Model.page_tag = Json.string_of(kept["tag"]) or Model.page_tag
  local bar = Model.right_of(Model.page_tag)
  going.bar = Line.new(String.trim(bar))
  --- Returns the stored lines of a history.
  local function lines_in(value: Json.Value?): Past.Lines
    local all: mut {string} = {}
    local none: {Json.Value} = {}
    for _, one in ipairs(if value ~= nil then Json.array_of(value) or none else none end) do
      all[#all + 1] = Json.string_of(one) or ""
    end
    return Past.new(all)
  end
  going.past = lines_in(kept["past"])
  -- The commands in the tag of older stored pages.
  Model.page_tag = Model.page_tag:gsub("^Newcol Home Agent Back ", "Newcol Back "):gsub("^Newcol Back ", "Back Newcol Tidy ")
  local began = Json.string_of(kept["began"])
  if began ~= "without List" and began ~= "without Talk" then
    if began ~= "with Map" and began ~= "with Talk" and began ~= "with Draw" then
      Model.page_tag = Model.page_tag:gsub("^Back Newcol Tidy ", "Back Newcol Tidy List "):gsub("^Back Newcol Tidy List List ", "Back Newcol Tidy List "):gsub("^Back Newcol Tidy List ", "Back Newcol Tidy List Map ")
    end
    Model.page_tag = Model.page_tag:gsub("^[^|]*", function(left: string): string
      return (left:gsub("%f[%S]Talk%s+", ""))
    end)
    if began ~= "with Draw" then
      Model.page_tag = Model.page_tag:gsub("^(Back Newcol Tidy List Map) ", "%1 Draw ")
    end
  end
  if began ~= "without List" then
    Model.page_tag = Model.page_tag:gsub("^Back Newcol Tidy List ", "Back Newcol Tidy ")
  end
  local gone: mut {string} = {}
  for i, one in ipairs(Json.array_of(kept["lacking"]) or {}) do
    gone[i] = Json.string_of(one) or ""
  end
  local offers = Able.tag(Model.page_tag, gone)
  Model.page_tag, going.lacking = offers.text, offers.lacking
  local resumes: mut {string: boolean} = {}
  local labels, _ = Fs.list("/prog/resume")
  for _, id in ipairs(labels or {}) do
    resumes[id] = true
  end
  for _, row in ipairs(Json.array_of(kept["parts"]) or {}) do
    -- An older version stored the windows themselves in this list.
    local id = Json.string_of(row)
    local one = Json.object_of(if id ~= nil then Json.decode_object(Kept.read(id .. ".json") or "") else row end) or {}
    local column = one["column"] == true
    if one["id"] == nil then continue end
    local body = if Json.string_of(one["text"]) ~= nil then Kept.text(id or "", Json.string_of(one["text"])!) else Json.string_of(one["body"]) end
    local part: Part = { id = Json.string_of(one["id"]) or "", tag = Json.string_of(one["tag"]) or "", size = Json.number_of(one["size"]) or 1, offered = Json.string_of(one["offered"]) or "",
      windows = if column then {} else nil end, body = body or "", rendered = one["rendered"] == true, changed = one["changed"] == true, blank = one["blank"] == true, input = one["input"] == true or one["asks"] == true, where = some(one["where"]), order = some(one["order"]), ran = if one["ran"] == "agent" then "Agent" else some(one["ran"]) end, past = lines_in(one["past"]), steps = Updates.restored(one["steps"]), undone = Updates.restored(one["undone"]), followers = {} }
    part.console, part.asker, part.holds = Json.integer_of(one["console"]), Json.string_of(one["asker"]), some(one["holds"])
    part.name, part.draft = Json.string_of(one["name"]), Json.string_of(one["draft"])
    part.folder, part.entered = Json.string_of(one["folder"]), lines_in(one["entered"])
    -- The program can have been stopped between the text and its record. What counts in the text then does not fit.
    local size = Json.integer_of(one["counts_in"])
    if size ~= nil and size ~= #part.body then
      part.steps, part.undone = nil, nil
      if part.console ~= nil then part.console = #part.body end
    end
    if not column and body == nil then
      local named = Model.name_of(part)
      local data, why = Start.got(named, part.order)
      if data == nil and named:find("^[/~]") == nil then
        -- Older versions had the guide and the programs in the home folder.
        local moved, _ = Start.got(Own.CAME .. "/" .. named, part.order)
        if moved ~= nil then
          data, part.tag = moved, Own.CAME .. "/" .. String.trim(part.tag) .. " "
        end
      end
      -- The pages of the documentation are not written yet.
      part.holds = if data ~= nil or Docs.holds(Model.name_of(part)) then Model.name_of(part) else nil end
      part.body = data or if Docs.holds(Model.name_of(part)) then "" else tostring(why) end
    end
    part.resumes = if resumes[part.id] == true then Start.resumes(part.id) else nil end
    -- The program that drew this text has ended, so nothing would handle its buttons. One that goes on draws it again, but a shell does not.
    if one["running"] == true and part.rendered and part.input ~= true and (part.console == nil or part.resumes == nil) then
      part.body = ""
    end
    if part.resumes == nil then
      -- Nothing would show a hidden window without a text again.
      if one["away"] == true and part.ran ~= nil and part.input ~= true and part.console == nil then
        continue
      end
      part.input, part.console = nil, nil
    elseif one["running"] == true then
      resuming[part.id] = true
    end
    if part.console ~= nil then
      part.cons, part.updates = Cons.new(false, false), Updates.new()
    end
    if one["away"] == true then part.away, part.waits = true, "" end
    parts[part.id] = part
  end
  if kept["places"] ~= nil then
    for name, where in pairs(Json.object_of(kept["places"]!) or {}) do
      places[name] = Json.string_of(where) or "{}"
    end
  end
  going.step = Json.integer_of(kept["step"]) or 0
  if kept["trail"] ~= nil then
    for n, one in pairs(Json.object_of(kept["trail"]!) or {}) do
      trail[math.tointeger(tonumber(n)) or 0] = Json.object_of(one) or {}
    end
  end
  going.recently = Json.string_of(kept["active"]) or ""
  local ok = Files.lay(Json.string_of(kept["layout"]) or "")
  if ok == nil then
    for id in pairs(parts) do
      parts[id] = nil
    end
  end
  -- A hidden window whose program is gone could not come back, so such windows move to a column of their own.
  local apart: Part? = nil
  for _, one in ipairs(Commands.ordered()) do
    if ok ~= nil and one.away == true and resuming[one.id] ~= true then
      local to = apart or Layout.new_column()
      apart = to
      one.away, one.waits = nil, nil
      Layout.put_in(to, one)
    end
  end
  for _, one in ipairs(Commands.ordered()) do
    if Start.is_over(one) and String.trim(one.body) == "" and one.waits == nil then
      Layout.take(assert(Layout.column_of(one).windows), one)
      parts[one.id] = nil
    end
  end
  Layout.laid()
  -- A page without columns starts from the beginning.
  return ok ~= nil and #columns > 0
end

going.held = function(window: Part): string
  local name = Model.name_of(window)
  -- A person can type the name of another file before the window has its text.
  return if name ~= "" and not Model.prints(window) and window.holds ~= nil then window.holds! else name end
end
going.sheet = function(window: Part): Sheet.Sheet
  local name, sheet = going.held(window), window.sheet or Sheet.new(window.id)
  window.sheet = sheet
  -- A text that is in no file is in /mnt/acme.
  sheet:look(name, if name == "" or Model.prints(window) then Sheet.own(window.id) else Pins.path(Model.place(name)) end, window.body)
  return sheet
end
going.drawn = function(window: Part)
  local sheet = window.sheet
  if sheet == nil or window.waits ~= nil then return end
  local times: mut {string} = {}
  local comments = sheet:talks(function(its: Pins.Said, old?: string): string
    times[#times + 1] = its.at
    return Shown.said(its.by or "you", its.at, its.text, old)
  end)
  window.said = times
  going.remarked(window)
  Model.tell({ kind = "drawing", id = window.id, marks = sheet:for_page(), comments = comments, tool = sheet.tool })
  Model.offer(window)
end
Sheet.on(function(id: string)
  local window = parts[id]
  if window ~= nil then going.drawn(window) end
end, function(path: string)
  -- A window without a file can go while the service is away, or at a new start.
  local ended = path:match("^" .. Acme.AT .. "/(%w+)/body$")
  if ended ~= nil and parts[ended] == nil then Sheet.ended(ended) end
  for _, window in pairs(parts) do
    if window.sheet ~= nil and (window.sheet!.path == path or Sheet.own(window.id) == path) then
      local _ = going.sheet(window)
    end
  end
end)

Poll.run(function()
  going.screen = assert(Screen.open())
  -- Whether something has happened since the last look at the windows.
  local stirs, stirred = Poll.notifier(), true
  going.stir = function()
    stirred = true
    stirs:notify_all()
  end
  Edits.presses = Channel.new({ capacity = 64, overflow = "close" })
  local kinds_text = Own.text("kinds.tl")
  local first_kinds = Kinds.read(kinds_text, Own.original("kinds.tl"))
  Model.kinds = if #first_kinds.faults == 0 then first_kinds.kinds else Kinds.read(Own.original("kinds.tl")).kinds end
  --- Returns the number of columns that `settings.tl` names.
  local function wanted(): integer
    return math.max(Settings.now().page!.columns!, 1)
  end
  Model.enter = Settings.now().page!.enter!
  going.view.count, going.view.rows = wanted(), math.max(Settings.now().page!.windows!, 1)
  -- The first layout already needs the sizes. The loop below reports the errors, because no column is there yet.
  local themed = Own.text("theme.tl")
  local theme_faults = going.dress(themed)
  local filed, unfiled = Acme.serve(Files.acme_page())
  going.files = filed
  local snarfed, unsnarfed = Snarf.serve(Model.tell, function(text: string)
    Start.trouble(Layout.active_column(), text)
  end)
  going.snarf = snarfed
  local pictured, unpictured = Pictures.serve(Model.tell, function(pid: integer): string?
    for id, one in pairs(parts) do
      if one.running ~= nil and one.running!.pid == pid then return id end
    end
    return nil
  end)
  going.pictures = pictured
  local served, unserved = Served.mount()
  local was = back()
  if was then
    for _, part in pairs(parts) do
      if part.waits ~= nil then continue end
      Layout.told(part)
      if part.windows == nil then Model.offer(part) end
    end
  else
    -- If the stored state was refused, its texts stay in files.
    local unread = ""
    local moved, unmoved = Kept.leave()
    if moved == nil then unread = tostring(unmoved) end
    local column = Layout.new_column()
    local ok, why = Start.open(column, "home.md")
    if ok == nil then Start.trouble(column, tostring(why)) end
    if unread ~= "" then Start.trouble(column, unread) end
  end
  if filed == nil then
    Start.trouble(Layout.in_view(#columns), Acme.AT .. ": " .. tostring(unfiled))
  end
  if snarfed == nil then
    Start.trouble(Layout.in_view(#columns), Snarf.TEXT .. ": " .. tostring(unsnarfed))
  end
  if pictured == nil then
    Start.trouble(Layout.in_view(#columns), Pictures.SCREEN .. ": " .. tostring(unpictured))
  end
  if served == nil then Start.trouble(Layout.in_view(#columns), tostring(unserved)) end
  Model.changed({ kind = "tag", id = "page", text = Model.page_tag })
  Model.worded("page", Model.page_tag)
  Files.told_active()
  Model.tell({ kind = "ready" })
  for _, part in ipairs(Commands.ordered()) do
    -- A press can have started it already.
    if resuming[part.id] == true and part.resumes ~= nil then Start.again(part, part.resumes!) end
  end
  local lines = Own.text("start.sh"):gsub("#[^\n]*", "")
  if String.trim(lines) ~= "" then
    Start.shell(Layout.in_view(#columns), ". " .. Own.path("start.sh"))
  end
  local serving: mut {Poll.Task} = { Poll.spawn(Edits.plumbing) }
  for port, told in pairs(Edits.PORTS) do
    serving[#serving + 1] = Poll.spawn(function() Plumb.follow(port, told) end)
  end
  for _, one in ipairs(Served.here()) do
    if served == nil then break end
    serving[#serving + 1] = Poll.spawn(function()
      -- A first page shows before it loads the parts of cosmic for a service. A window that is there again can need the service at once.
      if not was and one.soon ~= true and Clock.sleep(Clock.seconds(2)) == nil then return end
      Served.keep(one, function(why: string, rest: integer)
        Start.trouble(Layout.in_view(#columns), one.at .. " ended, and starts again in " .. tostring(math.max(rest // Clock.seconds(1), 1)) .. " s:\n" .. why)
      end)
    end)
  end
  serving[#serving + 1] = Poll.spawn(function()
    -- A first page shows before it makes the snapshot of the day.
    if Clock.sleep(Clock.seconds(2)) ~= nil then Dumps.daily() end
  end)
  serving[#serving + 1] = Poll.spawn(function() Sheet.ALL:follow() end)
  Poll.spawn(function()
    -- Write the documentation when the start of the page is over, or at once if one of them shows it.
    local readers: mut {Part} = {}
    for _, one in pairs(parts) do
      if one.windows == nil and Docs.holds(Model.name_of(one)) and not one.changed then
        readers[#readers + 1] = one
      end
    end
    if #readers == 0 and Clock.sleep(Clock.seconds(6)) == nil then return end
    local ready, why = Docs.ready()
    if ready == nil then Start.trouble(Layout.in_view(#columns), tostring(why)) end
    for _, one in ipairs(readers) do
      if parts[one.id] == one then local _, _ = Start.get(one) end
    end
  end)
  local drawing = Poll.spawn(Edits.viewing)
  local keeping = Poll.spawn(function()
    local rest = Clock.ms(100)
    while going.unkept or stirs:wait() ~= nil do
      if going.unkept then
        if Clock.sleep(rest) == nil then break end
        going.unkept = false
        local began = Clock.monotonic_ns()
        keep()
        -- Everything else waits for this write, and a program that prints causes one each time. So the writes take a fiftieth of the time,
        -- but a change does not wait for longer than 2 seconds.
        rest = math.min(math.max(Clock.ms(500), 49 * (Clock.monotonic_ns() - began)), Clock.seconds(2))
        -- After a failure, wait before the next try.
        if going.full and Clock.sleep(Clock.seconds(5)) == nil then break end
      end
    end
  end)
  -- The page gets the theme and the shortcuts whenever a window, a program or an agent changes them.
  -- Whether one of its files can have changed since it read them.
  local unread = true
  local function changed()
    unread = true
    going.stir()
  end
  -- It takes a while to begin with many files, so those that the person changes most are on their own.
  local own_files: mut {string} = {}
  local rest: mut {string} = {}
  for _, name in ipairs({ "theme.tl", "shortcuts.tl", "kinds.tl", "settings.tl", "plumbing.tl" }) do
    own_files[#own_files + 1] = name
    rest[#rest + 1] = Own.CAME .. "/" .. name
  end
  -- The person can have an own version of a word.
  for _, word in ipairs(Words.ALL) do
    rest[#rest + 1] = "apps/" .. word.name
  end
  local following = Poll.spawn(function()
    Own.follow(own_files, changed)
  end)
  local others = Poll.spawn(function()
    Own.follow(rest, changed)
  end)
  -- The files of rules that plumbing.tl takes in.
  local rules: Plumb.Read? = nil
  local taken, taking = "", Poll.spawn(function() end)
  local dressing = Poll.spawn(function()
    local Shortcuts = require("lib.shortcuts")
    --- The text of each file when it was read last.
    local seen: mut {string: string} = { ["theme.tl"] = themed }
    -- With an error, the loop reads the kinds again and reports it.
    if #first_kinds.faults == 0 then seen["kinds.tl"] = kinds_text end
    -- Whether this round of the loop below reads the files.
    local reads = true
    --- Returns the text of the file `name` if it has changed.
    local function anew(name: string): string?
      if not reads then return nil end
      local text = Own.text(name)
      if seen[name] == text then return nil end
      seen[name] = text
      return text
    end
    local function told_faults(faults: {string})
      if #faults > 0 then Start.trouble(Layout.in_view(#columns), table.concat(faults, "\n")) end
    end
    told_faults(theme_faults)
    local checked, owned = false, ""
    repeat
      while not stirred do
        if stirs:wait() == nil then return end
      end
      stirred = false
      reads, unread = unread, false
      Edits.addressed()
      -- The text or the name can have changed without the marks, as after a change in a form.
      for _, one in ipairs(Commands.ordered()) do
        if one.windows == nil and one.waits == nil then
          local _ = going.sheet(one)
        end
      end
      local mine = if reads then table.concat(Own.own(), " ") else owned end
      if mine ~= owned then
        owned = mine
        going.keys()
      end
      local theme, keys, its = anew("theme.tl"), anew("shortcuts.tl"), anew("kinds.tl")
      if theme ~= nil then told_faults(going.dress(theme)) end
      if keys ~= nil then
        local found = Shortcuts.read(keys, Own.original("shortcuts.tl"))
        -- After an error, the last shortcuts stay.
        if #found.faults == 0 then
          going.shortcuts = found.does
        elseif going.shortcuts == nil then
          going.shortcuts = Shortcuts.read(Own.original("shortcuts.tl")).does
        end
        going.keys()
        told_faults(found.faults)
      end
      local now = if reads then Plumb.again(rules) else rules end
      if now ~= nil and now ~= rules then
        rules = now
        told_faults(now.faults)
        local files: mut {string} = {}
        for path in pairs(now.texts) do
          files[#files + 1] = path
        end
        table.sort(files)
        if table.concat(files, "\n") ~= taken then
          taken = table.concat(files, "\n")
          taking:cancel()
          taking = Poll.spawn(function()
            if #files > 0 then Own.follow(files, changed) end
          end)
        end
      end
      if anew("settings.tl") ~= nil then told_faults(Settings.faults()) end
      local enter = if reads then Settings.now().page!.enter! else Model.enter end
      if enter ~= Model.enter then
        Model.enter = enter
        for _, one in pairs(parts) do
          if one.windows == nil and one.input == true then Model.stated(one) end
        end
      end
      if reads and wanted() ~= going.view.count then
        going.view.count = wanted()
        going.view:settle()
        going.shows()
      end
      local rows = if reads then math.max(Settings.now().page!.windows!, 1) else going.view.rows end
      if rows ~= going.view.rows then
        going.view.rows = rows
        for _, column in ipairs(columns) do
          if going.view.own[column.id] ~= nil then continue end
          -- The window where the person was last stays in view.
          local last = going.last_in(column)
          going.view.given[column.id] = nil
          if last ~= nil and last.turn ~= nil then
            local _ = going.view:reveal(column.id, last.id)
          end
        end
        going.strip()
        going.shows()
      end
      if its ~= nil then
        local found = Kinds.read(its, Own.original("kinds.tl"))
        told_faults(found.faults)
        if #found.faults == 0 then
          Model.kinds, checked = found.kinds, false
          for _, one in pairs(parts) do
            if one.windows == nil and not Model.prints(one) then
              if Model.kind_of(Model.name_of(one)) == "" then one.rendered = false end
              Model.stated(one)
            end
          end
        end
      end
      -- The names of the views are known only after the program of the views has started.
      if not checked and next(Model.views) ~= nil then
        checked = true
        for _, one in ipairs(Model.kinds) do
          if one.how ~= "" and one.how ~= "markdown" and one.how ~= "image" and Model.views[one.how] ~= true then
            Start.trouble(Layout.in_view(#columns), "kinds.tl:" .. tostring(one.line) .. ": there is no view " .. one.how .. ". Write markdown, image or the name of a file in views/")
            break
          end
        end
      end
    until Clock.sleep(Clock.ms(200)) == nil
  end)
  local ticking = Poll.spawn(function()
    while Clock.sleep(Clock.seconds(10)) ~= nil do
      Model.told_times()
    end
  end)
  for line in going.screen!:lines() do
    local call = Files.called(line)
    local path, data = Json.string_of(call["path"]) or "", Json.string_of(call["data"]) or ""
    if path == "page/measure" then
      Speed.store(data)
      continue
    end
    local began = Clock.monotonic_ns()
    local ok, why = Files.write(path, data, true, nil, Json.integer_of(call["on"]), Json.integer_of(call["lines"]), Json.integer_of(call["at"]))
    -- The page can have made changes since it sent this line. The number tells it which updates are older than those changes.
    Model.tell({ kind = "did", n = Json.integer_of(call["n"]) or 0, took = (Clock.monotonic_ns() - began) / 1000000, error = if ok == nil then tostring(why) else nil end })
    -- The page takes no update of a text that it has just changed, so what a program changed meanwhile goes there now.
    local typed = parts[path:match("^(%w+)/body$") or ""]
    if typed ~= nil and typed.updates ~= nil and typed.updates!:waits() then
      Model.sent_body(typed)
    end
  end
  -- What a program does as it ends changes nothing that is stored.
  if going.files ~= nil then going.files!.close() end
  if going.snarf ~= nil then going.snarf!.close() end
  if going.pictures ~= nil then going.pictures!.close() end
  for _, task in ipairs(serving) do
    task:cancel()
  end
  drawing:cancel()
  keeping:cancel()
  ticking:cancel()
  dressing:cancel()
  following:cancel()
  others:cancel()
  taking:cancel()
  keep()
  going.over = true
  -- The programs end with this one. Each has a moment to end by itself.
  --- Sends `signal` to all programs of the shell and what they started. Returns whether there were any.
  local function told_all(signal: integer): boolean
    for pid in pairs(going.children) do
      local _, _ = sys.kill(-pid, signal)
    end
    return next(going.children) ~= nil
  end
  for n = 1, 50 do
    if not told_all(if n == 1 then sys.SIGTERM else 0 end) then break end
    assert(Clock.sleep(Clock.ms(10)))
  end
  told_all(sys.SIGKILL)
  going.screen!:close()
  Proc.exit(0)
end)
