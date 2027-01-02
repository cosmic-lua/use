--- The list of `Go` and `Do` below a tag.

local Acts = require("lib.acts")
local Commands = require("apps.windows.commands")
local Failure = require("cosmic.failure")
local Host = require("lib.host")
local Layout = require("apps.windows.layout")
local Lines = require("lib.lines")
local Model = require("apps.windows.model")
local Own = require("lib.own")
local Palette = require("lib.palette")
local Start = require("apps.windows.start")
local String = require("cosmic.string")

local type Part = Model.Part
local going <const> = Model.going
local columns <const> = Model.columns
local parts <const> = Model.parts
local HOME <const> = Model.HOME

--- This module has no names of its own: it fills the record `going` (parts.tl).
local record Picking end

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
  for _, one in ipairs(Layout.ordered()) do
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

return Picking
