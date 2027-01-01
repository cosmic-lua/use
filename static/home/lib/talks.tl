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
  --- The conversations of one computer: its name, or "" for this machine, the newest ones, and how many there are.
  record Place
    name: string
    rows: {Talks.Row}
    count: integer
  end
  --- What a question to all computers gave: what those have that answer, and the names of those that do not.
  record Everywhere<T>
    found: {T}
    away: {string}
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

--- Returns the folder of the conversations of the computer whose files are at /n/NAME: the same as here, below that one. The computer can serve all its files there
--- (`cosmic machine --serve`), or only these (`cosmic agent serve agent`, mounted at /n/NAME/mnt/agent). "" is this machine.
function Talks.there(name: string): string
  return if name == "" then Talks.AT else "/n/" .. name .. Talks.AT end
end

--- Returns [`Talks.there`] if it answers, or nil.
function Talks.far(name: string): string?
  if name:find("^[%w._-]+$") == nil then return nil end
  return if Fs.stat(Talks.there(name) .. "/index") ~= nil then Talks.there(name) else nil end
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
function Talks.offers(name: string): boolean
  -- /n/NAME with an `index` has conversations itself, and is in the wrong place ([`Talks.there`]).
  return name ~= "agent" and Talks.COMPANIES[name] == nil and Fs.stat("/n/" .. name .. "/clone") ~= nil and Fs.stat("/n/" .. name .. "/index") == nil
end

--- When the conversation in the folder began, and the first words there. They do not change, so each log is read once.
local starts: mut {string: {string}} = {}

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
    local known = starts[at .. "/" .. row.id]
    if known ~= nil then
      row.at, row.words = known[1]!, known[2]!
      continue
    end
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
        if row.at ~= "" and row.words ~= "" then
          starts[at .. "/" .. row.id] = { row.at, row.words }
        end
      end
    end)
  end
  local whole, cut = true, Failure.cancelled()
  for _, task in ipairs(tasks) do
    -- If this task is cancelled, its reads must not go on.
    if not whole then task:cancel() end
    local joined, unjoined = task:join()
    if joined == nil and whole then
      whole, cut = false, unjoined
      task:cancel()
    end
  end
  if not whole then return nil, cut end
  return out, #lines
end

--- Returns an item of a Markdown list for a conversation, with its first words as a button that sends `press`, and with the name of its computer, if not "".
function Talks.item(row: Talks.Row, press: string, name: string): string
  -- Only words, so that nothing in them is Markdown.
  local words = String.trim((row.words:gsub("[^%w\128-\255.,:;?/' -]+", " "):gsub("%s+", " ")))
  if utf8.len(words) == nil then words = "" end
  local ends = utf8.offset(words, 61)
  if ends ~= nil and ends <= #words then words = words:sub(1, ends - 1) .. "…" end
  return "- [" .. (if words ~= "" then words else row.id end) .. "](<!" .. press .. ">) " .. row.model .. (if name ~= "" then " at **" .. name .. "**" else "" end) .. (if row.at ~= "" then ", " .. row.at:gsub("T", " ") .. " UTC" else "" end) .. (if row.state ~= "idle" then ", **" .. row.state .. "**" else "" end)
end

--- Returns whether `why` says that the computer answers and has no such file. So it is no computer with conversations.
function Talks.none(why?: Failure): boolean
  return why ~= nil and (why.errno == sys.ENOENT or why.errno == sys.ENOTDIR)
end

--- Returns the names in /n, each of which can be another computer with conversations. This asks none of them.
function Talks.names(): {string}
  local there: mut {string: true} = {}
  local names, _ = Fs.list("/n")
  for _, name in ipairs(names or {}) do
    there[name] = true
  end
  -- A mount below /n/NAME is not in that list if nothing is at /n/NAME itself.
  local mounts, _ = Fs.read("/prog/self/ns")
  for name in (mounts or ""):gmatch('"path":"/n/([%w._-]+)/') do
    there[name] = true
  end
  local out: mut {string} = {}
  for name in pairs(there) do
    if name:find("^[%w._-]+$") ~= nil then out[#out + 1] = name end
  end
  table.sort(out)
  return out
end

--- Returns whether /n/NAME, or something in it, is mounted from an address of another computer. What else is there and does not answer can be any service.
function Talks.is_mounted(name: string): boolean
  local mounts, _ = Fs.read("/prog/self/ns")
  for from, path in (mounts or ""):gmatch('"from":"([^"]*)","path":"/n/([^"]*)"') do
    if path:match("^[^/]+") == name and from:find("^%l+://") ~= nil then return true end
  end
  return false
end

--- Calls `asks` with this machine ("") and each of [`Talks.names`] at once. Returns when all have answered, when `asks` has returned false, or after 3 seconds.
--- Returns the computers that did not answer: `asks` returned nil and why, or nothing yet.
local function each_name(asks: function(name: string): (boolean) | (nil, Failure)): {string}
  local away: mut {string} = {}
  local enough = false
  Poll.within(function()
    local tasks: mut {Poll.Task} = {}
    local waits: mut {string: true} = {}
    local names: {string} = { "", table.unpack(Talks.names()) }
    for i, name in ipairs(names) do
      waits[name] = true
      tasks[i] = Poll.spawn(function()
        local answered, _ = asks(name)
        if answered == false then enough = true end
        if answered ~= nil then waits[name] = nil end
      end)
    end
    local ends = Clock.monotonic_ns() + Clock.seconds(3)
    for _, task in ipairs(tasks) do
      while not enough and Clock.monotonic_ns() < ends do
        local joined, _ = task:join(Clock.ms(20))
        if joined ~= nil then break end
      end
    end
    for i, name in ipairs(names) do
      tasks[i]!:cancel()
      if waits[name] ~= nil and (name == "" or Talks.is_mounted(name)) then
        away[#away + 1] = if name ~= "" then name else Talks.AT end
      end
    end
  end)
  return away
end

--- Returns the name of the computer that has the conversation `id`, or nothing.
function Talks.find(id: string): Talks.Everywhere<string>
  local found: mut {string} = {}
  local away = each_name(function(name: string): (boolean) | (nil, Failure)
    local there, why = Fs.stat(Talks.there(name) .. "/" .. id .. "/ctl")
    if there == nil then
      if Talks.none(why) then return true end
      return nil, why
    end
    found[#found + 1] = name
    return false
  end)
  return { found = found, away = away }
end

--- Returns the newest `most` conversations of this machine and of each other computer.
function Talks.all(most: integer): Talks.Everywhere<Talks.Place>
  local out: mut {Talks.Place} = {}
  local away = each_name(function(name: string): (boolean) | (nil, Failure)
    local rows, count = Talks.list(Talks.there(name), most)
    if rows == nil then
      if name ~= "" and Talks.none(count) then return true end
      return nil, count
    end
    out[#out + 1] = { name = name, rows = rows, count = count }
    return true
  end)
  return { found = out, away = away }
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
