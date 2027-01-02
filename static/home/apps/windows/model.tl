--- The windows of the page: their names, tags and states, and the messages to the host.

local Acts = require("lib.acts")
local Asks = require("lib.asks")
local Env = require("cosmic.env")
local Folder = require("lib.folder")
local Fs = require("cosmic.fs")
local Host = require("lib.host")
local Json = require("cosmic.json")
local Kinds = require("lib.kinds")
local Lines = require("lib.lines")
local Parts = require("apps.windows.parts")
local Sheet = require("lib.sheet")
local String = require("cosmic.string")
local Words = require("lib.words")
--- The limits of this program, in one record because a Lua function can have only 200 locals.
local record Most
  --- The size in bytes of the program output that a window keeps and of a text that gets colors.
  body: integer
  colors: integer
  --- The changes of a text that `Undo` can take back, and their size in bytes.
  steps: integer
  steps_bytes: integer
  --- The matches of a search that the page highlights.
  matches: integer
  --- The part of a long text that is rendered first.
  first: integer
  --- The height in pixels of a line of text, and of a tag of one line.
  line: number
  tag: number
end

local type Drawn = Parts.Drawn
local type Part = Parts.Part
local type Resumes = Parts.Resumes

--- The windows and columns, and what changes one of them.
local record Model
  HOME: string
  MOST: Most
  type Drawn = Drawn
  type Part = Part
  type Resumes = Resumes
  parts: mut {string: Part}
  columns: mut {Part}
  mut page_tag: string
  going: Parts.Going
  --- The questions to the host.
  asks: Asks.Asks
  --- What Enter does in the field for a message (settings.tl): `send` or `line`.
  mut enter: string
  WORDS: {string: boolean}
  mut views: mut {string: boolean}
  mut kinds: {Kinds.Kind}
end

local HOME <const> = Env.get("HOME") or "/machine"
Model.HOME = HOME
local MOST <const>: Most = { line = 24.0, tag = 34.0, body = 1 << 20, colors = 400 << 10, steps = 200, steps_bytes = 256 << 10, matches = 2000, first = 16 << 10 }
Model.MOST = MOST

local parts: mut {string: Part} = {}
Model.parts = parts
local columns: mut {Part} = {}
Model.columns = columns
Model.page_tag = "Back Newcol Tidy Map Draw | "
local going <const> = Parts.going
Model.going = going

function Model.tell(what: Host.Message)
  -- The page can have closed its windows already, and a message would show them again.
  if going.over then return end
  -- The page gets the columns with this part in view first.
  if what.id ~= nil and (what.kind == "focus" or what.kind == "came" or (what.kind == "show" and what.jump == true) or (what.kind == "place" and what.how ~= "before")) then
    going.bring(what.id!)
    local part = parts[what.id!]
    if what.kind ~= "came" and part ~= nil then going.chooses(part) end
  end
  assert(going.screen):tell(assert(Json.encode_any(what)))
  going.stir()
  if what.kind == "came" then going.meets(what.id) end
  if what.kind == "layout" or what.kind == "status" or what.kind == "words" then going.signs() end
end

function Model.changed(what: Host.Message)
  going.unkept = true
  Model.tell(what)
end

Model.asks = Asks.new(Model.tell)
Model.enter = "send"

--- Moves the cursor to a window, if the person did the act that shows it.
function Model.focus(window: Part, who: Acts.Who)
  if who == "person" then Model.tell({ kind = "focus", id = window.id }) end
end

--- Returns the text of a tag before the bar.
function Model.left_of(tag: string): string return tag:match("^([^|]*)|") or tag end

--- Returns the text of a tag after the bar.
function Model.right_of(tag: string): string return tag:match("|(.*)$") or " " end

--- Returns the line after the bar of a tag.
function Model.after_bar(part: Part): string
  local right = Model.right_of(part.tag)
  return String.trim(right)
end

local WORDS: mut {string: boolean} = {}
for _, one in ipairs(Words.ALL) do
  if one.ours == true then WORDS[one.name] = true end
end
Model.WORDS = WORDS

--- Returns the name of a window: the first word of its tag, unless that word is a command.
function Model.name_of(part: Part): string
  local word = Model.left_of(part.tag):match("^%s*(%S+)") or ""
  return if WORDS[word] == true then "" else word end
end

--- Returns true if the window shows the output of a line and not a file.
function Model.prints(window: Part): boolean return Model.is_output(Model.name_of(window)) end

--- Returns whether `name` is that of no file: `+ls`, `practice/+ls`, or `plan.md:4+Comment` for the comment on a line.
function Model.is_output(name: string): boolean
  local last = Fs.basename(name)
  return last:sub(1, 1) == "+" or last:find(":%d[%d,]*%+%w+$") ~= nil
end

--- Returns the index of a word in `words`, or nil.
function Model.index_of(words: {string}, word: string): integer?
  for i, one in ipairs(words) do
    if one == word then return i end
  end
  return nil
end

--- The commands that this program adds to a tag, in their order.
local OFFERED <const>: {string} = { "Source", "View", "Get", "Del", "Send", "Now", "Undo", "Redo", "Put", "Stop" }

--- A command in a tag, with its first and last byte.
local record Command
  from: integer
  last: integer
  word: string
end

--- Returns the commands in `tag`: all words before the bar, except the name of a window.
function Model.commands(tag: string, window: boolean): {Command}
  local out: mut {Command} = {}
  local left = Model.left_of(tag)
  for from, word in left:gmatch("()(%S+)") do
    if window and from == (left:find("%S") or 0) and WORDS[word] ~= true then continue end
    out[#out + 1] = { from = from, last = from + #word - 1, word = word }
  end
  return out
end

going.none = function(window: Part): string
  local out: mut {string} = {}
  local draws = window.sheet ~= nil and window.sheet!.tool ~= nil
  if (if draws then #window.sheet!.past else #(window.steps or {}) end) == 0 then
    out[#out + 1] = "Undo"
  end
  if (if draws then #window.sheet!.undone else #(window.undone or {}) end) == 0 then
    out[#out + 1] = "Redo"
  end
  local name = Model.name_of(window)
  if not window.changed and not Model.prints(window) and (window.holds == name or name == "" or going.lists(name)) then
    out[#out + 1] = "Put"
  end
  if window.running == nil then out[#out + 1] = "Stop" end
  return table.concat(out, " ")
end

--- Returns the part of `tag` that is not in sight while nobody uses the tag: the words between the name of a window and the bar. Returns nil if all of it
--- stays: there are no such words, the tag has no bar, or the person draws on the window and needs the tools.
local function at_rest(tag: string, window?: Part): {integer}?
  if tag:find("|", 1, true) == nil or (window ~= nil and window.sheet ~= nil and window.sheet!.tool ~= nil) then
    return nil
  end
  local left = Model.left_of(tag)
  local named = if window ~= nil and Model.name_of(window) ~= "" then left:match("^%s*%S+()") or 1 else 1 end
  local from, past = left:match("()%S.-()%s*$", named)
  return if from ~= nil and past ~= nil then Json.array({ Lines.units(tag, math.tointeger(from)! - 1), Lines.units(tag, math.tointeger(past)! - 1) }) else nil end
end

--- Tells the page which words of a tag are commands, which of them have nothing to do now, which are not in sight at rest, and the name of the window.
function Model.worded(id: string, tag: string, window?: Part)
  local all, dim, lit: mut {{integer}}, mut {{integer}}, mut {{integer}} = {}, {}, {}
  if window ~= nil then window.dim = going.none(window) end
  local none = String.split(if window ~= nil then window.dim or "" else "" end, " ")
  for _, one in ipairs(Model.commands(tag, window ~= nil)) do
    local range = Json.array({ Lines.units(tag, one.from - 1), Lines.units(tag, one.last) })
    all[#all + 1] = range
    if Model.index_of(none, one.word) ~= nil then
      dim[#dim + 1] = range
    elseif window ~= nil and one.word == "Put" then
      lit[#lit + 1] = range
    end
  end
  local first = tag:match("^%s*([^%s|]+)") or ""
  Model.tell({ kind = "words", id = id, name = if WORDS[first] == true then "" else first end, ranges = Json.array(all), dim = Json.array(dim), lit = Json.array(lit), rest = at_rest(tag, window), prints = window ~= nil and Model.prints(window) })
end

function Model.tagged(part: Part)
  Model.changed({ kind = "tag", id = part.id, text = part.tag })
  -- A completion ends when something else changes the tag.
  if going.completing ~= nil and going.completing!.id == part.id and not going.completing!.body and going.completing!.tag ~= part.tag then
    going.completed()
  end
  Model.worded(part.id, part.tag, if part.windows == nil then part else nil end)
end

--- Returns true if the text belongs to no file and no program, as in +Plan, or if the program leaves it to the person. The person can then write and
--- send it.
function Model.is_free(window: Part): boolean
  return window.windows == nil and Model.prints(window) and window.ran == nil
end

--- The names of the available views.
Model.views = {}
--- How to show each kind of file (~/kinds.tl).
Model.kinds = {}

--- Returns the path of the file `name`, relative to the folder of the file `beside`.
function Model.place(name: string, beside?: string): string
  if String.starts_with(name, "/") then return name end
  if name == "~" or String.starts_with(name, "~/") then return HOME .. name:sub(2) end
  local folder = if beside == nil or beside == "" then HOME
    elseif String.ends_with(beside, "/") then Model.place(beside) else Fs.dirname(Model.place(beside)) end
  return (folder:gsub("/$", "")) .. "/" .. (name:gsub("^%./", ""))
end

going.lists = function(name: string): boolean
  return name ~= "" and Folder.is(Model.place(name))
end

--- Returns true if the window shows a file of GitHub, where strangers write. A link of a stranger can name such a file with `..`, which means the folder above
--- only after the system has followed the links before it. So the system reads such a path, and one that it cannot read counts as strange.
function Model.is_strange(window: Part): boolean
  local name = Model.name_of(window)
  if going.lists(name) or name:find("/%+[^/]*$") ~= nil then return false end
  local path: string? = Model.place(name)
  if (path! .. "/"):find("/../", 1, true) ~= nil then
    -- A new file is not there yet, but its folder is.
    local file, _ = Fs.absolute(path!)
    local folder, _ = Fs.absolute(Fs.dirname(path!))
    path = file or folder
    if path == nil then return true end
  elseif Model.prints(window) then
    return false
  end
  local real = path!:gsub("/[%./]*/", "/") .. "/"
  return String.starts_with(real, "/mnt/github/") or String.starts_with(real, "/n/github/")
end

--- Returns how to show the file `name`: `markdown`, `image`, the name of a view, or "" for its source.
function Model.kind_of(name: string): string
  if going.lists(name) then return "markdown" end
  local how = Kinds.of(Model.kinds, name)
  return if how == "markdown" or how == "image" or Model.views[how] == true then how else "" end
end

--- Returns true if the window shows an image whose file is not text. The body is then Markdown that shows the image, and not the file.
function Model.is_picture(window: Part): boolean
  return Model.kind_of(Model.name_of(window)) == "image" and String.starts_with(window.body, "![")
end

--- Updates the commands in the tag of a window to those that apply now. Other words stay. A command that someone removed is added again only after it
--- has stopped applying in between.
function Model.offer(window: Part)
  --- Returns the place of a command among the others, or nil for another word. Those for a drawing are last.
  local function order_of(word: string): integer?
    local tool = Model.index_of(Sheet.COMMANDS, word)
    return if tool ~= nil then #OFFERED + tool else Model.index_of(OFFERED, word) end
  end
  local out: mut {string} = {}
  local draws = window.sheet ~= nil and window.sheet!.tool ~= nil
  if Model.is_free(window) or (not Model.prints(window) and Model.kind_of(Model.name_of(window)) ~= "" and not going.lists(Model.name_of(window)) and not Model.is_picture(window)) then
    out[#out + 1] = if window.rendered then "Source" else "View" end
  end
  if not Model.prints(window) then
    out[#out + 1] = "Get"
  end
  out[#out + 1] = "Del"
  if Model.is_free(window) then
    out[#out + 1] = "Send"
    out[#out + 1] = "Now"
  elseif window.cons ~= nil and window.cons!.hold then
    out[#out + 1] = "Send"
  end
  -- Where the person can type, `Undo`, `Redo` and `Put` are always there, so that the tag does not move at each key.
  -- During a drawing, `Undo` and `Redo` are about the marks.
  if draws or not window.rendered or #(window.steps or {}) > 0 then out[#out + 1] = "Undo" end
  if draws or not window.rendered or #(window.undone or {}) > 0 then out[#out + 1] = "Redo" end
  if (not window.rendered or window.changed) and not Model.prints(window) then
    out[#out + 1] = "Put"
  end
  if window.running ~= nil and window.begins ~= true then
    out[#out + 1] = "Stop"
  end
  if draws then
    for _, word in ipairs(Sheet.COMMANDS) do
      out[#out + 1] = word
    end
  end
  local was = String.split(window.dim or "", " ")
  if window.dim ~= going.none(window) then Model.worded(window.id, window.tag, window) end
  local dim = String.split(window.dim or "", " ")
  local now, lit = table.concat(out, " "), false
  local before: mut {string} = {}
  for _, word in ipairs(String.split(window.offered, " ")) do
    -- A command that has something to do again counts as a new one, so that it comes back if someone removed it.
    if Model.index_of(was, word) ~= nil and Model.index_of(dim, word) == nil then
      lit = true
    else
      before[#before + 1] = word
    end
  end
  if now == window.offered and not lit then return end
  window.offered = now
  local left, right = Model.left_of(window.tag), Model.right_of(window.tag)
  local words: mut {string} = {}
  for word in left:gmatch("%S+") do
    -- A tool such as `Text` can also be a word of a program.
    if (Model.index_of(OFFERED, word) == nil and (Model.index_of(Sheet.COMMANDS, word) == nil or Model.index_of(before, word) == nil)) or Model.index_of(out, word) ~= nil then
      words[#words + 1] = word
    end
  end
  for _, word in ipairs(out) do
    if Model.index_of(before, word) == nil and Model.index_of(words, word) == nil then
      -- Insert the command after those that precede it in OFFERED, or directly after the name.
      local after = if Model.name_of(window) == "" then 0 else 1 end
      for i, one in ipairs(words) do
        local order = order_of(one)
        if order ~= nil and order < assert(order_of(word)) then after = i end
      end
      table.insert(words, after + 1, word)
    end
  end
  local tag = table.concat(words, " ") .. " |" .. right
  if tag == window.tag then return end
  window.tag = tag
  Model.tagged(window)
end

function Model.state(window: Part): Host.State
  return { rendered = window.rendered, running = window.running ~= nil, changed = window.changed, input = window.input == true, lines = if window.input == true and Model.enter == "line" then true else nil end, free = Model.is_free(window), fits = window.ran ~= nil and window.input ~= true and window.console == nil, console = window.console ~= nil and not assert(window.cons).hold, asks = window.asks, markdown = Model.is_free(window) or Model.kind_of(Model.name_of(window)) == "markdown", tab = window.tab or Lines.TAB }
end

return Model
