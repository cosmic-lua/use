--- What a press, a search, a word of a tag, typed or spoken text and the edit commands do in a window.

local Channel = require("cosmic.channel")
local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Edit = require("lib.edit")
local Failure = require("cosmic.failure")
local Fragment = require("lib.fragment")
local Fs = require("cosmic.fs")
local Heard = require("lib.heard")
local Html = require("cosmic.html")
local Json = require("cosmic.json")
local Layout = require("apps.windows.layout")
local Line = require("lib.line")
local Lines = require("lib.lines")
local Model = require("apps.windows.model")
local Own = require("lib.own")
local Past = require("lib.past")
local Poll = require("cosmic.poll")
local Proc = require("cosmic.proc")
local Shown = require("lib.shown")
local Start = require("apps.windows.start")
local Stream = require("cosmic.stream")
local State = require("lib.state")
local String = require("cosmic.string")
local Units = require("lib.units")
local Updates = require("lib.updates")
local sys = require("cosmic.sys")

local type Drawn = Model.Drawn
local type Part = Model.Part
local going <const> = Model.going
local MOST <const> = Model.MOST
local parts <const> = Model.parts
local HOME <const> = Model.HOME
local asked_for <const> = Model.asked_for
local columns <const> = Model.columns

--- What acts on the text of a window.
local record Edits
  mut presses: Channel.Queue<Press>?
  mut spoken: string
end

--- A press that waits for the plumber.
local record Press
  text: string
  window: string
  person: boolean
  --- The name at the mouse.
  word?: string
  --- The byte of the text that was clicked, if the page can search for the text instead.
  at?: integer
  --- The whole line that was clicked, in the output of a program.
  line?: string
end
Edits.presses = nil

function Edits.plumb(from: Part, rest: string, at?: integer, word?: string, line?: string)
  local _, _ = assert(Edits.presses):try_send({ text = rest, window = from.waits or from.id, person = Model.by_person, at = at, word = word, line = line })
end

--- Returns the selection of the page in a window, or an empty range at the cursor or the end. A program does not use the selection of the person.
function Edits.dot_of(window: Part): Edit.Range
  local none: {string: Json.Value} = {}
  local its = if Model.by_person then window.selected or none else none end
  local start = Json.integer_of(its["start"])
  if start == nil then return { from = #window.body + 1, past = #window.body + 1 } end
  local from = Lines.byte(window.body, start) + 1
  return { from = from, past = math.max(from, Lines.byte(window.body, Json.integer_of(its["end"]) or start) + 1) }
end

--- Selects the bytes `at` on the page and scrolls to them.
local function shows(window: Part, at: Edit.Range)
  Model.caught_up(window)
  Model.outline_open(window, at.from - 1)
  Model.tell({ kind = "show", id = window.id, from = Lines.units(window.body, at.from - 1), to = Lines.units(window.body, at.past - 1), jump = Model.by_person })
end

--- Returns a pattern for the words of `text`. Between two words it allows any space, and also the signs of Markdown if `rendered` is true. Returns nil
--- if there are too many words for a pattern.
local function pattern_of(text: string, rendered: boolean): string?
  local words: mut {string} = {}
  for word in text:gmatch("%S+") do
    words[#words + 1] = (word:gsub("%p", "%%%0"))
  end
  if #words == 0 or #words > 50 then return nil end
  return table.concat(words, if rendered then "[%s*_`~>]+" else "%s+" end)
end

--- Returns true if the whole of `found` is a match of `text`.
function Edits.matches_at(found: string, text: string): boolean
  local pattern = pattern_of(text:lower(), true)
  return pattern ~= nil and found:lower():find("^" .. pattern .. "$") ~= nil
end

--- Returns the places of `text` in a window. If `text` has no capital letters, the search ignores case.
function Edits.matches(window: Part, text: string): {Edit.Range}
  -- The target of a link does not show in a rendered text.
  local body = if window.rendered then window.body:gsub("%]%b()", function(link: string): string return "]" .. (" "):rep(#link - 1) end) else window.body end
  if text == text:lower() then body = body:lower() end
  local pattern = pattern_of(text, window.rendered)
  local out: mut {Edit.Range} = {}
  if text == "" then return out end
  local at = 1
  while true do
    local from, to = body:find(pattern or text, at, pattern == nil)
    if from == nil or to == nil then break end
    out[#out + 1] = { from = from, past = to + 1 }
    at = to + 1
  end
  return out
end

--- Selects the next occurrence of `text` after the byte `at`, or the first one if there is none after it. Returns false if the text does not occur
--- at any other position than `at`.
function Edits.search(window: Part, text: string, at: integer): boolean
  local all = Edits.matches(window, text)
  local its = all[1]
  for _, one in ipairs(all) do
    if one.from > at then
      its = one
      break
    end
  end
  if its == nil then return false end
  window.sought = text
  shows(window, its)
  return its.from > at or its.past - 1 <= at
end

--- Highlights all matches of the words and selects one: the first from the start of the search, the `next` one after the selection, or the `last` one before
--- it. The status shows its number. Without words, no match is highlighted.
going.found = function(window: Part, words: string, how?: string)
  local body, all = window.body, Edits.matches(window, words)
  local ranges: mut {{integer}} = {}
  local byte, unit = 1, 0
  for i, one in ipairs(all) do
    if i > MOST.matches then break end
    local range: mut {integer} = {}
    for _, at in ipairs({ one.from, one.past }) do
      local gap = body:sub(byte, at - 1)
      unit = unit + Lines.units(gap, #gap)
      byte = at
      range[#range + 1] = unit
    end
    ranges[i] = range
  end
  Model.tell({ kind = "finds", id = window.id, ranges = Json.array(ranges) })
  window.finds = if words == "" then nil else "no match" end
  if #all > 0 then
    local dot = Edits.dot_of(window)
    local n = if how == "last" then #all else 1 end
    local start = if how == "next" then dot.past else Lines.byte(body, going.typing(window).from) + 1 end
    for i, one in ipairs(all) do
      if how == "last" then
        if one.past <= dot.from then n = i end
      elseif one.from >= start then
        n = i
        break
      end
    end
    window.sought, window.finds = words, tostring(n) .. " of " .. tostring(#all)
    local its = assert(all[n])
    Model.caught_up(window)
    Model.outline_open(window, its.from - 1)
    Model.tell({ kind = "show", id = window.id, from = Lines.units(body, its.from - 1), to = Lines.units(body, its.past - 1) })
  end
  Model.told_status(window)
end

--- Searches for the words after `Look` in the tag.
going.seeks = function(window: Part, how: string)
  going.found(window, Line.words(Model.after_bar(window)) or "", how)
end

going.typing = function(part: Part?): Line.Line
  if part == nil then return going.bar end
  local line = part.line or Line.new(Model.after_bar(part))
  part.line = line
  return line
end

--- Tells the host what the words in the tag are for. If `takes` is true, the cursor goes to the tag, or back to the text.
going.mode = function(part: Part?, takes: boolean)
  local line = going.typing(part)
  local how: string? = line.how
  if how == "list" then
    local now = going.picking
    if now == nil or now.id ~= (if part ~= nil then part.id else "page" end) then how = nil end
  elseif how == "words" and part ~= nil then
    local held = Json.string_of((part.selected or {})["text"]) or ""
    -- If nothing is selected and the program takes lines, they go to the program.
    if line.comment or held ~= "" or part.input ~= true then how = "comment" end
  end
  Model.tell({ kind = "mode", id = if part ~= nil then part.id else "page" end, how = how, jump = takes })
end

--- Begins to take words for the text.
going.asks = function(window: Part, comment: boolean, id?: string)
  local line = going.typing(window)
  if line.how == "look" then going.found(window, "") end
  line:ask(Model.after_bar(window), comment, id)
end

--- Ends the search or the words, and brings back the line from before. If `takes` is true, the cursor goes to the text.
going.unmode = function(window: Part, takes: boolean)
  local line = going.typing(window)
  local sought = line.how == "look"
  going.retag(window, String.trim(Model.left_of(window.tag)) .. " | " .. line:back())
  if sought then going.found(window, "") end
  going.mode(window, takes)
end

--- The person has changed the tag of a part, or of the page.
going.typed = function(part: Part?)
  local window = if part ~= nil and part.windows == nil then part else nil end
  local now = Model.right_of(if part ~= nil then part.tag else Model.page_tag end)
  local change = going.typing(part):typed(now, window == nil or window.input == true)
  if window == nil or change == nil then return end
  if change == "end" then
    going.found(window, "")
  elseif change == "search" then
    going.seeks(window, "")
  end
  -- The host answers a new search with the place where it begins (`find AT`), and the search goes from there.
  if change ~= "search" then going.mode(window, false) end
end

--- The cursor has left the tag of a part, or of the page.
going.leaves = function(part: Part?)
  local id = if part ~= nil then part.id else "page" end
  local now, line = going.completing, going.typing(part)
  if now ~= nil and now.id == id and not now.body then going.completed() end
  if line.how == "list" then
    local _, _ = going.pick(part, "gone")
    return
  end
  if part == nil or part.windows ~= nil then return end
  if line.how == "look" then going.found(part, "") end
  -- The words of speech can still come.
  if part.listens ~= nil then return end
  local back = line:leave(Model.after_bar(part))
  if back ~= nil then
    going.retag(part, String.trim(Model.left_of(part.tag)) .. " | " .. back)
    going.mode(part, false)
  end
end

--- Selects the next occurrence of the selection, or of the word at the cursor, or the previous one if `back` is true. If the selection is a match of
--- the last search, uses the words of that search.
going.nearest = function(window: Part, back: boolean)
  local line = going.typing(window)
  if line.how == "look" and not line.away then
    return going.seeks(window, if back then "last" else "next" end)
  end
  local dot, sought = Edits.dot_of(window), window.sought or ""
  local text = window.body:sub(dot.from, dot.past - 1)
  if text ~= "" and sought ~= "" and Edits.matches_at(text, sought) then text = sought end
  if text == "" then text = Units.name(window.body, dot.from) end
  if text == "" then return end
  if not back then
    Edits.search(window, text, dot.past - 1)
    return
  end
  local all = Edits.matches(window, text)
  local its = all[#all]
  for _, one in ipairs(all) do
    if one.past <= dot.from then its = one end
  end
  if its == nil then return end
  window.sought = text
  shows(window, its)
end

--- Replaces the bytes `at` of a window with `text`. The person can undo it, and sees where it is.
local function put_text(window: Part, body: string, at: Edit.Range)
  Model.remember(window, body, false)
  if not Model.prints(window) then window.changed = true end
  Model.set_body(window, body)
  Model.offer(window)
  Start.happened(window, { kind = "body", typed = Model.by_person })
  if Model.by_person and at.past > at.from then
    shows(window, at)
  else
    Start.light(window, at.from, at.past - at.from)
  end
end

--- Runs a line of the shell that starts with `|`, `<` or `>`, as Acme does. The text `at` is the input of the line after `|` and `>`. The output of
--- the line after `|` and `<` replaces the text. If the line fails, the text stays.
local function piped(window: Part, line: string, at: Edit.Range): (true) | (nil, Failure)
  local how, rest = line:sub(1, 1), String.trim(line:sub(2))
  if rest == "" then
    return nil, Failure.new(how .. ": write a command after it, such as " .. how .. "sort")
  end
  local old = window.body:sub(at.from, at.past - 1)
  if how == ">" then
    Start.shell(window, rest, Model.prints(window), nil, old)
    return true
  end
  local cwd = window.folder or Start.folder_of(window)
  local env = Start.shell_env(cwd, window.id, window.id)
  local handle, why = Child.start({ assert(Proc.executable()), "sh", "-c", assert(env["COMMANDS"]) .. rest },
    { cwd = cwd, env = env, input = if how == "|" then old else "" end, stdout = "capture", stderr = "capture", timeout_ns = Child.FOREVER })
  if handle == nil then return nil, why end
  going.children[handle.pid] = true
  if window.running == nil then window.running = handle end
  Model.stated(window)
  local person = Model.by_person
  Poll.spawn(function()
    local result, lost = handle:wait()
    going.children[handle.pid] = nil
    if window.running == handle then window.running = nil end
    if parts[window.id] == nil then return end
    Model.stated(window)
    Model.by_person = person
    local status = if result ~= nil then Child.shell_status(result) else 1 end
    if result == nil or status ~= 0 then
      Start.trouble(window, line .. ": " .. (if result == nil then tostring(lost) else String.as_utf8(result.stderr or "") .. "exit " .. tostring(status) end))
      return
    end
    if (result.stderr or "") ~= "" then
      Start.trouble(window, String.as_utf8(result.stderr or ""))
    end
    if window.body:sub(at.from, at.past - 1) ~= old then
      Start.trouble(window, line .. ": the text changed while the line ran, so the output was discarded")
      return
    end
    local new = String.as_utf8(result.stdout or "")
    -- A command ends its output with a line break, which a part of a line does not have.
    if old:sub(-1) ~= "\n" and at.past <= #window.body + 1 then new = new:gsub("\n$", "") end
    put_text(window, window.body:sub(1, at.from - 1) .. new .. window.body:sub(at.past), { from = at.from, past = at.from + #new })
  end)
  return true
end

--- Runs `words`, the text after `Edit`, on the text of a window.
function Edits.edited(window: Part, words: string): (true) | (nil, Failure)
  local its, why = Edit.run(window.body, words, Edits.dot_of(window))
  if its == nil then return nil, why end
  if its.selects ~= nil then
    shows(window, its.selects!)
    return true
  end
  if its.line ~= nil and its.at ~= nil then return piped(window, its.line!, its.at!) end
  local first = assert(its.changes[1])
  put_text(window, Edit.apply(window.body, its.changes), { from = first.from, past = first.from + #first.text })
  return true
end

--- Returns the words of a command for the text of a window: a line that starts with `|`, `<` or `>`, or the text after `Edit`. Returns nil for any
--- other line.
function Edits.text_command(line: string): string?
  return if line:find("^[|<>]") ~= nil then line else line:match("^Edit%s+(.+)$") end
end

--- Runs all views in one program, which is generated here with a `require` for each view. The file `~/views/NAME.tl` draws the blocks NAME. The
--- program starts with the first block, and restarts if a view changes.
function Edits.viewing()
  local ROOT <const> = HOME .. "/.views"
  local running: Child.Handle? = nil
  local each: (function(): string?)? = nil
  local stamp = ""
  --- The error of each view that does not compile, by name.
  local broken: mut {string: string} = {}
  local function start(): (true) | (nil, string)
    assert(Fs.mkdirs(ROOT))
    for _, name in ipairs({ "lib", "views" }) do
      if Fs.lstat(ROOT .. "/" .. name) ~= nil then assert(Fs.remove(ROOT .. "/" .. name)) end
      assert(Fs.symlink(Own.path(name), ROOT .. "/" .. name))
    end
    local all: mut {string} = {}
    for name in pairs(Model.views) do
      if broken[name] == nil then
        all[#all + 1] = "  " .. name .. ' = require("views.' .. name .. '"),\n'
      end
    end
    table.sort(all)
    assert(Fs.write(ROOT .. "/main.tl", 'local Views = require("lib.views")\nViews.serve({\n' .. table.concat(all) .. "})\n"))
    local handle, why = Child.start({ assert(Proc.executable()), "main.tl" }, { cwd = ROOT, stdin = "stream", stdout = "stream", stderr = "stdout", timeout_ns = Child.FOREVER })
    if handle == nil then return nil, tostring(why) end
    running, each = handle, Stream.lines(assert(handle.stdout_stream), 64 << 20):each()
    return true
  end
  local function ended()
    if running ~= nil then local _, _ = sys.kill(running!.pid, sys.SIGKILL) end
    running, each = nil, nil
  end
  --- Returns the result for one block, or the error.
  local function answer(name: string, text: string): ({string: Json.Value}) | (nil, string)
    for try = 1, 20 do
      if broken[name] ~= nil then return nil, broken[name] or "" end
      if running == nil then
        local ok, why = start()
        if ok == nil then return nil, why end
      end
      local handle, next_line = assert(running), assert(each)
      local _, _ = assert(handle.stdin_stream):write(assert(Json.encode({ name = name, text = text, zone = Shown.zone.name })) .. "\n")
      local slow = false
      local late = Poll.spawn(function()
        if Clock.sleep(Clock.seconds(10)) ~= nil then
          slow = true
          local _, _ = sys.kill(handle.pid, sys.SIGKILL)
        end
      end)
      local printed: mut {string} = {}
      while true do
        local line = next_line()
        if line == nil then break end
        local got_it, _ = Json.decode_object(line)
        if got_it ~= nil then
          late:cancel()
          return got_it
        end
        printed[#printed + 1] = line
      end
      late:cancel()
      ended()
      local said = table.concat(printed, "\n")
      if slow then return nil, "views/" .. name .. ".tl: the view was stopped after 10 seconds" end
      -- Leave out the view that does not compile, so that the others can draw.
      local found = false
      for bad in said:gmatch("views/([%w_]+)%.tl:%d") do
        if broken[bad] == nil then
          broken[bad], found = said, true
        end
      end
      -- One that ended without a word was stopped with the last page, and starts again.
      if not found and (said ~= "" or try > 1) then return nil, said end
    end
    return nil, "the program of the views did not start"
  end
  --- Reads the names of the views, and a value that changes if a view changes.
  local function look()
    local folder = Own.path("views")
    local names, _ = Fs.list(folder)
    local now: mut {string} = {}
    local there: mut {string: boolean} = {}
    for _, file in ipairs(names or {}) do
      local name = file:match("^([%a_][%w_]*)%.tl$")
      local text = if name ~= nil then Fs.read(folder .. "/" .. file) else nil end
      if name ~= nil and text ~= nil then
        there[name] = true
        now[#now + 1] = name .. "\n" .. text
      end
    end
    local parts_text, _ = Fs.read(Own.path("lib/parts.tl"))
    local all = table.concat(now, "\n") .. (parts_text or "")
    if all == stamp then return end
    local first = stamp == ""
    stamp, Model.views, Model.drawings, Model.made_count, broken = all, there, {}, 0, {}
    going.stir()
    ended()
    if first then return end
    for _, one in pairs(parts) do
      if one.windows == nil then
        one.recent, one.page = nil, nil
        if one.rendered then Model.drawn(one) end
      end
    end
  end
  look()
  local looking = Poll.spawn(function()
    Own.follow({ "views", "lib/parts.tl" }, look)
  end)
  local queue: Channel.Queue<true> = Channel.new({ capacity = 1, overflow = "drop_newest" })
  Model.calls = queue
  -- Draw the blocks that appeared before this program ran.
  for _, one in pairs(parts) do
    if one.windows == nil and one.rendered then Model.drawn(one) end
  end
  while true do
    local key, one = next(asked_for)
    if key == nil or one == nil then
      local more = queue:receive()
      if more == nil or more == false then break end
      continue
    end
    asked_for[key] = nil
    -- The zone can change before the answer is there.
    local its_key = Shown.zone.name .. "\n" .. one.name .. "\n" .. one.text
    local got_it, why = answer(one.name, one.text)
    local fault = if got_it == nil then why elseif got_it["error"] ~= nil then Json.string_of(got_it["error"]) or "" else nil end
    local its: Drawn = { html = "", values = {}, fields = {}, text = one.text }
    if fault ~= nil or got_it == nil then
      its = { html = '<pre class="fault">' .. Html.raw(Html.escape(tostring(fault))) .. "</pre><pre>" .. Html.raw(Html.escape(one.text)) .. "</pre>", values = {}, fields = {}, text = one.text }
    else
      local fields: mut {{string: Json.Value}} = {}
      for i, field in ipairs(Json.array_of(got_it["fields"]) or {}) do
        fields[i] = Json.object_of(field) or {}
      end
      its = { html = Json.string_of(got_it["html"]) or "", values = Json.object_of(got_it["values"]) or {}, fields = fields, text = one.text }
    end
    Model.made_count = Model.made_count + 1
    if Model.made_count > 1000 then Model.drawings, Model.made_count = {}, 1 end
    Model.drawings[its_key] = its
    local window = parts[one.window]
    if window ~= nil then
      local recent = window.recent or {}
      recent[one.at] = its
      window.recent = recent
      Model.drawn(window)
    end
  end
  looking:cancel()
  ended()
end

--- Runs the plumber, which decides what each press means. The person's own version has priority over the original.
function Edits.plumbing()
  local OWN <const>, FIRST <const> = Own.path("apps/plumber/main.tl"), Own.CAME .. "/apps/plumber/main.tl"
  local running: Child.Handle? = nil
  local lines: (function(): string?)? = nil
  local source = ""
  --- Sends `line` to the plumber at `path`, whose source is `now`, and returns its answer. Returns nil and the output of the plumber if there is no
  --- answer.
  local function said(path: string, now: string, line: string): (string) | (nil, string)
    if running == nil or source ~= now then
      if running ~= nil then local _, _ = sys.kill(running!.pid, sys.SIGKILL) end
      local handle, why = Child.start({ assert(Proc.executable()), path }, { cwd = Own.base(path), stdin = "stream", stdout = "stream", stderr = "stdout", timeout_ns = Child.FOREVER })
      if handle == nil then return nil, tostring(why) end
      running, source, lines = handle, now, Stream.lines(assert(handle.stdout_stream)):each()
    end
    local handle, each = assert(running), assert(lines)
    if line == "" then return "" end
    local _, _ = assert(handle.stdin_stream):write(line .. "\n")
    local late = Poll.spawn(function()
      if Clock.sleep(Clock.seconds(10)) ~= nil then
        local _, _ = sys.kill(handle.pid, sys.SIGKILL)
      end
    end)
    local printed: mut {string} = {}
    while true do
      local one = each()
      if one == nil then break end
      if one:match("^open ") ~= nil or one:match("^browse ") ~= nil or one:match("^run ") ~= nil or one == "" then
        late:cancel()
        return one
      end
      printed[#printed + 1] = one
    end
    late:cancel()
    running, lines = nil, nil
    return nil, table.concat(printed, "\n")
  end
  local function own(): string?
    local text, _ = Fs.read(OWN)
    return text
  end
  local first = assert(Fs.read(FIRST))
  -- Start the plumber before the first press, so that this press does not wait for the start.
  local _, _ = said(if own() ~= nil then OWN else FIRST end, own() or first, "")
  while true do
    local press = assert(Edits.presses):receive()
    if press == nil or press == false then break end
    local from = parts[press.window] or Layout.active_column()
    local line = assert(Json.encode({ text = press.text, word = press.word or press.text, window = from.id, name = Model.name_of(from), folder = from.folder or Start.folder_of(from) }))
    local mine = own()
    local answer, why = said(if mine ~= nil then OWN else FIRST end, mine or first, line)
    if answer == nil and mine ~= nil then
      Start.trouble(from, why .. "\nThe original plumber handled this press instead of yours.")
      answer, why = said(FIRST, first, line)
    end
    Model.by_person = press.person
    local verb, what = (answer or ("open " .. press.text)):match("^(%a+) (.+)$")
    local ok, unopened: true?, Failure? = true, nil
    if verb == "open" and what ~= nil then
      ok, unopened = Start.open(from, what)
    elseif verb == "browse" and what ~= nil then
      Model.tell({ kind = "browse", text = what })
    elseif verb == "run" and what ~= nil then
      Start.shell(from, what)
    end
    if ok == nil and press.line ~= nil then
      -- A click on the text of a line such as `plan.md:8:- a map` goes to that place too.
      local place_there = Lines.address(press.line!, function(name: string): boolean
        local its, _ = Fs.status(Model.place(name, Model.name_of(from)))
        return its ~= nil and not its.is_dir
      end, true)
      if place_there ~= nil then
        ok, unopened = Start.open(from, place_there)
      end
    end
    if ok == nil and (press.at == nil or (not Edits.search(from, press.text, press.at!) and press.text:find(":%d") ~= nil)) then
      Start.trouble(from, tostring(unopened))
    end
  end
end

--- Sets the line after the bar of a tag.
function Edits.set_line(window: Part, line: string)
  local left = Model.left_of(window.tag)
  window.tag = left .. "| " .. line
  going.typing(window):put(line)
  Model.tagged(window)
end

--- Queues `event` for the program of `window`, and restarts that program if it has ended.
function Edits.wake(window: Part, event: {string: Json.Value})
  -- The program can belong to another window, and it has then already received the event.
  if window.ran == nil then return end
  local waiting = window.waiting or {}
  local line = assert(Json.encode(event))
  waiting[#waiting + 1] = line
  window.waiting = waiting
  if window.running == nil then Start.shell(window, window.ran or "", nil, nil, nil, true) end
end

--- Tells the program of a window to stop its work for the text that comes next. One that does not work gets only the text: it could take that first, and
--- would then stop the work on it.
local function interrupts(window: Part)
  local first = State.first(window.records or {})
  if window.running ~= nil and first ~= nil and first.state == "working" then
    local _ = Start.happened(window, { kind = "now" })
  end
end

--- Gives a text to a program that reads `cons` in raw mode, and starts it again if it has ended. The first line of a text from the window `from` says so.
function Edits.console_gives(window: Part, text: string, from?: Part)
  local head = if from ~= nil and from ~= window then ("From %s (window %s):\n"):format(Start.called_by(from, window.id), from.id) else "" end
  local said = head .. String.as_utf8(text)
  Model.console_raw(window):put(if String.ends_with(said, "\n") then said else said .. "\n" end)
  Model.console_wakes(window)
end

--- Sends the program of a console a line. `typed` says whether it is a part of the text already. If not, it is one from above, which
--- loses its prompt if the text would come after a prompt.
function Edits.console_enters(window: Part, line: string, typed: boolean)
  if Model.by_person then
    going.spoke = Clock.monotonic_ns()
  end
  window.entered = window.entered or Past.new()
  local said = line
  if not typed and window.body:sub(1, window.console or 0):find("%f[^\n\0][$>] $") ~= nil then
    said = line:gsub("^[$>] ", "")
  end
  for one in said:gmatch("[^\n]+") do
    Past.add(window.entered!, String.trim(one))
  end
  if not typed then Model.console_sends(window, said) end
end

--- Handles the change that the person made in a console, which now has the body `body`. `lines` is the number of lines that Enter or a paste ended. Without
--- it, only one line break is Enter: a longer text can be one that the browser returned after an undo, and must not run.
function Edits.console_typed(window: Part, body: string, lines?: integer)
  local count = lines or if Updates.difference(window.body, body).now == "\n" then 1 else 0 end
  Model.console_moved(window, body)
  window.body = body
  local cons = assert(window.cons)
  local start, past = cons:draft(assert(window.console)), #(body:match("^.*\n") or "")
  if cons.hold or past <= start then return end
  -- The lines before those that Enter ended are a part of the output, also if `Undo` returned them.
  if #cons.sent == 0 then
    local before = past
    for _ = 1, count do
      if before > start then before = #(body:sub(1, before - 1):match("^.*\n") or "") end
    end
    start = math.max(start, before)
    window.console = start
  end
  if count == 0 then return end
  -- `Undo` cannot take back a line that runs.
  window.steps, window.undone = nil, nil
  Edits.console_enters(window, body:sub(start + 1, past - 1), true)
  cons:send(past, false)
  Model.console_wakes(window)
end

--- Formats a selection for a program: the address, the selected text as a quote, and the person's `words` about it, if there are any.
function Edits.quoted_of(window: Part, what: {string: Json.Value}): string
  local words, chosen = Json.string_of(what["words"]) or "", String.trim(Json.string_of(what["text"]) or "")
  local folder = Start.folder_of(window)
  local name = if Model.name_of(window) == "" then window.id else Start.seen_from(Model.place(Model.name_of(window)), folder) end
  local start, past = Json.integer_of(what["start"]), Json.integer_of(what["end"])
  local out = "[" .. name .. "](<./" .. name .. ">)\n"
  if start ~= nil and past ~= nil then
    local from, to = Lines.byte(window.body, start) + 1, Lines.byte(window.body, past)
    local lines = Lines.between(window.body, from, to)
    out = "[" .. name .. ":" .. lines .. "](<./" .. name .. ":" .. lines .. Fragment.make(window.body, from, to, Start.is_markdown(name)) .. ">)\n"
  end
  if chosen ~= "" then
    out = out .. "\n> " .. chosen:gsub("\n+", "\n> ") .. "\n"
  end
  if words ~= "" then out = out .. "\n" .. words .. "\n" end
  return out
end

--- Returns the names that a person can say in a window: its files, the windows, the commands, and names in the visible texts.
local function said_names(window: Part): Heard.Names
  local names: mut {string: string} = {}
  local _ = Heard.own(names, going.words)
  for _, one in pairs(parts) do
    Heard.add(names, Model.left_of(one.tag))
  end
  local files, _ = Fs.list(Start.folder_of(window))
  for _, name in ipairs(files or {}) do
    Heard.add(names, name)
  end
  Heard.add(names, window.body:sub(-MOST.said))
  for _, one in pairs(parts) do
    if one ~= window and one.windows == nil then Heard.add(names, one.body:sub(-MOST.said)) end
  end
  return names
end

--- `talk WHERE` starts speech input in the window. WHERE is JSON from the page:
--- - `body`: whether typed text would go into the body
--- - `start` and `end`: the selection there
--- - `fresh`: whether the line after the bar has not run yet
---
--- Without WHERE, the page must start to listen.
function Edits.talk(window: Part, rest: string): (true) | (nil, Failure)
  if rest == "" then
    Model.tell({ kind = "talk", id = window.id })
    return true
  end
  local what, why = Json.decode_object(rest)
  if what == nil then return nil, why end
  local in_body, sends, asking = what["body"] == true, "", going.typing(window).how == "words"
  if in_body then
    if Model.is_free(window) then sends = "[↑](!Send \"Send\")" end
  else
    sends = if asking then "[+](!Enter \"Comment\")" elseif window.input == true then "[↑](!Enter \"Send\")" else "[►](!Enter \"Run\")" end
  end
  window.talks, window.listens = Heard.STATES["starting"], sends
  Model.told_status(window)
  if in_body then
    local body = window.body
    local start, past = Lines.byte(body, Json.integer_of(what["start"]) or 0), Lines.byte(body, Json.integer_of(what["end"]) or 0)
    going.saying = { window = window, in_body = true, before = body:sub(1, start), after = body:sub(past + 1), was = body, now = body, prose = Model.is_free(window) or Start.is_markdown(Model.name_of(window)), names = said_names(window) }
    return true
  end
  local line = if what["fresh"] == true then Model.after_bar(window) else "" end
  going.saying = { window = window, in_body = false, before = line, after = "", was = "", now = Model.after_bar(window), prose = asking or window.input == true, names = said_names(window) }
  return true
end

--- Ends the speech in a window.
function Edits.unheard(window: Part)
  local one = going.saying
  if one ~= nil and one.window == window then
    going.saying = nil
    if one.in_body and window.body == one.now and one.now ~= one.was then
      -- The speech so far is one change for `Undo`.
      window.body = one.was
      Model.remember(window, one.now, false)
      window.body = one.now
      if not Model.prints(window) then window.changed = true end
      Model.stated(window)
    end
  end
  window.talks, window.listens = nil, nil
end

--- `heard WORDS` receives the speech recognized so far as JSON: `text`, and `last` if it is complete.
function Edits.words_came(window: Part, rest: string): (true) | (nil, Failure)
  local what, why = Json.decode_object(rest)
  if what == nil then return nil, why end
  local one, last = going.saying, what["last"] == true
  if one == nil or one.window ~= window then
    -- An action of the page can wait for the last words.
    if last then Model.tell({ kind = "hush", how = "now" }) end
    return true
  end
  if one.now ~= (if one.in_body then window.body else Model.after_bar(window) end) then
    Edits.unheard(window)
    Model.told_status(window)
    Model.tell({ kind = "hush", how = "now" })
    return true
  end
  local text = Heard.mend(String.trim(String.as_utf8(Json.string_of(what["text"]) or "")), one.names, one.prose)
  local gap = if text ~= "" and one.before ~= "" and one.before:find("%s$") == nil then " " else "" end
  local tail = if text ~= "" and one.after:find("^[%w\128-\255]") ~= nil then " " else "" end
  local whole = if text == "" then (if one.in_body then one.was else one.now end) else one.before .. gap .. text .. tail .. one.after end
  one.now = whole
  if one.in_body then
    if last then
      -- The whole speech is one change for `Undo`.
      window.body = one.was
      Model.remember(window, whole, false)
      if whole ~= one.was and not Model.prints(window) then window.changed = true end
    end
    if window.body ~= whole or last then Model.set_body(window, whole) end
    if last then
      Model.stated(window)
      Model.colored(window)
      Start.happened(window, { kind = "body", typed = true })
    end
  elseif whole ~= Model.after_bar(window) then
    Edits.set_line(window, whole)
  end
  local past = #one.before + #gap + #text
  if not last then
    -- The line stands at the end of the tag.
    local all, ahead = if one.in_body then whole else window.tag end, if one.in_body then 0 else #window.tag - #whole end
    if one.in_body then Model.outline_open(window, past) end
    Model.tell({ kind = "spoken", id = window.id, body = one.in_body, from = Lines.units(all, ahead + past - #text), to = Lines.units(all, ahead + past) })
  end
  if last then
    going.saying = nil
    window.talks = if text ~= "" and not one.in_body then window.listens else nil end
    window.listens = nil
    Model.told_status(window)
    if one.in_body then Model.outline_open(window, past) end
    Model.tell({ kind = "said", id = window.id, body = one.in_body, to = Lines.units(whole, past) })
  end
  return true
end

--- Undoes the last change of the body, or redoes it if `again` is true.
function Edits.undo(window: Part, again: boolean): (true) | (nil, Failure)
  local from, to = window.steps or {}, window.undone or {}
  if again then from, to = to, from end
  local step = table.remove(from)
  if step == nil then return true end
  local old, new = step.now, step.was
  if again then old, new = new, old end
  if window.body:sub(step.at, step.at + #old - 1) ~= old then
    -- A program replaced the text.
    window.steps, window.undone = nil, nil
    Model.offer(window)
    return nil, Failure.new((if again then "Redo" else "Undo" end) .. ": a program has changed that text since")
  end
  to[#to + 1] = { at = step.at, was = step.was, now = step.now, typed = 0, from = step.from, to = step.to }
  window.steps, window.undone = if again then to else from end, if again then from else to end
  local name = if again then step.to else step.from end
  if name ~= nil then
    window.tag = name .. (window.tag:match("^%s*%S+(.*)$") or " | ")
    Model.tagged(window)
    going.holds(window, name)
  end
  Model.set_body(window, window.body:sub(1, step.at - 1) .. new .. window.body:sub(step.at + #old))
  if not Model.prints(window) then
    local saved = if Model.name_of(window) ~= "" then Start.got(Model.name_of(window), window.order) else nil end
    window.changed = saved ~= window.body
  end
  Model.stated(window)
  Start.light(window, step.at, #new)
  Start.happened(window, { kind = "body", how = if again then "redo" else "undo" end, was = old, now = new })
  return true
end

--- The window whose program the person last talked to.
Edits.spoken = ""

going.linked = function(window: Part): (string, Part?)
  local named = Model.after_bar(window)
  local there = if named ~= "" then Start.window_of(named, Model.name_of(window)) else nil end
  return named, if there ~= nil and there.input == true then there else nil end
end

--- Returns the window whose program receives a text of `window`: the one named in the line of its tag, else the one that the person last talked
--- to, else the last one that takes lines.
local function reader(window: Part): Part?
  local _, there = going.linked(window)
  if there ~= nil then return there end
  local last = parts[Edits.spoken]
  if last ~= nil and last.input == true then return last end
  local found: Part? = nil
  for _, column in ipairs(columns) do
    for _, one in ipairs(column.windows or {}) do
      if one.input == true then found = one end
    end
  end
  return found
end

--- Shows the receiver at the right of each tag that contains `Send`.
function Edits.addressed()
  for _, one in pairs(parts) do
    if one.windows ~= nil or one.ran ~= nil or (not Model.is_free(one) and (" " .. Model.left_of(one.tag) .. " "):find(" Send ", 1, true) == nil) then
      continue
    end
    local to = reader(one)
    local status = if to ~= nil then "to [" .. Start.called_by(to, one.id) .. "](<" .. Start.called_by(to, one.id) .. ">)" else "" end
    if status ~= (one.status or "") then
      one.status = status
      Model.told_status(one)
    end
  end
end

--- Sends the program of a window what the person typed in its field. If `now` is true, the program must stop its current work and handle it first.
going.says = function(window: Part, now: boolean): (true) | (nil, Failure)
  local text = String.trim(window.draft or "")
  if window.input ~= true or text == "" then return true end
  window.draft = nil
  if now then interrupts(window) end
  Edits.spoken = window.id
  going.spoke = Clock.monotonic_ns()
  Edits.console_gives(window, text)
  Model.changed({ kind = "draft", id = window.id, text = "" })
  Model.tell({ kind = "latest", id = window.id })
  return true
end

--- Sends a text to the program that reads the person's input, such as an agent:
--- - what the person has selected
--- - otherwise the line after the bar or what is in the field, if the program of this window takes lines, or the whole text
---
--- A text that belongs only to the person loses these words in the same step. What the person types before the page knows that belongs to the next message
--- (lib/updates.tl). If `now` is true, the program must stop its current work and handle this text first.
function Edits.send(from: Part, now: boolean): (true) | (nil, Failure)
  local held = if Model.by_person then from.selected else nil end
  local what = if held ~= nil and String.trim(Json.string_of(held["text"]) or "") ~= "" then held else nil end
  local takes = from.input == true and what == nil
  if takes and Model.after_bar(from) == "" then return going.says(from, now) end
  local text = if what ~= nil then Edits.quoted_of(from, what) elseif takes then Model.after_bar(from) else Start.fresh(from.body, Model.name_of(from)) end
  --- The remaining text of a window that belongs only to the person, and the position of the cursor after a selection.
  local left, at = "", 0
  if what ~= nil then
    local dot = Edits.dot_of(from)
    at = dot.past
    if Model.is_free(from) then
      text = Start.fresh(from.body:sub(dot.from, dot.past - 1), Model.name_of(from))
      left, at = from.body:sub(1, dot.from - 1) .. from.body:sub(dot.past), dot.from
    end
  end
  text = String.trim(text)
  if text == "" then return true end
  local to = if takes then from else reader(from) end
  if to == nil then
    return nil, Failure.new("Send: there is no agent to receive this. Type Claude, Gemini or Agent in a tag, and press Enter")
  end
  if Model.is_free(from) then
    Model.remember(from, left, false)
    Model.set_body(from, left)
    Model.offer(from)
  elseif what == nil and not takes then
    text = "[" .. Start.called_by(from, to.id) .. "](<" .. Start.called_by(from, to.id) .. ">)\n\n" .. text
  end
  if what ~= nil then
    -- Nothing is selected any more, and the cursor is where the selection was.
    from.selected = nil
    Model.tell({ kind = "select", id = from.id, from = Lines.units(from.body, at - 1), to = Lines.units(from.body, at - 1) })
  end
  -- The program first stops what it does.
  if now then interrupts(to) end
  if takes then Edits.set_line(from, "") end
  Edits.console_gives(to, text)
  Model.tell({ kind = "latest", id = to.id })
  return true
end

return Edits
