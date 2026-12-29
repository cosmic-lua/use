--- A scripted stand-in for an agent, used by the demo. No model answers here, but the changes to windows and files are real.

local Clock = require("cosmic.clock")
local Comments = require("lib.comments")
local Json = require("cosmic.json")
local Link = require("lib.link")
local State = require("lib.state")
local String = require("cosmic.string")
local sys = require("cosmic.sys")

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

--- Answers and closes the open comments that the line `Comments WHERE` names.
local function work(where: string)
  local folder = assert(sys.getcwd())
  local found, why = Comments.find(where, folder, own)
  if found == nil then
    speak(tostring(why))
    return
  end
  local count = 0
  for _, one in ipairs(found) do
    if one.item.closed then continue end
    count = count + 1
    local id = one.name .. "#" .. one.item.id
    local ok, unchanged = Comments.change(id, folder, "A real agent would do this now.", true)
    if ok == nil then
      speak(tostring(unchanged))
      return
    end
    say("- answered and closed [" .. id .. "](<" .. one.name .. ":" .. one.item.lines .. ">): " .. one.item.says[1]!.text .. "\n")
    rest(400)
  end
  say("\n")
  speak(if count == 0 then "There are no open comments." else "I am a script, not a model, so I changed nothing. A real agent would do what each comment asks." end)
end

local function answer(words: string)
  say("---\n\n> " .. words .. "\n\n")
  said = ""
  rest(300)
  local where = if words == "Comments" then "" else words:match("^Comments%s+(%S+)%s*$") end
  if where ~= nil then
    work(where)
    return
  end
  speak("I am a script, not a model, so I cannot answer that. I can only answer comments: type `Comments`.")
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
