--- Shows all conversations with agents in a window, the newest first, and follows them. Press one to show it.
---
---     Agents         shows them in this window, and those of the person's computer
---     Agents list    prints those of this page: the id, the model, the state and the first words

local Clock = require("cosmic.clock")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Poll = require("cosmic.poll")
local Proc = require("cosmic.proc")
local String = require("cosmic.string")
local Talks = require("lib.talks")
local Win = require("lib.win")

local own <const> = Win.own
--- How many conversations are in the list.
local MOST <const> = 50

local function fails(why: string): never
  local _, _ = Fs.stderr:write("Agents: " .. why .. "\n")
  Proc.exit(1)
end

--- Prints the list.
local function print_all()
  Talks.wait()
  -- A computer that is gone without a word never answers.
  local trouble = Talks.AT .. " does not answer"
  local asks = Poll.spawn(function()
    local rows, count = Talks.list(Talks.AT, MOST)
    if rows == nil then
      trouble = tostring(count)
      return
    end
    trouble = ""
    for _, row in ipairs(rows) do
      print(table.concat({ row.id, row.model, row.state, String.trim((row.words:gsub("%s+", " "))) }, "\t"))
    end
    if count > #rows then
      local _, _ = Fs.stderr:write("Agents: there are " .. tostring(count) .. ", and these are the newest " .. tostring(#rows) .. "\n")
    end
  end)
  local _, _ = asks:join(Clock.seconds(10))
  asks:cancel()
  if trouble ~= "" then fails(trouble) end
end

--- What the button of a conversation of the person's computer sends before its id.
local COMPUTERS <const> = "computer "

--- Returns the list of the conversations at `at`, whose buttons send `before` and the id.
local function listed(at: string, before: string): string
  local out: mut {string} = {}
  local rows, count = Talks.list(at, MOST)
  if rows == nil then
    out[#out + 1] = "**" .. at .. "** does not answer now."
  elseif #rows == 0 then
    out[#out + 1] = "There are no conversations yet."
  else
    for _, row in ipairs(rows) do
      out[#out + 1] = Talks.item(row, before)
    end
    if count > #rows then
      out[#out + 1] = "\nThese are the newest " .. tostring(#rows) .. " of " .. tostring(count) .. "."
    end
  end
  return table.concat(out, "\n") .. "\n"
end

--- Calls `does`, and returns its text, or `other` if that takes 10 seconds. A computer that is gone without a word never answers.
local function within(does: function(): string, other: string): string
  local text = other
  local asks = Poll.spawn(function() text = does() end)
  local _, _ = asks:join(Clock.seconds(10))
  asks:cancel()
  return text
end

--- Shows the list, and follows it until the window closes.
local function show()
  local presses = Win.events()
  Win.resumes()
  Poll.spawn(function()
    Talks.wait()
    local written, computers = "", ""
    -- So that a silent computer does not hold the list of this page.
    if Talks.far() == "" then
      Poll.spawn(function()
        repeat
          computers = within(function(): string
            return if Talks.answers(Talks.COMPUTER) then "\n## your computer\n\n" .. listed(Talks.COMPUTER, COMPUTERS) else "" end
          end, "")
        until Clock.sleep(Clock.seconds(3)) == nil
      end)
    end
    repeat
      local text = "[New agent](<!new>)\n\n" .. within(function(): string
        return listed(Talks.AT, "")
      end, "**" .. Talks.AT .. "** does not answer now.\n") .. computers
      if text ~= written then assert(Win.write(own .. "/body", text)) end
      written = text
    until Clock.sleep(Clock.seconds(3)) == nil
  end)
  Win.does(own, "view\ntop\n")
  for event in presses do
    if event["kind"] ~= "press" then continue end
    local text = Json.string_of(event["text"]) or ""
    if text == "new" then
      assert(Win.start("Agent", own))
      continue
    end
    local id = if String.starts_with(text, COMPUTERS) then text:sub(#COMPUTERS + 1) else text end
    if Talks.is_id(id) then
      local at = if id ~= text then Talks.COMPUTER else Talks.AT end
      local there: string? = nil
      for _, one in ipairs(assert(Win.all())) do
        -- The first line of its window names the conversation.
        local body = if one.runs then Win.read(one.id .. "/body") else nil end
        if body ~= nil and there == nil and (body:match("^[^\n]*") or ""):find(at .. "/" .. id, 1, true) ~= nil then
          there = one.id
        end
      end
      if there ~= nil then
        assert(Win.act(there, "show"))
      else
        assert(Win.start((if id ~= text then "Claude " else "Agent " end) .. id, own))
      end
    end
  end
end

local verb = arg[1] or ""
if #arg > 1 or (verb ~= "" and verb ~= "list") then
  fails("write Agents or Agents list")
elseif verb == "list" or own == "" then
  Poll.run(print_all)
else
  Poll.run(show)
end
