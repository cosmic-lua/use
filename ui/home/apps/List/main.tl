--- Lists all windows, with buttons to show, hide and close each one: run `List` in any tag.

local Json = require("cosmic.json")
local Link = require("lib.link")
local Poll = require("cosmic.poll")
local String = require("cosmic.string")

local own = Link.own

local record Row
  id: string
  name: string
  hidden: boolean
  --- The status that the program reports, such as `running`.
  status: string
end

local function rows(): {Row}
  local out: mut {Row} = {}
  for line in String.lines(assert(Link.read(""))) do
    local id, name, rest = line:match("^(%S+) ?(%S*) ?(.*)$")
    if id == nil or name == nil or rest == nil or id == own then continue end
    local status, count = rest:gsub(" ?%(hidden%)$", "")
    out[#out + 1] = { id = id, name = name, hidden = count > 0, status = status }
  end
  return out
end

--- Returns the label of a window. For a running program, this is the line that started it.
local function called(row: Row): string
  local tag, _ = Link.read(row.id .. "/tag")
  local line = String.trim((tag or ""):match("|(.*)$") or "")
  if row.name:find("^%+") ~= nil and row.status == "running" and line ~= "" then return line end
  return if row.name ~= "" then row.name else "unnamed" end
end

local shown = ""
local function draw()
  local hidden: mut {string} = {}
  local there: mut {string} = {}
  for _, row in ipairs(rows()) do
    -- The name of a visible window links to it.
    local name = "`" .. called(row):gsub("`", "'") .. "`"
    local text = "- " .. (if row.hidden or row.name == "" then name else "[" .. name .. "](<" .. row.name .. ">)" end) .. " " .. (if row.status ~= "" then "*" .. row.status .. "* " else "" end)
    if row.hidden then
      hidden[#hidden + 1] = text .. "[Show](<!show " .. row.id .. ">) [Del](<!del " .. row.id .. ">)\n"
    else
      there[#there + 1] = text .. "[Hide](<!hide " .. row.id .. ">) [Del](<!del " .. row.id .. ">)\n"
    end
  end
  local text = "**Hidden**\n\n" .. (if #hidden > 0 then table.concat(hidden) else "None. `Hide` moves a window here, and its program continues to run.\n" end) .. "\n**On the page**\n\n" .. table.concat(there)
  if text == shown then return end
  shown = text
  assert(Link.write(own .. "/body", text))
end

-- If a list is already open, show it instead of a second one.
for _, row in ipairs(rows()) do
  if row.name == "+List" and row.status == "running" then
    assert(Link.write(row.id .. "/ctl", "show"))
    return
  end
end

local events = assert(Link.follow("page"))
local presses = assert(Link.follow(own))
Poll.run(function()
  assert(Link.write(own .. "/ctl", "view"))
  draw()
  Poll.spawn(function()
    for event in events do
      local kind = Json.string_of(event["kind"])
      if kind == "windows" or kind == "status" or kind == "ended" then draw() end
    end
  end)
  for event in presses do
    if event["kind"] == "press" then
      local what, id = (Json.string_of(event["text"]) or ""):match("^(%l+) (%w+)$")
      -- The window can have closed since the list was drawn.
      if what ~= nil and id ~= nil then local _, _ = Link.write(id .. "/ctl", what) end
      draw()
    end
  end
end)
