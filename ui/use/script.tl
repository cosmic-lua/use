--- A stand-in for an agent, to see how work with one looks: no model answers here, this script does. What it does to windows and files is real.

local Clock = require("cosmic.clock")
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
      if line:match("^%[[^%]]+%]%(<") ~= nil then count = count + 1 end
    end
    say("- read and emptied [" .. name .. "](<" .. name .. ">), " .. String.counted(count, "note") .. "\n\n" .. data .. "\n")
    rest(400)
    speak("Each note has its address, so a real agent would go to those lines and work through them here.")
  else
    say("- read [" .. name .. "](<" .. name .. ">), " .. String.counted(#String.split(data, "\n"), "line") .. "\n\n")
    speak("I am a script, not a model. A real agent would go on with that text in view.")
  end
end

local function answer(words: string)
  say("---\n\n**You:** " .. words .. "\n\n")
  rest(300)
  local source = words:match("^read%s+(%S+)%s*$")
  if source ~= nil then
    take_in(source)
    return
  end
  speak("I am a script, not a model, so I cannot answer that. I can read a window: type `read +Notes`.")
end

local record Script
end

--- Answers in this window until it is stopped.
function Script.serve()
  local events = assert(Link.follow(own))
  if assert(Link.read(own .. "/body")) == "" then
    say("*A scripted agent. It shows how work with one looks. Press `Key` at the top of the page to give a key of a model, which then answers here.*\n\n")
  end
  assert(Link.write(own .. "/ctl", "asks\nview\nline"))
  for event in events do
    if event["kind"] == "run" then
      assert(Link.write(own .. "/ctl", "line"))
      answer(Json.string_of(event["text"]) or "")
    end
  end
end

if arg[1] == "demo" then Script.serve() end

return Script
