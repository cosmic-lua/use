--- The commands of `ctl`, for a window, a column and the page, and of the tags.

local Able = require("lib.able")
local Acts = require("lib.acts")
local Clock = require("cosmic.clock")
local Edits = require("apps.windows.edits")
local Failure = require("cosmic.failure")
local Forms = require("apps.windows.forms")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Layout = require("apps.windows.layout")
local Lines = require("lib.lines")
local Model = require("apps.windows.model")
local Own = require("lib.own")
local Past = require("lib.past")
local Poll = require("cosmic.poll")
local Shown = require("lib.shown")
local Running = require("apps.windows.running")
local Start = require("apps.windows.start")
local String = require("cosmic.string")
local Texts = require("apps.windows.texts")
local Words = require("lib.words")

local type Part = Model.Part
local going <const> = Model.going
local columns <const> = Model.columns
local parts <const> = Model.parts
local HOME <const> = Model.HOME
local WORDS <const> = Model.WORDS
local trail <const> = Layout.trail

--- What the lines of `ctl` do.
local record Commands
  --- What an act does on a window or a column.
  type OnPart = function(part: Part, rest: string, who: Acts.Who, on?: integer): (true) | (nil, Failure)
  --- What each act does. The modules `acts_of_*` fill it.
  does: Does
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
    Texts.colored(part)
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

--- What each act of lib/acts.tl does. The modules `acts_of_*` fill the lists, because an act can run another one.
local record Does
  mut window: {Acts.Name: Commands.OnPart}
  mut column: {Acts.Name: Commands.OnPart}
  --- Those of a window or a column alike, and those that do the same everywhere. Without a part, they are for the page.
  mut anywhere: {Acts.Name: function(part: Part?, rest: string, who: Acts.Who): (true) | (nil, Failure)}
  mut page: {Acts.Name: function(rest: string, who: Acts.Who): (true) | (nil, Failure)}
end
local ACTS <const>: Does = { window = {}, column = {}, anywhere = {}, page = {} }
Commands.does = ACTS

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
  local own = if part == nil then nil elseif part.windows ~= nil then ACTS.column[act.name] else ACTS.window[act.name] end
  if own ~= nil then return own(part!, rest, who, on) end
  local anywhere = ACTS.anywhere[act.name]
  if anywhere ~= nil then return anywhere(part, rest, who) end
  return assert(ACTS.page[act.name])(rest, who)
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
    Texts.caught_up(window)
    local held = if at["held"] ~= nil then Json.object_of(at["held"]!) else nil end
    local start = if held ~= nil then Json.integer_of(held["start"]) else nil end
    if start ~= nil then Texts.outline_open(window, Lines.byte(window.body, start)) end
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

--- Does a word of the tags that the person wrote in the tag of `part`, or that an app does there.
function Commands.does_word(part: Part?, its: Words.Line, who: Acts.Who): (true) | (nil, Failure)
  local there = going.target(part, its)
  if its.word.asks ~= true then return Commands.control(there, its.does, who) end
  if there == nil then return nil, Failure.new(its.word.name .. ": there is no window") end
  local sought = its.does:match("^look%s+(.+)$")
  local act = Acts.of(its.does)
  -- For a program, this program does what it can.
  if who == "person" or (sought == nil and (act == nil or ACTS.window[act.name] == nil)) then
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
    return Commands.does_word(part, its, who)
  end
  if part == nil then
    if its ~= nil then return Commands.does_word(nil, its, who) end
    -- No window started a command of the page, so its output appears in the last column in view, or in a new one.
    local last = Layout.in_view(#columns)
    if goes_to(rest, last, who) then return true end
    if is_file(rest, HOME .. "/") then return Start.open(Layout.active_column(), rest, who) end
    Running.shell(last, rest, who)
    return true
  end
  -- While the person draws, some words are about the marks.
  if part.windows == nil and part.sheet ~= nil and part.sheet!:takes(rest) then
    return going.sheet(part):press(rest, part.body, Json.string_of((part.selected or {})["mark"]))
  end
  local empty: {string: Json.Value} = {}
  local values = if how == "press" and part.windows == nil then Forms.values_in(part) else empty end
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
  if its ~= nil then return Commands.does_word(part, its, who) end
  -- A line that the person executes does not take the place of a program that runs.
  local apart = if executes and part.running ~= nil then true else nil end
  if mine then
    Running.shell(part, rest, who, apart, values)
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
  Running.shell(part, rest, who, apart, values)
  return true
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
  return (Layout.active_column().windows or {})[1] or Layout.ordered()[1]
end

going.retag = function(part: Part?, tag: string, who: Acts.Who)
  if part ~= nil then
    part.tag = tag
    Model.tagged(part)
    if part.windows == nil then
      Texts.colored(part)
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
  Texts.remember(part, body, false)
  Texts.set_body(part, body)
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
  for _, one in ipairs(Layout.ordered()) do
    if one.windows ~= nil then
      continue
    elseif apps[(one.ran or ""):match("^[%w_-]+") or ""] == true then
      Running.again(one, Start.resumes(one.id) or { line = one.ran!, folder = one.folder or Start.folder_of(one) })
    elseif not one.changed and not Model.prints(one) and paths[Model.place(Model.name_of(one))] == true then
      local ok, unread = Start.get(one)
      if ok == nil then return nil, unread end
    end
  end
  return true
end

return Commands
