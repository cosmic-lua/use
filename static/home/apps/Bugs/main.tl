--- Shows the faults and ideas that you or an agent recorded, and follows them. It also records and changes them, in a tag, a script or for an agent:
---
---     Bugs                     shows them in this window
---     Bugs list [--all]        prints them, with --all also the closed ones
---     Bugs add WORDS           records one about the window where you run this line, with the words selected there. Prints its id
---     Bugs attach ID [FILE]    attaches a file, or without FILE the image that you copied
---     Bugs answer ID WORDS     adds a text
---     Bugs close ID [WORDS]    closes one, with a last text
---     Bugs open ID             opens it again
---
--- Put WORDS in double quotes if they have an apostrophe, and write `\` before each `$`, `"` and backquote in them.
---
--- `add` also attaches what `Info` prints, as `info.md`. Everything is in files at /mnt/bugs, whose `README` tells how to point at other files, and how
--- another machine records there.

local Bugs = require("lib.bugs")
local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Comments = require("lib.comments")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Own = require("lib.own")
local Pins = require("lib.pins")
local Poll = require("cosmic.poll")
local Proc = require("cosmic.proc")
local Pulls = require("lib.pulls")
local Quote = require("lib.quote")
local Shape = require("cosmic.shape")
local Snarf = require("lib.snarf")
local Stream = require("cosmic.stream")
local String = require("cosmic.string")
local sys = require("cosmic.sys")
local Win = require("lib.win")

local own <const> = Win.own
--- Whether all programs of this page use the bugs of another machine. What has no name there is of the person at that machine.
local AWAY <const> = Own.mounts(Bugs.AT)
local BUG <const> = Shape.record_of("lib.bugs.Bug")

local function fails(why: Failure | string): never
  local _, _ = Fs.stderr:write("Bugs: " .. tostring(why) .. "\n")
  Proc.exit(1)
end

--- Waits until the service answers, for at most 10 seconds. It starts after the windows, or is on another machine.
local function ready()
  local ends <const> = Clock.monotonic_ns() + Clock.seconds(10)
  while true do
    local there, why = Fs.stat(Bugs.AT .. "/index")
    if there ~= nil then return end
    if Clock.monotonic_ns() > ends or Clock.sleep(Clock.ms(50)) == nil then
      fails("the service at " .. Bugs.AT .. " does not answer: " .. tostring(why))
    end
  end
end

--- Returns whether `id` can be the id of a bug.
local function is_id(id: string): boolean
  return id:find("^%l[%l%d]*$") ~= nil
end

--- Returns the bugs in the file `name`, the newest first.
local function read(name: string): ({Bugs.Bug}) | (nil, Failure)
  local text, why = Fs.read(Bugs.AT .. "/" .. name)
  if text == nil then return nil, why end
  local out: mut {Bugs.Bug} = {}
  for line in text:gmatch("[^\n]+") do
    local bug = assert(BUG:decode_into(line))
    -- Another machine can send any text as an id, and the buttons of this window have it.
    if is_id(bug.id) then table.insert(out, 1, bug) end
  end
  return out
end

--- Returns the folder of the bug `id`.
local function folder_of(id: string?): string
  if id == nil or not is_id(id) or Fs.stat(Bugs.AT .. "/" .. id .. "/bug") == nil then
    fails("there is no bug " .. (id or "") .. ". `Bugs list --all` prints their ids")
  end
  return Bugs.AT .. "/" .. id
end

--- Writes `text` to the file `path` of a bug.
local function put(path: string, text: string)
  local ok, why = Fs.append(path, text)
  if ok == nil then fails(why) end
end

--- Adds `words` to the bug in `folder`.
local function say(folder: string, words: string)
  if String.trim(words) == "" then return end
  local by = Comments.author()
  put(folder .. (if by ~= nil then "/as/" .. by else "/said" end), words)
end

--- Returns the address of a text, such as `/machine/plan.md:3`.
local function address(one: Bugs.About): string
  local line = if one.on ~= nil then one.on!.line else nil end
  return one.path .. (if line ~= nil then ":" .. tostring(line) else "" end)
end

--- Returns the place that the person selected in the window `id`, or nil if nothing is selected.
local function selected(id: string): Quote.Point?
  local words, _ = Win.read(id .. "/rdsel")
  if words == nil or String.trim(words) == "" then return nil end
  -- The same words can be at several places, and the address tells which one it is. It is given back as it was, because all programs share it.
  local before, _ = Win.read(id .. "/addr")
  local asked, _ = Win.write(id .. "/ctl", "addr=dot\n")
  if asked == nil then return nil end
  local now, _ = Win.read(id .. "/addr")
  if before ~= nil then local _, _ = Win.write(id .. "/addr", String.trim(before)) end
  local body, _ = Win.read(id .. "/body")
  local from, past = (now or ""):match("^#(%d+),#(%d+)")
  if body == nil or from == nil or past == nil then return nil end
  local first, last = utf8.offset(body, math.tointeger(tonumber(from))! + 1), utf8.offset(body, math.tointeger(tonumber(past))! + 1)
  if first == nil or last == nil then return nil end
  return Quote.at(body, first - 1, last)
end

--- Records `words`, about the window of this line if there is one, and prints the id.
local function add(words: string)
  local from = Win.from()
  local path = Comments.path(from)
  local about: mut {Bugs.Ref} = {}
  if path ~= nil then
    local on = selected(from)
    about[1] = { path = path, on = if on ~= nil then { offset = on.offset, line = on.line, quote = on.quote, before = on.before, after = on.after } else nil end }
  end
  local draft: Bugs.Draft = { text = words, by = Comments.author(), about = Json.array(about) }
  local fd, why, errno = sys.open(Bugs.AT .. "/new", sys.O_RDWR)
  if fd == nil then fails(Failure.of_errno(errno, why)) end
  local sent, unsent, code = sys.write(fd, assert(Json.encode_any(draft)))
  if sent == nil then fails(Failure.of_errno(code, unsent)) end
  local answer, refused, reason = sys.read(fd, 64)
  if answer == nil then fails(Failure.of_errno(reason, refused)) end
  local _, _ = sys.close(fd)
  local id = String.trim(answer)
  assert(Fs.stdout:write(id .. "\n"))
  local ran, unrun = Child.run({ assert(Proc.executable()), Own.app("Info") }, { cwd = Own.CAME, stdout = "capture", stderr = "capture", timeout_ns = Clock.seconds(30) })
  if ran == nil then fails(unrun) end
  if Child.shell_status(ran) ~= 0 then
    fails("the bug is recorded, but without info.md: " .. (ran.stderr or ""))
  end
  -- Its last words are about its own window.
  put(Bugs.AT .. "/" .. id .. "/files/info.md", ((ran.stdout or ""):gsub("\nNothing of this was sent%..*$", "")))
end

--- Attaches `file` to the bug in `folder`, or the image on the clipboard.
local function attach(folder: string, file?: string)
  local data, why = Fs.read(file or (Snarf.AT .. "/image/png"))
  if data == nil then fails(why) end
  local name = if file ~= nil then Fs.basename(file) else "image.png" end
  local count = 1
  local there, unread = Fs.list(folder .. "/files")
  if there == nil then fails(unread) end
  while file == nil and table.concat(there, "\n"):find(name, 1, true) ~= nil do
    count = count + 1
    name = "image-" .. tostring(count) .. ".png"
  end
  local ok, unwritten = Fs.write(folder .. "/files/" .. name, data)
  if ok == nil then fails(unwritten) end
end

--- Returns the bugs as text.
local function listed(all: {Bugs.Bug}): string
  local out: mut {string} = {}
  for i, bug in ipairs(all) do
    local rows: mut {string} = { bug.id .. (if bug.state == "closed" then " (closed)" else "" end) }
    for _, one in ipairs(bug.about) do
      local quote = if one.on ~= nil then one.on!.quote else nil end
      rows[#rows + 1] = "  about " .. address(one) .. (if quote ~= nil then " on " .. assert(Json.encode(quote)) else "" end)
    end
    for _, one in ipairs(bug.files) do
      rows[#rows + 1] = "  file " .. Bugs.AT .. "/" .. bug.id .. "/files/" .. one.name
    end
    for _, said in ipairs(bug.said) do
      rows[#rows + 1] = "  " .. (said.by or "the person") .. ", " .. said.at .. ": " .. said.text:gsub("\n", "\n  ")
    end
    out[i] = table.concat(rows, "\n") .. "\n"
  end
  return table.concat(out, "\n")
end

--- Returns `text` as words in a line of Markdown, in which no sign has a meaning.
local function plain(text: string): string
  return (text:gsub("%c", " "):gsub("[\\`*_~%[%]<>|&!]", "\\%0"))
end

--- Returns `text` as code in a line of Markdown, where an address is no link.
local function code(text: string): string
  local fence = "`"
  for marks in text:gmatch("`+") do
    if #marks >= #fence then fence = marks .. "`" end
  end
  local space = if fence == "`" then "" else " " end
  return fence .. space .. text:gsub("%c", " ") .. space .. fence
end

--- Returns a link to the file `path`, which shows as `name`.
local function link(name: string, path: string): string
  return "[" .. plain(name) .. "](<" .. path:gsub("[%c%%<>|\\&#]", function(sign: string): string
    return ("%%%02X"):format(sign:byte()!)
  end) .. ">)"
end

--- Returns the text of the window. With `all`, it has the closed bugs too.
local function page(open: {Bugs.Bug}, closed: {Bugs.Bug}, all: boolean): string
  local out: mut {string} = { String.counted(#open, "open bug") .. "." .. (if #closed == 0 then "" elseif all then " [Hide the closed ones](<!closed>)" else " [Show " .. tostring(#closed) .. " closed](<!closed>)" end) .. "\n" }
  if #open + #closed == 0 then
    out[#out + 1] = "To record one, select the words that it is about and type `Bugs add` and what is wrong in the tag of that window.\n"
  end
  local shown: mut {Bugs.Bug} = { table.unpack(open) }
  if all then
    for _, bug in ipairs(closed) do
      shown[#shown + 1] = bug
    end
  end
  for _, bug in ipairs(shown) do
    local id = bug.id
    out[#out + 1] = "---\n\n`" .. id .. "` " .. (if bug.state == "closed" then "[Open again](<!open " .. id .. ">)" else "[Close](<!close " .. id .. ">) [Attach the copied image](<!attach " .. id .. ">)" end) .. "\n"
    for _, one in ipairs(bug.about) do
      local words = if one.on ~= nil then one.on!.quote else nil end
      -- A path of another machine can be another file here.
      out[#out + 1] = (if AWAY or one.from ~= nil then code(address(one)) .. (if one.from ~= nil then " of " .. plain(one.from!) else "" end) else link(address(one), address(one)) end) .. "\n" .. (if words ~= nil then "\n" .. Pulls.said(words, "> ") else "" end)
    end
    for _, said in ipairs(bug.said) do
      out[#out + 1] = "**" .. plain(said.by or (if AWAY then "the person there" else "you" end)) .. "** " .. plain(said.at) .. "\n\n" .. Pulls.said(said.text, "> ")
    end
    for _, one in ipairs(bug.files) do
      local path = Bugs.AT .. "/" .. id .. "/files/" .. one.name
      local picture = one.name:lower():find("%.%a+$") ~= nil and (" .png .jpg .jpeg .gif .webp .svg "):find(" " .. one.name:lower():match("%.%a+$")! .. " ", 1, true) ~= nil
      out[#out + 1] = (if picture then "!" else "" end) .. link(one.name, path) .. "\n"
    end
  end
  return table.concat(out, "\n")
end

--- Shows the bugs, and follows them until the window closes.
local function show()
  local all, written = false, ""
  local function draw()
    local open, unread = read("index")
    local closed, unlisted = read("archive/index")
    -- Another machine can go away. Its bugs are read again once its service answers.
    if open == nil or closed == nil then
      local _, _ = Win.add(own .. "/errors", "Bugs: " .. tostring(unread or unlisted) .. "\n")
      return
    end
    local text = page(open, closed, all)
    if text == written then return end
    written = text
    assert(Win.write(own .. "/body", text))
  end
  Poll.spawn(function()
    repeat
      -- `event` is open before the bugs are read, so no change is missed.
      local events, _ = Stream.open(Bugs.AT .. "/event")
      if events ~= nil then
        draw()
        for _ in Stream.lines(events):each() do
          draw()
        end
        local _, _ = events:close()
      end
    until Clock.sleep(Clock.ms(500)) == nil
  end)
  local presses = Win.events()
  Win.resumes()
  Win.does(own, "view\ntop\n")
  for event in presses do
    if event["kind"] ~= "press" then continue end
    local word, id = (Json.string_of(event["text"]) or ""):match("^(%a+) ?(.*)$")
    if word == "closed" then
      all = not all
      draw()
    elseif id == nil or not is_id(id) then
      -- A press can have any words, also those that the person writes in the tag.
      continue
    elseif word == "close" or word == "open" then
      -- The bug can be gone, or the other machine. That must not end this window.
      local ok, why = Fs.append(Bugs.AT .. "/" .. id .. "/ctl", "state " .. (if word == "close" then "closed" else "open" end) .. "\n")
      if ok == nil then
        local _, _ = Win.add(own .. "/errors", "Bugs: " .. tostring(why) .. "\n")
      end
    elseif word == "attach" then
      -- An empty clipboard must not end this window.
      local _, _ = Win.run("Bugs attach " .. id)
    end
  end
end

local verb, id, words = arg[1], arg[2], table.concat(arg, " ", 3)
ready()
if verb == nil then
  Poll.run(show)
elseif verb == "list" and (id == nil or id == "--all") and #arg <= 2 then
  local open, unread = read("index")
  if open == nil then fails(unread) end
  local all: mut {Bugs.Bug} = { table.unpack(open) }
  if id ~= nil then
    local closed, unlisted = read("archive/index")
    if closed == nil then fails(unlisted) end
    for _, one in ipairs(closed) do
      all[#all + 1] = one
    end
  end
  assert(Fs.stdout:write(listed(all)))
elseif verb == "add" and id ~= nil then
  add(table.concat(arg, " ", 2))
elseif verb == "attach" and (#arg == 2 or #arg == 3) then
  attach(folder_of(id), arg[3])
elseif verb == "answer" and #arg >= 3 then
  say(folder_of(id), words)
elseif (verb == "close" or verb == "open") and id ~= nil then
  local folder = folder_of(id)
  say(folder, words)
  put(folder .. "/ctl", "state " .. (if verb == "close" then "closed" else "open" end) .. "\n")
else
  fails("write one of these lines: Bugs, Bugs list [--all], Bugs add WORDS, Bugs attach ID [FILE], Bugs answer ID WORDS, Bugs close ID [WORDS], Bugs open ID")
end
