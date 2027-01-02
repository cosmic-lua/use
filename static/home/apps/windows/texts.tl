--- The texts of the windows: their changes, and what the host draws of each one.

local Channel = require("cosmic.channel")
local Clock = require("cosmic.clock")
local Complete = require("lib.complete")
local Cons = require("lib.cons")
local Drawing = require("lib.drawing")
local Fs = require("cosmic.fs")
local Highlight = require("cosmic.highlight")
local Host = require("lib.host")
local Html = require("cosmic.html")
local Json = require("cosmic.json")
local Lines = require("lib.lines")
local Marked = require("lib.marked")
local Model = require("apps.windows.model")
local Parts = require("apps.windows.parts")
local Poll = require("cosmic.poll")
local Sections = require("lib.sections")
local Shown = require("lib.shown")
local Speed = require("lib.speed")
local State = require("lib.state")
local Updates = require("lib.updates")

local type Drawn = Parts.Drawn
local type Part = Parts.Part
local parts <const> = Model.parts
local going <const> = Model.going
local MOST <const> = Model.MOST

--- A block that still needs a view, by window and position. A newer text replaces an older one.
local record Wanted
  window: string
  at: integer
  name: string
  text: string
end

local record Texts
  --- The results of the views, by time zone, view and text: a chart shows times too.
  mut drawings: mut {string: Drawn}
  mut made_count: integer
  asked_for: mut {string: Wanted}
  mut calls: Channel.Queue<true>?
end

--- Tells the page the distance of the tab stops, if the text of a window needs another one now.
function Texts.tabbed(window: Part)
  local tab = Lines.tab(window.body)
  if tab == (window.tab or Lines.TAB) then return end
  window.tab = tab
  Model.changed({ kind = "state", id = window.id, state = Model.state(window) })
end

--- Returns the headings of a Markdown window.
function Texts.outline_of(window: Part): Sections
  local its = window.sections or Sections.new(window.body, {})
  window.sections = its
  its:follow(window.body)
  return its
end

--- Returns whether the page shows the headings of a window.
function Texts.outline_shows(window: Part): boolean
  return window.windows == nil and (Model.kind_of(Model.name_of(window)) == "markdown" or Model.is_free(window) or (window.rendered and Model.prints(window)))
end

--- Sends the page the headings of a window. `page` is its rendered text, if that is new.
function Texts.outline_sent(window: Part, page?: Shown.Page)
  local shows = Texts.outline_shows(window)
  local all: {Host.Section} = {}
  if shows and #window.body <= MOST.colors then
    local its = Texts.outline_of(window)
    if page ~= nil then its.near = page.read.document end
    all = its:for_page()
  end
  if #all == 0 and window.outlined ~= true then return end
  window.outlined = #all > 0
  Model.tell({ kind = "sections", id = window.id, sections = Json.array(all), units = Lines.units(window.body, #window.body) })
end

--- Opens the sections that hide the place after `bytes` bytes of a window.
function Texts.outline_open(window: Part, bytes: integer)
  if window.sections ~= nil and Texts.outline_of(window):open(bytes) then
    going.unkept = true
    Texts.outline_sent(window)
  end
end

--- Sends the page the syntax colors of a source text, if its name implies a known language. The colors follow after a short delay, so that several
--- quick changes are colored once. Each position is relative to the previous one, in UTF-16 units. `units` is the length of the text, by which the
--- page recognizes outdated colors.
function Texts.colored(window: Part)
  if window.windows ~= nil or window.coloring == true then return end
  window.coloring = true
  Poll.spawn(function()
    local _, _ = Clock.sleep(Clock.ms(8))
    window.coloring = nil
    local language: Highlight.Language? = Highlight.language(Model.name_of(window))
    local text = window.body
    if window.rendered or parts[window.id] ~= window then return end
    Texts.outline_sent(window)
    -- A larger text gets no colors.
    if language == nil or #text > MOST.colors then
      if window.colored == true then Model.tell({ kind = "colors", id = window.id }) end
      window.colored, window.tinted = nil, nil
      return
    end
    -- The host keeps the colors while it shows the rendered text.
    local tinted = window.tinted
    if tinted ~= nil and tinted[1] == language and tinted[2] == text then return end
    local _ <close> = Speed.span("color")
    local at: mut {string: mut {integer}} = {}
    local last: mut {string: integer} = {}
    local plain, byte, unit = text:find("[\128-\255]") == nil, 1, 0
    for _, span in ipairs(Highlight.spans(text, language)) do
      local size = span.length
      if plain then
        unit = span.offset - 1
      else
        local gap, own_text = text:sub(byte, span.offset - 1), text:sub(span.offset, span.offset + span.length - 1)
        unit, size = unit + Lines.units(gap, #gap), Lines.units(own_text, #own_text)
      end
      local all = at[span.kind] or {}
      at[span.kind] = all
      all[#all + 1] = unit - (last[span.kind] or 0)
      all[#all + 1] = size
      last[span.kind] = unit
      byte, unit = span.offset + span.length, unit + size
    end
    local out: mut {string: {integer}} = {}
    for kind, all in pairs(at) do
      out[kind] = Json.array(all)
    end
    window.colored, window.tinted = true, { language, text }
    Model.tell({ kind = "colors", id = window.id, colors = out, units = Lines.units(text, #text) })
  end)
end

Texts.drawings = {}
Texts.made_count = 0
local asked_for: mut {string: Wanted} = {}
Texts.asked_for = asked_for
Texts.calls = nil

--- Returns the result of the view `name` for `text`, the block number `at` of the window. If the result is not ready, returns the last one, unless it
--- contains an input that the person can type in.
local function block_of(window: Part, at: integer, name: string, text: string): Drawn?
  local known = Texts.drawings[Shown.zone.name .. "\n" .. name .. "\n" .. text]
  if known ~= nil then return known end
  asked_for[window.id .. " " .. tostring(at)] = { window = window.id, at = at, name = name, text = text }
  if Texts.calls ~= nil then local _, _ = Texts.calls!:try_send(true) end
  local before = (window.recent or {})[at]
  return if before ~= nil and #before.fields == 0 then before else nil end
end

--- Sends the host what changed in the rendered text of the window since the last time. With `more`, the rest of the text comes later.
going.paged = function(window: Part, its: Shown.Page, more?: boolean)
  local change = Shown.change(its, if window.told == true then window.page else nil end)
  window.page, window.page_of, window.told = its, if more ~= true then window.body else nil end, true
  if change ~= nil then
    Model.tell({ kind = "html", id = window.id, from = change.from, gone = change.gone, ahead = change.ahead, blocks = change.blocks })
  end
  going.remarked(window)
end

--- Returns `times` with those that `blocks` show.
local function times_in(blocks: {Drawn}, times: {string}): {string}
  local out: mut {string} = { table.unpack(times) }
  for _, one in ipairs(blocks) do
    for time in one.html:gmatch('<time datetime="(%d%d%d%d%-%d%d%-%d%dT[%d:.]+Z)"') do
      out[#out + 1] = time
    end
  end
  return out
end

--- Sends the page the rendered text, or the syntax colors of a source text. With `reach`, sends only about that many bytes of the text now, and the
--- rest in larger steps, so that the start of a long text shows at once.
function Texts.drawn(window: Part, reach?: integer)
  window.stale, window.reach = nil, nil
  if not window.rendered then
    window.awaits = false
    going.remarked(window)
    Texts.colored(window)
    return
  end
  local _ <close> = Speed.span("render")
  local kind = if Model.prints(window) then "markdown" else Model.kind_of(Model.name_of(window)) end
  if kind == "image" and not Model.is_picture(window) then
    -- The image is the text of the window, which can have unsaved changes.
    if window.imaged ~= window.body then
      window.imaged, window.images = window.body, (window.images or 0) + 1
    end
    window.awaits, window.blocks, window.times = false, nil, nil
    return going.paged(window, Shown.entire('<p><img data-file="' .. window.id .. '/body.svg" data-stamp="' .. tostring(window.images) .. '" alt="' .. Html.raw(Html.escape(Model.name_of(window))) .. '"></p>', window.body))
  end
  if Model.views[kind] == true then
    local one = block_of(window, 1, kind, window.body)
    window.awaits = one == nil
    if one == nil then return end
    window.blocks, window.times = { one }, times_in({ one }, {})
    return going.paged(window, Shown.entire('<form class="block" data-block="1" data-view="' .. kind .. '">' .. one.html .. "</form>", window.body))
  end
  local blocks: mut {Drawn} = {}
  local at, missing = 0, false
  local first = window.report
  local whole = if first ~= nil and first.state == "works" then Shown.settled(window.body) else window.body end
  local start = if reach ~= nil and #whole > reach then whole:sub(1, reach):match("^.*\n\n") else nil end
  -- A view gets no part of its block.
  if start ~= nil then
    local _, fences = ("\n" .. start):gsub("\n```", "")
    if fences % 2 == 1 then start = start:match("^(.*\n)```") end
  end
  if start ~= nil then whole = start end
  -- A view can draw a button too, so its block shows as code.
  local plain = Model.is_strange(window)
  local its = Shown.page(whole, { plain = plain, views = if plain then {} else Model.views end, view = function(name: string, text: string): string
    at = at + 1
    local one = block_of(window, at, name, text)
    if one == nil then
      missing = true
      return ""
    end
    blocks[#blocks + 1] = one
    return '<form class="block" data-block="' .. tostring(at) .. '" data-view="' .. name .. '">' .. one.html .. "</form>"
  end, image = function(address: string): Shown.Image?
    local path = Model.place(address:gsub("%%(%x%x)", function(hex: string): string
      return string.char(tonumber(hex, 16) or 0)
    end), Model.name_of(window))
    -- A host asks for the file by a line of `ctl`, which has no place for a line break.
    if Model.kind_of(path) ~= "image" or path:find("\n", 1, true) ~= nil then return nil end
    local there = Fs.stat(path)
    if there == nil then return nil end
    return { path = path, stamp = tostring(there.mtime_ns) }
  end }, window.page)
  -- The page keeps the old text until all blocks are ready, which prevents a flash.
  window.awaits = missing
  if missing then return end
  window.blocks = blocks
  window.times = times_in(blocks, its.times)
  if start == nil or reach == nil then
    Texts.outline_sent(window, its)
    return going.paged(window, its)
  end
  -- The headings need the whole text, so they come with its end.
  going.paged(window, its, true)
  -- What reads the values of the forms waits for the whole text.
  window.stale, window.reach, window.awaits = true, reach, true
  Poll.spawn(function()
    -- The page shows this part first.
    if Clock.sleep(Clock.ms(1)) ~= nil and window.reach == reach then
      Texts.drawn(window, reach * 4)
    end
  end)
end
--- Sends the page the rendered text, unless the page already has it. With `later`, marks the text as changed and sends it a moment later.
function Texts.caught_up(window: Part, later?: boolean)
  if later == true then window.tinted = nil end
  if later ~= true then
    if window.stale == true then Texts.drawn(window) end
  elseif window.stale ~= true then
    window.stale = true
    Poll.spawn(function()
      if Clock.sleep(Clock.ms(30)) ~= nil and window.stale == true then Texts.drawn(window) end
    end)
  end
end

--- Tells the page the text of the times in the windows, or only of the time `one`.
function Texts.told_times(one?: string)
  local out: mut {string: string} = {}
  for _, window in pairs(parts) do
    for _, time in ipairs(window.times or {}) do
      if not window.rendered then break end
      if one == nil or one == time then out[time] = Shown.short(time) end
    end
  end
  if next(out) ~= nil then Model.tell({ kind = "times", times = out }) end
end

--- Tells the page the status at the right of a window's tag.
function Texts.told_status(window: Part)
  local status = window.finds or window.status or ""
  local first = window.report
  -- While a word is completed, the matches have the whole place.
  if going.completing ~= nil and going.completing!.id == window.id then
    Model.tell({ kind = "status", id = window.id, html = Complete.list(going.completing!), work = if first ~= nil then first.state else "" end, says = "" })
    return
  end
  local worked = if first ~= nil then State.worked(first, Clock.now_ns()) else nil end
  local right: mut {string} = {}
  for _, one in ipairs({ status, worked or "" }) do
    if one ~= "" then right[#right + 1] = one end
  end
  Model.tell({ kind = "status", id = window.id, html = Shown.line(table.concat(right, " · ")), work = if first ~= nil then first.state else "" end, says = if first ~= nil then State.told(first) else "" end })
end

--- Tells the page the state of a window if that state changed.
function Texts.stated(window: Part)
  Model.changed({ kind = "state", id = window.id, state = Model.state(window) })
  Texts.drawn(window, window.reach)
  Model.offer(window)
end

--- Records that the body changes to `body`. Continuous typing by the person counts as one change until the end of a line.
function Texts.remember(window: Part, body: string, person: boolean)
  local its = Updates.difference(window.body, body)
  local at, was, now = its.at, its.was, its.now
  if was == now then return end
  local steps = window.steps or {}
  window.steps, window.undone = steps, nil
  local time = if person then Clock.monotonic_ns() else 0 end
  local last = steps[#steps]
  local before, joined = window.body, false
  if last ~= nil and person and last.typed > 0 and time - last.typed < Clock.seconds(1) and last.now:sub(-1) ~= "\n" then
    local past = last.at + #last.now
    -- A letter next to an equal letter can count as inserted on either side of it.
    joined = at <= past + 1 and at + #was >= last.at - 1
    if joined then before = before:sub(1, last.at - 1) .. last.was .. before:sub(past) end
  end
  if joined then
    table.remove(steps)
    its = Updates.difference(before, body)
    at, was, now = its.at, its.was, its.now
  end
  if was ~= now then steps[#steps + 1] = { at = at, was = was, now = now, typed = time } end
  local bytes = 0
  for _, one in ipairs(steps) do
    bytes = bytes + #one.was + #one.now
  end
  while #steps > 1 and (#steps > MOST.steps or bytes > MOST.steps_bytes) do
    local first = table.remove(steps, 1)!
    bytes = bytes - #first.was - #first.now
  end
end

--- Sends the page the body of a window, or only `more`, the text that is new at its end. `anew` says that it is the output of another run.
function Texts.sent_body(window: Part, more?: string, anew?: boolean)
  local updates = window.updates or Updates.new()
  window.updates, window.tinted = updates, nil
  Texts.tabbed(window)
  if more ~= nil then
    updates:took(window.body, { at = #window.body - #more + 1, was = "", now = more })
  end
  Model.tell({ kind = if more ~= nil then "more" else "body" end, id = window.id, text = more or window.body, n = updates:sent(window.body), anew = anew })
  if window.sheet ~= nil then window.sheet!:follow(window.body) end
  if window.sections ~= nil then window.sections!:follow(window.body) end
  -- The page of a rendered text comes later, and then its marks.
  if not window.rendered then going.remarked(window) end
end

--- Returns the start of the typed text of a console after its body changes to `body`.
local function console_start(window: Part, body: string): integer
  local its = Updates.difference(window.body, body)
  return Cons.after(assert(window.console), its.at, #its.was, #its.now)
end

--- Moves the start of the typed text of a console, before its body changes to `body`.
function Texts.console_moved(window: Part, body: string)
  if window.console == nil then return end
  local its = Updates.difference(window.body, body)
  window.console = console_start(window, body)
  assert(window.cons):moved(its.at, #its.was, #its.now)
end

function Texts.set_body(window: Part, body: string, anew?: boolean, reach?: integer)
  -- The field of the page has no other line breaks, and its text must be that of the console.
  if window.console ~= nil then body = body:gsub("\r\n?", "\n") end
  Texts.console_moved(window, body)
  window.body, window.old, going.unkept = body, nil, true
  Texts.sent_body(window, nil, anew)
  Texts.drawn(window, reach)
  -- As in a tag, a completion ends when something else changes the line.
  local its = going.completing
  if its ~= nil and its.id == window.id and its.body and body:sub((window.console or #body) + 1) ~= its.tag then
    going.completed()
  end
end

--- Sends the host the ranges of the texts that a program marked, and of the words with open comments, after a change of the text or of them.
going.remarked = function(window: Part, again?: boolean)
  -- While the page of the new text is not ready, its marks are not either.
  if window.rendered and (window.page == nil or window.page_of ~= window.body) then return end
  local comments: mut {Marked.Range} = {}
  local none: {Drawing.Mark} = {}
  for _, one in ipairs(if window.sheet ~= nil then window.sheet!.marks else none end) do
    if one.kind == "comment" and one.closed ~= true and one.on.past > one.on.from then
      comments[#comments + 1] = { from = one.on.from, past = one.on.past }
    end
  end
  local marks, old = window.marks or "", window.placed
  if marks == "" and #comments == 0 and again ~= true and (old == nil or #old.its == 0) then
    return
  end
  local its = Marked.places(marks, comments, window.body, if window.rendered then window.page!.read else nil end)
  local same = old ~= nil and old.body == window.body and #old.its == #its
  if old ~= nil and same then
    for n, one in ipairs(its) do
      same = same and old.its[n]!.from == one.from and old.its[n]!.to == one.to
    end
  end
  if same and again ~= true then return end
  -- A host loses a mark whose words it saw change, so it gets them again after each change.
  window.placed = { body = window.body, its = its }
  Model.changed({ kind = "marks", id = window.id, marked = Json.array(its), units = Lines.units(window.body, #window.body) })
end

return Texts
