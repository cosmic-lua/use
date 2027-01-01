--- Shows pull requests of GitHub in this window, and follows them:
---
---     Pulls                     the open ones of all repositories that you gave the GitHub app
---     Pulls cosmic-lua/use      those of one repository
---     Pulls cosmic-lua/use#266  one of them. Its address at GitHub works too
---     Pulls 7285                one of cosmic-lua/cosmic, or of the repository of the folder in /mnt/github where you are
---
--- The window of one has a field: `Send` adds your text as a comment. A line that you type after the bar of its tag is a comment too. In
--- its tag are `Ready`, `Draft`, `Merge`, `Close`, `Reopen` and `Rerun` (the failed jobs), as far as they can be done now.
---
--- All of this is in the files of /mnt/github, for a program and an agent: /mnt/github/README.

local Clock = require("cosmic.clock")
local Defer = require("cosmic.defer")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Poll = require("cosmic.poll")
local Proc = require("cosmic.proc")
local Pulls = require("lib.pulls")
local Service = require("cosmic.service")
local Stream = require("cosmic.stream")
local String = require("cosmic.string")
local sys = require("cosmic.sys")
local Win = require("lib.win")

local own <const> = Win.own

local function fails(why: Failure | string): never
  local _, _ = Fs.stderr:write("Pulls: " .. tostring(why) .. "\n")
  Proc.exit(1)
end

local words <const> = table.concat(arg, " ")
if words == "--help" or words == "help" then
  for text in assert(Fs.read(arg[0]!)):gmatch("[^\n]+") do
    local help = text:match("^%-%-%- ?(.*)$")
    if help == nil then break end
    print(help)
  end
  return
end
local found = Pulls.place(words, assert(sys.getcwd()))
if found == nil then
  fails(words .. " names no pull request. Write one such as cosmic-lua/use#266, a repository such as cosmic-lua/use, or nothing for all")
end
local place <const>: Pulls.Place = found!
local folder <const>, name <const> = Pulls.folder(place), Pulls.name(place)
if own == "" then
  fails("there is no window here: cat " .. folder .. (if place.number ~= nil then "/body.md" else "/index" end))
end

-- If a window shows this already, go there. If its program has ended, this window takes its place.
for _, one in ipairs(assert(Win.all())) do
  if one.id == own or one.name ~= name then continue end
  if one.runs then
    assert(Win.act(one.id, "show"))
    return
  end
  assert(Win.write(one.id .. "/ctl", "delete"))
end

--- Waits for the service, which starts after the windows.
local function ready()
  local ends = Clock.monotonic_ns() + Clock.seconds(5)
  local socket = Service.socket("github")
  -- The socket is there a moment before the service answers.
  while socket ~= nil and (Fs.stat(socket) == nil or Fs.stat(Pulls.AT .. "/README") == nil) and Clock.monotonic_ns() < ends do
    if Clock.sleep(Clock.ms(50)) == nil then return end
  end
end

Poll.run(function()
  local events = Win.events()
  Win.does(own, "name " .. name .. "\nfolder " .. folder .. "\nview")
  if place.number ~= nil then assert(Win.write(own .. "/consctl", "fieldon")) end

  --- What the window shows, the words in its tag, why the last action failed, and the comments that GitHub did not take.
  local shown, offered, note = "", "", ""
  local unsent: mut {string} = {}
  local function show(text: string)
    local now = note .. table.concat(unsent) .. text
    if now == shown then return end
    shown = now
    -- A write to `body` would be a comment.
    assert(Win.write(own .. "/addr", ","))
    assert(Win.write(own .. "/data", now))
  end
  --- Shows why the files cannot be read, and what can help.
  local function refused(why: Failure)
    show("**" .. Pulls.plain(why.message) .. "**\n\n[Sign in to GitHub](<!sign in>) [Try again](<!again>)" .. (if place.number ~= nil then " [At GitHub](<https://github.com/" .. place.repo! .. "/pull/" .. place.number! .. ">)" else "" end) .. "\n")
  end
  -- One at a time, or an older text could come last.
  local turn = Poll.lock("the window is drawn already")
  local function draw()
    if turn:acquire() == nil then return end
    local _ <close> = Defer.new(function() turn:release() end)
    if place.number == nil then
      local text, why = Pulls.list(place)
      if text == nil then return refused(why) end
      return show(text)
    end
    local text, able = Pulls.one(place)
    if text == nil then return refused(able) end
    show(text)
    local tag = table.concat(able, " ")
    if tag ~= offered then
      offered = tag
      Win.does(own, "tag " .. name .. " Del Send " .. tag)
    end
  end
  -- Many events can come in a row.
  local due = false
  local function soon()
    if due then return end
    due = true
    Poll.spawn(function()
      assert(Clock.sleep(Clock.ms(50)))
      due = false
      draw()
    end)
  end
  --- Does `work` at GitHub, and shows the result. `ended` takes why it failed, or nil.
  local function does(doing: string, work: function(): (true) | (nil, Failure), ended: function(why?: string))
    Poll.spawn(function()
      assert(Win.write(own .. "/status", doing))
      local ok, why = work()
      ended(if ok == nil then Pulls.plain(why.message) else nil end)
      draw()
      assert(Win.write(own .. "/status", ""))
    end)
  end

  show("Asking GitHub...\n")
  ready()
  local stirred = Poll.notifier()
  Poll.spawn(function()
    while true do
      -- `event` first: it then tells of all that changes after the text was read.
      local file, _ = Stream.open(folder .. "/event")
      draw()
      if file ~= nil then
        for _ in Stream.lines(file):each() do
          soon()
        end
        local _, _ = file:close()
      end
      -- If GitHub refuses, ask again after a minute, or when the person wants it. If the service is away, it comes back soon.
      local _, ended = stirred:wait(if Fs.stat(Pulls.AT .. "/README") ~= nil then Clock.seconds(60) else Clock.seconds(1) end)
      if ended ~= nil and ended.kind == "cancelled" then return end
    end
  end)
  if place.number ~= nil then
    Poll.spawn(function()
      for text in Win.texts() do
        local _, _, rest = Win.sender(text)
        local comment = String.trim(rest or text)
        if comment ~= "" then
          does("sends", function(): (true) | (nil, Failure)
            return Fs.append(folder .. "/said", comment)
          end, function(why?: string)
            -- The field is empty already, so the words stay here until the person sends them again.
            local quote = "**\n\n" .. Pulls.block("text", comment) .. "\n"
            for i = #unsent, 1, -1 do
              if String.ends_with(unsent[i]!, quote) then table.remove(unsent, i) end
            end
            if why ~= nil then table.insert(unsent, "**Not sent: " .. why .. quote) end
          end)
        end
      end
    end)
  end
  for event in events do
    if event["kind"] ~= "press" then continue end
    local word = Json.string_of(event["text"]) or ""
    local line, other = Pulls.line(word), word:match("^show (%S+)$")
    if line ~= nil and place.number ~= nil then
      does(word, function(): (true) | (nil, Failure)
        return Fs.write(folder .. "/ctl", line .. "\n")
      end, function(why?: string)
        note = if why ~= nil then "**" .. word .. ": " .. why .. "**\n\n" else "" end
      end)
    elseif other ~= nil then
      assert(Win.start("Pulls " .. other, own))
    elseif word == "sign in" then
      assert(Win.start("GitHub", own))
    elseif word == "again" then
      stirred:notify_all()
      Poll.spawn(draw)
    end
  end
end)
