--- The list of all windows, with a button for each thing to do: `List` in any tag.

local Json = require("cosmic.json")
local Link = require("lib.link")
local Poll = require("cosmic.poll")
local String = require("cosmic.string")

local own = Link.own

local record Row
  id: string
  name: string
  hidden: boolean
  --- What its program says of itself, such as `running`.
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

--- What a window is called here. For one of a program that is the line that began it.
local function called(row: Row): string
  local tag, _ = Link.read(row.id .. "/tag")
  local line = String.trim((tag or ""):match("|(.*)$") or "")
  if row.name:find("^%+") ~= nil and row.status == "running" and line ~= "" then return line end
  return if row.name ~= "" then row.name else "no name" end
end

local shown = ""
local function draw()
  local hidden: mut {string} = {}
  local there: mut {string} = {}
  for _, row in ipairs(rows()) do
    -- The name of a window that is there leads to it.
    local name = "`" .. called(row):gsub("`", "'") .. "`"
    local text = "- " .. (if row.hidden or row.name == "" then name else "[" .. name .. "](<" .. row.name .. ">)" end) .. " " .. (if row.status ~= "" then "*" .. row.status .. "* " else "" end)
    if row.hidden then
      hidden[#hidden + 1] = text .. "[Show](<!show " .. row.id .. ">) [Del](<!del " .. row.id .. ">)\n"
    else
      there[#there + 1] = text .. "[Hide](<!hide " .. row.id .. ">) [Del](<!del " .. row.id .. ">)\n"
    end
  end
  local text = "**Hidden**\n\n" .. (if #hidden > 0 then table.concat(hidden) else "None. `Hide` puts a window here, and what runs in it goes on.\n" end) .. "\n**On the page**\n\n" .. table.concat(there)
  if text == shown then return end
  shown = text
  assert(Link.write(own .. "/body", text))
end

-- One list is enough: where there is one, that shows.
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
      -- A window that is gone meanwhile is in the list no more.
      if what ~= nil and id ~= nil then local _, _ = Link.write(id .. "/ctl", what) end
      draw()
    end
  end
end)
