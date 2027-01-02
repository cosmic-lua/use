--- The commands of `ctl`, for a window, a column and the page, and the lists of the tags.

local Apps = require("lib.apps")
local Able = require("lib.able")
local Acts = require("lib.acts")
local Clock = require("cosmic.clock")
local Codec = require("cosmic.codec")
local Complete = require("lib.complete")
local Docs = require("lib.docs")
local Drawing = require("lib.drawing")
local Edit = require("lib.edit")
local Edits = require("apps.windows.edits")
local Failure = require("cosmic.failure")
local Folder = require("lib.folder")
local Fs = require("cosmic.fs")
local Host = require("lib.host")
local Json = require("cosmic.json")
local Layout = require("apps.windows.layout")
local Line = require("lib.line")
local Lines = require("lib.lines")
local Model = require("apps.windows.model")
local Own = require("lib.own")
local Palette = require("lib.palette")
local Past = require("lib.past")
local Poll = require("cosmic.poll")
local Quote = require("lib.quote")
local Settings = require("lib.settings")
local Sheet = require("lib.sheet")
local Shown = require("lib.shown")
local Start = require("apps.windows.start")
local State = require("lib.state")
local String = require("cosmic.string")
local Units = require("lib.units")
local Words = require("lib.words")

local type Drawn = Model.Drawn
local type Part = Model.Part
local going <const> = Model.going
local columns <const> = Model.columns
local parts <const> = Model.parts
local HOME <const> = Model.HOME
local WORDS <const> = Model.WORDS
local trail <const> = Layout.trail

--- What the lines of `ctl` do.
local record Commands
  --- Runs one line of the `ctl` of `part`, or of the page if `part` is nil. `on` is the number of the last update of the text that the host had when it
  --- wrote the line.
  control: function(part: Part?, line: string, who: Acts.Who, on?: integer): (true) | (nil, Failure)
  --- Runs a line of a tag. `how` says for what it is:
  --- - `press`: a word that was pressed
  --- - `run`: for the program of the window if that takes lines, and no command of the page
  --- - `feeds`: for that program in any case
  --- - `exec`: never for it
  runs: function(part: Part?, how: string, line: string, who: Acts.Who): (true) | (nil, Failure)
end

local type OnPart = function(part: Part, rest: string, who: Acts.Who, on?: integer): (true) | (nil, Failure)

--- Sets the whole tag of a part, or of the page. The host shows already what the person wrote.
function Commands.tag(part: Part?, text: string, who: Acts.Who)
  local tag = text:gsub("\n.*$", "")
  local id = if part ~= nil then part.id else "page" end
  if part == nil then
    Model.page_tag = tag
  else
    -- The line from before the change can return.
    local _ = going.typing(part)
    -- A program can change the name of a window that shows no file, such as `+echo`, to that of a file.
    if who == "program" and part.windows == nil and Model.prints(part) and Fs.basename(part.holds or "+"):sub(1, 1) == "+" then
      part.holds = Model.name_of(part)
    end
    local before = Model.name_of(part)
    part.tag = tag
    -- The new name of a window names its folder. The program of a console says which one it has.
    if part.windows == nil and part.console == nil and Model.name_of(part) ~= before then
      part.folder = nil
    end
  end
  local listed = going.completing
  if listed ~= nil and listed.id == id and not listed.body and listed.tag ~= tag then
    going.completed()
  end
  if who == "person" then
    going.typed(part)
    going.picks(part)
  else
    going.typing(part):put(String.trim(Model.right_of(tag)))
    Model.tell({ kind = "tag", id = id, text = text })
  end
  going.unkept = true
  Model.worded(id, if part ~= nil then part.tag else Model.page_tag end, if part ~= nil and part.windows == nil then part else nil end)
  if part ~= nil then
    Model.colored(part)
    if part.windows == nil then
      Start.happened(part, { kind = "tag", typed = who == "person" })
    end
  end
end

--- Stores the selection `what` of the host: that of `dot` and `held`, and the answer to the question `sel`. `on` is the number of the last update of the
--- text that the host had then.
function Commands.selects(window: Part, what: {string: Json.Value}, on?: integer)
  local its: mut {string: Json.Value} = {}
  for name, value in pairs(what) do
    its[name] = value
  end
  -- Others can have changed the text since the host got it, such as with new output above the line that the person types.
  local start, last = Json.integer_of(what["start"]), Json.integer_of(what["end"])
  if window.updates ~= nil and on ~= nil and start ~= nil and last ~= nil then
    its["start"] = window.updates!:place(window.body, on, start, false)
    its["end"] = window.updates!:place(window.body, on, last, last > start)
  end
  window.selected = its
end

--- What each act of lib/acts.tl does. This module fills the lists below, because an act can run another one.
local record Does
  mut window: {Acts.Name: OnPart}
  mut column: {Acts.Name: OnPart}
  --- Those of a window or a column alike, and those that do the same everywhere. Without a part, they are for the page.
  mut anywhere: {Acts.Name: function(part: Part?, rest: string, who: Acts.Who): (true) | (nil, Failure)}
  mut page: {Acts.Name: function(rest: string, who: Acts.Who): (true) | (nil, Failure)}
end
Does.window, Does.column, Does.anywhere, Does.page = {}, {}, {}, {}

function Commands.control(part: Part?, line: string, who: Acts.Who, on?: integer): (true) | (nil, Failure)
  local word, rest = line:match("^(%S+)%s*(.-)%s*$")
  if word == nil or rest == nil then return true end
  local place: Acts.Place = if part == nil then "page" elseif part.windows ~= nil then "column" else "window" end
  local act, why = Acts.take(word, rest, place)
  if act == nil then return nil, why end
  -- In a window, `draw pen` is for this program and not for the host, and so is the end of a drawing.
  local here = part ~= nil and (rest ~= "" or (part.sheet ~= nil and part.sheet!.tool ~= nil))
  if act.needs ~= nil and not (act.name == "draw" and here) then
    local able, lack = Able.does(act.needs!)
    if able == nil then return nil, lack end
  end
  local own = if part == nil then nil elseif part.windows ~= nil then Does.column[act.name] else Does.window[act.name] end
  if own ~= nil then return own(part!, rest, who, on) end
  local anywhere = Does.anywhere[act.name]
  if anywhere ~= nil then return anywhere(part, rest, who) end
  return assert(Does.page[act.name])(rest, who)
end

--- Returns true if a word in a tag is the name of a file to open. A word that starts with `./` is a program to run.
local function is_file(word: string, folder: string): boolean
  if word:find("%s") ~= nil or String.starts_with(word, "./") then return false end
  -- In `cat<*.md`, the shell reads the `*`.
  if word:find("*", 1, true) ~= nil and word:find("[<>|;&$]") ~= nil then return false end
  local path = Model.place((word:gsub(":%d+$", ""):gsub(":%d+,%d+$", "")), folder)
  if Start.got(Start.short(path)) ~= nil then return true end
  -- A window cannot show this file, so the person gets the reason. A program in it runs.
  local there, _ = Fs.stat(path)
  return there ~= nil and (there.mode & 0x49) == 0
end

--- Shows the window `word`, such as +Plan or sub/+Plan, relative to the folder of `from`, and creates it if it is missing. Returns false if `word`
--- is not such a name.
local function goes_to(word: string, from: Part, who: Acts.Who): boolean
  if word:match("^[^%s|]*%+[%w_.-]+$") == nil or Fs.basename(word):sub(1, 1) ~= "+" then
    return false
  end
  local folder = Start.folder_of(from)
  local there = Start.window_of(word, folder .. "/")
  if there ~= nil then Layout.appear(there) end
  local window = there or Layout.new_window(Layout.output_column(from), Start.short(Model.place(word, folder .. "/")) .. " | ", if from.windows == nil then from else nil end)
  Model.focus(window, who)
  going.begun = window.id
  return true
end

--- Shows the position of the step `n` again. If its window was closed, opens the file.
local function went(n: integer): (true) | (nil, Failure)
  local at = trail[n]
  if at == nil then return true end
  local id, name = Json.string_of(at["id"]) or "", Json.string_of(at["name"]) or ""
  local window = parts[id]
  if window == nil and name ~= "" then
    window = Start.window_of(name)
    if window == nil and Fs.basename(name):sub(1, 1) ~= "+" then
      local ok, why = Start.open(Layout.active_column(), Model.place(name), "program")
      if ok == nil then return nil, why end
      window = Start.window_of(name)
    end
  end
  if window ~= nil then
    Model.caught_up(window)
    local held = if at["held"] ~= nil then Json.object_of(at["held"]!) else nil end
    local start = if held ~= nil then Json.integer_of(held["start"]) else nil end
    if start ~= nil then Model.outline_open(window, Lines.byte(window.body, start)) end
    Model.tell({ kind = "place", id = window.id, data = assert(Json.encode(at)), how = "back" })
  end
  return true
end

going.steps = function(steps: integer): (true) | (nil, Failure)
  -- Only the last places are kept.
  local by = steps
  while by ~= 0 and trail[going.step + by + 1] == nil do
    by = by - (if by > 0 then 1 else -1 end)
  end
  if by == 0 then return true end
  going.step = going.step + by
  going.unkept = true
  return went(going.step + 1)
end

--- `enter WHAT` handles Enter in a tag. WHAT is JSON:
--- - `tag`: the text of the tag as the host shows it
--- - `from` and `to`: the selection in that text
--- - `here`: for `key`, whether the cursor is in the tag
--- - `fresh`: whether the line after the bar was typed since the last Enter
--- - `lines`: the selected words of a rendered text as the person sees them, if a line break in them is not one of the text
--- - `body`: for Enter in the text of a console, only this
--- - `runs`: whether the person executes the line, with Option. Otherwise a program that takes lines gets it
---
--- With `comment`, the line is a comment in any case.
local function enter(part: Part?, what: {string: Json.Value}, who: Acts.Who, comment?: boolean): (true) | (nil, Failure)
  if what["body"] == true then
    if part ~= nil then going.enters(part, who) end
    return true
  end
  -- The positions are those in `tag`, which the host shows. The program can have added a word such as `Stop` since then, and at the place of the cursor there
  -- can be another command now. So a place before the bar is one in that tag, and a place after it moves with the bar.
  local now = if part ~= nil then part.tag else Model.page_tag end
  local is_window = part ~= nil and part.windows == nil
  local tag = Json.string_of(what["tag"]) or now
  local from, to = Lines.byte(tag, Json.integer_of(what["from"]) or 0), Lines.byte(tag, Json.integer_of(what["to"]) or 0)
  local bar = tag:find("|", 1, true) or (#tag + 1)
  if from >= bar then
    local moved = (now:find("|", 1, true) or (#now + 1)) - bar
    tag, from, to, bar = now, from + moved, to + moved, bar + moved
  end
  local line = String.trim(tag:sub(bar + 1))
  local mode = if part ~= nil and is_window then going.typing(part) else nil end
  if mode ~= nil and mode.how == "look" and comment ~= true and from >= bar then
    going.seeks(assert(part), if what["back"] == true then "last" else "next" end, who)
    return true
  end
  local asking = mode ~= nil and mode.how == "words"
  local held = if is_window then assert(part).selected else nil end
  local text_held = if held ~= nil then Json.string_of(held["text"]) or "" else "" end
  -- A line that Up has just brought back counts as typed, also before the page has shown it.
  local past = if part ~= nil then part.past else going.past end
  local fresh_line = what["fresh"] == true or (past ~= nil and Past.shows(past, line))
  --- Remembers the line, and empties the bar if the person has just typed the line there. Other words stay, as they can be there for clicks.
  local function used()
    going.ran(part, line)
    if fresh_line then
      going.retag(part, String.trim(Model.left_of(now)) .. " | ", who)
    end
  end
  --- The words were not for the text, or have gone to the program.
  local function done()
    if not asking then return end
    local _ = assert(mode):back()
    going.mode(assert(part), false)
  end
  --- Makes a comment of the line on the selection. If the words are missing, the tag waits for them.
  local function give(): (true) | (nil, Failure)
    local window = assert(part)
    if line == "" or (not asking and not fresh_line) then
      going.asks(window, true)
      going.retag(window, String.trim(Model.left_of(now)) .. " | ", who)
      going.mode(window, true)
      return true
    end
    local its: mut {string: Json.Value} = { words = line, text = text_held }
    for _, place_of in ipairs({ "start", "end" }) do
      local at = if held ~= nil then held[place_of] else nil end
      if at ~= nil then its[place_of] = at end
    end
    -- After an error, the words stay in the tag.
    local ok, unmade = going.comment(window, assert(Json.encode(its)), who)
    if ok == nil then return nil, unmade end
    -- After a comment, nothing is selected, and the cursor returns to the text.
    local last = Edits.dot_of(window, who).past - 1
    window.selected = nil
    Model.tell({ kind = "select", id = window.id, from = Lines.units(window.body, last), to = Lines.units(window.body, last) })
    if not asking then
      going.typing(window).kept = ""
    end
    going.unmode(window, true)
    return true
  end
  if comment == true then return give() end
  local chosen = String.trim(tag:sub(from + 1, to))
  -- After Cmd+K, the whole line is selected. That is the line, and not a part of it.
  if chosen == line and from >= bar then chosen = "" end
  if chosen ~= "" and to < bar then return Commands.control(part, "press " .. chosen, who) end
  local executes = what["runs"] == true
  for _, one in ipairs(Model.commands(tag, is_window)) do
    -- After the bar, Enter is for the whole line.
    if from < bar and from >= one.from - 1 and from <= one.last then
      return Commands.control(part, "press " .. one.word, who)
    end
  end
  if chosen == "" and (from < bar or line == "") then return true end
  -- The line is for the list that it has opened, and not for the program of the window.
  if chosen == "" and part ~= nil and going.picking ~= nil and going.picking!.id == part.id then
    if line:find("%s%-%-help$") == nil then return going.pick(part, line, who) end
    if part.input == true or part.console ~= nil then
      return Commands.runs(part, "exec", line, who)
    end
  end
  -- A program that takes lines gets all of them, also one that is a command here. Option executes it.
  local sends = part ~= nil and is_window and not executes and (part.input == true or part.console ~= nil)
  if chosen == "" and part ~= nil and is_window and (executes or part.input ~= true or text_held ~= "") then
    -- A command for the text is not a comment on it. `Edit` can also be the first word of a comment.
    local words = Edits.text_command(line)
    if words ~= nil and (line:sub(1, 4) ~= "Edit" or text_held == "" or Edit.is_command(words)) then
      done()
      used()
      return Edits.edited(part, words, who)
    end
  end
  if chosen == "" and part ~= nil and is_window and not executes then
    -- Words that the person typed over a selection in the body are a comment on it (`asking`). A line that they typed in the tag itself runs. If the
    -- program takes lines, words typed in the body without a selection go to the program.
    if asking and (text_held ~= "" or assert(mode).comment or part.input ~= true) then
      return give()
    end
  end
  -- The name of the receiver stays, and the person goes on in the text. A word such as `Move 3` is a command here too.
  -- A host empties the line at once at Enter, so the program sends the tag again.
  if chosen == "" and part ~= nil and is_window and not asking and Model.is_free(part) and select(2, going.linked(part)) ~= nil and Words.of(line) == nil then
    going.completed()
    Model.tagged(part)
    Model.focus(part, who)
    return true
  end
  done()
  if chosen == "" then used() end
  going.asked = going.acts
  return Commands.runs(part, if executes then "exec" elseif sends then "feeds" else "run" end, if chosen ~= "" then chosen else line end, who)
end

--- Returns the values of the forms in a window by name, or nil if a view has not read the text yet.
function Commands.values_in(window: Part): {string: Json.Value}?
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

--- Returns the position in `body` of the text of the drawn block number `at`.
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
        its = Model.views[name or ""] == true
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

--- `change WHAT` updates the text of a block after the person changed a part of it. WHAT is JSON: the number of the `block`, the first byte `from` in
--- its text, the old text `was`, the new text `now`, and the `name` of the part. The name identifies the part if the text has changed in the
--- meantime.
local function change(window: Part, rest: string): (true) | (nil, Failure)
  local what, why = Json.decode_object(rest)
  if what == nil then return nil, why end
  local at, from = Json.integer_of(what["block"]) or 0, Json.integer_of(what["from"]) or 1
  local was, now = Json.string_of(what["was"]) or "", (Json.string_of(what["now"]) or ""):gsub("[\r\n]+", " ")
  local start = if not Model.prints(window) and Model.views[Model.kind_of(Model.name_of(window))] == true then 1 else place_of(window.body, at) end
  if start == nil then return nil, Failure.new("the text of that part has changed. Try again") end
  -- The text can have changed since the page got this block, so the name of the part and its last known place count first.
  local its = (window.blocks or {})[at]
  local none: {{string: Json.Value}} = {}
  -- If the text has changed in another way, nothing tells where an empty part is now.
  local known = its ~= nil and window.body:sub(start, start + #its.text - 1) == its.text
  local page_from, page_was, best = from, was, -1.0
  for _, field in ipairs(if its ~= nil then its.fields else none end) do
    local first, old = Json.integer_of(field["from"]) or 1, Json.string_of(field["was"]) or ""
    if field["name"] == what["name"] and (known or old ~= "") and window.body:sub(start + first - 1, start + first + #old - 2) == old then
      -- Several parts can have one name. The best one has the same text, and then the nearest place in the text that was drawn.
      local fits = (if old == page_was then 1 else 0 end) + 1 / (1 + math.abs((Json.integer_of(field["drawn"]) or first) - page_from))
      if fits > best then from, was, best = first, old, fits end
    end
  end
  if best < 0 and (was == "" or window.body:sub(start + from - 1, start + from + #was - 2) ~= was) then
    Model.caught_up(window, true)
    return true
  end
  local body = window.body:sub(1, start + from - 2) .. now .. window.body:sub(start + from + #was - 1)
  -- The page can have the block as it was before this change. The person's next change in it must still find its place.
  local blocks = window.blocks
  local block = if blocks ~= nil then blocks[at] else nil end
  if blocks ~= nil and block ~= nil then
    local fields: mut {{string: Json.Value}} = {}
    for i, field in ipairs(block.fields) do
      local first = Json.integer_of(field["from"]) or 1
      fields[i] = { name = Json.string_of(field["name"]) or "", drawn = Json.integer_of(field["drawn"]) or first, from = if first > from then first + #now - #was else first end, was = if first == from then now else Json.string_of(field["was"]) or "" end }
    end
    local all: mut {Drawn} = {}
    for i, one in ipairs(blocks) do
      all[i] = if i == at then { html = one.html, values = one.values, fields = fields, text = if known then one.text:sub(1, from - 1) .. now .. one.text:sub(from + #was) else one.text end } else one end
    end
    window.blocks = all
  end
  if body == window.body then
    Model.caught_up(window, true)
    return true
  end
  Model.remember(window, body, true)
  window.body = body
  Model.tabbed(window)
  Model.changed({ kind = "body", id = window.id, text = body })
  -- The page takes a new form only after it has heard that this change came, and a press waits for the new values.
  window.awaits = true
  Model.caught_up(window, true)
  if not Model.prints(window) then window.changed = true end
  Model.offer(window)
  Start.happened(window, { kind = "body", typed = true })
  return true
end

--- Returns all windows: first those on the page, then the hidden ones.
function Commands.ordered(): {Part}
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

--- Runs a line of the shell in a window of its own, which appears in the column `wanted`: its name, its id or its number. The number after the last column
--- makes a new one.
local function start_in(part: Part, wanted: string, line: string, who: Acts.Who): (true) | (nil, Failure)
  local at = math.tointeger(tonumber(wanted))
  if going.column(wanted) == nil and (at == nil or at < 1) then
    return nil, Failure.new("column: write the name or the number of a column, and then run LINE, such as column 3")
  end
  Start.shell(part, line, who, true)
  local window = assert(parts[going.begun])
  if window.waits == nil then
    -- The window of an earlier run of this line is on the page already.
    return Commands.control(window, "move " .. wanted, who)
  end
  -- The column of a number that is not there yet is made for the first window that needs it.
  local column = going.column(wanted)
  if column == nil then
    local shared = false
    for _, one in pairs(parts) do
      shared = shared or (one ~= window and one.waits ~= nil and one.into == wanted)
    end
    if not shared then going.fresh[wanted] = nil end
  end
  window.into = if column ~= nil then column.id else wanted end
  return true
end

--- Goes to the window `name`: a letter in the column of `part`, or the id of a window. A program only brings it into view.
local function goes_to_window(part: Part?, name: string, who: Acts.Who): (true) | (nil, Failure)
  local one = parts[name]
  if part ~= nil then
    local column = if part.windows ~= nil then part else Layout.column_of(part) end
    local n = Lines.place(name)
    if n ~= nil then one = column.windows![n] end
  end
  if one == nil or one.windows ~= nil then
    return nil, Failure.new("window: there is no window " .. name .. ". Write " .. if part ~= nil then "its letter in this column, such as b, or its id" else "its id" end)
  end
  if who == "person" then Model.tell({ kind = "focus", id = one.id }) else going.bring(one.id) end
  return true
end

--- Does a word of the tags that the person wrote in the tag of `part`, or that an app does there.
local function does_word(part: Part?, its: Words.Line, who: Acts.Who): (true) | (nil, Failure)
  local there = going.target(part, its)
  if its.word.asks ~= true then return Commands.control(there, its.does, who) end
  if there == nil then return nil, Failure.new(its.word.name .. ": there is no window") end
  local sought = its.does:match("^look%s+(.+)$")
  local act = Acts.of(its.does)
  -- For a program, this program does what it can.
  if who == "person" or (sought == nil and (act == nil or Does.window[act.name] == nil)) then
    Model.tell({ kind = "does", id = there.id, how = its.word.name .. its.does:sub(#its.word.name + 1) })
    return true
  end
  if sought == nil then return Commands.control(there, its.does, who) end
  if not Edits.search(there, sought, Edits.dot_of(there, who).past - 1, who) and #Edits.matches(there, sought) == 0 then
    return nil, Failure.new("Look: there is no match for " .. sought)
  end
  return true
end

function Commands.runs(part: Part?, how: string, line: string, who: Acts.Who): (true) | (nil, Failure)
  local rest = String.trim(line)
  local match = if how == "press" then rest:match("^Complete (%d+)$") else nil end
  if match ~= nil then
    return going.complete(part, '{"match":' .. match .. "}", who)
  end
  -- A word of the tags does the same wherever it is typed. A person's own version comes first, and runs as any other app.
  local executes, sends = how == "exec", how == "feeds" and part ~= nil and part.windows == nil
  local mine = Own.mine(rest:match("^%S+") or "") and not sends
  local its = if mine or sends then nil else Words.of(rest) end
  -- This line runs the app, which does not know of the list that the word has opened.
  if rest:find("^[GD]o%s+%-%-help$") ~= nil then
    assert(going.pick(part, "gone", who))
  end
  if its ~= nil and its.word.soon == true and (how ~= "press" or its.word.page == true or its.word.reads ~= nil) then
    return does_word(part, its, who)
  end
  if part == nil then
    if its ~= nil then return does_word(nil, its, who) end
    -- No window started a command of the page, so its output appears in the last column in view, or in a new one.
    local last = Layout.in_view(#columns)
    if goes_to(rest, last, who) then return true end
    if is_file(rest, HOME .. "/") then return Start.open(Layout.active_column(), rest, who) end
    Start.shell(last, rest, who)
    return true
  end
  -- While the person draws, some words are about the marks.
  if part.windows == nil and part.sheet ~= nil and part.sheet!:takes(rest) then
    return going.sheet(part):press(rest, part.body, Json.string_of((part.selected or {})["mark"]))
  end
  local empty: {string: Json.Value} = {}
  local values = if how == "press" and part.windows == nil then Commands.values_in(part) else empty end
  if values == nil then
    -- A view has not read the person's last input yet.
    Poll.spawn(function()
      for _ = 1, 400 do
        if part.awaits ~= true or Clock.sleep(Clock.ms(5)) == nil then break end
      end
      part.awaits = false
      local ok, why = Commands.runs(part, how, rest, who)
      if ok == nil then Start.trouble(part, tostring(why)) end
    end)
    return true
  end
  local words = if part.windows == nil and (executes or part.input ~= true) and not mine and not sends then Edits.text_command(rest) else nil end
  if words ~= nil then return Edits.edited(part, words, who) end
  -- A program does not get the words that this program adds to its tag. It can have buttons with the other names.
  local ours = WORDS[rest] == true and Words.of(rest) ~= nil and Acts.has(rest:lower(), "window")
  if part.windows == nil then
    local pressed, input = how == "press", part.input == true
    -- The name of a window in a tag leads to that window, even if a program handles the presses there.
    if pressed and goes_to(rest, part, who) then return true end
    if pressed and its ~= nil and (its.word.name == "Map" or its.word.name == "Lock") then
      return Commands.control(nil, its.does, who)
    end
    if pressed and who == "person" then
      part.goes = Clock.monotonic_ns()
    end
    if not executes and (part.console == nil or #part.followers > (part.deaf or 0)) and going.returns ~= true and (not ours or (input and not pressed)) then
      local event: mut {string: Json.Value} = { kind = if pressed then "press" else "line" end, text = rest }
      if pressed and next(values) ~= nil then event["values"] = values end
      if pressed and input and String.trim(part.draft or "") ~= "" then
        event["draft"] = part.draft!
      end
      local heard = false
      if input and not pressed then
        Edits.console_gives(part, rest, nil, false)
        heard = true
      else
        heard = Start.happened(part, event)
      end
      if input and who == "person" then
        Edits.spoken = part.id
        going.spoke = Clock.monotonic_ns()
        Model.tell({ kind = "latest", id = part.id })
      end
      if input and not heard then Edits.wake(part, event) end
      if input or heard then return true end
    end
  end
  if its ~= nil then return does_word(part, its, who) end
  -- A line that the person executes does not take the place of a program that runs.
  local apart = if executes and part.running ~= nil then true else nil end
  if mine then
    Start.shell(part, rest, who, apart, values)
    return true
  end
  if sends and part.console ~= nil then
    Edits.console_enters(part, rest, false, who)
    return true
  end
  if goes_to(rest, part, who) then return true end
  if is_file(rest, (part.folder or Start.folder_of(part)) .. "/") then
    return Start.open(part, rest, who)
  end
  if part.console ~= nil and not executes then
    -- The program can be a shell with a state of its own.
    Edits.console_enters(part, rest, false, who)
    return true
  end
  Start.shell(part, rest, who, apart, values)
  return true
end

--- Sets how many columns or windows the page shows.
local function shows_most(name: string, rest: string): (true) | (nil, Failure)
  local n = math.tointeger(tonumber(rest))
  if n == nil or n < 1 then
    return nil, Failure.new(name .. ": write a number, such as " .. name .. " 3")
  end
  return Settings.set("page", name, n)
end

--- Draws on a window, or changes its marks.
local function draws(name: string): OnPart
  return function(window: Part, rest: string): (true) | (nil, Failure)
    local ok, why = going.sheet(window):control(name, rest, window.body)
    -- The page shows what the person drew until it gets the marks again.
    if ok ~= nil then return true end
    if name ~= "draw" then going.drawn(window) end
    return nil, why
  end
end

-- The acts of a window.
Does.window = {
  edit = function(window: Part, rest: string, who: Acts.Who): (true) | (nil, Failure)
    return Edits.edited(window, rest, who)
  end,
  source = function(window: Part): (true) | (nil, Failure)
    window.rendered = false
    Model.stated(window)
    return true
  end,
  select = function(window: Part, rest: string, who: Acts.Who): (true) | (nil, Failure)
    Start.click(window, rest, who)
    return true
  end,
  reach = function(window: Part, rest: string, who: Acts.Who): (true) | (nil, Failure)
    Start.reach(window, rest, who)
    return true
  end,
  -- `tap AT` is a tap of a finger on the selection, or the second of two quick taps. On the selection, it selects the next larger unit, and otherwise the
  -- word at AT.
  tap = function(window: Part, rest: string, who: Acts.Who): (true) | (nil, Failure)
    local at, its = Start.numbers(rest)[1]!, window.selected or {}
    local from, past = Json.integer_of(its["start"]) or 0, Json.integer_of(its["end"]) or 0
    if from < past and at >= from and at <= past then
      Start.larger(window, ("%d %d"):format(from, past), who, true)
      return true
    end
    if String.trim(window.body) == "" then
      -- The page waits for an answer to each tap.
      Start.selects(window, { from = 1, past = 1, level = 2 }, who)
      return true
    end
    Start.click(window, ("%d 2"):format(at), who)
    return true
  end,
  -- `fold AT` collapses the section of the heading at a position, or opens it, and `fold AT all` does so with all of its level.
  fold = function(window: Part, rest: string): (true) | (nil, Failure)
    Model.outline_of(window):turn(Lines.byte(window.body, Start.numbers(rest)[1] or 0) + 1, String.ends_with(rest, " all"))
    going.unkept = true
    Model.outline_sent(window)
    return true
  end,
  -- `reveal AT` opens the sections that hide a position.
  reveal = function(window: Part, rest: string): (true) | (nil, Failure)
    Model.outline_open(window, Lines.byte(window.body, Start.numbers(rest)[1] or 0))
    return true
  end,
  more = function(window: Part, rest: string, who: Acts.Who): (true) | (nil, Failure)
    Start.larger(window, rest, who)
    return true
  end,
  less = function(window: Part, _: string, who: Acts.Who): (true) | (nil, Failure)
    Start.smaller(window, who)
    return true
  end,
  -- `dot WHAT` is the same as `held WHAT`, from a host whose active window this program has named. What the host wrote for the last window meanwhile
  -- made that one active again here. If the program has named another window since, the `dot` of that one comes too.
  dot = function(window: Part, rest: string, _: Acts.Who, on?: integer): (true) | (nil, Failure)
    local what, why = Json.decode_object(rest)
    if what == nil then return nil, why end
    Commands.selects(window, what, on)
    if going.named == window.id then going.chooses(window) end
    return true
  end,
  -- `held WHAT` reports the selection of the page.
  held = function(window: Part, rest: string, _: Acts.Who, on?: integer): (true) | (nil, Failure)
    local what, why = Json.decode_object(rest)
    if what == nil then return nil, why end
    Commands.selects(window, what, on)
    return true
  end,
  -- `find AT` begins a search from the first word after AT. The words are those after `Look` in the tag, now or as soon as the host has written them.
  find = function(window: Part, rest: string, who: Acts.Who): (true) | (nil, Failure)
    local line = Model.after_bar(window)
    going.typing(window):look(line, Start.numbers(rest)[1] or 0)
    going.mode(window, false)
    if Line.words(line) ~= nil then going.seeks(window, "", who) end
    return true
  end,
  -- `words` begins to take the words in the tag for the text.
  words = function(window: Part, _: string): (true) | (nil, Failure)
    going.asks(window, false)
    going.mode(window, false)
    return true
  end,
  -- `look AT` follows the word at a position, or the selection if it contains the position. The plumber decides what the word means. If it names no
  -- file, the page goes to its next occurrence. `look AT again` is another click at the same spot of the page, which now shows another part of the
  -- text: it goes to the next occurrence of the word that was searched for. Without AT, only looks for the next occurrence of the selection.
  look = function(window: Part, rest: string, who: Acts.Who): (true) | (nil, Failure)
    local dot = Edits.dot_of(window, who)
    local text = window.body:sub(dot.from, dot.past - 1)
    local sought = window.sought or ""
    local same = text ~= "" and (text:lower() == sought:lower() or (sought ~= "" and Edits.matches_at(text, sought)))
    if rest == "" or (rest:find("again", 1, true) ~= nil and same) then
      going.nearest(window, false, who)
      return true
    end
    local at = Lines.byte(window.body, Start.numbers(rest)[1] or 0) + 1
    local line = if Model.prints(window) then window.body:match("[ \t]*([^\n]*)", Lines.start(window.body, Lines.at(window.body, at))) else nil end
    local chosen = at >= dot.from and at < dot.past
    for _, one in ipairs(going.sheet(window).marks) do
      if one.kind ~= "comment" or one.closed == true or at < one.on.from or at >= one.on.past then
        continue
      end
      -- After a comment was shown, its words are selected. Another selection there is what the person means.
      if not chosen or (dot.from == one.on.from and dot.past == one.on.past) then
        return going.comments(one.id, who)
      end
    end
    if chosen then
      Edits.plumb(window, String.trim(text), who, dot.past - 1, line)
      return true
    end
    if Units.name(window.body, at) ~= "" then
      local all = Units.between(window.body, at)
      Edits.plumb(window, window.body:sub(all.from, all.past - 1), who, at, line, at - all.from)
    end
    return true
  end,
  -- `next` and `previous` select another occurrence of the selection.
  next = function(window: Part, _: string, who: Acts.Who): (true) | (nil, Failure)
    going.nearest(window, false, who)
    return true
  end,
  previous = function(window: Part, _: string, who: Acts.Who): (true) | (nil, Failure)
    going.nearest(window, true, who)
    return true
  end,
  -- The person opened `Go` or `Do` with a key, so the tag has the list also if its program takes lines.
  lists = function(window: Part): (true) | (nil, Failure)
    window.lists = true
    return true
  end,
  -- For the apps in mac/ and ios/: a click on a time shows the full time in its place. Another click shows the time since then. The page shows it in a
  -- box (times.js).
  whole = function(_: Part, rest: string): (true) | (nil, Failure)
    Shown.whole[rest] = Shown.whole[rest] ~= true
    Model.told_times(rest)
    return true
  end,
  view = function(window: Part): (true) | (nil, Failure)
    window.rendered = true
    Model.stated(window)
    return true
  end,
  get = function(window: Part): (true) | (nil, Failure) return Start.get(window) end,
  put = function(window: Part, rest: string, who: Acts.Who): (true) | (nil, Failure)
    return Start.put(window, rest, who)
  end,
  undo = function(window: Part): (true) | (nil, Failure) return Edits.undo(window, false) end,
  redo = function(window: Part): (true) | (nil, Failure) return Edits.undo(window, true) end,
  stop = function(window: Part): (true) | (nil, Failure)
    -- A program that wrote `stops` handles the event itself and continues to run.
    if window.stops ~= true or not Start.happened(window, { kind = "stop" }) then
      Start.stop(window)
    end
    return true
  end,
  del = function(window: Part, _: string, who: Acts.Who): (true) | (nil, Failure)
    Start.del(window, who)
    return true
  end,
  -- `sort COLUMN` sorts the files in the window of a folder.
  sort = function(window: Part, rest: string): (true) | (nil, Failure)
    if not going.lists(Model.name_of(window)) then
      return nil, Failure.new("Sort: this window does not show a folder")
    end
    local order = Folder.turned(window.order or "name", rest)
    if order == nil then
      return nil, Failure.new("Sort: there is no column " .. rest .. ". Write size, changed or name")
    end
    window.order = order
    return Start.get(window)
  end,
  -- `seen` reports that the person went to the window, which showed a result.
  seen = function(window: Part): (true) | (nil, Failure)
    if State.is_result(window.report) then
      window.report = if window.running ~= nil then { state = "idle" } else nil end
      going.stated(window)
      going.log(window, "state")
    end
    return true
  end,
  hide = function(window: Part): (true) | (nil, Failure)
    Start.hide(window)
    return true
  end,
  -- `drop ID Y` is the end of a drag of the window by its handle: into the column ID, Y points below the first window in view there.
  drop = function(window: Part, rest: string): (true) | (nil, Failure)
    return going.drags(window, "drop " .. rest)
  end,
  -- `divide SIZE` gives the window above SIZE points of the space of both.
  divide = function(window: Part, rest: string): (true) | (nil, Failure)
    return going.drags(window, "divide " .. rest)
  end,
  -- `try ACT` shows what `drop` or `divide` would do now, or for a column also `next` and `previous`, and changes nothing. Without an act, the page shows the present layout again.
  ["try"] = function(window: Part, rest: string): (true) | (nil, Failure)
    return going.tries(window, rest)
  end,
  -- `move N` moves the window to the column with the number or the id N. The number after the last column makes a new one, which stays out of view if
  -- the page is full. `move ID N` moves it to the place N, from 1, among the other windows of that column.
  move = function(window: Part, rest: string): (true) | (nil, Failure)
    local into, rank = rest:match("^(%w+) (%d+)$")
    if into ~= nil and rank ~= nil then
      return going.placed(window, going.column(into), math.tointeger(tonumber(rank)) or 0)
    end
    local spot, named = Lines.spot(rest), going.column(rest)
    local n, at = spot.column, spot.at
    if named ~= nil then at = nil end
    local column = named or (if n == nil then Layout.column_of(window) else columns[n] end)
    -- A letter after the last window means the end, but `to` is a word.
    if named == nil and ((n == nil and at == nil) or (at ~= nil and at > 26 and (column == nil or at > #column.windows!))) then
      return nil, Failure.new("Move: write a place, such as 3 for a column, b for a window, or 3b for both")
    end
    local from = Layout.column_of(window)
    local to = column or Layout.new_column()
    if to == from then
      if at == nil then return true end
      -- In its own column, a window keeps its size.
      local all = assert(to.windows)
      going.rank(all, window, if Layout.index_of_part(all, window) < at then at - 1 else at end)
    else
      Layout.take(assert(from.windows), window)
      if at == nil then Layout.put_in(to, window) else going.put_at(to, window, at) end
    end
    Layout.laid()
    return true
  end,
  swap = function(window: Part, rest: string): (true) | (nil, Failure)
    local spot = Lines.spot(rest)
    local n, at = spot.column, spot.at
    local from = Layout.column_of(window)
    if at == nil and (n ~= nil or going.column(rest) ~= nil) then return going.swaps(from, rest) end
    local to = if n ~= nil then columns[n] else from end
    local other = if to ~= nil and at ~= nil then to.windows![at] else nil end
    if other == nil then
      return nil, Failure.new("Swap: write the place of a window, such as 3b, or the number of a column")
    end
    -- Each takes the place and the size of the other one.
    local mine, its = assert(from.windows), assert(assert(to).windows)
    local here, there = Layout.index_of_part(mine, window), Layout.index_of_part(its, other)
    going.puts(mine, here, other)
    going.puts(its, there, window)
    window.size, other.size = other.size, window.size
    Layout.laid()
    return true
  end,
  show = function(window: Part, _: string, who: Acts.Who): (true) | (nil, Failure)
    Layout.appear(window)
    Layout.grow(Layout.column_of(window), window)
    Layout.laid()
    -- A program only returns the window to the page, and the view stays where it is.
    if who == "person" then Model.tell({ kind = "came", id = window.id }) end
    Model.focus(window, who)
    return true
  end,
  -- Scrolls to the start of the text. The page does not follow the output then.
  top = function(window: Part): (true) | (nil, Failure)
    Model.tell({ kind = "top", id = window.id })
    return true
  end,
  -- `clean` and `dirty` say whether the text has unsaved changes.
  clean = function(window: Part): (true) | (nil, Failure)
    window.changed = false
    Model.stated(window)
    Model.offer(window)
    return true
  end,
  dirty = function(window: Part): (true) | (nil, Failure)
    window.changed = true
    Model.stated(window)
    Model.offer(window)
    return true
  end,
  -- Puts the cursor at the end of the tag, or of the text of a console, if the person started the program of this window just now.
  cursor = function(window: Part): (true) | (nil, Failure)
    if Clock.monotonic_ns() - (going.spoke or -Clock.seconds(5)) < Clock.seconds(5) then
      Model.tell({ kind = "cursor", id = window.id })
    end
    return true
  end,
  open = function(window: Part, rest: string, who: Acts.Who): (true) | (nil, Failure)
    return Start.open(window, rest, who)
  end,
  send = function(window: Part, _: string, who: Acts.Who): (true) | (nil, Failure)
    local cons = window.cons
    if cons ~= nil and cons.hold then
      local at = cons:draft(assert(window.console))
      if String.trim(window.body:sub(at + 1)) == "" then return true end
      if not String.ends_with(window.body, "\n") then
        Model.console_puts(window, #window.body + 1, "", "\n", true)
        Model.sent_body(window, "\n")
      end
      window.steps, window.undone = nil, nil
      cons:send(#window.body, true)
      return true
    end
    return Edits.send(window, false, who)
  end,
  now = function(window: Part, _: string, who: Acts.Who): (true) | (nil, Failure)
    return Edits.send(window, true, who)
  end,
  line = function(window: Part, rest: string): (true) | (nil, Failure)
    Edits.set_line(window, rest)
    return true
  end,
  -- `hidden HOST BEGINS PROMPT` makes the page ask for the key for HOST, which must match the pattern BEGINS. The store of keys keeps the key, and this
  -- program never receives it. `typed key:HOST` tells the followers of this window the name of the key, which they send to HOST in place of the key.
  hidden = function(window: Part, rest: string): (true) | (nil, Failure)
    local host, begins, words = rest:match("^(%S+) (%S+) (.*)$")
    local prompt = (words or "") .. ". The key goes only to " .. (host or "")
    window.asks = if host ~= nil and begins ~= nil then { host = host, begins = begins, prompt = prompt, wrong = "This is not a valid key. " .. prompt } else nil end
    Model.stated(window)
    return true
  end,
  -- `talk ID` shows the comment ID on this window.
  talk = function(_: Part, rest: string, who: Acts.Who): (true) | (nil, Failure)
    return going.comments(rest, who)
  end,
  -- `talks ID` says that the window shows the comment ID, so that the page does not open another one for it.
  talks = function(window: Part, rest: string): (true) | (nil, Failure)
    window.talks = if rest ~= "" then rest else nil end
    return true
  end,
  -- `above LINE` shows a line of Markdown above the field for messages, which does not scroll away. Without a line, there is none.
  above = function(window: Part, rest: string): (true) | (nil, Failure)
    window.above = if rest ~= "" then rest else nil end
    Model.tell({ kind = "above", id = window.id, html = Shown.line(rest) })
    return true
  end,
  -- `forget HOST` makes the page show a button that deletes the key for HOST, because no program can delete one. `forgot key:HOST` tells the followers
  -- that the person pressed it.
  forget = function(window: Part, rest: string): (true) | (nil, Failure)
    if rest:find("^%S+$") == nil then
      return nil, Failure.new("forget: write `forget HOST`, such as `forget api.example.com`")
    end
    window.asks = { host = rest, begins = "", prompt = "", wrong = "", forget = true }
    Model.stated(window)
    return true
  end,
  forgot = function(window: Part, rest: string): (true) | (nil, Failure)
    window.asks = nil
    Model.stated(window)
    Start.happened(window, { kind = "forgot", text = rest })
    return true
  end,
  typed = function(window: Part, rest: string): (true) | (nil, Failure)
    window.asks = nil
    Model.stated(window)
    Start.happened(window, { kind = "typed", text = rest })
    return true
  end,
  stops = function(window: Part, rest: string): (true) | (nil, Failure)
    if rest ~= "" and rest ~= "only" then
      return nil, Failure.new("stops: write `stops`, or `stops only` if the program handles no presses")
    end
    window.stops = true
    if rest == "only" then window.deaf = math.min((window.deaf or 0) + 1, #window.followers) end
    return true
  end,
  -- `say` sends the program what is in the field of the window, and `say now` interrupts it for that.
  say = function(window: Part, rest: string): (true) | (nil, Failure)
    return going.says(window, rest == "now")
  end,
  name = function(window: Part, rest: string): (true) | (nil, Failure)
    local name = rest
    if rest:find("^~?/") ~= nil then
      name = Start.short(Model.place(rest))
      -- A word of the tags is no name.
      if WORDS[name] == true then name = "~/" .. name end
    end
    Commands.tag(window, name .. (if Model.name_of(window) ~= "" then window.tag:match("^%s*%S+(.*)$") or "" else " " .. (window.tag:gsub("^%s+", "")) end), "program")
    return true
  end,
  tag = function(window: Part, rest: string): (true) | (nil, Failure)
    -- Without a bar, what the person types after the bar stays.
    local typed = if rest:find("|", 1, true) == nil then " " .. (window.tag:match("|.*$") or "") else "" end
    Commands.tag(window, rest .. typed .. (if String.ends_with(rest, "|") then " " else "" end), "program")
    return true
  end,
  cleartag = function(window: Part): (true) | (nil, Failure)
    Commands.tag(window, (window.tag:match("^[^|]*|") or (window.tag .. " |")) .. " ", "program")
    return true
  end,
  -- `folder PATH` names the folder of the program, for one with a space in its name. Without a path, the name of the window shows the folder again.
  folder = function(window: Part, rest: string): (true) | (nil, Failure)
    -- The slash at the end keeps a space before it.
    window.folder = if rest ~= "" then (rest:gsub("(.)/$", "%1")) else nil end
    going.unkept = true
    return true
  end,
  -- `binds LINE` is what the shell binds before the program of this window goes on.
  binds = function(window: Part, rest: string): (true) | (nil, Failure)
    window.rebinds, going.unkept = rest, true
    return true
  end,
  change = change,
  focus = function(window: Part): (true) | (nil, Failure)
    Model.tell({ kind = "focus", id = window.id })
    return true
  end,
  size = function(window: Part, rest: string): (true) | (nil, Failure)
    if rest ~= "" and rest ~= "all" and rest ~= "share" and rest ~= "tag" then
      return nil, Failure.new("size: write all, share or tag")
    end
    going.sized(window, if rest ~= "" then rest else nil end)
    return true
  end,
  -- `execute AT` runs the word at a position, as the middle button does in Acme. The page does `Run` if its selection contains the position.
  execute = function(window: Part, rest: string, who: Acts.Who): (true) | (nil, Failure)
    local place = Lines.byte(window.body, Start.numbers(rest)[1]!) + 1
    local name = Units.name(window.body, place)
    if window.rendered then
      -- A link shows only its words.
      local first = Lines.start(window.body, Lines.at(window.body, place))
      local words = assert(window.body:match("[^\n]*", first))
      for from, label, past in words:gmatch("%[()([^%[%]]*)()%]%([^%s()]*%)") do
        local here = place - first + 1
        if here >= math.tointeger(from)! and here <= math.tointeger(past)! then
          name = Units.name(label, here - math.tointeger(from)! + 1)
        end
      end
    end
    if name == "" then return true end
    return Commands.runs(window, "exec", name, who)
  end,
  draw = draws("draw"),
  stroke = draws("stroke"),
  erase = draws("erase"),
}

-- The acts of a column.
Does.column = {
  -- `windows 5` is for this column, and `windows` gives it the number of the page again.
  windows = function(column: Part, rest: string): (true) | (nil, Failure)
    local n = math.tointeger(tonumber(rest))
    if rest ~= "" and (n == nil or n < 1) then
      return nil, Failure.new("windows: write a number, such as windows 3")
    end
    Layout.rows(column, n)
    return true
  end,
  -- `move N` moves the column to the place N, from 1, among the other columns.
  move = function(column: Part, rest: string): (true) | (nil, Failure)
    local at = math.tointeger(tonumber(rest))
    if at == nil or at < 1 then
      return nil, Failure.new("move: write the new number of the column")
    end
    going.rank(columns, column, at)
    Layout.laid(column.id, true)
    return true
  end,
  -- `name NAME` gives the column a name, which the files of the windows use (lib/acme.tl).
  name = function(column: Part, rest: string): (true) | (nil, Failure)
    column.name, going.unkept = rest, true
    return true
  end,
  -- `divide SIZE` gives the column at the left SIZE points of the width of both.
  divide = function(column: Part, rest: string): (true) | (nil, Failure)
    return going.drags(column, "divide " .. rest)
  end,
  -- `drop X` is the end of a drag of the column by its handle, X points from the left side of the page. The widths belong to the places on the page.
  drop = function(column: Part, rest: string): (true) | (nil, Failure)
    return going.drags(column, "drop " .. rest)
  end,
  ["try"] = function(column: Part, rest: string): (true) | (nil, Failure)
    return going.tries(column, rest)
  end,
  -- Shows as many windows of the column as fit.
  size = function(column: Part): (true) | (nil, Failure)
    going.view:most(Layout.index_of_part(columns, column))
    going.shows()
    return true
  end,
  -- `first` makes the column the first one in view, or as near to that as it can be. A host has moved there itself.
  first = function(column: Part): (true) | (nil, Failure)
    local _ = going.view:turn(Layout.index_of_part(columns, column) - going.view:at())
    going.shows(column.id)
    return true
  end,
  -- `next` and `previous` go to the window below or above, after a scroll over the column.
  next = function(column: Part): (true) | (nil, Failure)
    going.scrolls(column, 1)
    return true
  end,
  previous = function(column: Part): (true) | (nil, Failure)
    going.scrolls(column, -1)
    return true
  end,
  -- `show` brings the column into view.
  show = function(column: Part): (true) | (nil, Failure)
    Model.tell({ kind = "came", id = column.id })
    return true
  end,
  open = function(column: Part, rest: string, who: Acts.Who): (true) | (nil, Failure)
    return Start.open(column, rest, who)
  end,
  swap = function(column: Part, rest: string): (true) | (nil, Failure)
    return going.swaps(column, rest)
  end,
  delcol = function(column: Part, _: string, who: Acts.Who): (true) | (nil, Failure)
    -- The windows move below those of the column that gets the space. If this is the only column, its windows close.
    local at = Layout.index_of_part(columns, column)
    local heir = columns[at + 1] or columns[at - 1]
    if heir == nil then
      for _, window in ipairs({ table.unpack(column.windows or {}) }) do
        Start.del(window, who)
      end
    else
      Layout.in_pixels(heir)
      Layout.in_pixels(column)
      local windows = assert(heir.windows)
      for _, window in ipairs(column.windows or {}) do
        windows[#windows + 1] = window
      end
      for _, one in pairs(parts) do
        if one.waits == column.id then one.waits = heir.id end
      end
      Layout.active = heir.id
    end
    Layout.take(columns, column)
    parts[column.id] = nil
    Layout.laid()
    return true
  end,
}

-- The acts of a window or a column alike, and those that do the same everywhere. Without a part, they are for the page.
Does.anywhere = {
  -- Runs a line of the shell in its own window, even if the program of this window takes typed lines.
  start = function(part: Part?, rest: string, who: Acts.Who): (true) | (nil, Failure)
    Start.shell(assert(part), rest, who, true)
    return true
  end,
  -- `start-in N LINE` does the same, and the window appears in the column N.
  ["start-in"] = function(part: Part?, rest: string, who: Acts.Who): (true) | (nil, Failure)
    local wanted, line = rest:match("^(%S+)%s+(.+)$")
    return start_in(assert(part), wanted or "", line or "", who)
  end,
  window = function(part: Part?, rest: string, who: Acts.Who): (true) | (nil, Failure)
    return goes_to_window(part, rest, who)
  end,
  map = function(_: Part?): (true) | (nil, Failure)
    -- The page shows all windows small, and the person selects one there.
    Model.tell({ kind = "map" })
    return true
  end,
  plumb = function(part: Part?, rest: string, who: Acts.Who): (true) | (nil, Failure)
    Edits.plumb(part or Layout.active_column(), rest, who)
    return true
  end,
  new = function(part: Part?, rest: string, who: Acts.Who): (true) | (nil, Failure)
    return Start.begin(part or Layout.active_column(), rest, who)
  end,
  -- For the page, this shows the comment with the id `rest`.
  comment = function(part: Part?, rest: string, who: Acts.Who): (true) | (nil, Failure)
    if part == nil then return going.comments(rest, who) end
    return going.comment(part, rest, who)
  end,
  draw = function(_: Part?): (true) | (nil, Failure)
    Model.tell({ kind = "drawing", id = "page" })
    return true
  end,
  store = function(_: Part?): (true) | (nil, Failure)
    going.unkept = false
    going.keep()
    return true
  end,
  enter = function(part: Part?, rest: string, who: Acts.Who): (true) | (nil, Failure)
    local what, why = Json.decode_object(rest)
    if what == nil then return nil, why end
    going.completed()
    return enter(part, what, who)
  end,
  complete = function(part: Part?, rest: string, who: Acts.Who): (true) | (nil, Failure)
    return going.complete(part, rest, who)
  end,
  past = function(part: Part?, rest: string, who: Acts.Who): (true) | (nil, Failure)
    return going.recall(part, rest, who)
  end,
  leaves = function(part: Part?): (true) | (nil, Failure)
    going.leaves(part)
    return true
  end,
  -- `escape` ends the search, where the match stays selected, or the list.
  escape = function(part: Part?, _: string, who: Acts.Who): (true) | (nil, Failure)
    if going.typing(part).how == "look" then going.unmode(assert(part), true) end
    return going.pick(part, "end", who)
  end,
  pick = function(part: Part?, rest: string, who: Acts.Who): (true) | (nil, Failure)
    return going.pick(part, rest, who)
  end,
  -- `do WORD` does a word of the tags, such as `do Del`. With `Run`, `Now` or `Comment`, a host sends the state that decides what the word means, which is
  -- that of `enter`.
  ["do"] = function(part: Part?, rest: string, who: Acts.Who): (true) | (nil, Failure)
    local word, state = rest:match("^(%a+) ({.*)$")
    if word == "Run" or word == "Now" or word == "Comment" then
      local what, why = Json.decode_object(assert(state))
      if what == nil then return nil, why end
      going.completed()
      if part == nil then return true end
      return going.does(part, word!, what, who)
    end
    local its = Words.of(rest)
    if its == nil then
      return nil, Failure.new(Words.wrong(rest:match("^%S+") or ""))
    end
    return does_word(part, its, who)
  end,
  run = function(part: Part?, rest: string, who: Acts.Who): (true) | (nil, Failure)
    return Commands.runs(part, "run", rest, who)
  end,
  press = function(part: Part?, rest: string, who: Acts.Who): (true) | (nil, Failure)
    return Commands.runs(part, "press", rest, who)
  end,
}

-- The acts of the page.
Does.page = {
  -- `apply ID` makes the edit that the comment ID suggests.
  apply = function(rest: string, who: Acts.Who): (true) | (nil, Failure)
    return going.applies(rest, who)
  end,
  docs = function(_: string): (true) | (nil, Failure)
    -- This waits until the files of the documentation are written.
    return Docs.ready()
  end,
  -- `jumped WHAT` reports that the person moved from one position to another.
  jumped = function(rest: string): (true) | (nil, Failure)
    local what, why = Json.decode_object(rest)
    if what == nil then return nil, why end
    going.step = going.step + 1
    local n = going.step
    for one in pairs(trail) do
      if one > n or one < n - 200 then trail[one] = nil end
    end
    trail[n], trail[n + 1] = Json.object_of(what["from"]!) or {}, Json.object_of(what["to"]!) or {}
    for _, one in ipairs({ trail[n]!, trail[n + 1]! }) do
      local window = parts[Json.string_of(one["id"]) or ""]
      if window ~= nil then window.where = assert(Json.encode(one)) end
    end
    going.unkept = true
    return true
  end,
  picture = function(rest: string): (true) | (nil, Failure)
    -- The text of a window can be an image too.
    local window = parts[rest:match("^(%w+)/body%.svg$") or ""]
    if window ~= nil then
      Model.tell({ kind = "picture", name = rest, data = Codec.base64(window.body) })
      return true
    end
    local data, why = Fs.read(rest)
    if data == nil then return nil, why end
    Model.tell({ kind = "picture", name = rest, data = Codec.base64(data) })
    return true
  end,
  -- The person went by some steps in the history of the browser.
  go = function(rest: string): (true) | (nil, Failure)
    return going.steps(math.tointeger(tonumber(rest)) or 0)
  end,
  back = function(_: string): (true) | (nil, Failure)
    if trail[going.step] ~= nil then Model.tell({ kind = "back" }) end
    return going.steps(-1)
  end,
  left = function(_: string): (true) | (nil, Failure) return going.turn("-1") end,
  right = function(_: string): (true) | (nil, Failure) return going.turn("1") end,
  -- `turn 1 ID` goes to the column after the one with this id, which a person saw as the first one: a program can have moved the view since then.
  turn = function(rest: string): (true) | (nil, Failure) return going.turn(rest) end,
  columns = function(rest: string): (true) | (nil, Failure) return shows_most("columns", rest) end,
  windows = function(rest: string): (true) | (nil, Failure) return shows_most("windows", rest) end,
  -- The person goes to the window where they were last in that column. A program only brings it into view.
  column = function(rest: string, who: Acts.Who): (true) | (nil, Failure)
    local column = going.column(rest)
    if column == nil then
      return nil, Failure.new("column: write a number from 1 to " .. tostring(#columns) .. ", or the name of a column")
    end
    if who == "program" then
      going.bring(column.id)
      return true
    end
    local last = going.last_in(column)
    if last ~= nil then
      Model.tell({ kind = "focus", id = last.id })
    else
      Model.tell({ kind = "came", id = column.id })
    end
    return true
  end,
  restart = function(_: string): (true) | (nil, Failure)
    -- The page loads again, and the machine starts again.
    going.keep()
    Model.tell({ kind = "restart" })
    return true
  end,
  lock = function(rest: string): (true) | (nil, Failure)
    if rest ~= "" and rest ~= "new" then
      return nil, Failure.new("Lock takes no other word than new, for a new passkey")
    end
    -- Only the page can ask for a passkey.
    Model.tell({ kind = "lock", name = if rest ~= "" then rest else nil end })
    return true
  end,
  switch = function(rest: string): (true) | (nil, Failure)
    -- The list has done its work. It would be out of date when the person comes back.
    for _, one in ipairs(Commands.ordered()) do
      if Fs.basename(Model.name_of(one)) == "+Switch" then Start.close(one) end
    end
    -- A page has the name in its address, and an app in the name of a folder. `/` is the first environment.
    going.keep()
    Model.tell({ kind = "switch", name = if rest == "/" then "" else (rest:lower():gsub("[^%w_.-]+", "-")) end })
    return true
  end,
  -- Closes the output of programs that have ended, and empty columns.
  tidy = function(_: string): (true) | (nil, Failure)
    for _, one in ipairs(Commands.ordered()) do
      if Start.is_over(one) then Start.close(one) end
    end
    for _, column in ipairs({ table.unpack(columns) }) do
      if #columns > 1 and #(column.windows or {}) == 0 then
        Layout.take(columns, column)
        parts[column.id] = nil
      end
    end
    Layout.laid()
    return true
  end,
  newcol = function(rest: string, who: Acts.Who): (true) | (nil, Failure)
    local column = Layout.new_column()
    going.begun = column.id
    -- A column with a name is one that a program made, and it does not move the view.
    if rest ~= "" then
      column.name = rest
    else
      Model.tell({ kind = "came", id = column.id })
      -- The person can type a line there at once, such as `New plan.md`.
      if who == "person" then Model.tell({ kind = "cursor", id = column.id }) end
    end
    return true
  end,
}

-- An act that does nothing where lib/acts.tl says that it works would fail only when somebody uses it.
for _, act in ipairs(Acts.ALL) do
  for _, place in ipairs(act.on) do
    local own = if place == "page" then Does.page[act.name] ~= nil elseif place == "column" then Does.column[act.name] ~= nil else Does.window[act.name] ~= nil end
    assert(own or Does.anywhere[act.name] ~= nil, act.name .. ": nothing does this for a " .. place)
  end
end

--- Shows the comment `id` in a window of its own below its text, or a new one on the bytes from `from` to before `past`.
local function talk(window: Part, from: integer, past: integer, id?: string)
  for _, one in pairs(parts) do
    if id ~= nil and one.talks == id then
      Layout.appear(one)
      Model.tell({ kind = "focus", id = one.id })
      return
    end
  end
  local name = Model.name_of(window)
  local called = (if name == "" then window.id else name end) .. ":" .. tostring(Lines.at(window.body, from)) .. "+Comment"
  local taken: mut {string: boolean} = {}
  for _, one in pairs(parts) do
    taken[Model.name_of(one)] = true
  end
  local free, count = called, 1
  while taken[free] == true do
    count = count + 1
    free = called .. tostring(count)
  end
  local its = Layout.new_window(Layout.column_of(window), free .. " | ", window)
  its.talks = id
  local line = "Comments show " .. (id or "")
  if id == nil then
    local sheet = going.sheet(window)
    line = "Comments on '" .. assert(Json.encode_any({ path = sheet.path, on = Drawing.point(sheet.of, from, past) })):gsub("'", "'\\''") .. "'"
  end
  Start.shell(its, line, "person")
  -- The person can type at once. The program gets what came before it has started.
  local _ = Model.console_field(its)
  its.input = true
  Model.stated(its)
  Model.tell({ kind = "focus", id = its.id })
end

--- Shows the comment `id` of the window, or what was its place.
local function show(window: Part, id: string): (true) | (nil, Failure)
  for _, one in ipairs(going.sheet(window).marks) do
    if one.id ~= id or one.kind ~= "comment" then continue end
    Layout.appear(window)
    Model.caught_up(window)
    going.sheet(window):fold(id, false, false)
    Model.outline_open(window, one.on.from - 1)
    Model.tell({ kind = "show", id = window.id, from = Lines.units(window.body, one.on.from - 1), to = Lines.units(window.body, one.on.past - 1) })
    talk(window, one.on.from, one.on.past, id)
    return true
  end
  return nil, Failure.new("there is no comment " .. id)
end

--- Returns the window of the text that the comment `id` is on. It opens if there is none.
local function window_of(id: string, who: Acts.Who): (Part) | (nil, Failure)
  if Sheet.ALL.all[id] == nil then
    local ok, why = Sheet.ALL:look(id)
    if ok == nil then return nil, why end
  end
  local path = Sheet.ALL.all[id]!.path
  local function shown(): Part?
    for _, one in ipairs(Commands.ordered()) do
      if one.windows == nil and (path == Sheet.own(one.id) or path == going.sheet(one).path) then
        return one
      end
    end
    return nil
  end
  local window = shown()
  if window == nil then
    local opened, unopened = Start.open(Layout.active_column(), path, who)
    if opened == nil then return nil, unopened end
    window = shown()
  end
  if window == nil then return nil, Failure.new(path .. ": no window shows it") end
  return window
end

--- Shows the comment `id` in the window of its text.
going.comments = function(id: string, who: Acts.Who): (true) | (nil, Failure)
  local window, why = window_of(id, who)
  if window == nil then return nil, why end
  return show(window, id)
end

--- The bytes of a word that count: a text in Japanese has no spaces.
local WORD <const> = 24
--- Returns the last word of `text`, or "".
local function last_word(text: string): string
  return (text:match("([%w\128-\255]+)[^%w\128-\255]*$") or ""):sub(-WORD)
end
--- Returns the first word of `text`, or "".
local function first_word(text: string): string
  return (text:match("^[^%w\128-\255]*([%w\128-\255]+)") or ""):sub(1, WORD)
end

--- Makes the edit that the comment `id` suggests in the text that it is on, in one step for `Undo`.
going.applies = function(id: string, who: Acts.Who): (true) | (nil, Failure)
  local window, why = window_of(id, who)
  if window == nil then return nil, why end
  local mark = Sheet.ALL.all[id]!
  if mark.edit == nil then return nil, Failure.new("this comment suggests no edit") end
  local body, quote = window.body, mark.on.quote
  local found = Quote.find(body, mark.on)
  if found == nil or body:sub(found.from, found.past - 1) ~= quote then
    return nil, Failure.new("the words have changed, so the edit does not fit any more")
  end
  -- The same words can also be at another place. There, the words on both sides are others.
  local left, right = last_word(mark.on.before), first_word(mark.on.after)
  local beside = (last_word(body:sub(math.max(1, found.from - 200), found.from - 1)) == left and left ~= "") or
    (first_word(body:sub(found.past, found.past + 200)) == right and right ~= "")
  if not beside and (left ~= "" or right ~= "") then
    return nil, Failure.new("the text around the words has changed, so the edit does not fit any more")
  end
  return going.writes(window.id .. "/body", body:sub(1, found.from - 1) .. mark.edit! .. body:sub(found.past))
end

--- `comment WHAT` makes a comment, or changes the one with the `id`. This is for the host: a program writes to /mnt/marks. WHAT is JSON:
--- - `words`: what the person says. A comment that is there gets it as an answer
--- - `text`, `start`, `end`: for a new comment, the words that it is on, and their position. Without the position, it is on the first such words
--- - `closed`: true closes the comment, and false opens it again
--- - `folded`: true leaves only the sign of the comment on the window, and with `all`, also of the others there
--- - `draft`: the words that the person has typed in the field of the comment until now
going.comment = function(window: Part, rest: string, who: Acts.Who): (true) | (nil, Failure)
  local what, why = Json.decode_object(rest)
  if what == nil then return nil, why end
  local id, words, draft = Json.string_of(what["id"]), String.trim(Json.string_of(what["words"]) or ""), Json.string_of(what["draft"])
  local closed = if what["closed"] == nil then nil else what["closed"] == true end
  local sheet, body = going.sheet(window), window.body
  if id ~= nil then
    if what["folded"] ~= nil then
      sheet:fold(id, what["folded"] == true, what["all"] == true)
      return true
    end
    if draft ~= nil then
      sheet:keep(id, draft)
      return true
    end
    -- The words that the person sends are not a draft any more.
    if who == "person" then sheet.drafts[id] = nil end
    local ok, undone = sheet:remark(id, words, closed)
    if ok == nil and who == "person" and words ~= "" then
      sheet:keep(id, words)
      going.drawn(window)
      Model.tell({ kind = "answer", id = window.id, how = id, text = words })
    end
    if ok == nil then return nil, undone end
    return true
  end
  local chosen = Json.string_of(what["text"]) or ""
  if words == "" then return nil, Failure.new("comment: write some words") end
  if String.trim(chosen) == "" then
    return nil, Failure.new("comment: select the words that it is on")
  end
  local start, last = Json.integer_of(what["start"]), Json.integer_of(what["end"])
  if start ~= nil and last ~= nil then
    return sheet:comment(Lines.byte(body, start) + 1, Lines.byte(body, last) + 1, words)
  end
  local first, to = body:find(chosen, 1, true)
  if first == nil or to == nil then
    return nil, Failure.new((if sheet.name ~= "" then sheet.name else "the window" end) .. " does not contain the text " .. chosen)
  end
  return sheet:comment(first, to + 1, words)
end

--- Enter in the text of a console. The line at the end goes to the program, wherever the cursor is in it. A line above goes there again, and does not
--- change. The host puts the cursor at the end.
going.enters = function(window: Part, who: Acts.Who)
  if window.console == nil or assert(window.cons).hold then return end
  local body, at = window.body, Edits.dot_of(window, who).past
  local past = body:find("\n", at, true)
  if past ~= nil then
    local line = body:sub(Lines.start(body, Lines.at(body, at)), past - 1)
    if String.trim(line) ~= "" then Edits.console_enters(window, line, false, who) end
  else
    Edits.console_typed(window, body .. "\n", 1)
    Model.sent_body(window)
    Model.offer(window)
  end
  Model.tell({ kind = "latest", id = window.id })
end

--- `do WHAT STATE`: does what `Run`, `Now` or `Comment` means at this moment (lib/keypress.tl).
going.does = function(window: Part, key: string, what: {string: Json.Value}, who: Acts.Who): (true) | (nil, Failure)
  local its: {string: Json.Value} = window.selected or {}
  local dot = Edits.dot_of(window, who)
  local sends, shown = false, false
  for _, one in ipairs(Model.commands(window.tag, true)) do
    if one.word == "Send" then sends = true end
  end
  -- The words of a comment that the page has just shown are selected too.
  for _, one in ipairs(going.sheet(window).marks) do
    shown = shown or (its["jumped"] == true and one.kind == "comment" and one.closed ~= true and one.on.from == dot.from and one.on.past == dot.past)
  end
  local act = require("lib.keypress").of(key, { here = what["here"] == true, asking = going.typing(window).how == "words", words = Model.after_bar(window) ~= "", selected = String.trim(Json.string_of(its["text"]) or "") ~= "", shown = shown, sends = sends, free = Model.is_free(window), rendered = window.rendered, console = window.console ~= nil })
  if act == "comment" then
    -- A host without a field for it has the words in the tag already.
    if what["here"] == true and going.typing(window).how == "words" and Model.after_bar(window) ~= "" then
      return enter(window, what, who, true)
    end
    talk(window, dot.from, dot.past)
    return true
  end
  if act == "answer" then return going.commented(window, who) end
  if act == "send" or act == "now" then return Edits.send(window, act == "now", who) end
  if act == "enter" then
    Model.tell({ kind = "cursor", id = window.id, body = true, to = Lines.units(window.body, #window.body) })
    going.enters(window, who)
  end
  if act ~= "run" then return true end
  local text = String.trim(Json.string_of(what["lines"]) or Json.string_of(its["text"]) or "")
  if text == "" and not window.rendered then
    text = String.trim(window.body:match("[^\n]*", Lines.start(window.body, Lines.at(window.body, dot.from))) or "")
  end
  if text == "" then return true end
  return Commands.runs(window, if what["runs"] == true then "exec" else "run" end, if window.input == true then (text:gsub("%s*\n%s*", " ")) else Lines.joined(text) end, who)
end

going.commented = function(window: Part, who: Acts.Who): (true) | (nil, Failure)
  local dot = Edits.dot_of(window, who)
  local next_one, first: Drawing.Mark?, Drawing.Mark? = nil, nil
  for _, one in ipairs(going.sheet(window).marks) do
    if one.kind ~= "comment" or one.closed == true then continue end
    if first == nil or one.on.from < first.on.from then first = one end
    if one.on.past >= dot.from and (next_one == nil or one.on.from < next_one.on.from) then
      next_one = one
    end
  end
  local its = next_one or first
  if its == nil then return nil, Failure.new("Comment: select some words first") end
  return show(window, its.id)
end

going.keys = function()
  if going.shortcuts == nil then return end
  local own = Own.own()
  Model.tell({ kind = "shortcuts", shortcuts = going.shortcuts, own = if #own > 0 then own else nil end })
end

going.target = function(part: Part?, line: Words.Line): Part?
  local does, word = line.does:match("^%S+")!, line.word
  -- The tag where the person types decides whether the number is for the page or for a column.
  if does == "windows" then
    return if part == nil or part.windows ~= nil then part else Layout.column_of(part) end
  end
  if does == "pick" and part ~= nil and part.windows == nil then return part end
  if word.page == true or (part == nil and does == "draw") then return nil end
  if does == "swap" and part == nil then return going.recent() end
  if does == "delcol" then
    return if part == nil then Layout.active_column() elseif part.windows ~= nil then part else Layout.column_of(part) end
  end
  -- `size` alone is the handle of a column, but words such as `Share` are for a window.
  local to_column = does ~= "size" and word.asks ~= true and Acts.has(does, "column")
  if part ~= nil and (part.windows == nil or to_column) then return part end
  return if to_column then Layout.active_column() else going.recent() end
end

going.recent = function(): Part?
  local recent = parts[going.recently]
  if recent ~= nil and recent.waits == nil and recent.away ~= true then return recent end
  return (Layout.active_column().windows or {})[1] or Commands.ordered()[1]
end

going.retag = function(part: Part?, tag: string, who: Acts.Who)
  if part ~= nil then
    part.tag = tag
    Model.tagged(part)
    if part.windows == nil then
      Model.colored(part)
      Start.happened(part, { kind = "tag", typed = who == "person" })
    end
  else
    Model.page_tag = tag
    Model.changed({ kind = "tag", id = "page", text = Model.page_tag })
    Model.worded("page", Model.page_tag)
  end
  local line = Model.right_of(tag)
  going.typing(part):put(String.trim(line))
end

going.ran = function(part: Part?, line: string)
  -- In the bar, this line would show its list again.
  if going.picking_word(line) then return end
  if part == nil then
    Past.add(going.past, line)
  else
    part.past = part.past or Past.new()
    Past.add(part.past!, line)
  end
end

going.entry = function(part: Part, text: string, after: integer)
  local body = part.body:sub(1, assert(part.console)) .. text
  Model.remember(part, body, false)
  Model.set_body(part, body)
  Model.offer(part)
  Model.tell({ kind = "cursor", id = part.id, body = true, to = Lines.units(body, #body - after) })
end

--- `past up` writes the line that ran before the one in the bar, and `past down` the one after it. The answer is the tag and the position of the cursor.
--- `past up body` and `past down body` do the same with the line that the person types in the text of a console.
going.recall = function(part: Part?, how: string, who: Acts.Who): (true) | (nil, Failure)
  if part ~= nil and part.console ~= nil and String.ends_with(how, " body") then
    going.completed()
    local entered = part.entered
    local line = if entered ~= nil then Past.step(entered, String.trim(part.body:sub(part.console! + 1)), how == "up body") else nil end
    if line ~= nil then going.entry(part, line, 0) end
    return true
  end
  local left, right = Model.left_of(if part ~= nil then part.tag else Model.page_tag end), Model.right_of(if part ~= nil then part.tag else Model.page_tag end)
  local past = if part ~= nil then part.past else going.past end
  local line = if past ~= nil then Past.step(past, String.trim(right), how == "up") else nil end
  if line == nil then return true end
  local tag = left:gsub("%s*$", "") .. " | " .. line
  going.retag(part, tag, who)
  Model.tell({ kind = "cursor", id = if part ~= nil then part.id else "page" end, to = Lines.units(tag, #tag) })
  return true
end

--- Shows the list, or takes it away if there is none.
going.picked = function(id: string)
  local now = going.picking
  local shown: mut {Host.Choice} = {}
  local none: {Palette.Item} = {}
  for n, one in ipairs(if now ~= nil then now.shown else none end) do
    shown[n] = { text = one.text, note = one.note, here = if one.on ~= nil then true else nil end }
  end
  Model.tell({ kind = "choices", id = id, choices = if #shown > 0 then shown else nil end, at = if now == nil then nil elseif #shown == 0 then 0 else now.at end })
end

--- Returns all that `Go` or `Do` can choose in the tag of `part`, or of the page. The list is in the place of that tag, so `Do` begins with the commands of
--- the tag. In the page, those of the window where the person was come before them. With `Go`, the window where the person is comes after the other windows, so that Enter goes to the one before.
going.choices = function(word: string, part?: Part): {Palette.Item}
  local folder = Start.folder_of(part or going.recent() or Layout.active_column())
  if word == "Do" then
    local near: mut {Palette.Near} = {}
    local function add(id: string, tag: string, window?: Part)
      local words: mut {string} = {}
      local none = String.split(if window ~= nil then going.none(window) else "" end, " ")
      for _, one in ipairs(Model.commands(tag, window ~= nil)) do
        if Model.index_of(none, one.word) == nil then words[#words + 1] = one.word end
      end
      near[#near + 1] = { id = id, words = words }
    end
    local window = part or going.recent()
    if window ~= nil then
      add(window.id, window.tag, if window.windows == nil then window else nil end)
    end
    if part == nil then add("page", Model.page_tag) end
    return Palette.commands(near, going.shortcuts or {}, #columns)
  end
  local all: mut {Palette.Item} = {}
  local windows: mut {Part} = {}
  local open_now: mut {string: boolean} = {}
  for _, one in ipairs(Commands.ordered()) do
    if one.away ~= true and one.waits == nil then windows[#windows + 1] = one end
  end
  local order: mut {string: integer} = {}
  for n, one in ipairs(windows) do
    order[one.id] = if one.id == going.recently then 1000 else n - 1000 * (one.turn or 0) end
  end
  table.sort(windows, function(a: Part, b: Part): boolean return order[a.id]! < order[b.id]! end)
  for _, one in ipairs(windows) do
    local name = Model.name_of(one)
    if name ~= "" then open_now[Model.place(name)] = true end
    all[#all + 1] = { text = if name ~= "" then Start.short(Model.place(name)) else String.trim(Model.left_of(one.tag)) end, note = tostring(Layout.index_of_part(columns, Layout.column_of(one))) .. Lines.letter(Layout.index_of_part(Layout.column_of(one).windows!, one)), does = one.id }
  end
  for _, root in ipairs(if folder == HOME or String.starts_with(folder, HOME .. "/") or String.starts_with(folder .. "/", Own.CAME .. "/") then { HOME, Own.CAME } else { folder, HOME, Own.CAME } end) do
    for _, name in ipairs(Palette.files(root)) do
      local path = root .. "/" .. name
      if open_now[path] ~= true then all[#all + 1] = { text = Start.short(path), does = path } end
    end
  end
  return all
end

--- Returns true if `line` is `Go` or `Do` with or without other words, or the start of it.
going.picking_word = function(line: string): boolean
  local bare = String.trim(line)
  return bare == "" or bare == "G" or bare == "D" or bare:match("^Go%f[%A]") ~= nil or bare:match("^Do%f[%A]") ~= nil
end

--- Follows the line that the person types in a tag: after `Go` or `Do` and a space, the tag has a list. The words for an agent have none.
going.picks = function(part: Part?)
  local id = if part ~= nil then part.id else "page" end
  local line = Model.right_of(if part ~= nil then part.tag else Model.page_tag end)
  line = line:gsub("^%s+", "")
  local word, query = line:match("^(%a%a)%s+(.*)$")
  local lists = (word == "Go" or word == "Do") and (part == nil or part.input ~= true or part.lists == true) and not Own.mine(word!)
  local now = going.picking
  if now ~= nil and (not lists or now.id ~= id) then
    going.picking = nil
    going.picked(now.id)
    local its = parts[now.id]
    if its ~= nil then its.lists = nil end
    going.mode(its, false)
    now = nil
  end
  if not lists then return end
  going.typing(part):list()
  local list: Palette.Going = if now ~= nil and now.word == word then now else { id = id, word = assert(word), items = going.choices(assert(word), part), shown = {}, at = 1, query = "" } end
  list.query, list.at = String.trim(assert(query)), 1
  list.shown = Palette.best((list.query:gsub(":%d+$", "")), list.items, 12)
  going.picking = list
  going.picked(id)
  if now == nil then going.mode(part, false) end
end

--- `pick WHAT` handles the list below `Go` and `Do`:
--- - `Go` or `Do`: lets the host write that word in the tag of the window, or of the page. If the list is there, takes the chosen line
--- - `Go WORDS` or `Do WORDS`: takes the chosen line, or the best one for these words
--- - a number: takes that line
--- - `up`, `down`: chooses another line
--- - `write`: writes the chosen line in the tag
--- - `end`: takes the list and its word away, and the line from before comes back
--- - `gone`: the cursor has left the tag
going.pick = function(part: Part?, text: string, who: Acts.Who): (true) | (nil, Failure)
  local word, query = text:match("^(%a+)%s*(.*)$")
  if word ~= "Go" and word ~= "Do" then word = nil end
  local now = going.picking
  if now ~= nil and (if word ~= nil then now.word ~= word or now.query ~= query else now.id ~= (if part ~= nil then part.id else "page" end) end) then
    now = nil
  end
  local is_shown = now ~= nil
  if now == nil then
    if word == nil then
      -- The person deleted the word, so the list ended before.
      local line = going.typing(part)
      if line.how == "list" and (text == "end" or text == "gone") then
        going.retag(part, String.trim(Model.left_of(if part ~= nil then part.tag else Model.page_tag end)) .. " | " .. line:back(), who)
        going.mode(part, text == "end")
      end
      if part ~= nil then part.lists = nil end
      return true
    end
    if query == "" then
      Model.tell({ kind = "does", id = if part ~= nil and part.windows == nil then part.id else "page" end, how = word })
      return true
    end
    local items = going.choices(word!)
    now = { id = "page", word = word!, items = items, shown = Palette.best((query!:gsub(":%d+$", "")), items, 1), at = 1, query = assert(query) }
  end
  local list = now!
  local its = parts[list.id]
  local left, right = Model.left_of(if its ~= nil then its.tag else Model.page_tag end), Model.right_of(if its ~= nil then its.tag else Model.page_tag end)
  local tag = String.trim(left) .. " | "
  local count, line = #list.shown, list.query:match(":%d+$") or ""
  if text == "up" or text == "down" then
    if count > 0 then list.at = (list.at - 1 + (if text == "up" then -1 else 1 end)) % count + 1 end
    going.picked(list.id)
    return true
  end
  local one = list.shown[math.tointeger(tonumber(text)) or list.at]
  if text == "write" then
    if one == nil then return true end
    tag = tag .. list.word .. " " .. one.text .. line
    going.retag(its, tag, who)
    Model.tell({ kind = "cursor", id = list.id, to = Lines.units(tag, #tag) })
    going.picks(its)
    return true
  end
  if is_shown then
    going.picking = nil
    going.picked(list.id)
    right = String.trim(right)
    -- The line that the word replaced comes back. The word does not stay without its list, as it would hide the commands of the tag again.
    local back = going.typing(its):back()
    if right == "" or String.starts_with(right .. " ", list.word .. " ") then
      going.retag(its, tag .. back, who)
    end
    local keyed = its == nil or its.lists == true
    if its ~= nil then its.lists = nil end
    going.mode(its, text == "end" or (keyed and text ~= "gone"))
  end
  if text == "end" or text == "gone" then return true end
  if one == nil then
    return nil, Failure.new(list.word .. ": " .. (if list.word == "Go" then "no window or file" else "no command" end) .. " has the letters " .. list.query)
  end
  if list.word == "Do" then
    local on = one.on or list.id
    -- The window of the command can have closed in the meantime.
    if on ~= "page" and parts[on] == nil then return true end
    -- A command of the tag of a window is a press on it: a program that takes lines would get any other word as a message.
    return Commands.runs(parts[on], if one.on ~= nil and on ~= "page" then "press" else "exec" end, one.does, who)
  end
  local window = parts[one.does]
  if window ~= nil and line == "" then
    Model.focus(window, who)
    return true
  end
  return Start.open(its or going.recent() or Layout.active_column(), (if String.starts_with(one.does, "/") then one.does else Model.place(one.text) end) .. line, who)
end

going.notice = function(text: string)
  going.noticed, going.passing = going.noticed + 1, text
  local mine = going.noticed
  local function says_it()
    -- The matches of a completion are there now, and the words follow them.
    if going.completing == nil or going.completing!.id ~= "page" then
      Model.tell({ kind = "status", id = "page", html = Shown.line(going.passing or going.status) })
    end
  end
  says_it()
  Poll.spawn(function()
    if Clock.sleep(Clock.seconds(5)) == nil or mine ~= going.noticed then return end
    going.passing = nil
    says_it()
  end)
end

going.completed = function()
  local was = going.completing
  if was == nil then return end
  going.completing = nil
  local part = parts[was.id]
  if was.id == "page" then
    Model.tell({ kind = "status", id = "page", html = Shown.line(going.passing or going.status) })
  elseif part ~= nil and part.windows == nil then
    Model.told_status(part)
  elseif part ~= nil then
    Model.tell({ kind = "status", id = part.id, html = "" })
  end
end

--- `complete WHAT` completes the word at the cursor in a tag. WHAT is JSON:
--- - `at`: the position of the cursor
--- - `tag`: the text of the tag that the person sees
--- - `how`: `next` for `Tab`, `last` for `Shift+Tab`, `back` to return to the typed word, or `end` to keep the tag as it is
--- - `match`: the number of a match, instead of `how`
--- - `body`: whether the word is in the last line of a console. `tag` is then that line, and what the person typed in it takes the place of the tag.
---
--- The answer is the tag, the position of the cursor (`cursor`) and the matches in the `status`.
going.complete = function(part: Part?, text: string, who: Acts.Who): (true) | (nil, Failure)
  local what, why = Json.decode_object(text)
  if what == nil then return nil, why end
  local id = if part ~= nil then part.id else "page" end
  local how, match = Json.string_of(what["how"]) or "", Json.integer_of(what["match"])
  local console = if part ~= nil then part.console else nil end
  local in_body = console ~= nil and (what["body"] == true or (match ~= nil and going.completing ~= nil and going.completing!.body))
  local function tag_now(): string
    if part ~= nil and in_body then return part.body:sub(assert(part.console) + 1) end
    return if part ~= nil then part.tag else Model.page_tag end
  end
  local tag = tag_now()
  if going.completing ~= nil and (going.completing!.id ~= id or going.completing!.body ~= in_body or going.completing!.tag ~= tag) then
    going.completed()
  end
  --- Writes `word` in the place of the typed word.
  local function fill(now: Complete.Going, word: string)
    now.tag = now.before .. word .. now.after
    if part ~= nil and in_body then
      now.cursor = Lines.units(now.tag, #now.before + #word)
      going.entry(part, now.tag, #now.after)
      return
    end
    going.retag(part, now.tag, who)
    now.cursor = Lines.units(now.tag, #now.before + #word)
    Model.tell({ kind = "cursor", id = id, to = now.cursor })
  end
  --- Writes a match that needs no choice any more.
  local function choose(now: Complete.Going, one: Complete.Match)
    fill(now, one.text .. (if String.ends_with(one.text, "/") or now.after:find("^%s") ~= nil then "" else " " end))
    going.completed()
  end
  --- Shows the matches.
  local function list(now: Complete.Going)
    if part ~= nil and part.windows == nil then
      Model.told_status(part)
    else
      Model.tell({ kind = "status", id = id, html = Complete.list(now) })
    end
  end
  local was = going.completing
  if match ~= nil or how == "end" or how == "back" then
    if was == nil then return true end
    local one = if match ~= nil then was.matches[match] else nil end
    if one ~= nil then
      choose(was, one)
      return true
    end
    if how == "back" then fill(was, was.typed) end
    going.completed()
    return true
  end
  local seen, cursor = Json.string_of(what["tag"]) or "", Json.integer_of(what["at"]) or 0
  if in_body and String.ends_with(seen, tag) then
    -- The output before the typed text, such as the prompt, does not count.
    cursor = cursor - Lines.units(seen, #seen - #tag)
    seen = tag
    if cursor < 0 then return true end
  end
  -- A second quick Tab can come before the page shows the answer to the first one.
  local late = seen ~= tag
  if late and (was == nil or was.failed ~= nil) then return true end
  if was ~= nil and (was.failed ~= nil or (not late and cursor ~= was.cursor)) then
    going.completed()
  elseif was ~= nil then
    local count = #was.matches
    was.at = if how == "last" then (if was.at <= 1 then count else was.at - 1 end) else was.at % count + 1 end
    fill(was, was.matches[was.at]!.text)
    list(was)
    return true
  end
  local at = Lines.byte(tag, cursor)
  local is_window = part ~= nil and part.windows == nil
  local asking = part ~= nil and part.windows == nil and going.typing(part).how == "words"
  local folder = if part ~= nil then part.folder or Start.folder_of(part) else HOME end
  local names: mut {string} = {}
  for _, one in ipairs(Commands.ordered()) do
    if one ~= part and Model.prints(one) then
      names[#names + 1] = Start.seen_from(Model.place(Model.name_of(one)), folder)
    end
  end
  table.sort(names)
  local commands_here: mut {string} = {}
  for _, one in ipairs(Words.ALL) do
    if not Able.lacks(one.name) then commands_here[#commands_here + 1] = one.name end
  end
  -- The other words that are in this tag already, such as `Model`.
  for _, one in ipairs(Model.commands(tag, is_window)) do
    if (at < one.from or at > one.last) and Model.index_of(commands_here, one.word) == nil then
      commands_here[#commands_here + 1] = one.word
    end
  end
  local none: {string: Json.Value} = {}
  local held = if part ~= nil then part.selected or none else none end
  local about = String.trim(Json.string_of(held["text"]) or "") ~= "" and held["jumped"] ~= true
  local before = tag:sub(1, at)
  -- For the shell that reads the line, the window has no commands.
  if in_body then before, commands_here = "|" .. before, {} end
  local found = Complete.find({
    before = before,
    comment = about or asking,
    prose = is_window and (about or asking or (part ~= nil and part.input == true)),
    named = is_window, commands = commands_here, windows = names, columns = #columns,
    place = function(name: string, first: boolean): string
      return Model.place(name, if first then "" else folder .. "/" end)
    end,
    programs = function(): {string}
      local all: mut {string} = {}
      for _, name in ipairs(Able.of(Apps.all())) do
        all[#all + 1] = name
      end
      local shells, unread = Complete.shell()
      if shells == nil and part ~= nil then Start.trouble(part, tostring(unread)) end
      for _, name in ipairs(shells or {}) do
        all[#all + 1] = name
      end
      return all
    end,
  })
  local word, all_matches = found.word, found.matches
  -- The tag can change while the shell lists its commands.
  if tag_now() ~= tag or (part ~= nil and parts[id] ~= part) or (#all_matches == 0 and found.failed == nil) then
    return true
  end
  local now: Complete.Going = { id = id, before = tag:sub(1, at - #word), typed = word, after = tag:sub(at + 1), matches = all_matches, cursor = Lines.units(tag, at), at = 0, tag = tag, body = in_body, failed = found.failed }
  if #all_matches == 1 then
    choose(now, all_matches[1]!)
    return true
  end
  going.completed()
  going.completing = now
  if now.failed ~= nil then
    list(now)
    -- It has no link that a person can press, so it goes by itself.
    Poll.spawn(function()
      if Clock.sleep(Clock.seconds(5)) ~= nil and going.completing == now then going.completed() end
    end)
    return true
  end
  local shared = Complete.shared(all_matches)
  if #shared > #word or (#shared == #word and shared ~= word) then fill(now, shared) end
  list(now)
  return true
end

-- The dev server of the page sends these files. The windows that run a changed app by its name run it again, and those that show a changed file show the new
-- text. The person's own versions stay before them.
going.came = function(text: string): (true) | (nil, Failure)
  local files, why = Json.decode_object(text)
  if files == nil then return nil, why end
  local apps: mut {string: boolean} = {}
  local paths: mut {string: boolean} = {}
  for name, value in pairs(files) do
    local path = Own.CAME .. "/" .. name
    -- In /use, the name can lead to the file of the person.
    local ok, unwritten = Fs.write(Own.CAME .. "/original/" .. name, Json.string_of(value) or "")
    if ok == nil then return nil, unwritten end
    paths[path] = true
    local app = name:match("^apps/([^/]+)/")
    if app ~= nil then apps[app] = true end
  end
  for _, one in ipairs(Commands.ordered()) do
    if one.windows ~= nil then
      continue
    elseif apps[(one.ran or ""):match("^[%w_-]+") or ""] == true then
      Start.again(one, Start.resumes(one.id) or { line = one.ran!, folder = one.folder or Start.folder_of(one) })
    elseif not one.changed and not Model.prints(one) and paths[Model.place(Model.name_of(one))] == true then
      local ok, unread = Start.get(one)
      if ok == nil then return nil, unread end
    end
  end
  return true
end

return Commands
