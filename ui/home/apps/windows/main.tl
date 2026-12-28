--- Holds the windows: the page, its columns, their windows, and the tag and the body of each. Whoever changes them does it here, by the same few
--- calls: the page for what a person does (lines of JSON on the standard streams), and any program for itself (`win`, at a port of the loopback).
---
--- Paths, below `/dev/windows` once a program can serve files:
--- - `page/tag`, `page/ctl` and `page/layout`: which columns there are, their windows, and the share of each.
--- - `ID` is the id of a window, such as `k3f9a`, or its name, such as `+Notes/body`, from the folder of the program that asks. A program that takes a file reads it and leaves it empty,
---   in one step. What happens in every window is at `page/event`.
--- - `ID/status` and `page/status` are what stands at the right of a tag, in Markdown. It is no part of the line there, so a program can keep a clock in it, or a button.
--- - A block of code called `form`, `meter` or `chart` in a rendered body shows as what the view of that name makes of it (lib/views.tl). `ID/values` is a JSON object of what stands in the forms.
---   A press there comes with the same `values`. What the person changes in a form changes the text of the body.
--- - What is written to `ID/say` goes to the program of that window as an event `line`, with the window that it comes `from`. With an `ask`, a word that the writer makes up, that
---   program can write what it answers to its own `ID/answer`, with the same `ask`, and who follows the window gets an event `answer`.
--- - `ID/tag` and `ID/ctl` of a column or a window, `ID/body` and `ID/event` of a window. What is written to `ID/add` goes to the end of the body, and
---   `ID/marks` has the texts that the window shows as marked, with an empty line between them. A text may have its place in the
---   body before it, as `#120,#140 `, for one that is there more than once.
---
--- A line in `ctl` does something. A read of `ctl` says how the window is. Two of the lines are what a person does:
--- - `press WORDS` is a press on words in the tag or on a button in the body. In a tag, all that stands after the name and before the bar are commands, whoever wrote them.
---   Those that a window has from the start are done here. Any other is an event `press` for the program of the window, if it follows `event`, or else a line for the shell.
--- - `run LINE` is a line that was typed. It is for the shell, or an event `line` for the program of the window, once that wrote `input`. Such a program begins again when
---   something comes for it and it does not run. Another line that is run in the window ends that.

local Channel = require("cosmic.channel")
local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Env = require("cosmic.env")
local Failure = require("cosmic.failure")
local Fragment = require("lib.fragment")
local Heard = require("lib.heard")
local Highlight = require("cosmic.highlight")
local Html = require("cosmic.html")
local Shown = require("lib.shown")
local Units = require("lib.units")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Net = require("cosmic.net")
local Own = require("lib.own")
local Shortcuts = require("lib.shortcuts")
local Poll = require("cosmic.poll")
local Proc = require("cosmic.proc")
local Rand = require("cosmic.rand")
local Stream = require("cosmic.stream")
local String = require("cosmic.string")
local Time = require("cosmic.time")
local sys = require("cosmic.sys")

local HOME <const> = Env.get("HOME") or "/home"
local KEPT <const> = HOME .. "/.windows.json"
--- The most bytes that a window keeps of what a program prints.
local BODY_MOST <const> = 1 << 20

--- Who follows what happens, in one window or in all, and the window that each is in.
local record Watcher
  queue: Channel.Queue<string>
  asker: string
end

--- One change of a body: at the byte `at`, `was` stood where `now` does. `typed` is when a person typed the last of it, or 0.
local record Step
  at: integer
  was: string
  now: string
  typed: integer
end

--- What a view made of a block of the text (lib/views.tl): what shows, what a press on a button gives, and the pieces of the block that the person can change.
local record Drawn
  html: string
  values: {string: Json.Value}
  fields: {{string: Json.Value}}
end

--- What Shift and a click goes on from.
local record Anchor
  unit: Units.Unit
  text: string
  count: integer
end

--- A part of the page: a column, or a window in one.
local record Part
  id: string
  mut tag: string
  --- Its share of the room.
  mut size: number
  --- The commands that the tag was last given.
  mut offered: string
  --- Set for a column.
  windows?: mut {Part}
  mut body: string
  mut rendered: boolean
  --- What a program marked in the body.
  mut marks?: string
  --- What the person marked, by notes that are not sent yet.
  mut noted?: string
  --- Whether typed lines are for its program, and what waits until that runs.
  mut input?: boolean
  mut waiting?: mut {string}
  --- The changes of the body, the last one at the end, and those that were taken back.
  mut steps?: mut {Step}
  mut undone?: mut {Step}
  --- The line that was last run here.
  mut ran?: string
  --- Whether the body has changes that no file has.
  mut changed: boolean
  mut running?: Child.Handle
  --- The key that a program asks for here: its host, how it begins, and words for the person.
  mut hidden?: string
  --- Who follows `event`.
  followers: mut {Watcher}
  --- The window that shows what the last line run from here prints.
  mut output?: string
  --- The window that began this one, until this one has something to show and gets a place on the page.
  mut waits?: string
  --- When the person ran its line, where they are to go to it.
  mut goes?: integer
  --- Whether it has no place on the page because somebody hid it, or because its program has printed nothing yet. The app List shows it.
  mut away?: boolean
  --- Whether that is only until its program has something to show.
  mut quiet?: boolean
  --- What `more` selected here, one in the other, for `less`.
  mut grown?: {Units.Unit}
  --- What Shift and a click goes on from: the first thing that clicks or `more` selected, its text, and how many clicks take such a thing.
  mut anchor?: Anchor
  --- In the notes, while the person writes about what they had selected elsewhere: whether the notes were rendered before.
  mut quoting?: boolean
  mut was_rendered?: boolean
  --- Whether the page is still to get what a rendered text shows, and the times in what it has.
  mut stale?: boolean
  mut times?: {string}
  --- What its blocks showed last, the last answer for each, and whether some are still to come.
  mut blocks?: {Drawn}
  mut recent?: mut {integer: Drawn}
  mut awaits?: boolean
  --- What stands at the right of the tag, in Markdown, as a program wrote it. It is gone when the page loads again, as the program is.
  mut status?: string
  --- What the page says of the microphone there, beside that.
  mut talks?: string
  --- Whether its program does what `Stop` asks.
  mut stops?: boolean
  --- Whether the page has colors for the text, and whether new ones are on their way.
  mut colored?: boolean
  mut coloring?: boolean
  --- The place in the text where the person was: what is selected, and what is in sight.
  mut where?: string
end

local parts: mut {string: Part} = {}
local columns: mut {Part} = {}
local page_tag = "Back Newcol Tidy List Map Talk | "
local page_status = ""
local port = 0
--- How much of each text is read for names that somebody may say.
local SAID_MOST <const> = 100 << 10
--- Whether something is to be kept.
local unkept = false

local function tell(what: {string: Json.Value})
  assert(Fs.stdout:write(assert(Json.encode(what)) .. "\n"))
end

local function changed(path: string, data: string)
  unkept = true
  tell({ path = path, data = data })
end

--- The window that notes go to. It is text, which whoever does something with it reads and empties.
local NOTES <const> = "+Notes"
--- Whether the page asked for what is done now. Only then does the cursor go where it shows.
local by_person = false

local function focus(window: Part)
  if by_person then tell({ focus = window.id }) end
end

--- What stands before the bar of a tag, and what after it.
local function halves(tag: string): string, string
  local left, right = tag:match("^([^|]*)|(.*)$")
  if left == nil or right == nil then return tag, " " end
  return left, right
end

--- The line that a tag holds after its bar.
local function after_bar(part: Part): string
  local _, right = halves(part.tag)
  return String.trim(right)
end

local WORDS <const>: {string: boolean} = { Edit = true, View = true, Get = true, Put = true, Stop = true, Del = true, New = true, Sort = true, Delcol = true, Newcol = true, Note = true, Undo = true, Redo = true, Send = true, Now = true, Hide = true, Tidy = true, Map = true, Talk = true }

--- What a window is called: the first word of its tag, unless that is a command.
local function name_of(part: Part): string
  local word = halves(part.tag):match("^%s*(%S+)") or ""
  return if WORDS[word] == true then "" else word end
end

--- Whether the window shows what a line prints, and no file.
local function prints(window: Part): boolean
  return name_of(window):match("^%+") ~= nil or name_of(window):match("/%+[^/]*$") ~= nil
end

--- Where a word is in `words`, or nil.
local function index_of(words: {string}, word: string): integer?
  for i, one in ipairs(words) do
    if one == word then return i end
  end
  return nil
end

--- The words that a tag has from here, in their order.
local OFFERED <const>: {string} = { "Edit", "View", "Stop", "Hide", "Get", "Undo", "Redo", "Put", "Del", "Send", "Now" }

--- The page counts a text in units of 16 bits, and a program in bytes: how many units the first `bytes` bytes are.
local function units_of(text: string, bytes: integer): integer
  local _, most = text:sub(1, bytes):gsub("[\xF0-\xF7]", "")
  local _, rest = text:sub(1, bytes):gsub("[\128-\xBF]", "")
  return bytes - rest + most
end

--- A command in a tag: its first byte and its last one.
local record Command
  from: integer
  last: integer
  word: string
end

--- The words of `tag` that are commands: all before the bar, but for the name of a window.
local function commands(tag: string, window: boolean): {Command}
  local out: mut {Command} = {}
  local left = halves(tag)
  for from, word in left:gmatch("()(%S+)") do
    if window and from == (left:find("%S") or 0) and WORDS[word] ~= true then continue end
    out[#out + 1] = { from = from, last = from + #word - 1, word = word }
  end
  return out
end

--- Tells which words of a tag the page is to show as commands, and what the window is called.
local function worded(id: string, tag: string, window: boolean)
  local all: mut {Json.Value} = {}
  for _, one in ipairs(commands(tag, window)) do
    all[#all + 1] = Json.array({ units_of(tag, one.from - 1), units_of(tag, one.last) })
  end
  local first = tag:match("^%s*([^%s|]+)") or ""
  tell({ words = id, name = if WORDS[first] == true then "" else first end, at = Json.array(all) })
end

local function tagged(part: Part)
  changed(part.id .. "/tag", part.tag)
  worded(part.id, part.tag, part.windows == nil)
end

--- Whether the text of the window belongs to no file and to no program, as in +Notes or +Plan, so that it is the person's to write and to send.
local function is_free(window: Part): boolean
  return window.windows == nil and prints(window) and window.ran == nil
end

--- Has the tag of a window offer the commands that do something now. All other words in it stay, and what somebody took out does not come back while it would have stayed.
local function offer(window: Part)
  local out: mut {string} = {}
  if is_free(window) or String.ends_with(name_of(window), ".md") then
    out[1] = if window.rendered then "Edit" else "View" end
  end
  if window.running ~= nil then
    out[#out + 1] = "Stop"
    if window.input ~= true then out[#out + 1] = "Hide" end
  end
  if not prints(window) then
    out[#out + 1] = "Get"
  end
  if #(window.steps or {}) > 0 then out[#out + 1] = "Undo" end
  if #(window.undone or {}) > 0 then out[#out + 1] = "Redo" end
  if window.changed and not prints(window) then out[#out + 1] = "Put" end
  out[#out + 1] = "Del"
  if is_free(window) then
    out[#out + 1] = "Send"
    out[#out + 1] = "Now"
  end
  local now, before = table.concat(out, " "), String.split(window.offered, " ")
  if now == window.offered then return end
  window.offered = now
  local left, right = halves(window.tag)
  local words: mut {string} = {}
  for word in left:gmatch("%S+") do
    -- `Note` was one of them until 2026-12-27.
    if (index_of(OFFERED, word) == nil and (word ~= "Note" or index_of(before, word) == nil)) or index_of(out, word) ~= nil then
      words[#words + 1] = word
    end
  end
  for _, word in ipairs(out) do
    if index_of(before, word) == nil and index_of(words, word) == nil then
      -- After those that come before it, or else right after the name.
      local place = if name_of(window) == "" then 0 else 1 end
      for i, one in ipairs(words) do
        local order = index_of(OFFERED, one)
        if order ~= nil and order < assert(index_of(OFFERED, word)) then place = i end
      end
      table.insert(words, place + 1, word)
    end
  end
  local tag = table.concat(words, " ") .. " |" .. right
  if tag == window.tag then return end
  window.tag = tag
  tagged(window)
end

local function state(window: Part): string
  return assert(Json.encode({ rendered = window.rendered, running = window.running ~= nil, changed = window.changed, input = window.input == true, free = is_free(window), fits = window.ran ~= nil and window.input ~= true, quoting = window.quoting == true, hidden = window.hidden or "" }))
end

--- The most bytes of a text that gets colors.
local COLORS_MOST <const> = 400 << 10

--- Gives the page the colors of a text that is not rendered, where its name says a language that is known. They come a moment later, so that what changes
--- meanwhile is colored once. A place is told as the units from the last one, and `units` says of which text it all is.
local function colored(window: Part)
  if window.windows ~= nil or window.coloring == true then return end
  window.coloring = true
  Poll.spawn(function()
    local _, _ = Clock.sleep(Clock.ms(8))
    window.coloring = nil
    local language = Highlight.language(name_of(window))
    local text = window.body
    if window.rendered or parts[window.id] ~= window then return end
    if language == nil or #text > COLORS_MOST then
      if window.colored == true then tell({ colors = window.id }) end
      window.colored = nil
      return
    end
    local at: mut {string: mut {Json.Value}} = {}
    local last: mut {string: integer} = {}
    local plain, byte, unit = text:find("[\128-\255]") == nil, 1, 0
    for _, span in ipairs(Highlight.spans(text, language)) do
      local size = span.length
      if plain then
        unit = span.offset - 1
      else
        local gap, own_text = text:sub(byte, span.offset - 1), text:sub(span.offset, span.offset + span.length - 1)
        unit, size = unit + units_of(gap, #gap), units_of(own_text, #own_text)
      end
      local all = at[span.kind] or {}
      at[span.kind] = all
      all[#all + 1] = unit - (last[span.kind] or 0)
      all[#all + 1] = size
      last[span.kind] = unit
      byte, unit = span.offset + span.length, unit + size
    end
    local out: mut {string: Json.Value} = {}
    for kind, all in pairs(at) do
      out[kind] = Json.array(all)
    end
    window.colored = true
    tell({ colors = window.id, at = out, units = units_of(text, #text) })
  end)
end

--- The views that there are, by name, and what they made of each text.
local views: mut {string: boolean} = {}
local drawings: mut {string: Drawn} = {}
local made_count = 0
--- The blocks that a view is still to draw, by window and place. A newer text takes the place of an older one.
local record Wanted
  window: string
  at: integer
  name: string
  text: string
end
local asked_for: mut {string: Wanted} = {}
local calls: Channel.Queue<true>? = nil

--- What the view `name` makes of `text`, the block number `at` of the window: the last one where that is still to come and holds nothing that the person types.
local function block_of(window: Part, at: integer, name: string, text: string): Drawn?
  local known = drawings[name .. "\n" .. text]
  if known ~= nil then return known end
  asked_for[window.id .. " " .. tostring(at)] = { window = window.id, at = at, name = name, text = text }
  if calls ~= nil then local _, _ = calls!:try_send(true) end
  local before = (window.recent or {})[at]
  return if before ~= nil and #before.fields == 0 then before else nil end
end

--- Gives the page what a rendered text shows, or the colors of one that is not rendered.
local function drawn(window: Part)
  window.stale = nil
  if not window.rendered then
    colored(window)
    return
  end
  local blocks: mut {Drawn} = {}
  local at, missing = 0, false
  local whole = if String.starts_with(window.status or "", "working") then Shown.settled(window.body) else window.body end
  local its = Shown.page(whole, function(name: string, text: string): string?
    if views[name] ~= true then return nil end
    at = at + 1
    local one = block_of(window, at, name, text)
    if one == nil then
      missing = true
      return ""
    end
    blocks[#blocks + 1] = one
    return '<form class="block" data-block="' .. tostring(at) .. '" data-view="' .. name .. '">' .. one.html .. "</form>"
  end)
  -- What the page has stays until all of it is there, so that nothing flashes.
  window.awaits = missing
  if missing then return end
  window.blocks = blocks
  window.times = its.times
  tell({ html = window.id, data = its.html })
end
--- The same, unless the page has it.
local function caught_up(window: Part)
  if window.stale == true then drawn(window) end
end

--- Tells how the times in the windows show now, or only the time `one`.
local function told_times(one?: string)
  local out: mut {string: Json.Value} = {}
  for _, window in pairs(parts) do
    if not window.rendered then continue end
    for _, time in ipairs(window.times or {}) do
      if one == nil or one == time then out[time] = Shown.short(time) end
    end
  end
  if next(out) ~= nil then tell({ times = out }) end
end

--- Tells what stands at the right of the tag of a window.
local function told_status(window: Part)
  local status, talks = if window.quoting == true then "Cmd+Enter: back" else window.status or "" end, window.talks or ""
  tell({ status = window.id, data = Shown.line(status .. (if status ~= "" and talks ~= "" then " · " else "" end) .. talks) })
end

--- Tells how a window is, once that is another.
local function stated(window: Part)
  changed(window.id .. "/state", state(window))
  drawn(window)
  offer(window)
end

--- The most bytes and changes that a window keeps to take back.
local STEPS_MOST <const>, STEPS_BYTES <const> = 200, 256 << 10

--- Where `was` and `now` differ: the one part of each that the other does not have, with its first byte.
local function difference(was: string, now: string): (integer, string, string)
  local most = math.min(#was, #now)
  local same, high = 0, most
  while same < high do
    local middle = (same + high + 1) // 2
    if was:sub(same + 1, middle) == now:sub(same + 1, middle) then
      same = middle
    else
      high = middle - 1
    end
  end
  -- A letter of several bytes is not cut.
  local function inside(text: string, at: integer): boolean
    local byte = text:byte(at)
    return byte ~= nil and byte >= 0x80 and byte < 0xC0
  end
  while same > 0 and (inside(was, same + 1) or inside(now, same + 1)) do same = same - 1 end
  local tail, top = 0, most - same
  while tail < top do
    local middle = (tail + top + 1) // 2
    if was:sub(#was - middle + 1, #was - tail) == now:sub(#now - middle + 1, #now - tail) then
      tail = middle
    else
      top = middle - 1
    end
  end
  while tail > 0 and (inside(was, #was - tail + 1) or inside(now, #now - tail + 1)) do
    tail = tail - 1
  end
  return same + 1, was:sub(same + 1, #was - tail), now:sub(same + 1, #now - tail)
end

--- Remembers that the body becomes `body`. What a person types without a pause, up to the end of a line, is one change.
local function remember(window: Part, body: string, person: boolean)
  local at, was, now = difference(window.body, body)
  if was == now then return end
  local steps = window.steps or {}
  window.steps, window.undone = steps, nil
  local time = if person then Clock.monotonic_ns() else 0 end
  local last = steps[#steps]
  local before, joined = window.body, false
  if last ~= nil and person and last.typed > 0 and time - last.typed < Clock.seconds(1) and last.now:sub(-1) ~= "\n" then
    local past = last.at + #last.now
    -- A letter beside the same letter may count as put on either side of that.
    joined = at <= past + 1 and at + #was >= last.at - 1
    if joined then before = before:sub(1, last.at - 1) .. last.was .. before:sub(past) end
  end
  if joined then
    table.remove(steps)
    at, was, now = difference(before, body)
  end
  if was ~= now then steps[#steps + 1] = { at = at, was = was, now = now, typed = time } end
  local bytes = 0
  for _, one in ipairs(steps) do
    bytes = bytes + #one.was + #one.now
  end
  while #steps > 1 and (#steps > STEPS_MOST or bytes > STEPS_BYTES) do
    local first = table.remove(steps, 1)!
    bytes = bytes - #first.was - #first.now
  end
end

local function set_body(window: Part, body: string)
  window.body = body
  changed(window.id .. "/body", body)
  drawn(window)
end

--- Tells what is marked in a window.
local function marked(window: Part)
  changed(window.id .. "/marks", (window.marks or "") .. "\n\n" .. (window.noted or ""))
end

local function add_output(window: Part, text: string)
  local first = window.body == ""
  local said = String.as_utf8(text)
  if #window.body + #said > BODY_MOST then
    set_body(window, String.as_utf8((window.body .. said):sub(-BODY_MOST // 2)))
  else
    window.body = window.body .. said
    unkept = true
    tell({ path = window.id .. "/body", add = said })
    -- What comes in many pieces is drawn some times in a second.
    if first then
      drawn(window)
    elseif window.rendered and window.stale ~= true then
      window.stale = true
      Poll.spawn(function()
        if Clock.sleep(Clock.ms(30)) ~= nil then caught_up(window) end
      end)
    end
  end
end

local function layout(): string
  local out: mut {Json.Value} = {}
  for _, column in ipairs(columns) do
    local windows: mut {Json.Value} = {}
    for _, window in ipairs(column.windows or {}) do
      windows[#windows + 1] = { id = window.id, size = window.size }
    end
    out[#out + 1] = { id = column.id, size = column.size, windows = Json.array(windows) }
  end
  return assert(Json.encode(Json.array(out)))
end

--- Who follows the page, and so all windows.
local watchers: mut {Watcher} = {}

--- Tells them that a window came or went, or that a program began.
local function listed()
  for _, one in ipairs(watchers) do
    local _, _ = one.queue:try_send('{"kind":"windows"}')
  end
end

local function laid()
  changed("page/layout", layout())
  listed()
end

--- A new id: a letter, then four letters or digits, with one digit or more, so that it is no word.
local function new_id(): string
  while true do
    local out: mut {string} = {}
    for i = 1, 5 do
      local n = assert(assert(Rand.entropy(1)):byte()) % (if i == 1 then 26 else 36 end)
      out[i] = ("abcdefghijklmnopqrstuvwxyz0123456789"):sub(n + 1, n + 1)
    end
    local id = table.concat(out)
    if id:find("%d") ~= nil and parts[id] == nil then return id end
  end
end

--- How much room there is, in pixels, as the page last said it: of the page, of the windows of a column, and of the tag and the whole text of a window.
local record Room
  tag: number
  text: number
end
local page_width = 0.0
local heights: mut {string: number} = {}
local rooms: mut {string: Room} = {}
--- About the height of a line, and of a tag.
local LINE <const>, TAG <const> = 24.0, 34.0

local function tag_height(window: Part): number
  local room = rooms[window.id]
  return if room ~= nil then math.max(room.tag, TAG) else TAG end
end

--- The place of `part` in `all`, or 0.
local function index_of_part(all: {Part}, part: Part): integer
  for i, one in ipairs(all) do
    if one == part then return i end
  end
  return 0
end

--- Has the sizes of the windows of `column` be their heights.
local function in_pixels(column: Part)
  local windows, sum = assert(column.windows), 0.0
  for _, one in ipairs(windows) do
    sum = sum + one.size
  end
  for _, one in ipairs(windows) do
    one.size = (one.size / sum) * (heights[column.id] or 800)
  end
end

--- Makes `window` larger, with lines of the windows below and above, the nearest first: half of what each has, at most. So Acme does it.
local function grow(column: Part, window: Part)
  in_pixels(column)
  local windows, at = assert(column.windows), 0
  for i, one in ipairs(windows) do
    if one == window then at = i end
  end
  local lines = math.max(window.size - tag_height(window), 0) / LINE
  local wanted = math.max(5, lines / 2) * LINE
  for k = 1, #windows do
    for _, i in ipairs({ at + k, at - k }) do
      local other = windows[i]
      if other ~= nil and wanted > 0 then
        local given = math.min(wanted, math.max(other.size - tag_height(other), 0) / 2)
        other.size, window.size, wanted = other.size - given, window.size + given, wanted - given
      end
    end
  end
end

--- Puts a new `window` into `column` by the rules of Acme: into the largest blank space below a text, if that is large. Or else it halves the window `from`, where the
--- person is, unless that is much smaller than the largest one, which it halves then.
local function put_in(column: Part, window: Part, from?: Part)
  local windows = assert(column.windows)
  if #windows == 0 then
    windows[1] = window
    return
  end
  in_pixels(column)
  local function body(one: Part): number return one.size - tag_height(one) end
  local function blank(one: Part): number
    local room = rooms[one.id]
    return if room ~= nil then body(one) - room.text else 0 end
  end
  local big, empty, own = 1, 1, 0
  for i, one in ipairs(windows) do
    -- Of two that are the same the lower one.
    if body(one) >= body(assert(windows[big])) then big = i end
    if blank(one) >= blank(assert(windows[empty])) then empty = i end
    if one == from then own = i end
  end
  local largest, free = assert(windows[big]), blank(assert(windows[empty]))
  local at, share = big, 0.0
  if free > 15 * LINE or (free > 3 * LINE and free > body(largest) / 2) then
    at, share = empty, assert(windows[empty]).size - free
  else
    local here = windows[own]
    if here ~= nil and here.size > (largest.size * 2) / 3 then at = own end
  end
  local before = assert(windows[at])
  if body(before) <= 3 * LINE then grow(column, before) end
  if share == 0 then share = before.size / 2 end
  -- The one above does not keep more than its text takes, and the new one has two lines at least.
  local room = rooms[before.id]
  if room ~= nil then share = math.min(share, tag_height(before) + room.text) end
  share = math.max(math.min(share, before.size - TAG - 2 * LINE), math.min(tag_height(before), before.size / 2))
  window.size, before.size = before.size - share, share
  table.insert(windows, at + 1, window)
  if window.size < TAG + 2 * LINE then grow(column, window) end
end

--- Takes `part` out of `all`. The one after it gets its room, or else the one before.
local function take(all: mut {Part}, part: Part)
  for i, one in ipairs(all) do
    if one == part then
      table.remove(all, i)
      local heir = all[i] or all[i - 1]
      if heir ~= nil then heir.size = heir.size + part.size end
      return
    end
  end
end

local function column_of(window: Part): Part
  if window.waits ~= nil then
    local from = parts[window.waits!]
    if from ~= nil then return if from.windows ~= nil then from else column_of(from) end end
    return assert(columns[#columns])
  end
  for _, column in ipairs(columns) do
    for _, one in ipairs(column.windows or {}) do
      if one == window then return column end
    end
  end
  error("a window with no column")
end

--- Where the person was in files whose windows are closed, by name, and in each step of their jumps.
local places: mut {string: string} = {}
local trail: mut {integer: {string: Json.Value}} = {}

--- Tells all of a part, which is new to the page.
local function told(part: Part)
  local where = part.where or places[name_of(part)]
  local at = if where ~= nil then Json.decode_object(where) else nil end
  tagged(part)
  if part.windows == nil then
    changed(part.id .. "/state", state(part))
    -- Before the text, which is then shown at that place.
    if at ~= nil then tell({ place = part.id, at = at, as = "before" }) end
    changed(part.id .. "/body", part.body)
    drawn(part)
    marked(part)
  end
end

local function new_column(): Part
  local column: Part = { id = new_id(), tag = Own.setting("column", "tag") .. " | ", size = 1, offered = "", windows = {}, body = "", rendered = false, changed = false, followers = {} }
  parts[column.id] = column
  -- It gets two fifths of the last one.
  local last = columns[#columns]
  if last ~= nil then column.size, last.size = (last.size * 2) / 5, (last.size * 3) / 5 end
  columns[#columns + 1] = column
  laid()
  told(column)
  return column
end

--- The column where the person last did something.
local active = ""
local function active_column(): Part
  local part = parts[active]
  if part ~= nil and part.windows ~= nil then return part end
  return columns[#columns] or new_column()
end

--- The column for what programs print, and for notes: the last one. The only one is not it, unless the page is narrow.
local function output_column(): Part
  -- On a phone one window fills the page, so another column takes no room there.
  if #columns == 1 and (page_width <= 600 or page_width >= 700) then return new_column() end
  return columns[#columns] or new_column()
end

local function made_window(tag: string): Part
  local window: Part = { id = new_id(), tag = tag, size = 1, offered = "", body = "", rendered = false, changed = false, followers = {} }
  parts[window.id] = window
  return window
end

local function new_window(column: Part, tag: string, from?: Part): Part
  local window = made_window(tag)
  put_in(column, window, from)
  laid()
  told(window)
  offer(window)
  return window
end

--- Gives a window that waits its place on the page.
local function appear(window: Part)
  if window.waits == nil or parts[window.id] ~= window then return end
  local from = parts[window.waits!]
  window.waits = nil
  if window.away == true then
    window.away = nil
    listed()
  end
  put_in(output_column(), window, from)
  laid()
  told(window)
  offer(window)
  if Clock.monotonic_ns() - (window.goes or 0) < Clock.seconds(5) then
    tell({ came = window.id })
  end
  window.goes = nil
end

--- The file that `name` means in a window that shows the file `beside`.
local function place(name: string, beside?: string): string
  if String.starts_with(name, "/") then return name end
  if name == "~" or String.starts_with(name, "~/") then return HOME .. name:sub(2) end
  local folder = if beside == nil or beside == "" then HOME
    elseif String.ends_with(beside, "/") then place(beside) else Fs.dirname(place(beside)) end
  return (folder:gsub("/$", "")) .. "/" .. (name:gsub("^%./", ""))
end

--- The folder that a window works in, as in Acme: that of its name. Its commands run there, names in it begin there, and what comes of it is named there.
local function folder_of(part: Part): string
  local name = name_of(part)
  if name == "" then return HOME end
  local path = place(name)
  if String.ends_with(path, "/") and path ~= "/" then return (path:gsub("/+$", "")) end
  return Fs.dirname(path)
end

--- The name of `path` in a tag, which begins at the home folder.
local function short(path: string): string
  return if String.starts_with(path, HOME .. "/") and path ~= HOME .. "/" then path:sub(#HOME + 2) else path end
end

--- What a window in the folder `from` calls the file or window `path`.
local function seen_from(path: string, from: string): string
  return if String.starts_with(path, from .. "/") and path ~= from .. "/" then path:sub(#from + 2) else path end
end

--- The window called `name`, such as `+ls`, of the folder `folder`, in small or large letters, if there is one.
local function called_so(name: string, folder: string): Part?
  local path = place(name, folder .. "/"):lower()
  for _, one in pairs(parts) do
    if one.windows == nil and prints(one) and place(name_of(one)):lower() == path then
      return one
    end
  end
  return nil
end

--- Says what went wrong in the window `+Errors` of the folder that `from` works in.
local function trouble(from: Part, text: string)
  local folder = folder_of(from)
  local window = called_so("+Errors", folder) or
    new_window(output_column(), short(folder .. "/+Errors") .. " | ", from)
  appear(window)
  add_output(window, text .. "\n")
end

--- What a file holds, or the list of a folder as links.
local function got(name: string): (string) | (nil, Failure)
  local path = place(name)
  local there, why = Fs.status(path)
  if there == nil then return nil, why end
  if there.is_dir then
    local names, unread = Fs.list(path)
    if names == nil then return nil, unread end
    local out: mut {string} = {}
    for _, one in ipairs(names) do
      if one:sub(1, 1) ~= "." then
        local shown = if assert(Fs.status(path .. "/" .. one)).is_dir then one .. "/" else one end
        out[#out + 1] = "- [" .. shown .. "](<" .. path:gsub("/$", "") .. "/" .. shown .. ">)"
      end
    end
    return table.concat(out, "\n") .. "\n"
  end
  local data, unread = Fs.read(path)
  if data == nil then return nil, unread end
  if String.as_utf8(data) ~= data then return nil, Failure.new(name .. ": is no text") end
  return data
end

local function get(window: Part): (true) | (nil, Failure)
  local name = name_of(window)
  if name == "" then return nil, Failure.new("Get: the tag has no name of a file") end
  local data, why = got(name)
  if data == nil then return nil, why end
  window.changed = false
  -- What was not saved can come back.
  remember(window, data, false)
  if data ~= window.body then set_body(window, data) end
  offer(window)
  return true
end

local function put(window: Part): (true) | (nil, Failure)
  local name = name_of(window)
  if name == "" then return nil, Failure.new("Put: the tag has no name of a file") end
  local path = place(name)
  local made, why = Fs.mkdirs(Fs.dirname(path))
  if made == nil then return nil, why end
  local ok, unwritten = Fs.write(path, window.body)
  if ok == nil then return nil, unwritten end
  window.changed = false
  stated(window)
  return true
end

local function stop(window: Part)
  local handle = window.running
  if handle ~= nil then local _, _ = sys.kill(-handle.pid, sys.SIGINT) end
end

--- Whether the window collects notes.
local function is_notes(window: Part): boolean
  return Fs.basename(name_of(window)):lower() == NOTES:lower()
end

--- Shows no notes any more in the windows of `folder`, since those are gone.
local function forget(folder: string)
  for _, one in pairs(parts) do
    if one.noted ~= nil and folder_of(one) == folder then
      one.noted = nil
      marked(one)
    end
  end
end

--- What a program in the window `asker` calls the window `part`: its name from the folder of that program, or its number.
local function called_by(part: Part, asker?: string): string
  local from = if asker ~= nil then parts[asker] else nil end
  if name_of(part) == "" then return part.id end
  return seen_from(place(name_of(part)), if from ~= nil then folder_of(from) else HOME end)
end

--- Tells an event of a window to who follows it: whether the program of that window does. Who follows all windows gets it with the `window` and its `name`.
local function happened(window: Part, event: {string: Json.Value}): boolean
  local line = assert(Json.encode(event))
  local own = false
  for _, one in ipairs(window.followers) do
    local _, _ = one.queue:try_send(line)
    own = own or one.asker == window.id
  end
  -- What was typed hidden is for the program that asked.
  if event["kind"] ~= "typed" then
    for _, one in ipairs(watchers) do
      local whole: mut {string: Json.Value} = { window = window.id, name = called_by(window, one.asker) }
      for name, value in pairs(event) do
        whole[name] = value
      end
      if one.asker ~= window.id then local _, _ = one.queue:try_send(assert(Json.encode(whole))) end
    end
  end
  return own
end

local function close(window: Part)
  stop(window)
  happened(window, { kind = "ended" })
  if window.waits == nil then take(assert(column_of(window).windows), window) end
  parts[window.id], rooms[window.id] = nil, nil
  if window.away == true then listed() end
  if is_notes(window) then forget(folder_of(window)) end
  for _, one in ipairs(window.followers) do
    one.queue:close()
  end
  local name = name_of(window)
  if name ~= "" and not prints(window) then places[name] = window.where or "{}" end
  laid()
  -- Whoever was there is again where they were when they came to it.
  local came, latest = 0, 0
  for n, one in pairs(trail) do
    local to = trail[n + 1]
    if to == nil or parts[Json.string_of(one["id"]) or ""] == nil then continue end
    latest = math.max(latest, n)
    if Json.string_of(to["id"]) == window.id then came = math.max(came, n) end
  end
  local at = trail[if came > 0 then came else latest end]
  if at ~= nil and parts[Json.string_of(at["id"]) or ""] ~= nil then
    tell({ place = Json.string_of(at["id"]) or "", at = at, as = "lost" })
  end
end

--- Takes a window from the page, and leaves what runs there and its text: the app List shows it with a button that brings it back.
local function hide(window: Part, quiet?: boolean)
  if window.waits == nil then
    local column = column_of(window)
    take(assert(column.windows), window)
    window.waits = column.id
    laid()
  end
  window.away, window.quiet, unkept = true, quiet == true, true
  listed()
end

--- Whether a window has what a program printed, which has ended, and nobody changed that.
local function is_over(window: Part): boolean
  return window.windows == nil and prints(window) and window.running == nil and window.input ~= true and #(window.steps or {}) == 0 and (window.ran ~= nil or Fs.basename(name_of(window)) == "+Errors")
end

--- The window that `name` means, if one shows that: by its number, by its name, or by the file that it shows.
local function window_of(name: string, beside_name?: string): Part?
  local known = parts[name]
  if known ~= nil and known.windows == nil then return known end
  local path = place(name, beside_name)
  if Fs.basename(path):sub(1, 1) == "+" then return called_so(path, HOME) end
  for _, one in pairs(parts) do
    if one.windows == nil and name_of(one) ~= "" and place(name_of(one)) == path then
      return one
    end
  end
  return nil
end

--- Whether the text called `name` is Markdown.
local function is_markdown(name: string): boolean
  return String.ends_with(name, ".md") or Fs.basename(name):sub(1, 1) == "+"
end

--- Where the unit number `units` of a text begins, in bytes.
local function byte_of(text: string, units: integer): integer
  if text:find("[\128-\255]") == nil then return math.min(units, #text) end
  -- The piece of the text that it is in, and then the place there.
  local at, left = 0, units
  while at < #text do
    local its = units_of(text:sub(at + 1, at + 4096), 4096 - math.max(at + 4096 - #text, 0))
    if its >= left then break end
    at, left = at + 4096, left - its
  end
  local piece = text:sub(at + 1, at + 4096)
  local low, high = 0, #piece
  while low < high do
    local middle = (low + high) // 2
    if units_of(piece, middle) < left then low = middle + 1 else high = middle end
  end
  -- A letter of several bytes counts from its first one, so the rest of it is still to pass.
  local past = math.min(at + low, #text)
  while (text:byte(past + 1) or 0) // 64 == 2 do
    past = past + 1
  end
  return past
end

--- Which line of `text` the byte `at` is on, and the first byte of the line `line`.
local function line_at(text: string, at: integer): integer
  local _, breaks = text:sub(1, at - 1):gsub("\n", "")
  return breaks + 1
end
local function line_start(text: string, line: integer): integer
  local at = 1
  for _ = 2, line do
    local _, past = text:find("\n", at, true)
    if past == nil then break end
    at = past + 1
  end
  return at
end
local function lines_between(text: string, from: integer, to: integer): string
  local first, last = line_at(text, from), line_at(text, to)
  return tostring(first) .. (if last > first then "," .. tostring(last) else "" end)
end

--- The parts of an address: its name, its lines, and the fragment (fragment.tl) that says which words are meant.
local function address_of(address: string): string, string, string
  local head, fragment = address:match("^(.-)(#:~:text=.+)$")
  -- A fault names a column after the line, as in main.tl:12:5.
  local whole = (head or address):gsub(":$", ""):gsub("^(.+:%d+):%d+$", "%1")
  local name, lines = whole:match("^(.+):(%d[%d,]*)$")
  return name or whole, lines or "", fragment or ""
end

--- `text` with the address of each note as it is now: its fragment says where that belongs.
local function fresh(text: string, beside_name: string): string
  return (text:gsub("%[[^%]\n]*%]%(<%./([^>\n]+#:~:text=[^>\n]+)>%)", function(address: string): string
    local name, lines, fragment = address_of(address)
    local window = window_of(name, beside_name)
    local file, _ = got(place(name, beside_name))
    local body = if window ~= nil then window.body else file or "" end
    local found = Fragment.find(body, fragment, line_start(body, math.tointeger(tonumber(lines:match("^%d+") or "")) or 1), is_markdown(name))
    if found ~= nil then lines = lines_between(body, found.from, found.to) end
    return "[" .. name .. ":" .. lines .. "](<./" .. name .. ":" .. lines .. fragment .. ">)"
  end))
end

--- Has the page light up what is new in a body, and show it: `bytes` from the byte `at`, or the place where a text is gone.
local function light(window: Part, at: integer, bytes: integer)
  caught_up(window)
  tell({ light = window.id, start = units_of(window.body, at - 1), ["end"] = units_of(window.body, at - 1 + bytes) })
end

--- Has the page show a window, and the part of it that `lines`, such as `5` or `5,7`, and `fragment` say.
local function show(window: Part, lines: string, fragment: string)
  if lines == "" and fragment == "" then
    focus(window)
    return
  end
  local body = window.body
  local first = math.tointeger(tonumber(lines:match("^%d+") or "")) or 1
  local last = math.tointeger(tonumber(lines:match(",(%d+)") or "")) or first
  local from, to = line_start(body, first), 0
  to = math.max((body:find("\n", line_start(body, last), true) or (#body + 1)) - 1, from)
  if fragment ~= "" then
    local found = Fragment.find(body, fragment, from, is_markdown(name_of(window)))
    if found ~= nil then
      from, to = found.from, found.to
    elseif by_person then
      trouble(window, name_of(window) .. (if lines ~= "" then ":" .. lines else "" end) .. ": the words of that address are not there any more")
    end
  end
  caught_up(window)
  tell({ show = window.id, start = units_of(body, from - 1), ["end"] = units_of(body, to), jump = by_person })
end

--- What sort of text a window has, for what is a sentence in it.
local function sort_of(window: Part): Units.Kind
  local kind = Units.kind(name_of(window))
  return if window.rendered or (kind == "output" and (is_free(window) or window.input == true)) then "prose" else kind end
end

--- The numbers in `rest`.
local function numbers(rest: string): {integer}
  local out: mut {integer} = {}
  for word in rest:gmatch("%d+") do
    out[#out + 1] = math.tointeger(tonumber(word)) or 0
  end
  return out
end

--- Has the page select a part of a text.
local function selects(window: Part, unit: Units.Unit)
  caught_up(window)
  tell({ select = window.id, start = units_of(window.body, unit.from - 1), ["end"] = units_of(window.body, unit.past - 1), mine = by_person })
end

--- Keeps `unit`, which COUNT clicks take, for Shift and a click.
local function anchored(window: Part, unit: Units.Unit, count: integer)
  window.anchor = { unit = unit, text = window.body:sub(unit.from, unit.past - 1), count = count }
end

--- `reach AT`: selects from what was selected first up to the same sort of thing at AT, and all of that.
local function reach(window: Part, rest: string): (true) | (nil, Failure)
  local at = numbers(rest)[1]
  if at == nil then return nil, Failure.new("reach: no place, as in `reach 120`") end
  local body, anchor = window.body, window.anchor
  local unit = Units.click(body, sort_of(window), byte_of(body, at) + 1, if anchor ~= nil then anchor.count else 2 end, window.rendered)
  if unit == nil then return true end
  -- The text may be another one since.
  if anchor ~= nil and body:sub(anchor.unit.from, anchor.unit.past - 1) == anchor.text then
    local first = anchor.unit
    unit = { from = math.min(first.from, unit.from), past = math.max(first.past, unit.past), level = first.level }
  else
    anchored(window, unit, if anchor ~= nil then anchor.count else 2 end)
  end
  window.grown = { unit }
  selects(window, unit)
  return true
end

--- `select AT COUNT [TO]`: what COUNT clicks at the place AT take, up to the same at TO. A place is a number of units of 16 bits, as the page counts.
local function click(window: Part, rest: string): (true) | (nil, Failure)
  local all = numbers(rest)
  local at, times, to = all[1], all[2], all[3]
  if at == nil then return nil, Failure.new("select: no place, as in `select 120 2`") end
  local body, kind = window.body, sort_of(window)
  local unit = Units.click(body, kind, byte_of(body, at) + 1, times or 2, window.rendered)
  if unit == nil then return true end
  anchored(window, unit, times or 2)
  if to ~= nil then
    local byte = byte_of(body, to) + 1
    local other = if byte >= unit.from and byte < unit.past then nil else Units.click(body, kind, byte, times or 2, window.rendered) end
    if other ~= nil then
      unit = { from = math.min(unit.from, other.from), past = math.max(unit.past, other.past), level = unit.level }
    end
  end
  window.grown = { unit }
  selects(window, unit)
  return true
end

--- `more START END`: selects the next larger thing around that, and `less` goes back.
local function larger(window: Part, rest: string): (true) | (nil, Failure)
  local all = numbers(rest)
  local start, after = all[1], all[2]
  if start == nil then return nil, Failure.new("more: no place, as in `more 120 125`") end
  local from, past = byte_of(window.body, start) + 1, byte_of(window.body, after or start) + 1
  local grown: mut {Units.Unit} = {}
  local last = if window.grown ~= nil then window.grown![#window.grown!] else nil end
  if last ~= nil and last.from == from and last.past == past then
    grown = { table.unpack(window.grown!) }
  else
    grown[1] = { from = from, past = past, level = 2 }
  end
  local unit = Units.larger(window.body, sort_of(window), from, past, window.rendered)
  if unit == nil then return true end
  grown[#grown + 1] = unit
  window.grown = grown
  anchored(window, unit, unit.level)
  selects(window, unit)
  return true
end
local function smaller(window: Part)
  local grown = { table.unpack(window.grown or {}) }
  if #grown < 2 then return end
  table.remove(grown)
  window.grown = grown
  local unit = assert(grown[#grown])
  anchored(window, unit, unit.level)
  selects(window, unit)
end

--- Opens `address`, a name or a name and its lines as `home.md:5,7`, or those and a fragment, in a window beside `from`, or finds the one that shows it.
local function open(from: Part, address: string, begin?: boolean): (true) | (nil, Failure)
  local name, lines, fragment = address_of(address)
  -- A fault in an app names its file from the folder of the app.
  if not String.starts_with(name, "/") and Fs.stat(place(name, name_of(from))) == nil then
    for word in (from.ran or ""):gmatch("[%w_-]+") do
      local there = Own.app(word) .. "/" .. name
      if Fs.stat(there) ~= nil then
        name = there
        break
      end
    end
  end
  local path = place(name, name_of(from))
  local shown = window_of(name, name_of(from))
  if shown ~= nil then
    appear(shown)
    if not by_person and not prints(shown) and not shown.changed then
      local ok, unread = get(shown)
      if ok == nil then return nil, unread end
    end
    local column = column_of(shown)
    in_pixels(column)
    if shown.size - tag_height(shown) < 2 * LINE then
      grow(column, shown)
      laid()
    end
    show(shown, lines, fragment)
    return true
  end
  local called = short(path)
  local data, why = got(called)
  local begins = data == nil and Fs.lstat(path) == nil and not String.ends_with(called, "/")
  if begins and begin ~= true then
    return nil, Failure.new(called .. ": there is no such file. To begin it, run the line: New " .. called)
  end
  if data == nil and not begins then return nil, why end
  local window = new_window(if from.windows ~= nil then from else column_of(from) end, called .. " | ", if from.windows == nil then from else nil end)
  window.rendered = not begins and (String.ends_with(called, ".md") or String.ends_with(called, "/"))
  -- No file has it before the first `Put`.
  window.changed = begins
  stated(window)
  set_body(window, data or "")
  show(window, lines, fragment)
  return true
end

--- Opens a window for each file in `names`, which need not be there yet, or an empty one without a name.
local function begin(from: Part, names: string): (true) | (nil, Failure)
  if names == "" then
    focus(new_window(if from.windows ~= nil then from else column_of(from) end, " | ", if from.windows == nil then from else nil end))
    return true
  end
  for name in names:gmatch("%S+") do
    local ok, why = open(from, name, true)
    if ok == nil then return nil, why end
  end
  return true
end

--- What each line of the shell has: a command for each app, which runs in the folder of the app and goes from there to FROM (lib/link.tl), and scripts that have them too.
local function shell_commands(): string
  local out: mut {string} = {}
  for _, name in ipairs(Own.apps()) do
    local folder = Own.app(name)
    Own.link(folder)
    out[#out + 1] = name .. '() { (cd ' .. folder .. ' && FROM="$OLDPWD" cosmic main.tl "$@"); }\n'
  end
  out[#out + 1] = 'sh() { case "$1" in -*|"") cosmic sh "$@" ;; */*) cosmic sh -c "$COMMANDS . \\"\\$0\\"" "$@" ;; *) cosmic sh -c "$COMMANDS . \\"./\\$0\\"" "$@" ;; esac; }\n'
  return table.concat(out)
end

--- `name`, or with a number after it where a window has that name whose program takes lines, so that each agent has a name of its own.
local function free_name(name: string): string
  local free, count = name, 1
  while true do
    local there = called_so(free, HOME)
    if there == nil or there.input ~= true then return free end
    count = count + 1
    free = name .. tostring(count)
  end
end

--- The window where the last line of the shell began.
local begun = ""

--- Runs `line` by the shell. What it prints is shown in a window of its own, whose tag keeps the line, so that it can be run there again.
local function shell(from: Part, line: string, apart?: boolean, values?: {string: Json.Value})
  local called = short(folder_of(from) .. "/+" .. (line:match("^[%w_.-]+") or "sh"))
  -- A window whose program has ended is used again: by the same line, or by one that begins with the same word.
  local known: Part? = nil
  for _, one in pairs(parts) do
    if name_of(one) ~= called or not is_over(one) then continue end
    if one.ran == line then
      known = one
      break
    elseif apart ~= true then
      known = one
    end
  end
  local window = if from.windows == nil and prints(from) and apart ~= true then from
    elseif known ~= nil then known
    else made_window(free_name(called) .. " | " .. line) end
  if window ~= from and window ~= known then window.waits = from.waits or from.id end
  if window == known and window ~= from and after_bar(window) ~= line then
    window.tag = halves(window.tag):gsub("%s*$", "") .. " | " .. line
    tagged(window)
  end
  if window ~= from then from.output = window.id end
  if window.running ~= nil then stop(window) end
  begun = window.id
  -- The page brings what the line of a person prints in sight, where that comes soon.
  if by_person and window ~= from then
    window.goes = Clock.monotonic_ns()
    if window.waits == nil then tell({ came = window.id }) end
  end
  local env = Env.all()
  local cwd = folder_of(from)
  env["PWD"], env["WINDOWID"], env["WINDOWS"], env["COMMANDS"] = cwd, window.id, tostring(port), shell_commands()
  -- What stands in the forms of the window are variables of the line.
  for name, value in pairs(values or {}) do
    local word = name:gsub("[^%w_]", "_")
    if word:find("^[%a_]") ~= nil then env[word] = tostring(value) end
  end
  local script = assert(env["COMMANDS"]) .. line
  local handle, why = Child.start({ assert(Proc.executable()), "sh", "-c", script },
    { cwd = cwd, env = env, stdin = "null", stdout = "stream", stderr = "stdout", timeout_ns = Child.FOREVER })
  -- What takes lines goes on with its text when it begins again, as an agent does with its transcript.
  if window.ran ~= line then window.input = nil end
  window.ran = line
  if window.input ~= true then
    window.steps, window.undone = nil, nil
    set_body(window, "")
  end
  if handle == nil then
    appear(window)
    add_output(window, tostring(why) .. "\n")
    return
  end
  window.running, window.rendered = handle, false
  stated(window)
  listed()
  -- A command that runs on is a hidden window, so that it can be found and stopped. Only what it prints or draws needs a window.
  Poll.spawn(function()
    if Clock.sleep(Clock.seconds(1)) ~= nil and window.running == handle and window.waits ~= nil and window.away ~= true then
      hide(window, true)
    end
  end)
  Poll.spawn(function()
    local out = assert(handle.stdout_stream)
    while true do
      local data = out:read(65536)
      if data == nil or data == false then break end
      if parts[window.id] ~= nil and window.running == handle then
        if window.away ~= true or window.quiet == true then appear(window) end
        add_output(window, data)
      end
    end
    local result = handle:wait()
    if window.running ~= handle then return end
    window.running, window.hidden, window.stops = nil, nil, nil
    if parts[window.id] == nil then return end
    if window.status ~= nil then
      window.status = nil
      told_status(window)
    end
    happened(window, { kind = "ended" })
    local status = if result ~= nil then Child.shell_status(result) else 1 end
    if status ~= 0 and not (window.input == true and status == 130) then
      appear(window)
      add_output(window, "exit " .. tostring(status) .. "\n")
    end
    if window.waits ~= nil then
      -- It said nothing, so nothing shows it.
      parts[window.id] = nil
      if window.away == true then listed() end
      return
    end
    if window ~= from and window.body == "" and status == 0 and window.input ~= true and #window.followers == 0 then
      -- Its old text is gone, and there is no new one.
      close(window)
      return
    end
    stated(window)
  end)
end

--- A press that waits for the plumber.
local record Press
  text: string
  window: string
  person: boolean
end
local presses: Channel.Queue<Press>? = nil

local function plumb(from: Part, rest: string)
  local _, _ = assert(presses):try_send({ text = rest, window = from.waits or from.id, person = by_person })
end

--- Runs the views, all in one program, which is made here with a `require` for each: `~/views/NAME.tl` draws the blocks called NAME. It begins with the first block, and again when a view changes.
local function viewing()
  local ROOT <const> = HOME .. "/.views"
  local running: Child.Handle? = nil
  local each: (function(): string?)? = nil
  local stamp = ""
  --- What is wrong with a view that does not compile, by its name.
  local broken: mut {string: string} = {}
  local function start(): (true) | (nil, string)
    assert(Fs.mkdirs(ROOT))
    for _, name in ipairs({ "lib", "views" }) do
      if Fs.lstat(ROOT .. "/" .. name) ~= nil then assert(Fs.remove(ROOT .. "/" .. name)) end
      assert(Fs.symlink(Own.path(name), ROOT .. "/" .. name))
    end
    local all: mut {string} = {}
    for name in pairs(views) do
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
  --- The answer for one block, or what went wrong.
  local function answer(name: string, text: string): ({string: Json.Value}) | (nil, string)
    for _ = 1, 20 do
      if broken[name] ~= nil then return nil, broken[name] or "" end
      if running == nil then
        local ok, why = start()
        if ok == nil then return nil, why end
      end
      local handle, next_line = assert(running), assert(each)
      local _, _ = assert(handle.stdin_stream):write(assert(Json.encode({ name = name, text = text })) .. "\n")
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
      if slow then return nil, "views/" .. name .. ".tl: it did not end in 10 seconds" end
      -- The views that do compile draw without the one that does not.
      local found = false
      for bad in said:gmatch("views/([%w_]+)%.tl:%d") do
        if broken[bad] == nil then
          broken[bad], found = said, true
        end
      end
      if not found then return nil, said end
    end
    return nil, "the views do not start"
  end
  --- The names of the views, and what says whether one changed.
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
    stamp, views, drawings, made_count, broken = all, there, {}, 0, {}
    ended()
    if first then return end
    for _, one in pairs(parts) do
      if one.windows == nil and one.rendered then
        one.recent = nil
        drawn(one)
      end
    end
  end
  look()
  local looking = Poll.spawn(function()
    while Clock.sleep(Clock.ms(300)) ~= nil do
      look()
    end
  end)
  local queue: Channel.Queue<true> = Channel.new({ capacity = 1, overflow = "drop_newest" })
  calls = queue
  -- What was drawn before this ran.
  for _, one in pairs(parts) do
    if one.windows == nil and one.rendered then drawn(one) end
  end
  while true do
    local key, one = next(asked_for)
    if key == nil or one == nil then
      local more = queue:receive()
      if more == nil or more == false then break end
      continue
    end
    asked_for[key] = nil
    local got_it, why = answer(one.name, one.text)
    local fault = if got_it == nil then why elseif got_it["error"] ~= nil then Json.string_of(got_it["error"]) or "" else nil end
    local its: Drawn = { html = "", values = {}, fields = {} }
    if fault ~= nil or got_it == nil then
      its = { html = '<pre class="fault">' .. Html.raw(Html.escape(tostring(fault))) .. "</pre><pre>" .. Html.raw(Html.escape(one.text)) .. "</pre>", values = {}, fields = {} }
    else
      local fields: mut {{string: Json.Value}} = {}
      for i, field in ipairs(Json.array_of(got_it["fields"]) or {}) do
        fields[i] = Json.object_of(field) or {}
      end
      its = { html = Json.string_of(got_it["html"]) or "", values = Json.object_of(got_it["values"]) or {}, fields = fields }
    end
    made_count = made_count + 1
    if made_count > 1000 then drawings, made_count = {}, 1 end
    drawings[one.name .. "\n" .. one.text] = its
    local window = parts[one.window]
    if window ~= nil then
      local recent = window.recent or {}
      recent[one.at] = its
      window.recent = recent
      drawn(window)
    end
  end
  looking:cancel()
  ended()
end

--- Runs the plumber, a program that says what each press means: the person's own, or else the one that came with this.
local function plumbing()
  local OWN <const>, FIRST <const> = Own.path("apps/plumb/main.tl"), Own.CAME .. "/apps/plumb/main.tl"
  local running: Child.Handle? = nil
  local lines: (function(): string?)? = nil
  local source = ""
  --- What the plumber at `path`, whose text is `now`, says to `line`, or nil and what it printed.
  local function said(path: string, now: string, line: string): (string) | (nil, string)
    if running == nil or source ~= now then
      if running ~= nil then local _, _ = sys.kill(running!.pid, sys.SIGKILL) end
      local handle, why = Child.start({ assert(Proc.executable()), "main.tl" }, { cwd = Fs.dirname(path), stdin = "stream", stdout = "stream", stderr = "stdout", timeout_ns = Child.FOREVER })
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
  -- It starts before the first press, which then does not wait for that.
  local _, _ = said(if own() ~= nil then OWN else FIRST end, own() or first, "")
  while true do
    local press = assert(presses):receive()
    if press == nil or press == false then break end
    local from = parts[press.window] or active_column()
    local line = assert(Json.encode({ text = press.text, window = from.id, name = name_of(from), folder = folder_of(from) }))
    local mine = own()
    local answer, why = said(if mine ~= nil then OWN else FIRST end, mine or first, line)
    if answer == nil and mine ~= nil then
      trouble(from, why:gsub("%f[%w/]main%.tl:", "apps/plumb/main.tl:") .. "\nThe plumber that came with this does it in place of yours.")
      answer, why = said(FIRST, first, line)
    end
    by_person = press.person
    local verb, what = (answer or ("open " .. press.text)):match("^(%a+) (.+)$")
    local ok, unopened: true?, Failure? = true, nil
    if verb == "open" and what ~= nil then
      ok, unopened = open(from, what)
    elseif verb == "browse" and what ~= nil then
      tell({ browse = what })
    elseif verb == "run" and what ~= nil then
      shell(from, what)
    end
    if ok == nil then
      trouble(from, tostring(unopened))
    end
  end
end

--- Sets what stands after the bar of a tag.
local function set_line(window: Part, line: string)
  local left = halves(window.tag)
  window.tag = left .. "| " .. line
  tagged(window)
end

--- A new window called `name`, where output goes.
local function beside(name: string): Part
  return new_window(output_column(), name .. " | ")
end

--- Keeps `event` for the program of `window`, which begins again if it does not run.
local function wake(window: Part, event: {string: Json.Value})
  -- Its program may be one of another window, and then it heard that.
  if window.ran == nil then return end
  local waiting = window.waiting or {}
  local line = assert(Json.encode(event))
  waiting[#waiting + 1] = line
  window.waiting = waiting
  if window.running == nil then shell(window, window.ran or "") end
end

--- What the page needs to mark what was selected: its place in the text, where that is known, and the words.
local function mark_of(what: {string: Json.Value}): string
  local start, last = Json.integer_of(what["start"]), Json.integer_of(what["end"])
  local text = (String.trim(Json.string_of(what["text"]) or ""):gsub("\n+", "\n"))
  return (if start ~= nil and last ~= nil and text ~= "" then "#" .. tostring(start) .. ",#" .. tostring(last) .. " " else "" end) .. text
end

--- Adds a note to the window `+Notes` of the folder: the address, what was selected as a quotation, and the words.
local function note_of(window: Part, what: {string: Json.Value}): string
  local words, chosen = Json.string_of(what["words"]) or "", String.trim(Json.string_of(what["text"]) or "")
  local folder = folder_of(window)
  local name = if name_of(window) == "" then window.id else seen_from(place(name_of(window)), folder) end
  local start, past = Json.integer_of(what["start"]), Json.integer_of(what["end"])
  local out = "[" .. name .. "](<./" .. name .. ">)\n"
  if start ~= nil and past ~= nil then
    local from, to = byte_of(window.body, start) + 1, byte_of(window.body, past)
    local lines = lines_between(window.body, from, to)
    out = "[" .. name .. ":" .. lines .. "](<./" .. name .. ":" .. lines .. Fragment.make(window.body, from, to, is_markdown(name)) .. ">)\n"
  end
  if chosen ~= "" then
    out = out .. "\n> " .. chosen:gsub("\n+", "\n> ") .. "\n"
    window.noted = (window.noted or "") .. "\n\n" .. mark_of(what)
    marked(window)
  end
  if words ~= "" then out = out .. "\n" .. words .. "\n" end
  return out
end

--- Puts a note into the notes of the folder: JSON with the `words` of the person, and the `text` and the place of what is selected. Gives the window of the notes.
local function noted_in(window: Part, what: {string: Json.Value}): Part
  local folder = folder_of(window)
  local out = note_of(window, what)
  local notes = called_so(NOTES, folder)
  if notes == nil then
    notes = beside(short(folder .. "/" .. NOTES))
    notes.rendered = true
    stated(notes)
  end
  -- A note is a paragraph of its own, also after words that somebody wrote there.
  local gap = if notes.body == "" or String.ends_with(notes.body, "\n\n") then "" elseif String.ends_with(notes.body, "\n") then "\n" else "\n\n" end
  add_output(notes, gap .. out .. "\n")
  return notes
end
local function note(window: Part, text: string): (true) | (nil, Failure)
  local what, why = Json.decode_object(text)
  if what == nil then return nil, why end
  happened(noted_in(window, what), { kind = "body" })
  return true
end

--- `quote WHAT`: puts what is selected into the notes, and goes there, so that the person writes what they think of it below. With nothing selected it only goes to the notes, where there are some.
local function quote(window: Part, text: string): (true) | (nil, Failure)
  local what, why = Json.decode_object(text)
  if what == nil then return nil, why end
  if String.trim(Json.string_of(what["text"]) or "") == "" then
    local there = called_so(NOTES, folder_of(window))
    if there ~= nil and there.body ~= "" then
      appear(there)
      focus(there)
    end
    return true
  end
  local notes = noted_in(window, what)
  appear(notes)
  if notes.quoting ~= true then notes.was_rendered = notes.rendered end
  notes.quoting, notes.rendered = true, false
  stated(notes)
  told_status(notes)
  tell({ write = notes.id })
  return true
end

--- `noted`: the person is done with the words below a quote, and leaves the notes. Who reads the notes hears of it now, and not before.
local function noted(notes: Part)
  if notes.quoting ~= true then return end
  notes.quoting, notes.rendered = nil, notes.was_rendered == true
  stated(notes)
  told_status(notes)
  if notes.body ~= "" then happened(notes, { kind = "body" }) end
end

--- What is being said into a window, and where it goes: into the body, or into the line after the bar.
local record Saying
  window: Part
  in_body: boolean
  --- What stood there, with the words between the two.
  before: string
  after: string
  --- The body as it was, for `Undo`.
  was: string
  --- What stands there now. Where that is another, a person or a program changed it, and the words are not wanted any more.
  mut now: string
  prose: boolean
  names: Heard.Names
end
local saying: Saying? = nil

--- The names that somebody may say in a window: its files, the windows, the commands, and what stands in the texts on the page.
local function said_names(window: Part): Heard.Names
  local names: mut {string: string} = {}
  Heard.own(names, Own.text("words"))
  for _, one in pairs(parts) do
    Heard.add(names, (halves(one.tag)))
  end
  local files, _ = Fs.list(folder_of(window))
  for _, name in ipairs(files or {}) do
    Heard.add(names, name)
  end
  Heard.add(names, window.body:sub(-SAID_MOST))
  for _, one in pairs(parts) do
    if one ~= window and one.windows == nil then Heard.add(names, one.body:sub(-SAID_MOST)) end
  end
  return names
end

--- `talk WHERE`: somebody speaks into the window. WHERE is JSON of the page: `body`, whether typing would go into the body; `start` and `end`, what is selected there;
--- `fresh`, whether the line after the bar is still to run; `asking`, whether it has words for a note. Without WHERE the page is to listen.
local function talk(window: Part, rest: string): (true) | (nil, Failure)
  if rest == "" then
    tell({ talk = window.id })
    return true
  end
  local what, why = Json.decode_object(rest)
  if what == nil then return nil, why end
  local in_body = what["body"] == true
  window.talks = "listening"
  told_status(window)
  if in_body then
    local body = window.body
    local start, past = byte_of(body, Json.integer_of(what["start"]) or 0), byte_of(body, Json.integer_of(what["end"]) or 0)
    saying = { window = window, in_body = true, before = body:sub(1, start), after = body:sub(past + 1), was = body, now = body, prose = is_free(window) or is_markdown(name_of(window)), names = said_names(window) }
    return true
  end
  local line = if what["fresh"] == true then after_bar(window) else "" end
  saying = { window = window, in_body = false, before = line, after = "", was = "", now = after_bar(window), prose = what["asking"] == true or window.input == true, names = said_names(window) }
  return true
end

--- `heard WORDS`: what was said until now, as JSON: `text`, and `last` where no more comes.
local function words_came(window: Part, rest: string): (true) | (nil, Failure)
  local what, why = Json.decode_object(rest)
  if what == nil then return nil, why end
  local one, last = saying, what["last"] == true
  if one == nil or one.window ~= window then return true end
  if one.now ~= (if one.in_body then window.body else after_bar(window) end) then
    saying, window.talks = nil, nil
    told_status(window)
    tell({ hush = true })
    return true
  end
  local text = Heard.mend(String.trim(String.as_utf8(Json.string_of(what["text"]) or "")), one.names, one.prose)
  local gap = if text ~= "" and one.before ~= "" and one.before:find("%s$") == nil then " " else "" end
  local tail = if text ~= "" and one.after:find("^[%w\128-\255]") ~= nil then " " else "" end
  local whole = if text == "" and not one.in_body then one.now else one.before .. gap .. text .. tail .. one.after end
  one.now = whole
  if one.in_body then
    if last then
      -- All that was said is one change.
      window.body = one.was
      remember(window, whole, false)
      if whole ~= one.was and not prints(window) then window.changed = true end
    end
    if window.body ~= whole or last then set_body(window, whole) end
    if last then
      stated(window)
      colored(window)
      happened(window, { kind = "body", typed = true })
    end
  elseif whole ~= after_bar(window) then
    set_line(window, whole)
  end
  if last then
    saying = nil
    window.talks = if text ~= "" and not one.in_body then "[Enter](!Enter)" else nil end
    told_status(window)
    local past = #one.before + #gap + #text
    tell({ said = window.id, body = one.in_body, at = units_of(whole, past) })
  end
  return true
end

--- Takes the last change of the body back, or makes it again where `again` is set.
local function undo(window: Part, again: boolean): (true) | (nil, Failure)
  local from, to = window.steps or {}, window.undone or {}
  if again then from, to = to, from end
  local step = table.remove(from)
  if step == nil then return true end
  local old, new = step.now, step.was
  if again then old, new = new, old end
  if window.body:sub(step.at, step.at + #old - 1) ~= old then
    -- A program wrote over it.
    window.steps, window.undone = nil, nil
    offer(window)
    return nil, Failure.new((if again then "Redo" else "Undo" end) .. ": the text there is another one now")
  end
  to[#to + 1] = { at = step.at, was = step.was, now = step.now, typed = 0 }
  window.steps, window.undone = if again then to else from end, if again then from else to end
  set_body(window, window.body:sub(1, step.at - 1) .. new .. window.body:sub(step.at + #old))
  if not prints(window) then
    local saved = if name_of(window) ~= "" then got(name_of(window)) else nil end
    window.changed = saved ~= window.body
  end
  stated(window)
  light(window, step.at, #new)
  happened(window, { kind = "body", how = if again then "redo" else "undo" end, was = old, now = new })
  return true
end

--- The window whose program the person talked to last.
local spoken = ""

--- Where the notes in `window` go: to the program that the line of its tag names, or else to the one that the person talked to last, or else to the last one that takes lines.
local function reader(window: Part): Part?
  local named = after_bar(window)
  if named ~= "" then
    local there = window_of(named, name_of(window))
    if there ~= nil and there.input == true then return there end
  end
  local last = parts[spoken]
  if last ~= nil and last.input == true then return last end
  local found: Part? = nil
  for _, column in ipairs(columns) do
    for _, one in ipairs(column.windows or {}) do
      if one.input == true then found = one end
    end
  end
  return found
end

--- Says at the right of each window that has the word `Send` where that goes.
local function addressed()
  for _, one in pairs(parts) do
    if one.windows ~= nil or one.ran ~= nil or (not is_free(one) and (" " .. halves(one.tag) .. " "):find(" Send ", 1, true) == nil) then
      continue
    end
    local to = reader(one)
    local status = if to ~= nil then "to [" .. called_by(to, one.id) .. "](<" .. called_by(to, one.id) .. ">)" else "" end
    if status ~= (one.status or "") then
      one.status = status
      told_status(one)
    end
  end
end

--- Gives a text to the program that reads what the person sends, such as an agent: what is selected, as JSON like that of a note; or with `notes` all that stands in the notes of the
--- folder; or else the line of a window whose program takes lines, or all of the text. A text that is the person's alone is empty after that, in one step, so what they type next is for the next
--- time. With `now` the program is to stop what it does and take this first.
local function send(window: Part, rest: string, now: boolean): (true) | (nil, Failure)
  local from = window
  if rest == "notes" then
    local notes = called_so(NOTES, folder_of(window))
    if notes == nil then return true end
    from = notes
  end
  local what: {string: Json.Value}? = nil
  if String.starts_with(rest, "{") then
    local got_it, why = Json.decode_object(rest)
    if got_it == nil then return nil, why end
    what = got_it
  end
  local takes = from.input == true and what == nil
  local text = if what ~= nil then note_of(from, what) elseif takes then after_bar(from) else fresh(from.body, name_of(from)) end
  --- What stays of a text that is the person's alone.
  local left = ""
  if what ~= nil and is_free(from) then
    local start, past = byte_of(from.body, Json.integer_of(what["start"]) or 0), byte_of(from.body, Json.integer_of(what["end"]) or 0)
    text = fresh(from.body:sub(start + 1, past), name_of(from))
    left = from.body:sub(1, start) .. from.body:sub(past + 1)
  end
  text = String.trim(text)
  if text == "" then return true end
  local to = if takes then from else reader(from) end
  if to == nil then
    -- The page may have emptied it already.
    set_body(from, from.body)
    return nil, Failure.new("Send: no agent is here to take it. Type Claude, Gemini or Agent in a tag, and press Enter")
  end
  local event: mut {string: Json.Value} = { kind = "line", text = text }
  if now then event["now"] = true end
  if not takes then event["of"] = called_by(from, to.id) end
  if is_free(from) then
    remember(from, left, false)
    set_body(from, left)
    if left == "" and is_notes(from) then forget(folder_of(from)) end
    offer(from)
  elseif what == nil and not takes then
    event["text"] = "[" .. called_by(from, to.id) .. "](<" .. called_by(from, to.id) .. ">)\n\n" .. text
  end
  if not happened(to, event) then wake(to, event) end
  tell({ latest = to.id })
  return true
end

--- What each line of `ctl` does in a window, by its first word.
local WINDOW <const>: {string: function(window: Part, rest: string): (true) | (nil, Failure)} = {
  talk = talk,
  heard = words_came,
  -- `talks TEXT` is what the page says of the microphone.
  talks = function(window: Part, rest: string): (true) | (nil, Failure)
    window.talks = if rest == "" then nil else rest end
    told_status(window)
    return true
  end,
  hush = function(_: Part): (true) | (nil, Failure)
    tell({ hush = true })
    return true
  end,
  map = function(_: Part, _: string): (true) | (nil, Failure)
    tell({ map = true })
    return true
  end,
  edit = function(window: Part): (true) | (nil, Failure)
    window.rendered = false
    stated(window)
    return true
  end,
  select = click,
  reach = reach,
  quote = quote,
  noted = function(window: Part): (true) | (nil, Failure)
    noted(window)
    return true
  end,
  more = larger,
  less = function(window: Part): (true) | (nil, Failure)
    smaller(window)
    return true
  end,
  -- `look AT` has the plumber decide what the words at a place mean.
  look = function(window: Part, rest: string): (true) | (nil, Failure)
    local name = Units.name(window.body, byte_of(window.body, numbers(rest)[1] or 0) + 1)
    if name ~= "" then plumb(window, name) end
    return true
  end,
  -- A click on a time shows all of it, and one more how long ago it is.
  whole = function(_: Part, rest: string): (true) | (nil, Failure)
    Shown.whole[rest] = Shown.whole[rest] ~= true
    told_times(rest)
    return true
  end,
  view = function(window: Part): (true) | (nil, Failure)
    window.rendered = true
    stated(window)
    return true
  end,
  get = function(window: Part): (true) | (nil, Failure) return get(window) end,
  put = function(window: Part): (true) | (nil, Failure) return put(window) end,
  undo = function(window: Part): (true) | (nil, Failure) return undo(window, false) end,
  redo = function(window: Part): (true) | (nil, Failure) return undo(window, true) end,
  stop = function(window: Part): (true) | (nil, Failure)
    -- A program that wrote `stops` ends what it does by itself, and goes on.
    if window.stops ~= true or not happened(window, { kind = "stop" }) then stop(window) end
    return true
  end,
  del = function(window: Part): (true) | (nil, Failure)
    close(window)
    return true
  end,
  hide = function(window: Part): (true) | (nil, Failure)
    hide(window)
    return true
  end,
  show = function(window: Part): (true) | (nil, Failure)
    appear(window)
    grow(column_of(window), window)
    laid()
    focus(window)
    return true
  end,
  new = begin,
  open = function(window: Part, rest: string): (true) | (nil, Failure)
    return open(window, rest)
  end,
  plumb = function(from: Part, rest: string): (true) | (nil, Failure)
    plumb(from, rest)
    return true
  end,
  send = function(window: Part, rest: string): (true) | (nil, Failure)
    return send(window, rest, false)
  end,
  now = function(window: Part, rest: string): (true) | (nil, Failure)
    return send(window, rest, true)
  end,
  line = function(window: Part, rest: string): (true) | (nil, Failure)
    set_line(window, rest)
    return true
  end,
  note = note,
  -- `hidden HOST BEGINS PROMPT` has the page ask for the key for HOST, which begins as the pattern BEGINS says. The key itself never comes here: the browser keeps it,
  -- and `typed key:HOST` tells the programs that follow this window its name, which they send to HOST in place of it.
  hidden = function(window: Part, rest: string): (true) | (nil, Failure)
    window.hidden = if rest == "" then nil else rest end
    stated(window)
    return true
  end,
  typed = function(window: Part, rest: string): (true) | (nil, Failure)
    window.hidden = nil
    stated(window)
    happened(window, { kind = "typed", text = rest })
    return true
  end,
  stops = function(window: Part): (true) | (nil, Failure)
    window.stops = true
    return true
  end,
  -- The program of this window takes the lines that are typed here.
  input = function(window: Part): (true) | (nil, Failure)
    window.input = true
    stated(window)
    return true
  end,
}
local COLUMN <const>: {string: function(column: Part, rest: string): (true) | (nil, Failure)} = {
  map = function(_: Part, _: string): (true) | (nil, Failure)
    tell({ map = true })
    return true
  end,
  plumb = function(from: Part, rest: string): (true) | (nil, Failure)
    plumb(from, rest)
    return true
  end,
  new = begin,
  open = function(column: Part, rest: string): (true) | (nil, Failure)
    return open(column, rest)
  end,
  sort = function(column: Part): (true) | (nil, Failure)
    table.sort(assert(column.windows), function(a: Part, b: Part): boolean
      return name_of(a) < name_of(b)
    end)
    laid()
    return true
  end,
  delcol = function(column: Part): (true) | (nil, Failure)
    -- Its windows go below those of the column that gets its room. The only column has none beside it, so its windows close.
    local at = index_of_part(columns, column)
    local heir = columns[at + 1] or columns[at - 1]
    if heir == nil then
      for _, window in ipairs({ table.unpack(column.windows or {}) }) do
        close(window)
      end
    else
      in_pixels(heir)
      in_pixels(column)
      local windows = assert(heir.windows)
      for _, window in ipairs(column.windows or {}) do
        windows[#windows + 1] = window
      end
      for _, one in pairs(parts) do
        if one.waits == column.id then one.waits = heir.id end
      end
      active = heir.id
    end
    take(columns, column)
    parts[column.id] = nil
    laid()
    return true
  end,
}

--- Whether what a tag asks for is the name of a file, which opens then. One that begins with `./` is a program to run.
local function is_file(word: string, folder: string): boolean
  if word:find("%s") ~= nil or String.starts_with(word, "./") then return false end
  return got(short(place((word:gsub(":%d+$", ""):gsub(":%d+,%d+$", "")), folder))) ~= nil
end

--- Shows the window called `word`, such as +Notes or sub/+Plan, from the folder of `from`, and makes it where there is none. False where the word is no such name.
local function goes_to(word: string, from: Part): boolean
  if word:match("^[^%s|]*%+[%w_.-]+$") == nil or Fs.basename(word):sub(1, 1) ~= "+" then
    return false
  end
  local folder = folder_of(from)
  local there = window_of(word, folder .. "/")
  if there ~= nil then appear(there) end
  focus(if there ~= nil then there else new_window(output_column(), short(place(word, folder .. "/")) .. " | ") end)
  return true
end

--- Shows the place of the step `n` again. A file whose window was closed opens for that.
local function went(n: integer): (true) | (nil, Failure)
  local at = trail[n]
  if at == nil then return true end
  local id, name = Json.string_of(at["id"]) or "", Json.string_of(at["name"]) or ""
  local window = parts[id]
  if window == nil and name ~= "" then
    window = window_of(name)
    if window == nil and Fs.basename(name):sub(1, 1) ~= "+" then
      by_person = false
      local ok, why = open(active_column(), place(name))
      if ok == nil then return nil, why end
      window = window_of(name)
    end
  end
  if window ~= nil then
    caught_up(window)
    tell({ place = window.id, at = at, as = "back" })
  end
  return true
end

--- Does one line of `ctl`.
local type Does = function(Part?, string): (true) | (nil, Failure)

--- `enter WHAT`: somebody pressed Enter in a tag, or `Note`. WHAT is JSON: `from` and `to`, what is selected in the tag; `note`, whether it was `Note`; `fresh`, whether the
--- line after the bar was typed since the last one; `asking`, the line that words for a note took the place of; and `held`, what is selected in the window.
local function enter(part: Part?, text: string, does: Does): (true) | (nil, Failure)
  local what, why = Json.decode_object(text)
  if what == nil then return nil, why end
  local tag = if part ~= nil then part.tag else page_tag end
  local is_window = part ~= nil and part.windows == nil
  local from, to = byte_of(tag, Json.integer_of(what["from"]) or 0), byte_of(tag, Json.integer_of(what["to"]) or 0)
  local bar = tag:find("|", 1, true) or (#tag + 1)
  local line = String.trim(tag:sub(bar + 1))
  if part ~= nil and part.talks ~= nil then
    saying, part.talks = nil, nil
    told_status(part)
  end
  local asking = if what["asking"] ~= nil then Json.object_of(what["asking"]) else nil end
  local held = if what["held"] ~= nil then Json.object_of(what["held"]) else nil end
  local text_held = if held ~= nil then Json.string_of(held["text"]) or "" else "" end
  local fresh_line = what["fresh"] == true
  --- Makes a note of the line and of what is selected, one of which is enough.
  local function give(): (true) | (nil, Failure)
    local window = assert(part)
    local ready = line ~= "" and (asking ~= nil or fresh_line)
    if not ready and text_held == "" then
      tell({ entered = window.id, as = "ask" })
      return true
    end
    local after = if asking ~= nil then Json.string_of(asking["line"]) or "" elseif ready then "" else line end
    tell({ entered = window.id, as = "note", line = after })
    local its: mut {string: Json.Value} = { words = if ready then line else "" end, text = text_held }
    for _, place_of in ipairs({ "start", "end" }) do
      local at = if held ~= nil then held[place_of] else nil end
      if at ~= nil then its[place_of] = at end
    end
    return note(window, assert(Json.encode(its)))
  end
  if what["note"] == true then
    if is_window then return give() end
    return true
  end
  local chosen = String.trim(tag:sub(from + 1, to))
  if chosen ~= "" and to < bar then return does(part, "press " .. chosen) end
  for _, one in ipairs(commands(tag, is_window)) do
    if from >= one.from - 1 and from <= one.last then return does(part, "press " .. one.word) end
  end
  if chosen == "" and (from < bar or line == "") then return true end
  if chosen == "" and part ~= nil and is_window then
    -- With something that the person selected in the window, a line that was typed is a note about it. What is typed in the body is for the program, where that takes lines.
    local about = text_held ~= "" and (asking ~= nil or held == nil or held["jumped"] ~= true)
    local takes = if about then asking ~= nil or fresh_line else asking ~= nil and (asking["note"] == true or part.input ~= true) end
    if takes then return give() end
  end
  if part ~= nil and is_window then tell({ entered = part.id, as = "run" }) end
  return does(part, "run " .. if chosen ~= "" then chosen else line end)
end

--- What stands in the forms of a window, by the names there: nil where a view is still to read it.
local function values_in(window: Part): {string: Json.Value}?
  local out: mut {string: Json.Value} = {}
  if not window.rendered then return out end
  if window.awaits == true then return nil end
  for _, one in ipairs(window.blocks or {}) do
    for name, value in pairs(one.values) do
      out[name] = value
    end
  end
  return out
end

--- Where the text of the block number `at` of those that a view draws begins in `body`.
local function place_of(body: string, at: integer): integer?
  local count, from = 0, 1
  local fence, start, its = "", 1, false
  while from <= #body do
    local last = body:find("\n", from, true) or (#body + 1)
    local line = body:sub(from, last - 1)
    if fence == "" then
      local marks, name = line:match("^%s*(```+)%s*([%w_+.-]*)")
      if marks == nil then marks, name = line:match("^%s*(~~~+)%s*([%w_+.-]*)") end
      if marks ~= nil then
        fence, start = marks, last + 1
        its = views[name or ""] == true
        if its then count = count + 1 end
      end
    elseif String.starts_with(String.trim(line), fence) and String.trim(line):gsub(fence:sub(1, 1), "") == "" then
      if its and count == at then return start end
      fence = ""
    end
    from = last + 1
  end
  if fence ~= "" and its and count == at then return start end
  return nil
end

--- `change WHAT`: the person changed a part of a block, so its text changes. WHAT is JSON: the number of the `block`; the first byte `from` in its text, and what `was` there; the text `now`; and
--- the `name` of the part, by which it is found again where the text has changed since.
local function change(window: Part, rest: string): (true) | (nil, Failure)
  local what, why = Json.decode_object(rest)
  if what == nil then return nil, why end
  local at, from = Json.integer_of(what["block"]) or 0, Json.integer_of(what["from"]) or 1
  local was, now = Json.string_of(what["was"]) or "", (Json.string_of(what["now"]) or ""):gsub("[\r\n]+", " ")
  local start = place_of(window.body, at)
  if start == nil then return nil, Failure.new("that part is not there any more") end
  if window.body:sub(start + from - 1, start + from + #was - 2) ~= was then
    local its = (window.blocks or {})[at]
    local none: {{string: Json.Value}} = {}
    local found = false
    for _, field in ipairs(if its ~= nil then its.fields else none end) do
      local first, old = Json.integer_of(field["from"]) or 1, Json.string_of(field["was"]) or ""
      if field["name"] == what["name"] and window.body:sub(start + first - 1, start + first + #old - 2) == old then
        from, was, found = first, old, true
      end
    end
    if not found then
      drawn(window)
      return true
    end
  end
  local body = window.body:sub(1, start + from - 2) .. now .. window.body:sub(start + from + #was - 1)
  if body == window.body then return true end
  remember(window, body, true)
  set_body(window, body)
  if not prints(window) then window.changed = true end
  offer(window)
  happened(window, { kind = "body", typed = true })
  return true
end

--- All windows, those with a place on the page and those without.
local function ordered(): {Part}
  local out: mut {Part} = {}
  for _, column in ipairs(columns) do
    for _, one in ipairs(column.windows or {}) do
      out[#out + 1] = one
    end
  end
  for _, one in pairs(parts) do
    if one.windows == nil and one.away == true then out[#out + 1] = one end
  end
  return out
end

--- Does one line of the `ctl` of `part`, the page where that is nil.
local function control(part: Part?, line: string): (true) | (nil, Failure)
  local word, rest = line:match("^(%S+)%s*(.-)%s*$")
  if word == nil or rest == nil then return true end
  if word == "change" and part ~= nil and part.windows == nil then return change(part, rest) end
  if word == "start" and part ~= nil then
    -- A line of the shell in a window of its own, also from a window whose program takes what is typed there.
    shell(part, rest, true)
    return true
  end
  if word == "enter" then return enter(part, rest, control) end
  if word == "run" or word == "press" then
    if part == nil then
      if rest == "Newcol" then return control(nil, "newcol") end
      if rest == "Tidy" then return control(nil, "tidy") end
      if rest == "Map" then return control(nil, "map") end
      if rest == "Lock" then return control(nil, "lock") end
      if rest == "Talk" then return control(nil, "talk") end
      if rest:match("^%S+") == "New" then
        return begin(active_column(), (rest:gsub("^New%s*", "")))
      end
      if goes_to(rest, active_column()) then return true end
      if is_file(rest, HOME .. "/") then return open(active_column(), rest) end
      -- What the page is asked for shows in its last column, or in a new one.
      local column = active_column()
      shell(column, rest)
      return true
    end
    local empty: {string: Json.Value} = {}
    local values = if word == "press" and part.windows == nil then values_in(part) else empty end
    if values == nil then
      -- A view is still to read what the person typed.
      local person = by_person
      Poll.spawn(function()
        for _ = 1, 400 do
          if part.awaits ~= true or Clock.sleep(Clock.ms(5)) == nil then break end
        end
        part.awaits = false
        by_person = person
        local ok, why = control(part, line)
        if ok == nil then trouble(part, tostring(why)) end
      end)
      return true
    end
    local does = if part.windows ~= nil then COLUMN else WINDOW end
    local command = if WORDS[rest] == true then does[rest:lower()] else nil end
    if part.windows == nil then
      local pressed, input = word == "press", part.input == true
      -- The name of a window in a tag is a way there, also where a program takes what is pressed.
      if pressed and goes_to(rest, part) then return true end
      if pressed and rest == "Map" then return control(nil, "map") end
      if pressed and rest == "Lock" then return control(nil, "lock") end
      if pressed and by_person then
        part.goes = Clock.monotonic_ns()
      end
      if command == nil or (input and not pressed) then
        local event: mut {string: Json.Value} = { kind = if pressed then "press" else "line" end, text = rest }
        if pressed and next(values) ~= nil then event["values"] = values end
        local heard = happened(part, event)
        if input and by_person then
          spoken = part.id
          tell({ latest = part.id })
        end
        if input and not heard then wake(part, event) end
        if input or (heard and pressed) then return true end
      end
    end
    if command ~= nil then return command(part, "") end
    if rest:match("^New%s") ~= nil then return begin(part, (rest:gsub("^New%s+", ""))) end
    if goes_to(rest, part) then return true end
    if is_file(rest, folder_of(part) .. "/") then return open(part, rest) end
    shell(part, rest, nil, values)
    return true
  end
  if part == nil then
    if word == "plumb" then
      plumb(active_column(), rest)
      return true
    end
    if word == "jumped" then
      -- `jumped WHAT`: the person went from one place to another, as the step `n` of the page.
      local what, why = Json.decode_object(rest)
      if what == nil then return nil, why end
      local n = (Json.integer_of(what["n"]) or 0) + 1
      for one in pairs(trail) do
        if one > n or one < n - 200 then trail[one] = nil end
      end
      trail[n], trail[n + 1] = Json.object_of(what["from"]!) or {}, Json.object_of(what["to"]!) or {}
      for _, one in ipairs({ trail[n]!, trail[n + 1]! }) do
        local window = parts[Json.string_of(one["id"]) or ""]
        if window ~= nil then window.where = assert(Json.encode(one)) end
      end
      unkept = true
      return true
    end
    if word == "go" then return went((math.tointeger(tonumber(rest)) or 0) + 1) end
    if word == "new" then return begin(active_column(), rest) end
    if word == "map" then
      -- The page shows all windows, small, and where the person goes from there.
      tell({ map = true })
      return true
    end
    if word == "lock" then
      -- Only the page can ask for a passkey.
      tell({ lock = true })
      return true
    end
    if word == "talk" then
      tell({ talk = "page" })
      return true
    end
    if word == "tidy" then
      -- What programs printed that have ended, and columns with nothing in them.
      for _, one in ipairs(ordered()) do
        if is_over(one) then close(one) end
      end
      for _, column in ipairs({ table.unpack(columns) }) do
        if #columns > 1 and #(column.windows or {}) == 0 then
          take(columns, column)
          parts[column.id] = nil
        end
      end
      laid()
      return true
    end
    if word ~= "newcol" then return nil, Failure.new(word .. ": the page has no such command") end
    local column = new_column()
    tell({ came = column.id })
    return true
  end
  local does = (if part.windows ~= nil then COLUMN else WINDOW end)[word]
  if does == nil then return nil, Failure.new(word .. ": no such line of ctl") end
  return does(part, rest)
end

--- A part and its share in a layout.
local record Row
  part: Part
  size: number
  windows: {Row}
end

--- Puts the columns and windows as `text` says, which names each that there is.
local function lay(text: string): (true) | (nil, Failure)
  local rows, why = Json.decode_array(text)
  if rows == nil then return nil, why end
  local old = 0
  for _, part in pairs(parts) do
    if part.waits == nil then old = old + 1 end
  end
  local seen: mut {string: boolean} = {}
  local all: mut {Row} = {}
  local function read(row: Json.Value, column: boolean): (Part, number) | (nil, Failure)
    local one = Json.object_of(row) or {}
    local id, size = Json.string_of(one["id"]) or "", Json.number_of(one["size"]) or 0
    local part = parts[id]
    if part == nil or (part.windows ~= nil) ~= column or seen[id] == true or not (size > 0) then
      return nil, Failure.new("layout: " .. id .. " does not fit")
    end
    seen[id], old = true, old - 1
    return part, size
  end
  for _, row in ipairs(rows) do
    local column, size = read(row, true)
    if column == nil then return nil, size end
    local windows: mut {Row} = {}
    for _, one in ipairs(Json.array_of((Json.object_of(row) or {})["windows"]) or {}) do
      local window, share = read(one, false)
      if window == nil then return nil, share end
      windows[#windows + 1] = { part = window, size = share, windows = {} }
    end
    all[#all + 1] = { part = column, size = size, windows = windows }
  end
  if old ~= 0 then return nil, Failure.new("layout: it does not name every window") end
  while #columns > 0 do table.remove(columns) end
  for _, one in ipairs(all) do
    local column = one.part
    column.size = one.size
    columns[#columns + 1] = column
    local windows = assert(column.windows)
    while #windows > 0 do table.remove(windows) end
    for _, each in ipairs(one.windows) do
      each.part.size = each.size
      windows[#windows + 1] = each.part
    end
  end
  laid()
  return true
end

--- What the path of a file of a window means, for a program in the window `asker`.
local function find(path: string, asker?: string): (Part | false, string) | (nil, Failure)
  local id, file = path:match("^(.+)/(%a+)$")
  if id == "page" and file ~= nil then return false, file end
  local from = if asker ~= nil then parts[asker] else nil end
  local part = if id ~= nil then parts[id] or window_of(id, if from ~= nil then folder_of(from) .. "/" else nil end) else nil end
  if part == nil or file == nil then return nil, Failure.new(path .. ": no such file") end
  return part, file
end

local function read(path: string, asker?: string): (string) | (nil, Failure)
  if path == "" then
    local out: mut {string} = {}
    for _, window in ipairs(ordered()) do
      local status = (String.split(window.status or (if window.running ~= nil then "running" else "" end), "\n")[1] or "") .. (if window.away == true then " (hidden)" else "" end)
      out[#out + 1] = window.id .. (if name_of(window) == "" then "" else " " .. called_by(window, asker) .. (if status == "" then "" else " " .. status end) end) .. "\n"
    end
    return table.concat(out)
  end
  local part, file = find(path, asker)
  if part == nil then return nil, file end
  if part == false then
    if file == "tag" then
      return page_tag
    elseif file == "layout" then
      return layout()
    elseif file == "status" then
      return page_status
    end
  elseif file == "tag" then
    return part.tag
  elseif file == "status" then
    return part.status or ""
  elseif part.windows == nil and file == "body" then
    return part.body
  elseif part.windows == nil and file == "ctl" then
    return state(part) .. "\n"
  elseif part.windows == nil and file == "values" then
    -- What stands in the forms there, once a view has read all of the text.
    for _ = 1, 400 do
      if part.awaits ~= true or Clock.sleep(Clock.ms(5)) == nil then break end
    end
    part.awaits = false
    return assert(Json.encode(values_in(part) or {})) .. "\n"
  end
  return nil, Failure.new(path .. ": cannot be read")
end

--- Writes `data`. `person` says that it is the page, which shows it already.
local function write(path: string, data: string, person: boolean, asker?: string, ask?: string): (true) | (nil, Failure)
  if person and path == "page/room" then
    local said, why = Json.decode_object(data)
    if said == nil then return nil, why end
    page_width = Json.number_of(said["width"]) or 0
    local zone, _ = Time.zone(Json.string_of(said["zone"]) or "UTC")
    if zone ~= nil and zone.name ~= Shown.zone.name then
      Shown.zone = zone
      for _, one in pairs(parts) do
        if #(one.times or {}) > 0 then drawn(one) end
      end
    end
    for _, row in ipairs(Json.array_of(said["parts"]) or {}) do
      local one = Json.object_of(row) or {}
      local id, height = Json.string_of(one["id"]) or "", Json.number_of(one["height"])
      if height ~= nil then
        heights[id] = height
      else
        rooms[id] = { tag = Json.number_of(one["tag"]) or TAG, text = Json.number_of(one["text"]) or 0 }
      end
    end
    return true
  end
  by_person = person
  --- What is new in a body that somebody else changed: its first byte, and how many.
  local new_at, new_bytes = 0, 0
  local part, file = find(path, asker)
  if part == nil then return nil, file end
  if part ~= false and file ~= "say" and file ~= "status" and file ~= "answer" and (file ~= "ctl" or (not String.starts_with(data, "plumb ") and not String.starts_with(data, "start ") and data:find("^hide%s*$") == nil and data:find("^del%s*$") == nil)) and (part.away ~= true or part.quiet == true or asker ~= part.id) then
    appear(part)
  end
  -- So does it with the window that a program shows for what they pressed.
  local shower = if asker ~= nil then parts[asker] else nil end
  if part ~= false and file == "ctl" and String.trim(data) == "show" and shower ~= nil and shower ~= part and Clock.monotonic_ns() - (shower.goes or 0) < Clock.seconds(5) then
    shower.goes = nil
    tell({ came = part.id })
  end
  if person and part ~= false then
    active = if part.windows ~= nil then part.id else column_of(part).id end
  end
  if file == "ctl" then
    for line in String.lines(data) do
      local ok, why = control(if part == false then nil else part end, line)
      if ok == nil then
        if person then
          trouble(if part == false then columns[#columns] or new_column() else part end, tostring(why))
        end
        return nil, why
      end
    end
    return true
  elseif file == "status" then
    if part == false then page_status = data else part.status = data end
    if part == false then
      tell({ status = "page", data = Shown.line(data) })
    else
      told_status(part)
      happened(part, { kind = "status", text = data })
    end
    return true
  elseif file == "say" and part ~= false and part.windows == nil then
    if part.input ~= true and part.running == nil then
      return nil, Failure.new(path .. ": no program there takes lines")
    end
    local event: mut {string: Json.Value} = { kind = "line", text = data }
    local from = if asker ~= nil then parts[asker] else nil end
    if from ~= nil and from ~= part then event["from"] = called_by(from, part.id) end
    if ask ~= nil then event["ask"] = ask end
    if not happened(part, event) then wake(part, event) end
    return true
  elseif file == "answer" and part ~= false then
    happened(part, { kind = "answer", text = data, ask = ask or "" })
    return true
  elseif file == "tag" then
    local tag = data:gsub("\n.*$", "")
    if part == false then
      page_tag = tag
    else
      part.tag = tag
    end
  elseif part == false then
    if file == "layout" then return lay(data) end
    return nil, Failure.new(path .. ": cannot be written")
  elseif part.windows == nil and file == "add" then
    add_output(part, data)
    return true
  elseif part.windows == nil and file == "where" and person then
    part.where = data
    unkept = true
    return true
  elseif part.windows == nil and file == "marks" then
    part.marks = data
    marked(part)
    return true
  elseif part.windows == nil and file == "body" then
    if String.as_utf8(data) ~= data then return nil, Failure.new(path .. ": is no text") end
    if part.body == data then return true end
    -- A program that draws its own window has no use for this.
    local at, _, now = difference(part.body, data)
    if asker == part.id then
      part.steps, part.undone = nil, nil
    else
      remember(part, data, person)
    end
    part.body = data
    if not person and asker ~= part.id and data ~= "" then new_at, new_bytes = at, #now end
    if data == "" and is_notes(part) then forget(folder_of(part)) end
    if not prints(part) then
      part.changed = true
    end
    offer(part)
  else
    return nil, Failure.new(path .. ": cannot be written")
  end
  unkept = true
  if not person then
    tell({ path = (if part == false then "page" else part.id end) .. "/" .. file, data = data })
    if part ~= false and file == "body" then drawn(part) end
  end
  if file == "tag" then
    worded(if part == false then "page" else part.id end, if part == false then page_tag else part.tag end, part ~= false and part.windows == nil)
  end
  if part ~= false and (person or file == "tag") then colored(part) end
  if part ~= false and new_at > 0 then light(part, new_at, new_bytes) end
  if part ~= false and part.windows == nil and (person or asker ~= part.id) then
    happened(part, { kind = file, typed = person })
  end
  return true
end

--- The call in a line, empty where it is none.
local function called(line: string): {string: Json.Value}
  local call, _ = Json.decode_object(line)
  return call or {}
end

--- Serves one program: each line that it sends is a call, and gets a line. After `follow` the lines are the events of that window.
local function serve(conn: Net.Conn)
  local function reply(what: {string: Json.Value}): boolean
    return conn:write(assert(Json.encode(what)) .. "\n") ~= nil
  end
  for line in Stream.lines(conn, 64 << 20):each() do
    local call = called(line)
    local path, asker = Json.string_of(call["read"]), Json.string_of(call["from"])
    if path ~= nil then
      local data, why = read(path, asker)
      -- Nothing comes between the two, so no note is lost.
      if data ~= nil and call["take"] == true then
        local ok, unwritten = write(path, "", false, asker)
        if ok == nil then data, why = nil, unwritten end
        if data ~= nil then
          local taken = find(path, asker)
          data = fresh(data, if taken ~= nil and taken ~= false then name_of(taken) else "" end)
        end
      end
      reply(if data ~= nil then { data = data } else { error = tostring(why) } end)
    elseif Json.string_of(call["write"]) ~= nil then
      begun = ""
      local ok, why = write(Json.string_of(call["write"]) or "", Json.string_of(call["data"]) or "", false, asker, Json.string_of(call["ask"]))
      reply(if ok ~= nil then { data = "", began = begun } else { error = tostring(why) } end)
    else
      local name = Json.string_of(call["follow"]) or ""
      local found: (false | Part)? = if name ~= "page" then find(name .. "/event", asker) else false end
      if found == nil or (found ~= false and found.windows ~= nil) then
        reply({ error = name .. ": no such window" })
      else
        local queue: Channel.Queue<string> = Channel.new({ capacity = 1024, overflow = "close" })
        if found == false then
          watchers[#watchers + 1] = { queue = queue, asker = asker or "" }
        else
          found.followers[#found.followers + 1] = { queue = queue, asker = asker or "" }
        end
        reply({ data = "" })
        if found ~= false and asker == found.id then
          for _, event in ipairs(found.waiting or {}) do
            local _, _ = queue:try_send(event)
          end
          found.waiting = nil
        end
        Poll.spawn(function()
          while true do
            local event = queue:receive()
            if event == nil or event == false or conn:write(event .. "\n") == nil then break end
          end
          local _, _ = conn:close()
        end)
        -- Until it goes.
        while true do
          local more = conn:read(4096)
          if more == nil or more == false then break end
        end
        queue:close()
        if found ~= false then
          for i, one in ipairs(found.followers) do
            if one.queue == queue then
              table.remove(found.followers, i)
              break
            end
          end
        end
        for i, one in ipairs(watchers) do
          if one.queue == queue then
            table.remove(watchers, i)
            break
          end
        end
        return
      end
    end
  end
end

--- The changes in the form in which they are kept, and back.
local function steps_out(steps?: {Step}): Json.Value
  local out: mut {Json.Value} = {}
  for _, one in ipairs(steps or {}) do
    out[#out + 1] = { at = one.at, was = one.was, now = one.now }
  end
  return Json.array(out)
end
local function steps_in(value: Json.Value?): mut {Step}
  local out: mut {Step} = {}
  if value == nil then return out end
  for _, row in ipairs(Json.array_of(value) or {}) do
    local one = Json.object_of(row) or {}
    out[#out + 1] = { at = Json.integer_of(one["at"]) or 1, was = Json.string_of(one["was"]) or "", now = Json.string_of(one["now"]) or "", typed = 0 }
  end
  return out
end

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

local function keep()
  local all: mut {Json.Value} = {}
  for id, part in pairs(parts) do
    -- A program ends with the page, so its window stays only where it says something.
    if (part.waits ~= nil and part.away ~= true) or (part.away == true and part.ran ~= nil and part.input ~= true) then
      continue
    end
    all[#all + 1] = { away = part.away == true, running = part.running ~= nil, id = id, tag = part.tag, size = part.size, noted = part.noted or "", input = part.input == true, offered = part.offered, steps = steps_out(part.steps), undone = steps_out(part.undone), ran = part.ran or "", rendered = part.rendered, changed = part.changed, where = part.where or "",
      column = part.windows ~= nil, body = if part.changed or prints(part) or name_of(part) == "" then part.body else false end }
  end
  local _, _ = Fs.write(KEPT, assert(Json.encode({ began = "with Talk", tag = page_tag, layout = layout(), parts = Json.array(all), places = places_out(), trail = trail_out() })))
end

--- The text in `value`, or nil where that is empty.
local function some(value: Json.Value?): string?
  local text = if value ~= nil then Json.string_of(value) or "" else "" end
  return if text == "" then nil else text end
end

--- Takes back what was kept: whether there was something.
local function back(): boolean
  local text = Fs.read(KEPT)
  local kept = if text ~= nil then Json.decode_object(text) else nil end
  if kept == nil then return false end
  page_tag = Json.string_of(kept["tag"]) or page_tag
  -- What it began with until 2026-12-27.
  page_tag = page_tag:gsub("^Newcol Home Agent Back ", "Newcol Back "):gsub("^Newcol Back ", "Back Newcol Tidy ")
  if kept["began"] == "with Map" then
    page_tag = page_tag:gsub("^Back Newcol Tidy List Map ", "Back Newcol Tidy List Map Talk ")
  elseif kept["began"] ~= "with Talk" then
    page_tag = page_tag:gsub("^Back Newcol Tidy ", "Back Newcol Tidy List "):gsub("^Back Newcol Tidy List List ", "Back Newcol Tidy List "):gsub("^Back Newcol Tidy List ", "Back Newcol Tidy List Map Talk ")
  end
  for _, row in ipairs(Json.array_of(kept["parts"]) or {}) do
    local one = Json.object_of(row) or {}
    local column = one["column"] == true
    local part: Part = { id = Json.string_of(one["id"]) or "", tag = Json.string_of(one["tag"]) or "", size = Json.number_of(one["size"]) or 1, offered = Json.string_of(one["offered"]) or "",
      windows = if column then {} else nil end, body = Json.string_of(one["body"]) or "", rendered = one["rendered"] == true, changed = one["changed"] == true, noted = some(one["noted"]), input = one["input"] == true or one["asks"] == true, where = some(one["where"]), ran = if one["ran"] == "agent" then "Agent" else some(one["ran"]) end, steps = steps_in(one["steps"]), undone = steps_in(one["undone"]), followers = {} }
    if not column and one["body"] == false then
      local data, why = got(name_of(part))
      part.body = data or tostring(why)
    end
    if name_of(part) == "+notes" then part.tag = part.tag:gsub("%+notes", NOTES) end
    -- What a program drew has nobody any more who hears its buttons.
    if one["running"] == true and part.rendered and part.input ~= true then part.body = "" end
    if one["away"] == true then part.away, part.waits = true, "" end
    parts[part.id] = part
  end
  if kept["places"] ~= nil then
    for name, where in pairs(Json.object_of(kept["places"]!) or {}) do
      places[name] = Json.string_of(where) or "{}"
    end
  end
  if kept["trail"] ~= nil then
    for n, one in pairs(Json.object_of(kept["trail"]!) or {}) do
      trail[math.tointeger(tonumber(n)) or 0] = Json.object_of(one) or {}
    end
  end
  local ok = lay(Json.string_of(kept["layout"]) or "")
  if ok == nil then
    for id in pairs(parts) do
      parts[id] = nil
    end
  end
  for _, one in ipairs(ordered()) do
    if is_over(one) and String.trim(one.body) == "" and one.waits == nil then
      take(assert(column_of(one).windows), one)
      parts[one.id] = nil
    end
  end
  laid()
  -- A page that was left empty begins again.
  return ok ~= nil and #columns > 0
end

Poll.run(function()
  presses = Channel.new({ capacity = 64, overflow = "close" })
  local listener = assert(Net.listen(Net.tcp("127.0.0.1", 0)))
  port = assert(listener.address.port)
  if back() then
    for _, part in pairs(parts) do
      if part.waits ~= nil then continue end
      told(part)
      if part.windows == nil then offer(part) end
    end
  else
    local column = new_column()
    local ok, why = open(column, "home.md")
    if ok == nil then trouble(column, tostring(why)) end
  end
  changed("page/tag", page_tag)
  worded("page", page_tag, false)
  tell({ ready = true })
  local lines = Own.text("start.sh"):gsub("#[^\n]*", "")
  if String.trim(lines) ~= "" then shell(active_column(), ". " .. Own.path("start.sh")) end
  local serving = Poll.spawn(function()
    while true do
      local conn = listener:accept()
      if conn == nil then break end
      Poll.spawn(function()
        serve(conn)
        local _, _ = conn:close()
      end)
    end
  end)
  local pipes = Poll.spawn(plumbing)
  local drawing = Poll.spawn(viewing)
  local keeping = Poll.spawn(function()
    while Clock.sleep(Clock.ms(100)) ~= nil do
      if unkept then
        unkept = false
        keep()
      end
    end
  end)
  -- The page takes the style and the shortcuts as soon as anybody changes them: a window, a program or an agent.
  local dressing = Poll.spawn(function()
    local style: string? = nil
    local short_ones: string? = nil
    repeat
      addressed()
      local now, keys = Own.text("style.css"), Own.text("shortcuts")
      if now ~= style then tell({ style = now }) end
      if keys ~= short_ones then
        local got_ones = Shortcuts.read(keys)
        tell({ shortcuts = got_ones.does })
        if #got_ones.faults > 0 then
          trouble(active_column(), table.concat(got_ones.faults, "\n"))
        end
      end
      style, short_ones = now, keys
    until Clock.sleep(Clock.ms(200)) == nil
  end)
  local ticking = Poll.spawn(function()
    while Clock.sleep(Clock.seconds(10)) ~= nil do
      told_times()
    end
  end)
  for line in Stream.lines(Stream.from_fd(0), 64 << 20):each() do
    local call = called(line)
    local ok, why = write(Json.string_of(call["path"]) or "", Json.string_of(call["data"]) or "", true)
    -- What the page did in the meantime comes after this, so it knows what is older than its own.
    tell({ did = Json.integer_of(call["n"]) or 0, error = if ok == nil then tostring(why) else Json.null end })
  end
  serving:cancel()
  pipes:cancel()
  drawing:cancel()
  keeping:cancel()
  ticking:cancel()
  dressing:cancel()
  keep()
  -- What runs in a window goes on until the machine ends it, and this does not wait for that.
  Proc.exit(0)
end)
