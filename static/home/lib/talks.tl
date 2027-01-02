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
local String = require("cosmic.string")
local sys = require("cosmic.sys")
local Win = require("lib.win")

local record Talks
  --- A conversation in a list, and the first words that the person said there.
  record Row
    id: string
    model: string
    state: string
    --- When it began, as `2027-01-01T18:19`, or "".
    at: string
    words: string
  end
  --- The folder of the conversations. A program with one of the computer changes it to [`Talks.COMPUTER`].
  mut AT: string
  --- The folder with the conversations of the person's computer, where Claude Code is, if it serves them as `agent`.
  COMPUTER: string
  --- What the programs of an agent have from the window that shows its conversation.
  record Place
    --- The id of the window, or "" if none shows the conversation now.
    window: string
    --- The folder of the window, or that of the last one.
    folder: string
    --- What the shell of the window has bound, as in its variable BINDS (lib/apps.tl).
    binds: string
  end
  --- The companies that have models with an API, and the names of their products.
  COMPANIES: {string: string}
end

Talks.AT, Talks.COMPUTER = "/mnt/agent", "/n/agent"
Talks.COMPANIES = { anthropic = "Anthropic", gemini = "Google", openai = "OpenAI", openrouter = "OpenRouter" }

--- Before the name of a model of OpenRouter, which has a slash as the models of Claude Code do.
local ROUTED <const> = "openrouter/"

--- Returns who has the conversations: "" for this machine, the computer that serves them if a line of the script `namespace` or the shell mounts them from
--- it, or "your computer" for [`Talks.COMPUTER`].
function Talks.far(): string
  if Talks.AT == Talks.COMPUTER then return "your computer" end
  return ((Own.mounted(Talks.AT) or ""):gsub("^%l+://", ""):gsub(":%d+$", ""))
end

--- Waits until /mnt/agent answers, for at most 20 seconds. Its program starts with the page, beside that of the windows. Does not wait for another machine.
function Talks.wait()
  if Talks.far() ~= "" then return end
  local ends <const> = Clock.monotonic_ns() + Clock.seconds(20)
  while not Talks.answers() and Clock.monotonic_ns() < ends do
    if Clock.sleep(Clock.ms(50)) == nil then return end
  end
end

--- Returns whether the conversations answer, or those at `at`.
function Talks.answers(at?: string): boolean
  return Fs.stat((at or Talks.AT) .. "/clone") ~= nil
end

--- Returns whether `word` can be the id of a conversation. Each id has a digit, and an open of `clone` begins a conversation.
function Talks.is_id(word: string): boolean
  return word:find("^%w*%d%w*$") ~= nil
end

--- Returns whether the conversations answer and have none with that id. If another computer has them and does not answer, it can have it.
function Talks.lacks(id: string): boolean
  local _, why = Fs.stat(Talks.AT .. "/" .. id .. "/ctl")
  return why ~= nil and why.errno == sys.ENOENT and Talks.answers()
end

--- Returns the settings of the conversation `id` of this program's folder or of `at`, or nil if there is no such conversation.
function Talks.settings(id: string, at?: string): {string: string}?
  if not Talks.is_id(id) then return nil end
  local ctl, _ = Fs.read((at or Talks.AT) .. "/" .. id .. "/ctl")
  if ctl == nil then return nil end
  local out: mut {string: string} = {}
  for name, value in ctl:gmatch("(%l+) ([^\n]*)") do
    out[name] = value
  end
  return out
end

--- Says that the programs of the agent of the conversation `id` belong to the window of `place`, once no answer is to come. If that is so now, this
--- waits until the program that ran those of another window has gone.
function Talks.belongs(id: string, place: Talks.Place): (true) | (nil, Failure)
  local path = Talks.AT .. "/" .. id .. "/files/window"
  local text = assert(Json.encode({ window = place.window, folder = place.folder, binds = place.binds })) .. "\n"
  if Fs.read(path) == text then return true end
  local ok, why = Fs.write(path, text)
  if ok == nil then return nil, why end
  for _ = 1, 50 do
    local said, _ = Fs.read(Talks.AT .. "/" .. id .. "/status")
    local status, _ = Json.decode_object(said or "")
    if status == nil or status["loop"] ~= true or status["state"] ~= "idle" or Clock.sleep(Clock.ms(20)) == nil then
      break
    end
  end
  return true
end

--- Returns where the programs of the agent of the conversation `id` belong: what [`Talks.belongs`] said last, without a window that has closed or whose
--- program has ended. The folder can be one that only the binds make.
function Talks.place(id: string): Talks.Place
  local text, _ = Fs.read(Talks.AT .. "/" .. id .. "/files/window")
  local read, _ = Json.decode_object(text or "")
  local its = read or {}
  local function word(name: string): string return Json.string_of(its[name]) or "" end
  local window, folder = word("window"), word("folder")
  local ctl, _ = Win.read(window .. "/ctl")
  local row, _ = Json.decode_object(ctl or "")
  return { window = if window ~= "" and row ~= nil and row["runs"] == true then window else "" end, folder = if folder ~= "" then folder else Own.HOME end, binds = word("binds") }
end

--- Returns the newest `most` conversations of the folder `at`, the newest first, and how many there are.
function Talks.list(at: string, most: integer): ({Talks.Row}, integer) | (nil, Failure)
  local index, why = Fs.read(at .. "/index")
  if index == nil then return nil, why end
  local lines: mut {string} = {}
  for line in String.lines(index) do
    if line ~= "" then lines[#lines + 1] = line end
  end
  local out: mut {Talks.Row} = {}
  for i = #lines, math.max(#lines - most + 1, 1), -1 do
    local one, unread = Json.decode_object(lines[i]!)
    if one == nil then return nil, unread end
    local function its(name: string): string return Json.string_of(one[name]) or "" end
    out[#out + 1] = { id = its("id"), model = its("model"), state = its("state"), at = its("began"):match("^%d+%-%d+%-%d+T%d+:%d+") or "", words = its("text") }
  end
  return out, #lines
end

--- Returns an item of a Markdown list for a conversation, with its first words as a button that sends its id after `before`.
function Talks.item(row: Talks.Row, before: string): string
  -- Only words, so that nothing in them is Markdown.
  local words = String.trim((row.words:gsub("[^%w\128-\255.,:;?/' -]+", " "):gsub("%s+", " ")))
  if utf8.len(words) == nil then words = "" end
  local ends = utf8.offset(words, 61)
  if ends ~= nil and ends <= #words then words = words:sub(1, ends - 1) .. "…" end
  return "- [" .. (if words ~= "" then words else row.id end) .. "](<!" .. before .. row.id .. ">) " .. row.model .. (if row.at ~= "" then ", " .. row.at:gsub("T", " ") .. " UTC" else "" end) .. (if row.state ~= "idle" then ", **" .. row.state .. "**" else "" end)
end

--- Returns the setting `model` for what a person calls a model, such as `opus`, `maker/name` of OpenRouter or `claude/opus`. Returns nil if nothing has that name.
function Talks.model(name: string): string?
  if name:match("^[^/]+") == "claude" or String.starts_with(name, ROUTED) then return name end
  local company = Choice.provider(name)
  if company == nil then return nil end
  return if company == "openrouter" then ROUTED .. name else name end
end

--- Returns the company whose API answers for the setting `model`, or nil if Claude Code does.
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
