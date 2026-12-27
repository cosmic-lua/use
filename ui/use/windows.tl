--- Holds the windows: the page, its columns, their windows, and the tag and the body of each. Whoever changes them does it here, by the same few
--- calls: the page for what a person does (lines of JSON on the standard streams), and any program for itself (`win`, at a port of the loopback).
---
--- Paths, below `/dev/windows` once a program can serve files:
--- - `page/tag`, `page/ctl` and `page/layout`: which columns there are, their windows, and the share of each.
--- - `ID` is the number of a window, or its name, such as `+Notes/body`, from the folder of the program that asks. A program that takes a file reads it and leaves it empty,
---   in one step. What happens in every window is at `page/event`.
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
local Fragment = require("fragment")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Net = require("cosmic.net")
local Poll = require("cosmic.poll")
local Proc = require("cosmic.proc")
local Stream = require("cosmic.stream")
local String = require("cosmic.string")
local sys = require("cosmic.sys")

local HOME <const> = Env.get("HOME") or "/home"
local KEPT <const> = HOME .. "/.windows.json"
--- Where this program lies, with `win.tl` and the first page.
local HERE <const> = Fs.dirname(arg[0] or "/use/windows.tl")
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
  --- What a program asks for here that is not to be shown as it is typed, such as a key.
  mut hidden?: string
  --- Who follows `event`.
  followers: mut {Watcher}
  --- The window that shows what the last line run from here prints.
  mut output?: string
end

local parts: mut {string: Part} = {}
local columns: mut {Part} = {}
local page_tag = "Newcol Home Agent Back | "
local count = 0
local port = 0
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

local WORDS <const>: {string: boolean} = { Edit = true, View = true, Get = true, Put = true, Stop = true, Del = true, New = true, Sort = true, Delcol = true, Newcol = true, Home = true, Agent = true, Note = true, Undo = true, Redo = true }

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
local OFFERED <const>: {string} = { "Edit", "View", "Stop", "Get", "Undo", "Redo", "Put", "Del", "Note" }

--- Has the tag of a window offer the commands that do something now. All other words in it stay, and what somebody took out does not come back while it would have stayed.
local function offer(window: Part)
  local out: mut {string} = { if window.rendered then "Edit" else "View" end }
  if window.running ~= nil then out[#out + 1] = "Stop" end
  if not prints(window) then
    out[#out + 1] = "Get"
  end
  if #(window.steps or {}) > 0 then out[#out + 1] = "Undo" end
  if #(window.undone or {}) > 0 then out[#out + 1] = "Redo" end
  if window.changed and not prints(window) then out[#out + 1] = "Put" end
  out[#out + 1] = "Del"
  out[#out + 1] = "Note"
  local now, before = table.concat(out, " "), String.split(window.offered, " ")
  if now == window.offered then return end
  window.offered = now
  local left, right = halves(window.tag)
  local words: mut {string} = {}
  for word in left:gmatch("%S+") do
    if index_of(OFFERED, word) == nil or index_of(out, word) ~= nil then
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
  changed(window.id .. "/tag", tag)
end

local function state(window: Part): string
  return assert(Json.encode({ rendered = window.rendered, running = window.running ~= nil, changed = window.changed, input = window.input == true, hidden = window.hidden or "" }))
end

--- Tells how a window is, once that is another.
local function stated(window: Part)
  changed(window.id .. "/state", state(window))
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
end

--- Tells what is marked in a window.
local function marked(window: Part)
  changed(window.id .. "/marks", (window.marks or "") .. "\n\n" .. (window.noted or ""))
end

local function add_output(window: Part, text: string)
  local said = String.as_utf8(text)
  if #window.body + #said > BODY_MOST then
    set_body(window, String.as_utf8((window.body .. said):sub(-BODY_MOST // 2)))
  else
    window.body = window.body .. said
    unkept = true
    tell({ path = window.id .. "/body", add = said })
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

local function laid() changed("page/layout", layout()) end

local function new_id(): string
  count = count + 1
  return tostring(count)
end

--- Puts `part` among `all`, after `after` or the largest, which gives it half of its room.
local function add(all: mut {Part}, part: Part, after?: Part)
  local at = 0
  for i, one in ipairs(all) do
    if one == after or (after == nil and (at == 0 or one.size > assert(all[at]).size)) then
      at = i
    end
  end
  local before = all[at]
  if before ~= nil then
    before.size = before.size / 2
    part.size = before.size
  end
  table.insert(all, at + 1, part)
end

--- Takes `part` out of `all`. The one before it gets its room, or the one after.
local function take(all: mut {Part}, part: Part)
  for i, one in ipairs(all) do
    if one == part then
      table.remove(all, i)
      local heir = all[math.max(i - 1, 1)]
      if heir ~= nil then heir.size = heir.size + part.size end
      return
    end
  end
end

local function column_of(window: Part): Part
  for _, column in ipairs(columns) do
    for _, one in ipairs(column.windows or {}) do
      if one == window then return column end
    end
  end
  error("a window with no column")
end

--- Tells all of a part, which is new to the page.
local function told(part: Part)
  changed(part.id .. "/tag", part.tag)
  if part.windows == nil then
    changed(part.id .. "/state", state(part))
    changed(part.id .. "/body", part.body)
    marked(part)
  end
end

local function new_column(): Part
  local column: Part = { id = new_id(), tag = "New Sort Delcol | ", size = 1, offered = "", windows = {}, body = "", rendered = false, changed = false, followers = {} }
  parts[column.id] = column
  add(columns, column)
  laid()
  told(column)
  return column
end

local function new_window(column: Part, tag: string, after?: Part): Part
  local window: Part = { id = new_id(), tag = tag, size = 1, offered = "", body = "", rendered = false, changed = false, followers = {} }
  parts[window.id] = window
  add(assert(column.windows), window, after)
  laid()
  told(window)
  offer(window)
  return window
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
    new_window(if from.windows ~= nil then from else column_of(from) end, short(folder .. "/+Errors") .. " | ")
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
  if not there.exists and (name == "home.md" or name == "plumb.tl") then
    return Fs.read(HERE .. "/" .. name)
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

local function close(window: Part)
  stop(window)
  local column = column_of(window)
  take(assert(column.windows), window)
  parts[window.id] = nil
  if is_notes(window) then forget(folder_of(window)) end
  for _, one in ipairs(window.followers) do
    one.queue:close()
  end
  laid()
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

--- The page counts a text in units of 16 bits, and a program in bytes: how many units the first `bytes` bytes are, and where a unit begins.
local function units_of(text: string, bytes: integer): integer
  local _, most = text:sub(1, bytes):gsub("[\xF0-\xF7]", "")
  local _, rest = text:sub(1, bytes):gsub("[\128-\xBF]", "")
  return bytes - rest + most
end
local function byte_of(text: string, units: integer): integer
  local low, high = 0, #text
  while low < high do
    local middle = (low + high) // 2
    if units_of(text, middle) < units then low = middle + 1 else high = middle end
  end
  return low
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
  local whole = head or address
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
  tell({ show = window.id, start = units_of(body, from - 1), ["end"] = units_of(body, to), jump = by_person })
end

--- Opens `address`, a name or a name and its lines as `home.md:5,7`, or those and a fragment, in a window beside `from`, or finds the one that shows it.
local function open(from: Part, address: string): (true) | (nil, Failure)
  local name, lines, fragment = address_of(address)
  local path = place(name, name_of(from))
  local shown = window_of(name, name_of(from))
  if shown ~= nil then
    if not by_person and not prints(shown) and not shown.changed then
      local ok, unread = get(shown)
      if ok == nil then return nil, unread end
    end
    show(shown, lines, fragment)
    return true
  end
  local called = short(path)
  local data, why = got(called)
  if data == nil then return nil, why end
  local window = new_window(if from.windows ~= nil then from else column_of(from) end, called .. " | ", if from.windows == nil then from else nil end)
  window.rendered = String.ends_with(called, ".md") or String.ends_with(called, "/")
  stated(window)
  set_body(window, data)
  show(window, lines, fragment)
  return true
end

--- What each line of the shell has: `win`, until a program can serve files, and the agents. `Agent` asks which model it is to be, and the others are of one company.
local COMMANDS <const> = 'win() { cosmic ' .. HERE .. '/win.tl "$@"; }\nAgent() { cosmic ' .. HERE .. '/agent.tl any "$@"; }\nClaude() { cosmic ' .. HERE .. '/agent.tl anthropic "$@"; }\nGemini() { cosmic ' .. HERE ..
  '/agent.tl gemini "$@"; }\nGPT() { cosmic ' .. HERE .. '/agent.tl openai "$@"; }\nOpenRouter() { cosmic ' .. HERE .. '/agent.tl openrouter "$@"; }\n'

--- Runs `line` by the shell. What it prints is shown in a window of its own, whose tag keeps the line, so that it can be run there again.
local function shell(from: Part, line: string)
  local shown = from.output
  local known = if shown ~= nil then parts[shown] else nil end
  local window = if from.windows == nil and prints(from) then from
    elseif known ~= nil and known.running == nil and after_bar(known) == line then known
    else new_window(if from.windows ~= nil then from else column_of(from) end, short(folder_of(from) .. "/+" .. (line:match("^[%w_.-]+") or "sh")) .. " | " .. line, if from.windows == nil then from else nil end) end
  if window ~= from then from.output = window.id end
  if window.running ~= nil then stop(window) end
  local env = Env.all()
  local cwd = folder_of(from)
  env["PWD"], env["WINDOWID"], env["WINDOWS"] = cwd, window.id, tostring(port)
  local script = COMMANDS .. line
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
    add_output(window, tostring(why) .. "\n")
    return
  end
  window.running, window.rendered = handle, false
  stated(window)
  Poll.spawn(function()
    local out = assert(handle.stdout_stream)
    while true do
      local data = out:read(65536)
      if data == nil or data == false then break end
      if parts[window.id] ~= nil and window.running == handle then add_output(window, data) end
    end
    local result = handle:wait()
    if window.running ~= handle then return end
    window.running, window.hidden = nil, nil
    if parts[window.id] == nil then return end
    local status = if result ~= nil then Child.shell_status(result) else 1 end
    if status ~= 0 and not (window.input == true and status == 130) then
      add_output(window, "exit " .. tostring(status) .. "\n")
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
  local _, _ = assert(presses):try_send({ text = rest, window = from.id, person = by_person })
end

--- Runs the plumber, a program that says what each press means: the person's own, or else the one that came with this.
local function plumbing()
  local OWN <const>, FIRST <const> = HOME .. "/plumb.tl", HERE .. "/plumb.tl"
  local running: Child.Handle? = nil
  local lines: (function(): string?)? = nil
  local source = ""
  --- What the plumber at `path`, whose text is `now`, says to `line`, or nil and what it printed.
  local function said(path: string, now: string, line: string): (string) | (nil, string)
    if running == nil or source ~= now then
      if running ~= nil then local _, _ = sys.kill(running!.pid, sys.SIGKILL) end
      local handle, why = Child.start({ assert(Proc.executable()), path }, { cwd = HOME, stdin = "stream", stdout = "stream", stderr = "stdout", timeout_ns = Child.FOREVER })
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
    local from = parts[press.window] or columns[#columns] or new_column()
    local line = assert(Json.encode({ text = press.text, window = from.id, name = name_of(from), folder = folder_of(from) }))
    local mine = own()
    local answer, why = said(if mine ~= nil then OWN else FIRST end, mine or first, line)
    if answer == nil and mine ~= nil then
      trouble(from, "plumb.tl: " .. why .. "\nThe plumber that came with this does it in place of yours.")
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

--- Who follows all windows.
local watchers: mut {Watcher} = {}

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

--- Sets what stands after the bar of a tag.
local function set_line(window: Part, line: string)
  local left = halves(window.tag)
  window.tag = left .. "| " .. line
  changed(window.id .. "/tag", window.tag)
end

--- A new window called `name`, in the last column, which is not the only one.
local function beside(name: string): Part
  local column = if #columns == 1 then new_column() else columns[#columns] or new_column() end
  return new_window(column, name .. " | ")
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
local function note(window: Part, text: string): (true) | (nil, Failure)
  local what, why = Json.decode_object(text)
  if what == nil then return nil, why end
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
  local notes = called_so(NOTES, folder)
  if notes == nil then
    notes = beside(short(folder .. "/" .. NOTES))
    notes.rendered = true
    stated(notes)
  end
  add_output(notes, out .. "\n")
  happened(notes, { kind = "body" })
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

--- What each line of `ctl` does in a window, by its first word.
local WINDOW <const>: {string: function(window: Part, rest: string): (true) | (nil, Failure)} = {
  edit = function(window: Part): (true) | (nil, Failure)
    window.rendered = false
    stated(window)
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
    stop(window)
    return true
  end,
  del = function(window: Part): (true) | (nil, Failure)
    close(window)
    return true
  end,
  open = open,
  plumb = function(from: Part, rest: string): (true) | (nil, Failure)
    plumb(from, rest)
    return true
  end,
  line = function(window: Part, rest: string): (true) | (nil, Failure)
    set_line(window, rest)
    return true
  end,
  note = note,
  -- `hidden PROMPT` has the page ask for a text that it does not show, and `typed` gives it to the programs that follow this window. It is kept nowhere here.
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
  -- The program of this window takes the lines that are typed here.
  input = function(window: Part): (true) | (nil, Failure)
    window.input = true
    stated(window)
    return true
  end,
}
local COLUMN <const>: {string: function(column: Part, rest: string): (true) | (nil, Failure)} = {
  plumb = function(from: Part, rest: string): (true) | (nil, Failure)
    plumb(from, rest)
    return true
  end,
  new = function(column: Part): (true) | (nil, Failure)
    focus(new_window(column, " | "))
    return true
  end,
  open = open,
  sort = function(column: Part): (true) | (nil, Failure)
    table.sort(assert(column.windows), function(a: Part, b: Part): boolean
      return name_of(a) < name_of(b)
    end)
    laid()
    return true
  end,
  delcol = function(column: Part): (true) | (nil, Failure)
    for _, window in ipairs({ table.unpack(column.windows or {}) }) do
      close(window)
    end
    take(columns, column)
    parts[column.id] = nil
    laid()
    return true
  end,
}

--- Does one line of the `ctl` of `part`, the page where that is nil.
local function control(part: Part?, line: string): (true) | (nil, Failure)
  local word, rest = line:match("^(%S+)%s*(.-)%s*$")
  if word == nil or rest == nil then return true end
  if word == "run" or word == "press" then
    if part == nil then
      if rest == "Newcol" then return control(nil, "newcol") end
      -- What the page is asked for shows in its last column, or in a new one.
      local column = columns[#columns] or new_column()
      if rest == "Home" then return open(column, "home.md") end
      if rest == "Agent" then
        shell(column, "Agent")
        return true
      end
      shell(column, rest)
      return true
    end
    local does = if part.windows ~= nil then COLUMN else WINDOW end
    local command = if WORDS[rest] == true then does[rest:lower()] else nil end
    if part.windows == nil then
      local pressed, input = word == "press", part.input == true
      if command == nil or (input and not pressed) then
        local event: {string: Json.Value} = { kind = if pressed then "press" else "line" end, text = rest }
        local heard = happened(part, event)
        if input and not heard then wake(part, event) end
        if input or (heard and pressed) then return true end
      end
    end
    if command ~= nil then return command(part, "") end
    shell(part, rest)
    return true
  end
  if part == nil then
    if word == "plumb" then
      plumb(columns[#columns] or new_column(), rest)
      return true
    end
    if word ~= "newcol" then return nil, Failure.new(word .. ": the page has no such command") end
    new_column()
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
  for _ in pairs(parts) do
    old = old + 1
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
    for _, column in ipairs(columns) do
      for _, window in ipairs(column.windows or {}) do
        out[#out + 1] = window.id .. (if name_of(window) == "" then "" else " " .. called_by(window, asker) end) .. "\n"
      end
    end
    return table.concat(out)
  end
  local part, file = find(path, asker)
  if part == nil then return nil, file end
  if part == false then
    if file == "tag" then return page_tag elseif file == "layout" then return layout() end
  elseif file == "tag" then
    return part.tag
  elseif part.windows == nil and file == "body" then
    return part.body
  elseif part.windows == nil and file == "ctl" then
    return state(part) .. "\n"
  end
  return nil, Failure.new(path .. ": cannot be read")
end

--- Writes `data`. `person` says that it is the page, which shows it already.
local function write(path: string, data: string, person: boolean, asker?: string): (true) | (nil, Failure)
  by_person = person
  --- What is new in a body that somebody else changed: its first byte, and how many.
  local new_at, new_bytes = 0, 0
  local part, file = find(path, asker)
  if part == nil then return nil, file end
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
  end
  if part ~= false and new_at > 0 then light(part, new_at, new_bytes) end
  if part ~= false and part.windows == nil and (person or asker ~= part.id) then
    happened(part, { kind = file })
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
      local ok, why = write(Json.string_of(call["write"]) or "", Json.string_of(call["data"]) or "", false, asker)
      reply(if ok ~= nil then { data = "" } else { error = tostring(why) } end)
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

local function keep()
  local all: mut {Json.Value} = {}
  for id, part in pairs(parts) do
    all[#all + 1] = { id = id, tag = part.tag, size = part.size, noted = part.noted or "", input = part.input == true, offered = part.offered, steps = steps_out(part.steps), undone = steps_out(part.undone), ran = part.ran or "", rendered = part.rendered, changed = part.changed,
      column = part.windows ~= nil, body = if part.changed or prints(part) or name_of(part) == "" then part.body else false end }
  end
  local _, _ = Fs.write(KEPT, assert(Json.encode({ count = count, tag = page_tag, layout = layout(), parts = Json.array(all) })))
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
  count, page_tag = Json.integer_of(kept["count"]) or 0, Json.string_of(kept["tag"]) or page_tag
  local _, line = halves(page_tag)
  page_tag = "Newcol Home Agent Back |" .. line
  for _, row in ipairs(Json.array_of(kept["parts"]) or {}) do
    local one = Json.object_of(row) or {}
    local column = one["column"] == true
    local part: Part = { id = Json.string_of(one["id"]) or "", tag = Json.string_of(one["tag"]) or "", size = Json.number_of(one["size"]) or 1, offered = Json.string_of(one["offered"]) or "",
      windows = if column then {} else nil end, body = Json.string_of(one["body"]) or "", rendered = one["rendered"] == true, changed = one["changed"] == true, noted = some(one["noted"]), input = one["input"] == true or one["asks"] == true, ran = if one["ran"] == "agent" then "Agent" else some(one["ran"]) end, steps = steps_in(one["steps"]), undone = steps_in(one["undone"]), followers = {} }
    if not column and one["body"] == false then
      local data, why = got(name_of(part))
      part.body = data or tostring(why)
    end
    if name_of(part) == "+notes" then part.tag = part.tag:gsub("%+notes", NOTES) end
    parts[part.id] = part
  end
  local ok = lay(Json.string_of(kept["layout"]) or "")
  if ok == nil then
    for id in pairs(parts) do
      parts[id] = nil
    end
    count = 0
  end
  -- A page that was left empty begins again.
  return ok ~= nil and #columns > 0
end

Poll.run(function()
  presses = Channel.new({ capacity = 64, overflow = "close" })
  local listener = assert(Net.listen(Net.tcp("127.0.0.1", 0)))
  port = assert(listener.address.port)
  if back() then
    for _, part in pairs(parts) do
      told(part)
      if part.windows == nil then offer(part) end
    end
  else
    local column = new_column()
    local ok, why = open(column, "home.md")
    if ok == nil then trouble(column, tostring(why)) end
  end
  changed("page/tag", page_tag)
  tell({ ready = true })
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
  local keeping = Poll.spawn(function()
    while Clock.sleep(Clock.ms(100)) ~= nil do
      if unkept then
        unkept = false
        keep()
      end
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
  keeping:cancel()
  keep()
end)
