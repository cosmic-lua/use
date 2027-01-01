--- Shows which hosts have a key of yours: run `Keys` in any tag. You can add a key and delete one. `Keys api.example.com` asks for
--- the key of that host. In the page, while this window is open, a request that needs a missing key waits, and the window asks you for that key.
---
--- The keys are outside of the machine. Programs have the files of the service that keeps them, and no file gives a key back:
---
---     cat /mnt/factotum/ctl      lists the keys
---     cat /mnt/factotum/README   tells how to add one and how to use one

local Clock = require("cosmic.clock")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Own = require("lib.own")
local Poll = require("cosmic.poll")
local String = require("cosmic.string")
local Win = require("lib.win")

local own = Win.own
--- The hosts whose key the page asks for, in turn. The field is for the first one.
local wanted: mut {string} = {}
--- What went wrong, or "".
local said = ""

local function draw()
  local out: mut {string} = { "# Keys\n\n" }
  if said ~= "" then out[#out + 1] = "**" .. said .. "**\n\n" end
  if wanted[1] ~= nil then
    out[#out + 1] = "Type the key for **" .. wanted[1]! .. "** in the field above, or click [No key](<!skip>).\n\n"
  end
  local hosts, why = Own.hosts()
  if hosts == nil then
    out[#out + 1] = "**The keys cannot be read:** " .. why.message .. "\n\n"
  elseif #hosts == 0 then
    out[#out + 1] = "There are no keys.\n\n"
  else
    for _, host in ipairs(hosts) do
      out[#out + 1] = "- " .. host .. " [Delete](<!delete " .. host .. ">)\n"
    end
    out[#out + 1] = "\n"
  end
  out[#out + 1] = "```form\nhost: \n```\n\n[Add a key](<!add>) [GitHub](<!GitHub>)\n\nA program sends `key:HOST` to that host in place of the key. It cannot read the key.\n"
  assert(Win.write(own .. "/body", table.concat(out)))
end

--- Has the page ask for the key of the first host that waits, or for none.
local function ask()
  local host = wanted[1]
  if host == nil then
    assert(Win.write(own .. "/ctl", "hidden"))
  else
    -- Each text can be a key.
    local done, why = Win.write(own .. "/ctl", "hidden " .. host .. " .* Type the key for " .. host .. " and press Enter")
    if done == nil then said = tostring(why) end
  end
end

--- Asks for the key of `host` after those that are asked for already.
local function wants(host: string)
  for _, one in ipairs(wanted) do
    if one == host then return end
  end
  wanted[#wanted + 1] = host
  if #wanted == 1 then ask() end
  draw()
end

--- Asks no more for the key of `host`.
local function done_with(host: string)
  for i, one in ipairs(wanted) do
    if one == host then
      table.remove(wanted, i)
      break
    end
  end
  ask()
  draw()
end

--- Asks for each key that a request waits for, until the window ends.
local function follow()
  while true do
    local file, _ = Fs.open_read(Own.FACTOTUM .. "/needkey")
    if file ~= nil then
      local held <close> = file
      while true do
        local part = held:read(4096)
        if part == nil or part == false then break end
        for line in part:gmatch("[^\n]+") do
          local one, _ = Json.decode_object(line)
          local host = if one == nil then nil else Json.string_of(one["host"]) end
          if host ~= nil and one ~= nil and Json.string_of(one["proto"]) == "header" then
            wants(host)
          elseif host ~= nil then
            said = "A program needs the sign-in to " .. host .. ": click GitHub"
            draw()
          end
        end
      end
    end
    -- The service starts again with the next page.
    if Clock.sleep(Clock.seconds(1)) == nil then return end
  end
end

local events = Win.events()
assert(Win.write(own .. "/ctl", "view"))
draw()
Poll.run(function()
  local following = Poll.spawn(follow)
  --- Refuses all that waits for a key: the service does that as the last reader of `needkey` closes it.
  local function refuses()
    following:kill()
    wanted = {}
    ask()
    draw()
    following = Poll.spawn(follow)
  end
  local given = String.trim(arg[1] or "")
  if given ~= "" then wants(given) end
  for event in events do
    local kind, text = event["kind"], Json.string_of(event["text"]) or ""
    said = ""
    if kind == "typed" or kind == "forgot" then
      done_with((text:gsub("^key:", "")))
    elseif kind == "press" and text == "add" then
      local values = Json.object_of(event["values"])
      local host = String.trim(if values ~= nil then Json.string_of(values["host"]) or "" else "" end):lower()
      if host:find("^[%w.:-]+$") ~= nil then
        wants(host)
      else
        said = "Write the name of a host, such as api.example.com"
        draw()
      end
    elseif kind == "press" and text == "skip" then
      refuses()
    elseif kind == "press" and text == "GitHub" then
      assert(Win.run("GitHub"))
    elseif kind == "press" and String.starts_with(text, "delete ") then
      local done, why = Win.write(own .. "/ctl", "forget " .. text:sub(8))
      if done == nil then
        said = tostring(why)
        draw()
      end
    end
  end
  following:kill()
end)
