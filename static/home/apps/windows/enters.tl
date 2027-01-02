--- Enter in a tag or in the text of a console, and the keys that run, send or comment.

local Acts = require("lib.acts")
local Commands = require("apps.windows.commands")
local Commented = require("apps.windows.commented")
local Edit = require("lib.edit")
local Edits = require("apps.windows.edits")
local Failure = require("cosmic.failure")
local Json = require("cosmic.json")
local Lines = require("lib.lines")
local Model = require("apps.windows.model")
local Past = require("lib.past")
local String = require("cosmic.string")
local Texts = require("apps.windows.texts")
local Words = require("lib.words")

local type Part = Model.Part
local going <const> = Model.going

local record Enters end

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
function Enters.enter(part: Part?, what: {string: Json.Value}, who: Acts.Who, comment?: boolean): (true) | (nil, Failure)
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
    local ok, unmade = going.comment(window, assert(Json.encode(its)))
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
    Texts.sent_body(window)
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
      return Enters.enter(window, what, who, true)
    end
    Commented.talk(window, dot.from, dot.past)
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

return Enters
