--- Shows the open comments in a window, the newest first, and follows them. For a script or an agent, prints and changes them:
---
---     Comments [WHERE]               shows the comments in this window
---     Comments list [--all] [WHERE]  prints them, with --all also the closed ones
---     Comments add NAME TEXT WORDS   makes a comment on TEXT, some words of the text NAME
---     Comments answer ID WORDS       adds an answer
---     Comments close ID [WORDS]      closes a comment, with a last answer
---     Comments open ID               opens it again
---
--- WHERE is a folder, with all files below it, or one text. Without it, these are the comments on all open windows. An ID is the name of a text and the
--- id of the comment, such as `plan.md#k3x9a7bq`, or only the id. In the tag of an agent, `Comments WHERE` gives the comments to that agent.

local Clock = require("cosmic.clock")
local Comments = require("lib.comments")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Pins = require("lib.pins")
local Poll = require("cosmic.poll")
local Proc = require("cosmic.proc")
local String = require("cosmic.string")
local sys = require("cosmic.sys")
local Win = require("lib.win")

local own <const> = Win.own
local folder <const> = assert(sys.getcwd())

local function fails(why: Failure | string): never
  local _, _ = Fs.stderr:write("Comments: " .. tostring(why) .. "\n")
  Proc.exit(1)
end
local function change(id: string, words: string, closed?: boolean)
  local ok, why = Comments.change(id, words, closed)
  if ok == nil then fails(why) end
end

--- Returns `text` as a quote of Markdown.
local function quote(text: string): string
  return "> " .. text:gsub("\n", "\n> ") .. "\n"
end

--- Returns a button.
local function button(name: string, line: string): string
  return "[" .. name .. "](<!" .. line .. ">)"
end

--- Returns the text of the window. With `all`, it has the closed comments too.
local function page(where: string, found: {Comments.Found}, all: boolean): string
  local open = 0
  for _, one in ipairs(found) do
    if not one.closed then open = open + 1 end
  end
  local closed = #found - open
  local on = if where == "" then "on the open windows" else "in " .. where end
  local out: mut {string} = { String.counted(open, "open comment") .. " " .. on .. "." .. (if closed == 0 then "" elseif all then " " .. button("Hide the closed ones", "closed") else " " .. button("Show " .. tostring(closed) .. " closed", "closed") end) .. "\n" }
  if where == "" then
    out[1] = out[1]! .. "\n`Comments ./` in a tag also shows those on the other files of its folder.\n"
  end
  for _, item in ipairs(found) do
    if item.closed and not all then continue end
    local address = item.name .. ":" .. item.lines
    local id = item.id
    -- The full path, because a name such as `~/plan.md` is not one in every link.
    out[#out + 1] = "---\n\n" .. (if item.link == "" then button(address, "answer " .. id) else "[" .. address .. "](<" .. item.link .. ":" .. item.lines .. item.fragment .. ">)" end) .. " " .. (if item.closed then button("Open again", "open " .. id) else button("Answer", "answer " .. id) .. " " .. button("Close", "close " .. id) end) .. (if item.old ~= nil then " [Old text](<" .. item.old! .. ">)" else "" end) .. "\n"
    out[#out + 1] = quote(item.words) .. (if item.deleted then "\nThese words are deleted.\n" else "" end)
    for _, said in ipairs(item.says) do
      out[#out + 1] = "**" .. (said.by or "you") .. "** " .. said.at .. "\n\n" .. quote(said.text)
    end
  end
  return table.concat(out, "\n")
end

--- Shows the comments, and follows them until the window closes.
local function show(where: string)
  local all, written = false, ""
  local due: integer? = nil
  local function draw()
    local found, why = Comments.find(where, folder, true)
    if found == nil then fails(why) end
    local text = page(where, found, all)
    if text == written then return end
    written = text
    assert(Win.write(own .. "/body", text))
  end
  -- Many events can come in a row.
  local function soon()
    if due ~= nil then return end
    due = Clock.monotonic_ns()
    Poll.spawn(function()
      assert(Clock.sleep(Clock.ms(50)))
      due = nil
      draw()
    end)
  end
  local events = Win.every()
  Poll.spawn(function()
    for event in events do
      local op = event["op"]
      -- With another text, the words of a comment can be at another place.
      if event["id"] ~= own and (op == "put" or op == "del" or op == "new") then soon() end
    end
  end)
  Poll.spawn(function() Pins.follow(soon) end)
  local presses = Win.events()
  Win.resumes()
  draw()
  Win.does(own, "view\ntop\n")
  for event in presses do
    if event["kind"] ~= "press" then continue end
    local word, id = (Json.string_of(event["text"]) or ""):match("^(%a+) ?(.*)$")
    if word == "closed" then
      all = not all
    elseif word == "answer" then
      change(id!, "")
    elseif word == "close" or word == "open" then
      change(id!, "", word == "close")
    else
      continue
    end
    draw()
  end
end

local verb = arg[1] or ""
if verb == "list" then
  local all = arg[2] == "--all"
  local found, why = Comments.find(arg[if all then 3 else 2 end] or "", folder, all)
  if found == nil then fails(why) end
  assert(Fs.stdout:write(Comments.listed(found)))
elseif verb == "add" and #arg >= 4 then
  local ok, why = Comments.add(arg[2]!, folder, arg[3]!, table.concat(arg, " ", 4))
  if ok == nil then fails(why) end
elseif verb == "answer" and #arg >= 3 then
  change(arg[2]!, table.concat(arg, " ", 3))
elseif (verb == "close" or verb == "open") and #arg >= 2 then
  change(arg[2]!, table.concat(arg, " ", 3), verb == "close")
elseif #arg <= 1 and verb ~= "add" and verb ~= "answer" and verb ~= "close" and verb ~= "open" then
  Poll.run(function() show(verb) end)
else
  fails("write one of these lines: Comments [WHERE], Comments list [--all] [WHERE], Comments add NAME TEXT WORDS, Comments answer ID WORDS, Comments close ID [WORDS], Comments open ID")
end
