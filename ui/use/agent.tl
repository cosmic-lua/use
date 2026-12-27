--- A stand-in for an agent, to see how work with one looks: no model answers here, this script does. What it does to windows and files is real.

local Clock = require("cosmic.clock")
local Env = require("cosmic.env")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Link = require("link")
local String = require("cosmic.string")

local own = Link.own

local function say(text: string) assert(Link.write(own .. "/add", text)) end
local function rest(ms: integer) assert(Clock.sleep(Clock.ms(ms))) end

--- Says `text` word by word, as an answer comes.
local function speak(text: string)
  for word in text:gmatch("%S+%s*") do
    say(word)
    rest(35)
  end
  say("\n\n")
end

--- `text` as a quotation.
local function quoted(text: string): string
  return "> " .. String.trim(text):gsub("\n", "\n> ") .. "\n\n"
end

--- Each change that was offered: the note `add` for the window `window`, below the line `below`. They outlive this program, as the transcript does.
local KEPT <const> = (Env.get("HOME") or "/home") .. "/.agent-" .. own .. ".json"
local record Change
  window: string
  name: string
  below: string
  add: string
end
local changes: mut {Change} = {}
local text_kept = Fs.read(KEPT)
local kept, _ = Json.decode_array(text_kept or "[]")
for _, row in ipairs(kept or {}) do
  local one = Json.object_of(row) or {}
  local function word(name: string): string return Json.string_of(one[name]) or "" end
  local change: Change = { window = word("window"), name = word("name"), below = word("below"), add = word("add") }
  changes[#changes + 1] = change
end

--- Puts `to` for the first `from` in the body of a window.
local function edit(window: string, from: string, to: string): (true) | (nil, string)
  local body, why = Link.read(window .. "/body")
  if body == nil then return nil, tostring(why) end
  local at, last = body:find(from, 1, true)
  if at == nil or last == nil then return nil, "That text is not there any more." end
  local ok, unwritten = Link.write(window .. "/body", body:sub(1, at - 1) .. to .. body:sub(last + 1))
  if ok == nil then return nil, tostring(unwritten) end
  return true
end

--- The buttons of a change.
local function offer(n: integer): string
  return "[Add the note](<!add " .. tostring(n) .. ">) [No](<!no " .. tostring(n) .. ">)"
end

--- Reads what a window holds, as `read NAME` asks. Notes are taken: they are gone from their window then, as they are here.
local function take_in(name: string)
  local notes = Fs.basename(name):lower() == "+notes"
  local from = if notes then Link.take else Link.read end
  local data, why = from(name .. "/body")
  if data == nil then
    speak(tostring(why))
  elseif String.trim(data) == "" then
    speak(name .. " is empty.")
  elseif notes then
    local count = 0
    for line in String.lines(data) do
      if line:match("^%S+:%d[%d,]*$") ~= nil then count = count + 1 end
    end
    say("- read and emptied [" .. name .. "](<" .. name .. ">), " .. String.counted(count, "note") .. "\n\n" .. data .. "\n")
    rest(400)
    speak("Each note has its address, so a real agent would go to those lines and work through them here.")
  else
    say("- read [" .. name .. "](<" .. name .. ">), " .. String.counted(#String.split(data, "\n"), "line") .. "\n\n")
    speak("I am a script, not a model. A real agent would go on with that text in view.")
  end
end

local function answer(event: {string: Json.Value})
  local id, name = Json.string_of(event["window"]) or "", Json.string_of(event["name"]) or ""
  local words, text = Json.string_of(event["words"]) or Json.string_of(event["text"]) or "", Json.string_of(event["text"]) or ""
  local line = Json.integer_of(event["line"])
  local shown = if name == "" then "window " .. id else name end
  if event["kind"] ~= "ask" then
    say("---\n\n**You:** " .. words .. "\n\n")
    rest(300)
    local source = words:match("^read%s+(%S+)%s*$")
    if source ~= nil then
      take_in(source)
      return
    end
    speak("I am a script, not a model, so I cannot answer that. Select something in another window, type, and press Enter.")
    return
  end
  say("---\n\n**You:**\n\n" .. (Json.string_of(event["at"]) or shown) .. "\n" .. (if text ~= "" then quoted(Json.string_of(event["quote"]) or text) else "\n" end) .. words .. "\n\n")
  rest(400)
  local body, why = Link.read(id .. "/body")
  if body == nil then
    speak(tostring(why))
    return
  end
  local lines = String.split(body, "\n")
  local count = 0
  for _ in text:gmatch("%S+") do
    count = count + 1
  end
  if text ~= "" then assert(Link.write(id .. "/marks", Json.string_of(event["mark"]) or text)) end
  if id == own then
    speak(if text == "" then "I am a script, not a model. A real agent would answer that here."
      else "You selected " .. String.counted(count, "word") .. " of our own transcript, and I marked them there. A real agent would answer with that part in view." end)
    return
  end
  say("- read [" .. shown .. "](<" .. name .. ">), " .. tostring(#lines) .. " lines\n")
  rest(500)
  local heads: mut {string} = {}
  for n, one in ipairs(lines) do
    local level, head = one:match("^(#+)%s+(.+)$")
    if level ~= nil and head ~= nil then
      heads[#heads + 1] = ("  "):rep(#level - 1) .. "- " .. head .. ", line " .. tostring(n)
    end
  end
  if #heads > 0 then
    local short = (Fs.basename(shown):gsub("%.md$", "")) .. ".outline.md"
    -- An agent works in the folder of its window.
    local path = (Env.get("PWD") or "/home") .. "/" .. short
    assert(Fs.write(path, "# Outline of " .. shown .. "\n\n" .. table.concat(heads, "\n") .. "\n"))
    assert(Link.write(id .. "/ctl", "open " .. path))
    say("- opened [" .. short .. "](<" .. path .. ">), " .. tostring(#heads) .. " headings\n")
    rest(500)
  end
  say("\n")
  if text == "" or line == nil then
    speak("You selected nothing there, so I have the whole of " .. shown .. " to go by. I am a script, not a model: a real agent would answer here.")
    return
  end
  if String.starts_with(Fs.basename(name), "+") then
    speak("You selected " .. String.counted(count, "word") .. " and I marked them in " .. shown .. ". A real agent would answer here, with that output in view.")
    return
  end
  speak("You selected " .. String.counted(count, "word") .. " and I marked them in " .. shown .. ". I am a script, not a model. A real agent would answer here, " ..
      "with what you selected and where it is. What I can do is keep your words as a note below line " .. tostring(line) .. ".")
  local change: Change = { window = id, name = shown, below = assert(lines[line]) .. "\n", add = "\n> Note: " .. words .. "\n" }
  changes[#changes + 1] = change
  local all: mut {Json.Value} = {}
  for _, one in ipairs(changes) do
    all[#all + 1] = { window = one.window, name = one.name, below = one.below, add = one.add }
  end
  assert(Fs.write(KEPT, assert(Json.encode(Json.array(all)))))
  say(offer(#changes) .. "\n\n")
end

--- Makes, takes back or drops the change `n`, and says so where it was offered.
local function decide(what: string, n: integer, change: Change)
  local link = "[" .. change.name .. "](<" .. change.name .. ">)"
  local made = "- changed " .. link .. ", 1 note [Undo](<!undo " .. tostring(n) .. ">)"
  local ok, why: true?, string? = true, nil
  if what == "add" then
    ok, why = edit(change.window, change.below, change.below .. change.add)
    if ok ~= nil then ok, why = edit(own, offer(n), made) end
  elseif what == "undo" then
    ok, why = edit(change.window, change.add, "")
    if ok ~= nil then ok, why = edit(own, made, offer(n)) end
  else
    ok, why = edit(own, offer(n), "- left " .. link .. " as it is")
    local _, _ = Link.write(change.window .. "/marks", "")
  end
  if ok == nil then speak(why) end
end

local events = assert(Link.follow(own))
if assert(Link.read(own .. "/body")) == "" then
  say("*A scripted agent. It shows how work with one looks.*\n\n")
end
assert(Link.write(own .. "/ctl", "asks\nview\nline"))
for event in events do
  local text = Json.string_of(event["text"]) or ""
  local what, number = text:match("^(%l+) (%d+)$")
  local n = math.tointeger(tonumber(number or "")) or 0
  local change = changes[n]
  if event["kind"] == "run" and change ~= nil and (what == "add" or what == "undo" or what == "no") then
    decide(what, n, change)
  elseif event["kind"] == "ask" or event["kind"] == "run" then
    if event["kind"] == "run" then assert(Link.write(own .. "/ctl", "line")) end
    answer(event)
  end
end
