--- Opens a window for texts to an agent: `Say [AGENT]`. Write there, and send the text with Cmd+Enter. Enter begins a new line.
---
--- The name or the id after the bar of the tag is the agent that receives the text. AGENT is one of these. Without it, that is the agent in whose window
--- `Say` ran, or the first one on the page. `Comments` in the tag puts the open comments into the text, and nothing goes to the agent before you
--- send it.
---
--- There is one such window. If it is open, `Say` goes there and leaves its text and its agent as they are. Only if that agent is gone, it gets another.
---
--- The window program does the rest for any app that writes `compose` and `fixed` (apps/windows/main.tl).

local Comments = require("lib.comments")
local Env = require("cosmic.env")
local type Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Link = require("lib.link")
local Proc = require("cosmic.proc")
local State = require("lib.state")
local String = require("cosmic.string")
local sys = require("cosmic.sys")

local own <const> = Link.own
local folder <const>, HOME <const> = assert(sys.getcwd()), Env.get("HOME") or "/home"

--- A window, with the full path of its name, or "" if it has none.
local record Window
  id: string
  path: string
end

local function fails(why: Failure | string): never
  local _, _ = Fs.stderr:write("Say: " .. tostring(why) .. "\n")
  Proc.exit(1)
end

--- Returns the full path of `name` in the folder `beside`.
local function path_of(name: string, beside: string): string
  if String.starts_with(name, "~/") then return HOME .. name:sub(2) end
  return if String.starts_with(name, "/") then name else (beside:gsub("/$", "")) .. "/" .. name end
end

--- Returns the windows in their order on the page.
local function windows(): {Window}
  local out: mut {Window} = {}
  for line in String.lines(assert(Link.read(""))) do
    local id, name = line:match("^(%S+) ?(%S*)")
    if id ~= nil and id ~= own then
      out[#out + 1] = { id = id, path = if (name or "") ~= "" then path_of(name!, folder) else "" end }
    end
  end
  return out
end

--- Returns the state of a window. It can have closed since it was listed.
local function state_of(id: string): {string: Json.Value}
  local text, _ = Link.read(id .. "/ctl")
  local its = if text ~= nil then Json.decode_object(text) else nil end
  local none: {string: Json.Value} = {}
  return its or none
end

--- Returns the window among `all` that `name` names in the folder `beside`, if it takes text.
local function agent_of(all: {Window}, name: string, beside: string): Window?
  local path = path_of(name, beside)
  for _, one in ipairs(all) do
    if (one.id == name or one.path == path) and state_of(one.id)["input"] == true then
      return one
    end
  end
  return nil
end

--- Returns the program that a window runs or ran, or "".
local function ran_in(id: string): string
  local line, _ = Link.read(id .. "/ran")
  return (line or ""):match("^%S+") or ""
end

--- Returns the agent for a new window.
local function chosen(all: {Window}): Window?
  local from = agent_of(all, Link.from, folder)
  if from ~= nil then return from end
  local first: Window? = nil
  for _, one in ipairs(all) do
    if state_of(one.id)["input"] ~= true then continue end
    -- Other programs take lines too. An agent reports what it does. `Docs` reports that too, but it is no agent.
    local its, _ = Link.state(one.id)
    if its ~= nil and its.state ~= "" and ran_in(one.id) ~= "Docs" then return one end
    first = first or one
  end
  return first
end

--- Returns what names the window `one` in a tag of the folder `beside`.
local function called(all: {Window}, one: Window, beside: string): string
  if one.path == "" then return one.id end
  for _, other in ipairs(all) do
    if other ~= one and other.path == one.path then return one.id end
  end
  local inside = (beside:gsub("/$", "")) .. "/"
  if String.starts_with(one.path, inside) then return one.path:sub(#inside + 1) end
  return if String.starts_with(one.path, HOME .. "/") then "~" .. one.path:sub(#HOME + 1) else one.path end
end

--- Returns the command that puts this window below the window `id`, or "" if that is hidden.
local function below(id: string): string
  for _, row in ipairs(assert(Json.decode_array(assert(Link.read("page/layout"))))) do
    local column = Json.object_of(row) or {}
    local at = 0
    for _, one in ipairs(Json.array_of(column["windows"]) or {}) do
      local its = Json.string_of((Json.object_of(one) or {})["id"])
      if its ~= own then at = at + 1 end
      if its == id then
        return "move " .. (Json.string_of(column["id"]) or "") .. " " .. tostring(at + 1)
      end
    end
  end
  return ""
end

--- Shows the text of the window `id`, if only its tag is in view because another window has all the space, or because the person collapsed it.
local function shares(id: string)
  for _, row in ipairs(assert(Json.decode_array(assert(Link.read("page/layout"))))) do
    local here, small = false, false
    for _, one in ipairs(Json.array_of((Json.object_of(row) or {})["windows"]) or {}) do
      local its = Json.object_of(one) or {}
      local mine = its["id"] == id
      here = here or mine
      small = small or its["how"] == (if mine then "tag" else "all" end)
    end
    if here and small then Link.does(id, "size share") end
  end
end

--- Opens this window, or goes to the one that is open and ends.
local function open()
  local all = windows()
  for _, one in ipairs(all) do
    if ran_in(one.id) ~= "Say" or state_of(one.id)["free"] ~= true then continue end
    if Link.read(one.id .. "/to") == "" then
      local other = if arg[1] ~= nil then agent_of(all, arg[1]!, folder) else nil end
      other = other or chosen(all)
      if other ~= nil then
        Link.does(one.id, "line " .. called(all, other, if one.path ~= "" then Fs.dirname(one.path) else HOME end))
      end
    end
    shares(one.id)
    Link.does(one.id, "cursor")
    Proc.exit(0)
  end
  local agent = if arg[1] ~= nil then agent_of(all, arg[1]!, folder) else chosen(all) end
  if agent == nil then
    fails(if arg[1] ~= nil then arg[1]! .. " is no agent on this page" else "there is no agent. Type Claude, Gemini or Agent in a tag, and press Enter" end)
  end
  Link.does(own, "compose\nfixed 3\n" .. below(agent.id))
  local left = assert(Link.read(own .. "/tag")):match("^([^|]*)") or ""
  assert(Link.write(own .. "/tag", String.trim(left) .. " Comments | " .. called(all, agent, folder)))
  Link.does(own, "cursor")
end

--- Adds the open comments to the text, with names as the agent reads them.
local function comments()
  local all = windows()
  local agent = agent_of(all, assert(Link.read(own .. "/to")), folder)
  local found, unread = Comments.find("", if agent ~= nil and agent.path ~= "" then Fs.dirname(agent.path) else folder end, if agent ~= nil then agent.id else nil end)
  if found == nil then
    State.failed(tostring(unread))
    return
  end
  local listed = Comments.listed(found, unread)
  if listed == "" then
    State.done("There are no open comments")
    return
  end
  local body = assert(Link.read(own .. "/body"))
  local gap = if body == "" or String.ends_with(body, "\n\n") then "" elseif String.ends_with(body, "\n") then "\n" else "\n\n" end
  assert(Link.write(own .. "/add", gap .. "The open comments:\n\n" .. listed))
  State.idle()
end

-- After a new start of the page, a press starts this program again in its window.
local events = assert(Link.follow(own))
if state_of(own)["free"] ~= true then open() end
for event in events do
  if event["kind"] ~= "press" then continue end
  local word = String.trim(Json.string_of(event["text"]) or "")
  if word == "Comments" then
    comments()
  elseif word ~= "" then
    assert(Link.run(word))
  end
end
