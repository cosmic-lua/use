--- Makes a comment on the selected text, in a window below it. Without a selection, shows the comment at the cursor, or the next one: `Comment`.
---
---     Comment show ID    shows a comment in this window: the words that it is on, and what was said
---     Comment on MARK    the same for a new one, which begins with the first message. MARK is JSON as /mnt/marks/new takes it
---
--- What the person types in the window is a part of the conversation in /mnt/marks/ID/said. A message that names an agent, such as `+Claude`, goes to that
--- agent too, and its answer comes here. `Close` in the tag closes the comment, and `Del` only the window. If the comment suggests
--- an edit, `Apply` makes it in the text and closes the comment.

local Clock = require("cosmic.clock")
local Comments = require("lib.comments")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Pins = require("lib.pins")
local Poll = require("cosmic.poll")
local Proc = require("cosmic.proc")
local type Quote = require("lib.quote")
local Shape = require("cosmic.shape")
local State = require("lib.state")
local String = require("cosmic.string")
local Win = require("lib.win")

local own <const> = Win.own
local NEW <const> = Shape.record_of("lib.pins.New")

local function fails(why: Failure | string): never
  local _, _ = Fs.stderr:write("Comment: " .. tostring(why) .. "\n")
  Proc.exit(1)
end

--- Returns `text` as Markdown after the name of its writer. A list or a code block begins on its own line, and a code block that is open ends.
local function said(by: string, text: string): string
  local _, fences = ("\n" .. text):gsub("\n```", "")
  return "**" .. by .. ":**" .. (if text:find("^%s*[-*#>|`%d]") ~= nil then "\n\n" else " " end) .. text .. (if fences % 2 == 1 then "\n```" else "" end)
end

--- Returns the text of the window.
local function page(words: string, item?: Comments.Found, note: string): string
  local out: mut {string} = { "> " .. words:gsub("\n", "\n> ") }
  local last: mut {string} = {}
  if item ~= nil then
    if item.edit == "" then
      out[#out + 1] = "**instead:** nothing. The words go away."
    elseif item.edit ~= nil then
      out[#out + 1] = "**instead:**\n\n> " .. item.edit!:gsub("\n", "\n> ")
    end
    for _, one in ipairs(item.says) do
      out[#out + 1] = said(one.by or "you", one.text)
      if one.at ~= "" then last[1] = one.at end
    end
    if not item.deleted and item.link ~= "" then
      last[#last + 1] = "[in the text](<" .. item.link .. ":" .. item.lines .. item.fragment .. ">)"
    end
    if item.deleted then
      last[#last + 1] = if item.name == "" then "the text is not there any more" else "the words are deleted" end
    end
    if item.deleted and item.old ~= nil then
      last[#last + 1] = "[old text](<" .. item.old! .. ">)"
    end
    if item.closed then last[#last + 1] = "closed, [open again](<!Open>)" end
  end
  if note ~= "" then last[#last + 1] = note end
  if #last > 0 then out[#out + 1] = "```quiet\n" .. table.concat(last, " · ") .. "\n```" end
  return table.concat(out, "\n\n") .. "\n"
end

--- Gives the comment to each agent that `text` names. Returns what to tell the person, or "".
local function asks(item: Comments.Found, text: string): string
  local sent: mut {string} = {}
  local seen: mut {string: boolean} = {}
  for before, name in (" " .. text):gmatch("([^%w_+/])(%+%a[%w_-]*)") do
    if seen[name] == true or before == "" then continue end
    seen[name] = true
    local to = Win.find(name)
    local takes, _ = Win.read((if to ~= nil then to.id else "none" end) .. "/consctl")
    if to == nil or takes == nil or takes:find("fieldon", 1, true) == nil then
      sent[#sent + 1] = "no window " .. name .. " takes messages"
      continue
    end
    local ok, why = Win.say(to.id, "The person asks you in a comment. Answer there, with Window.answer(" .. ("%q"):format(item.id) .. ", words), and not here. Leave the comment open.\n\n" .. Comments.listed({ item }))
    sent[#sent + 1] = if ok == nil then tostring(why) else "sent to " .. name end
  end
  return table.concat(sent, ", ")
end

local function show(known: string, new?: Pins.New)
  local id, words, note, written = known, if new ~= nil then new.on.quote else "" end, "", ""
  --- Returns the comment as it is now.
  local function item(): Comments.Found?
    if id == "" then return nil end
    local mark, why = Pins.one(id)
    if mark == nil then fails(why) end
    local all, _ = Comments.find(mark.path, "/", true)
    for _, one in ipairs(all or {}) do
      if one.id == id then return one end
    end
    -- The text was moved or deleted.
    return { id = id, name = "", link = "", closed = mark.state == "closed", words = mark.on.quote, deleted = true, lines = tostring(mark.on.line), fragment = "", old = Pins.old(mark), edit = mark.edit, says = mark.said }
  end
  local function draw()
    local its = item()
    if its ~= nil then
      words = its.words
      -- The address in the tag stays that of the words.
      local tag = assert(Win.read(own .. "/tag"))
      local name = tag:match("^%S+") or ""
      local now = name:gsub(":%d[%d,]*(%+Comment%d*)$", ":" .. (its.lines:match("^%d+") or "1") .. "%1")
      if now ~= name then assert(Win.write(own .. "/ctl", "name " .. now)) end
    end
    local text = page(words, its, note)
    if text == written then return end
    written = text
    -- A write to `body` would be a message for this program.
    assert(Win.write(own .. "/addr", ","))
    assert(Win.write(own .. "/data", text))
    assert(Win.write(own .. "/ctl", "clean"))
  end
  local due = false
  -- Many events can come in a row.
  local function soon()
    if due then return end
    due = true
    Poll.spawn(function()
      assert(Clock.sleep(Clock.ms(50)))
      due = false
      draw()
    end)
  end
  --- Adds a text to the conversation. The first one makes the comment. Returns false if this failed.
  local function says(text: string, by?: string): boolean
    if id == "" then
      local made, why = Pins.make({ path = new!.path, on = new!.on, by = by, text = text })
      if made == nil then
        note = tostring(why)
        return false
      end
      id = made
      Win.resumes({ "show", id })
      assert(Win.write(own .. "/ctl", "talks " .. id))
    else
      local ok, why = Pins.say(id, text, by)
      if ok == nil then
        note = tostring(why)
        return false
      end
    end
    local its = item()
    note = if by == nil and its ~= nil then asks(its, text) else "" end
    return true
  end

  assert(Win.write(own .. "/consctl", "fieldon"))
  assert(Win.write(own .. "/ctl", "stops\nview" .. (if id ~= "" then "\ntalks " .. id else "" end)))
  local events, every = Win.events(), Win.every()
  Win.resumes()
  draw()
  -- It waits for the person, so `Del` ends it at once.
  State.idle()
  local name = assert(Win.read(own .. "/tag")):match("^%S+") or ""
  local first = item()
  assert(Win.write(own .. "/ctl", "tag " .. name .. " Del " .. (if first ~= nil and first.edit ~= nil then "Apply " else "" end) .. "Close"))
  Poll.spawn(function()
    for event in every do
      local op = event["op"]
      -- With another text, the words can be at another place.
      if event["id"] ~= own and (op == "put" or op == "del" or op == "new") then soon() end
    end
  end)
  Poll.spawn(function() Pins.follow(soon) end)
  -- A text that is stored now comes before the press that closes the comment.
  local turns = Poll.lock("the window of a comment takes a text outside of a task")
  local function in_turn(does: function())
    local turn, _ = turns:acquire()
    if turn == nil then return end
    does()
    turns:release()
  end
  local handed = ""
  local function presses(word: string, draft: string)
    if word == "Open" and id ~= "" then
      local _, _ = Pins.set(id, "open")
      draw()
    end
    if word ~= "Close" and (word ~= "Apply" or id == "") then return end
    -- What the person has typed and not sent belongs to the comment too. It stays in the field if the press fails after this.
    if draft ~= "" and draft ~= handed then
      if not says(draft) then
        draw()
        return
      end
      handed = draft
    end
    local ok, why: true?, Failure? = true, nil
    if word == "Apply" then ok, why = Win.act("page", "apply " .. id) end
    if ok ~= nil and id ~= "" then ok, why = Pins.set(id, "closed") end
    if ok == nil then
      note = tostring(why)
      draw()
      return
    end
    assert(Win.write(own .. "/ctl", "del"))
  end
  Poll.spawn(function()
    for event in events do
      if event["kind"] ~= "press" then continue end
      -- A text that the person sent just before comes by another file, perhaps a moment later.
      assert(Clock.sleep(Clock.ms(50)))
      in_turn(function()
        presses(String.trim(Json.string_of(event["text"]) or ""), String.trim(Json.string_of(event["draft"]) or ""))
      end)
    end
  end)
  for given in Win.texts() do
    local name_of, _, message = Win.sender(given)
    local text = String.trim(message or given)
    in_turn(function()
      if text ~= "" then local _ = says(text, name_of) end
      draw()
    end)
  end
end

if arg[1] == "show" and arg[2] ~= nil then
  Poll.run(function() show(arg[2]!) end)
elseif arg[1] == "on" and arg[2] ~= nil then
  local new, why = NEW:decode_into(arg[2]!)
  if new == nil then fails(why) end
  Poll.run(function() show("", new) end)
else
  Win.acts(Win.from(), "Comment")
end
