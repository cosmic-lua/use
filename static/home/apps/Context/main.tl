--- Shows how full the context of an agent was after each of its answers, and what each answer used: `Context` in the tag of the agent, or `Context ID`
--- for a conversation of /mnt/agent. The numbers are from the log of the conversation (lib/told.tl).

local Fs = require("cosmic.fs")
local Proc = require("cosmic.proc")
local Table = require("lib.table")
local Talks = require("lib.talks")
local Told = require("lib.told")
local Win = require("lib.win")

--- How many answers the chart and the table have.
local MOST <const> = 40

local function refuses(why: string): never
  local _, _ = Fs.stderr:write(why .. "\n")
  Proc.exit(1)
end

--- Returns a number of tokens for a person, such as `82k`.
local function tokens(count: integer): string
  return if count >= 1000000 then ("%.1fM"):format(count / 1e6) elseif count >= 1000 then ("%.0fk"):format(count / 1e3) else tostring(count) end
end

local id = arg[1] or ""
if id == "" then
  -- The first line of an agent's window has the id.
  local body, _ = Win.read(Win.from() .. "/body")
  id = (body or ""):match("The conversation is /%S+/(%w+)%.") or ""
end
if id == "" then
  refuses("Context: this window has no agent. Write the id of a conversation after it. `cat /mnt/agent/index` has them")
end
if Talks.far() == "" and Talks.settings(id) == nil and Talks.settings(id, Talks.COMPUTER) ~= nil then
  Talks.AT = Talks.COMPUTER
end
local log, why = Fs.read(Talks.AT .. "/" .. id .. "/log")
if log == nil then refuses("Context: " .. tostring(why)) end
local told = Told.new()
for line in log:gmatch("[^\n]+") do
  told:take(line)
end
local all = told.spent
local last = all[#all]
if last == nil then
  print("There is no answer yet whose tokens are known.")
  Proc.exit(0)
end

local cost = 0.0
local about = false
for _, one in ipairs(all) do
  cost = cost + one.cost
end
local from = math.max(#all - MOST + 1, 1)
local bars: mut {string} = { "thousands of tokens in the context after each answer" }
local rows: mut {{string}} = {}
for i = from, #all do
  local one = all[i]!
  about = about or one.about
  bars[#bars + 1] = ("%d %.1f"):format(i, one.held / 1e3)
  rows[#rows + 1] = { tostring(i), (one.at:match("^[%d-]+T[%d:]+") or "") .. "Z", (if one.about then "~" else "" end) .. tokens(one.held), tokens(one.input), tokens(one.cached), tokens(one.output), ("$%.3f"):format(one.cost) }
end

local now = (if last!.about then "about " else "" end) .. tokens(last!.held) .. " tokens"
if last!.holds > 0 then
  now = ("%d%% full: "):format(math.min((last!.held * 100) // last!.holds, 100)) .. now .. " of " .. tokens(last!.holds)
end
print("The context of `" .. last!.model .. "` is " .. now .. ".\n")
print("```chart\n" .. table.concat(bars, "\n") .. "\n```\n")
print(Table.text({ "", "", "context", "new", "cached", "written", "cost" }, rows))
print(("\nAll answers together: $%.2f. This is the list price of the API. A subscription does not pay it."):format(cost))
if about then
  print("\n`~` is an estimate: the log has only the sum of all calls of the model in an answer, and this is their mean.")
end
