--- The conversations of /mnt/agent, for the window that shows one (apps/Agent) and for the program that serves them (apps/agents): what the words after
--- `Agent` name, which key a model needs, and which window shows a conversation.

local Choice = require("cosmic.agent.choice")
local Clock = require("cosmic.clock")
local Env = require("cosmic.env")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Keys = require("cosmic.agent.keys")
local Machine = require("cosmic.machine")
local Own = require("lib.own")
local String = require("cosmic.string")
local Win = require("lib.win")

local record Talks
  --- The folder of the conversations.
  AT: string
  --- The companies that have models with an API, and the names of their products.
  COMPANIES: {string: string}
end

Talks.AT = "/mnt/agent"
Talks.COMPANIES = { anthropic = "Anthropic", gemini = "Google", openai = "OpenAI", openrouter = "OpenRouter" }

--- Before the name of a model of OpenRouter, which has a slash as the models of an agent service do.
local ROUTED <const> = "openrouter/"

--- Waits until /mnt/agent answers, for at most 20 seconds. Its program starts with the page, beside that of the windows.
function Talks.wait()
  local ends <const> = Clock.monotonic_ns() + Clock.seconds(20)
  while Fs.stat(Talks.AT .. "/index") == nil and Clock.monotonic_ns() < ends do
    if Clock.sleep(Clock.ms(50)) == nil then return end
  end
end

--- Returns the settings of the conversation `id`, or nil if there is no such conversation.
function Talks.settings(id: string): {string: string}?
  -- Each id has a digit, and `new/ctl` begins a conversation.
  if id:find("^%w*%d%w*$") == nil then return nil end
  local ctl, _ = Fs.read(Talks.AT .. "/" .. id .. "/ctl")
  if ctl == nil then return nil end
  local out: mut {string: string} = {}
  for name, value in ctl:gmatch("(%l+) ([^\n]*)") do
    out[name] = value
  end
  return out
end

--- Returns whether the computer has the agent service `name`.
function Talks.offers(name: string): boolean
  return name ~= "computer" and Talks.COMPANIES[name] == nil and Machine.sockets()[name] ~= nil
end

--- Returns the setting `model` for what a person calls a model, such as `opus`, `maker/name` of OpenRouter or `claude/opus`. Returns nil if nothing has that name.
function Talks.model(name: string): string?
  local service = name:match("^[^/]+") or ""
  if service == "claude" or Talks.offers(service) or String.starts_with(name, ROUTED) then
    return name
  end
  local company = Choice.provider(name)
  if company == nil then return nil end
  return if company == "openrouter" then ROUTED .. name else name end
end

--- Returns the company whose API answers for the setting `model`, or nil if an agent service does.
function Talks.company(model: string): string?
  if String.starts_with(model, ROUTED) then return "openrouter" end
  return if model:find("/", 1, true) == nil then Choice.provider(model) else nil end
end

--- Returns what the API of `company` needs for the model `name`, with the person's key. Returns nil and why if it cannot answer, and whether only the key
--- is missing.
function Talks.backend(company: string, name: string): (Choice.Backend) | (nil, Failure, boolean)
  -- The file contains only names, so it is not secret, but [`Keys.read`] requires this mode.
  if Fs.stat(Own.KEYS) ~= nil then
    local fits, unfit = Fs.chmod(Own.KEYS, 0x180)
    if fits == nil then return nil, unfit, false end
  end
  local keys, unread = Keys.read(Own.KEYS)
  if keys == nil then return nil, unread, false end
  return Choice.backend(function(variable: string): string?
    return if variable == Keys.VARIABLES[company] then keys[company] else Env.get(variable) end
  end, { provider = company, model = name })
end

--- Returns the file where the window `window` keeps which conversation it shows.
function Talks.kept(window: string): string return Own.HOME .. "/.agent-" .. window end

--- Returns the window that shows the conversation `id`, or nil if there is none.
function Talks.window(id: string): Win.Row?
  local all, _ = Win.all()
  for _, one in ipairs(all or {}) do
    local kept, _ = Fs.read(Talks.kept(one.id))
    if kept ~= nil and kept:match("^%w+") == id then return one end
  end
  return nil
end

return Talks
