--- Shows all conversations with agents in a window, the newest first, and follows them. Press one to show it.
---
---     Agents         shows them in this window
---     Agents list    prints them: the id, the model, the state and the first words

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
    local rows, count = Talks.list(MOST)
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

--- Returns the text of the window.
local function page(): string
  local out: mut {string} = { "[New agent](<!new>)\n" }
  local rows, count = Talks.list(MOST)
  if rows == nil and Talks.alone() then
    out[#out + 1] = "The agent service at " .. Talks.AT .. " has no list of its conversations."
  elseif rows == nil then
    out[#out + 1] = "**" .. Talks.AT .. "** does not answer now."
  elseif #rows == 0 then
    out[#out + 1] = "There are no conversations yet."
  else
    for _, row in ipairs(rows) do
      out[#out + 1] = Talks.item(row)
    end
    if count > #rows then
      out[#out + 1] = "\nThese are the newest " .. tostring(#rows) .. " of " .. tostring(count) .. "."
    end
  end
  return table.concat(out, "\n") .. "\n"
end

--- Shows the list, and follows it until the window closes.
local function show()
  local presses = Win.events()
  Win.resumes()
  Poll.spawn(function()
    Talks.wait()
    local written = ""
    repeat
      -- A computer that is gone without a word never answers.
      local text = "**" .. Talks.AT .. "** does not answer now.\n"
      local asks = Poll.spawn(function() text = page() end)
      local _, _ = asks:join(Clock.seconds(10))
      asks:cancel()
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
    elseif Talks.is_id(text) then
      local there: string? = nil
      for _, one in ipairs(assert(Win.all())) do
        -- The first line of its window names the conversation.
        local body = if one.runs then Win.read(one.id .. "/body") else nil end
        if body ~= nil and there == nil and (body:match("^[^\n]*") or ""):find(Talks.AT .. "/" .. text, 1, true) ~= nil then
          there = one.id
        end
      end
      if there ~= nil then
        assert(Win.act(there, "show"))
      else
        assert(Win.start("Agent " .. text, own))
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
