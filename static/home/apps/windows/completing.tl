--- Completion of the word at the cursor in a tag or in the last line of a console.

local Able = require("lib.able")
local Acts = require("lib.acts")
local Apps = require("lib.apps")
local Clock = require("cosmic.clock")
local Complete = require("lib.complete")
local Failure = require("cosmic.failure")
local Json = require("cosmic.json")
local Layout = require("apps.windows.layout")
local Lines = require("lib.lines")
local Model = require("apps.windows.model")
local Poll = require("cosmic.poll")
local Shown = require("lib.shown")
local Start = require("apps.windows.start")
local String = require("cosmic.string")
local Texts = require("apps.windows.texts")
local Words = require("lib.words")

local type Part = Model.Part
local going <const> = Model.going
local columns <const> = Model.columns
local parts <const> = Model.parts
local HOME <const> = Model.HOME

going.completed = function()
  local was = going.completing
  if was == nil then return end
  going.completing = nil
  local part = parts[was.id]
  if was.id == "page" then
    Model.tell({ kind = "status", id = "page", html = Shown.line(going.passing or going.status) })
  elseif part ~= nil and part.windows == nil then
    Texts.told_status(part)
  elseif part ~= nil then
    Model.tell({ kind = "status", id = part.id, html = "" })
  end
end

--- This module has no names of its own: it fills the record `going` (parts.tl).
local record Completing end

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
      Texts.told_status(part)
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
  for _, one in ipairs(Layout.ordered()) do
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

return Completing
