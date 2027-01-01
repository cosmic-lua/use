--- The conversations of /mnt/agent, for the window that shows one (apps/Agent) and for the program that serves them (services/agent.tl): what the words after
--- `Agent` name, and which key a model needs.

local Choice = require("cosmic.agent.choice")
local Clock = require("cosmic.clock")
local Env = require("cosmic.env")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Keys = require("cosmic.agent.keys")
local Own = require("lib.own")
local Poll = require("cosmic.poll")
local String = require("cosmic.string")
local sys = require("cosmic.sys")

local record Talks
  --- A conversation in a list, and the first words that the person said there.
  record Row
    id: string
    model: string
    state: string
    --- When it began, as `2027-01-01T18:19`, or "".
    mut at: string
    mut words: string
  end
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

--- Returns whether `word` can be the id of a conversation. Each id has a digit, and an open of `clone` begins a conversation.
function Talks.is_id(word: string): boolean
  return word:find("^%w*%d%w*$") ~= nil
end

--- Returns the folder of the conversations that another computer serves (`cosmic agent serve agent`) and this machine has at /n/NAME, or nil if there are none.
function Talks.far(name: string): string?
  if name == "agent" or name:find("^[%w._-]+$") == nil then return nil end
  return if Fs.stat("/n/" .. name .. "/index") ~= nil then "/n/" .. name else nil end
end

--- Returns whether the conversations in the folder `at` answer and have none with that id. A computer that does not answer can have it.
function Talks.lacks(at: string, id: string): boolean
  local _, why = Fs.stat(at .. "/" .. id .. "/ctl")
  return why ~= nil and why.errno == sys.ENOENT and Fs.stat(at .. "/index") ~= nil
end

--- Returns the settings of the conversation `id` in the folder `at`, or nil if there is no such conversation.
function Talks.settings(at: string, id: string): {string: string}?
  if not Talks.is_id(id) then return nil end
  local ctl, _ = Fs.read(at .. "/" .. id .. "/ctl")
  if ctl == nil then return nil end
  local out: mut {string: string} = {}
  for name, value in ctl:gmatch("(%l+) ([^\n]*)") do
    out[name] = value
  end
  return out
end

--- Returns whether the agent service `name` of the computer answers. Each agent service begins a conversation by its file `clone`, and /n/agent is /mnt/agent.
--- The conversations of another computer are no service: they begin and stay there ([`Talks.far`]).
function Talks.offers(name: string): boolean
  return name ~= "agent" and Talks.COMPANIES[name] == nil and Fs.stat("/n/" .. name .. "/clone") ~= nil and Talks.far(name) == nil
end

--- Returns the newest `most` conversations in the folder `at`, the newest first, and how many there are.
function Talks.list(at: string, most: integer): ({Talks.Row}, integer) | (nil, Failure)
  local index, why = Fs.read(at .. "/index")
  if index == nil then return nil, why end
  local lines: mut {string} = {}
  for line in String.lines(index) do
    if line ~= "" then lines[#lines + 1] = line end
  end
  local out: mut {Talks.Row} = {}
  local tasks: mut {Poll.Task} = {}
  for i = #lines, math.max(#lines - most + 1, 1), -1 do
    local one, unread = Json.decode_object(lines[i]!)
    if one == nil then return nil, unread end
    local row: Talks.Row = { id = Json.string_of(one["id"]) or "", model = Json.string_of(one["model"]) or "", state = Json.string_of(one["state"]) or "", at = "", words = "" }
    out[#out + 1] = row
    -- Each read waits for the other computer, so they wait together.
    tasks[#tasks + 1] = Poll.spawn(function()
      local there, _ = Fs.open_read(at .. "/" .. row.id .. "/log")
      if there == nil then return end
      local log <close> = there
      local start, _ = log:read(8192)
      if start is string then
        row.at = start:match('"at":"(%d+%-%d+%-%d+T%d+:%d+)') or ""
        local first, _ = Json.decode_object(start:match("^[^\n]*") or "")
        row.words = if first ~= nil then Json.string_of(first["text"]) or "" else "" end
      end
    end)
  end
  for _, task in ipairs(tasks) do
    local _, _ = task:join()
  end
  return out, #lines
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
  local keys, unread = Own.keys()
  if keys == nil then return nil, unread, false end
  return Choice.backend(function(variable: string): string?
    return if variable == Keys.VARIABLES[company] then keys[company] else Env.get(variable) end
  end, { provider = company, model = name })
end

return Talks
