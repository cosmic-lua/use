--- Shows all conversations with agents in a window, the newest first, and follows them: those of this machine, and those of each other computer that serves its
--- own at /n/NAME/mnt/agent (`cosmic agent serve agent`). Press one to show it.
---
---     Agents         shows them in this window
---     Agents list    prints them: the id, the computer or `-`, the model, the state and the first words
---
--- `Agent ID` shows one of them, wherever it is.

local Clock = require("cosmic.clock")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Poll = require("cosmic.poll")
local Proc = require("cosmic.proc")
local String = require("cosmic.string")
local Talks = require("lib.talks")
local Win = require("lib.win")

local own <const> = Win.own
--- How many conversations of each computer are in the list.
local MOST <const> = 50

local function fails(why: Failure | string): never
  local _, _ = Fs.stderr:write("Agents: " .. tostring(why) .. "\n")
  Proc.exit(1)
end

--- A conversation and the name of its computer.
local record One
  name: string
  row: Talks.Row
end

--- Returns the conversations of all `places`, the newest first.
local function merged(places: {Talks.Place}): {One}
  local out: mut {One} = {}
  for _, place in ipairs(places) do
    for _, row in ipairs(place.rows) do
      out[#out + 1] = { name = place.name, row = row }
    end
  end
  table.sort(out, function(a: One, b: One): boolean
    if a.row.at ~= b.row.at then return a.row.at > b.row.at end
    return a.row.id < b.row.id
  end)
  return out
end

--- Prints the list.
local function print_all()
  Talks.wait()
  local asked = Talks.all(MOST)
  local places, away = asked.found, asked.away
  for _, one in ipairs(merged(places)) do
    local words = String.trim((one.row.words:gsub("%s+", " ")))
    print(table.concat({ one.row.id, if one.name ~= "" then one.name else "-" end, one.row.model, one.row.state, words }, "\t"))
  end
  for _, place in ipairs(places) do
    if place.count > #place.rows then
      local _, _ = Fs.stderr:write("Agents: " .. (if place.name ~= "" then place.name else "this machine" end) .. " has " .. tostring(place.count) .. ", and these are the newest " .. tostring(#place.rows) .. "\n")
    end
  end
  for _, name in ipairs(away) do
    local _, _ = Fs.stderr:write("Agents: no answer from " .. name .. "\n")
  end
end

--- Returns the text of the window. `away` has the computers that do not answer.
local function page(places: {Talks.Place}, away: {string}): string
  local out: mut {string} = { "[New agent](<!new>)\n" }
  local all = merged(places)
  if #all == 0 then out[#out + 1] = "There are no conversations yet." end
  for _, one in ipairs(all) do
    out[#out + 1] = Talks.item(one.row, if one.name ~= "" then one.name .. " " .. one.row.id else one.row.id end, one.name)
  end
  for _, place in ipairs(places) do
    if place.count > #place.rows then
      out[#out + 1] = "\nThese are the newest " .. tostring(#place.rows) .. " of " .. tostring(place.count) .. (if place.name ~= "" then " at **" .. place.name .. "**" else " of this machine" end) .. "."
    end
  end
  for _, name in ipairs(away) do
    out[#out + 1] = "\n**" .. (if name ~= "" then name else Talks.AT end) .. "** does not answer now."
  end
  return table.concat(out, "\n") .. "\n"
end

--- Shows the list, and follows it until the window closes.
local function show()
  local written = ""
  local places: mut {string: Talks.Place} = {}
  -- What does not answer now.
  local away: mut {string: true} = {}
  local function draw()
    local now: mut {Talks.Place} = {}
    for _, place in pairs(places) do
      now[#now + 1] = place
    end
    table.sort(now, function(a: Talks.Place, b: Talks.Place): boolean return a.name < b.name end)
    local gone: mut {string} = {}
    for name in pairs(away) do
      gone[#gone + 1] = name
    end
    table.sort(gone)
    local text = page(now, gone)
    if text == written then return end
    written = text
    assert(Win.write(own .. "/body", text))
  end
  -- Each computer has a task of its own, so that one that never answers stops no other one.
  local follows: mut {string: true} = {}
  local function follow(name: string)
    if follows[name] ~= nil then return end
    follows[name] = true
    Poll.spawn(function()
      repeat
        -- A computer that is gone without a word never answers.
        local got, why: Talks.Place?, Failure? = nil, nil
        local asks = Poll.spawn(function()
          local rows, count = Talks.list(if name == "" then Talks.AT else Talks.there(name) end, MOST)
          if rows == nil then
            why = count
          else
            got = { name = name, rows = rows, count = count }
          end
        end)
        local _, _ = asks:join(Clock.seconds(10))
        asks:cancel()
        places[name], away[name] = nil, nil
        local place = got
        if place ~= nil then
          places[name] = place
        elseif not Talks.none(why) then
          away[name] = true
        end
        draw()
      until Clock.sleep(Clock.seconds(3)) == nil
    end)
  end
  local presses = Win.events()
  Win.resumes()
  Talks.wait()
  follow("")
  Poll.spawn(function()
    repeat
      for _, name in ipairs(Talks.names()) do
        follow(name)
      end
    until Clock.sleep(Clock.seconds(3)) == nil
  end)
  Win.does(own, "view\ntop\n")
  for event in presses do
    if event["kind"] ~= "press" then continue end
    local text = Json.string_of(event["text"]) or ""
    if text == "new" then
      assert(Win.start("Agent", own))
    elseif Talks.is_id(text:match("^[%w._-]+ (%w+)$") or text) then
      local name, id = text:match("^(%S+) (%w+)$")
      local talk = (if name ~= nil then Talks.there(name) else Talks.AT end) .. "/" .. (id or text)
      local there: string? = nil
      for _, one in ipairs(assert(Win.all())) do
        -- The first line of its window names the conversation.
        local body = if one.runs then Win.read(one.id .. "/body") else nil end
        if body ~= nil and there == nil and (body:match("^[^\n]*") or ""):find(talk, 1, true) ~= nil then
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
