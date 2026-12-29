--- A scripted stand-in for an agent, used by the demo. No model answers here, but the changes to windows and files are real.

local Clock = require("cosmic.clock")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Link = require("lib.link")
local State = require("lib.state")
local String = require("cosmic.string")

local own = Link.own

--- The answer so far.
local said = ""

local function say(text: string)
  said = said .. text
  assert(Link.write(own .. "/add", text))
end
local function rest(ms: integer) assert(Clock.sleep(Clock.ms(ms))) end

--- Adds `text` word by word, as the answer of a model arrives.
local function speak(text: string)
  for word in text:gmatch("%S+%s*") do
    say(word)
    rest(35)
  end
  say("\n\n")
end

--- Reads the window that the line `read NAME` gives. Notes are taken, so their window is empty afterwards.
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
    speak("Each note has its address, so a real agent would open those lines and work through the notes here.")
  else
    say("- read [" .. name .. "](<" .. name .. ">), " .. String.counted(#String.split(data, "\n"), "line") .. "\n\n")
    speak("I am a script, not a model. A real agent would continue with that text.")
  end
end

local function answer(words: string)
  say("---\n\n> " .. words .. "\n\n")
  said = ""
  rest(300)
  local source = words:match("^read%s+(%S+)%s*$")
  if source ~= nil then
    take_in(source)
    return
  end
  speak("I am a script, not a model, so I cannot answer that. I can only read a window: type `read +Notes`.")
end

--- Answers lines in this window until the program is stopped.
local function serve()
  local events = assert(Link.follow(own))
  if assert(Link.read(own .. "/body")) == "" then
    say("*A scripted agent, for the demo.*\n\n")
  end
  assert(Link.write(own .. "/ctl", "input\nview\nline"))
  for event in events do
    if event["kind"] == "line" then
      assert(Link.write(own .. "/ctl", "line"))
      State.working()
      answer(Json.string_of(event["text"]) or "")
      -- A program that asked with [`Link.ask`] waits for this.
      local ask = Json.string_of(event["ask"])
      if ask ~= nil then assert(Link.answer(ask, String.trim(said))) end
      State.done()
    end
  end
end

serve()
