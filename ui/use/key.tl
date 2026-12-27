--- Asks for the key of a model's company, and keeps it where `cosmic agent key` does. The window shows no letter of it.

local Env = require("cosmic.env")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Keys = require("cosmic.agent.keys")
local Link = require("link")
local String = require("cosmic.string")

local path = assert(Keys.path(Env.get))
local function say(text: string) assert(Fs.stdout:write(text .. "\n")) end

--- The company that a key is of, by how it begins.
local function company_of(key: string): string?
  for _, name in ipairs({ "anthropic", "openrouter", "gemini", "openai" }) do
    if Keys.fault(name, key) == nil then return name end
  end
  return nil
end

local kept: mut {string} = {}
for name in pairs(assert(Keys.read(path))) do
  kept[#kept + 1] = name
end
table.sort(kept)
say("A key of Google (Gemini), Anthropic, OpenAI or OpenRouter. It is kept in this browser, in the file " .. path .. ", and goes to that company alone when an agent asks its model.")
if #kept > 0 then
  say("There is one of " .. table.concat(kept, ", ") .. " now. `rm " .. path .. "` forgets it.")
end

local events = assert(Link.follow(Link.own))
assert(Link.write(Link.own .. "/ctl", "hidden Paste a key, then press Enter"))
for event in events do
  if event["kind"] == "typed" then
    local key = String.trim(Json.string_of(event["text"]) or "")
    local company = company_of(key)
    if company ~= nil then
      assert(Keys.keep(path, company, key))
      -- An agent begins again with it when it is next spoken to.
      for line in String.lines(assert(Link.read(""))) do
        local id = line:match("^%S+")
        local state = if id ~= nil then Json.decode_object(assert(Link.read(id .. "/ctl"))) else nil end
        if id ~= nil and state ~= nil and state["asks"] == true then
          assert(Link.write(id .. "/ctl", "stop"))
        end
      end
      say("\nKept the key of " .. company .. ". Its model answers in each agent now. Run `agent` in a tag to begin one.")
      break
    end
    say("\nThat is no whole key of any of them.")
    assert(Link.write(Link.own .. "/ctl", "hidden Paste a key, then press Enter"))
  end
end
