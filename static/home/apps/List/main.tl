--- Lists all windows in a table, by column, with links to go to a window and to close it: run `List` in any tag.

local Json = require("cosmic.json")
local Link = require("lib.link")
local Poll = require("cosmic.poll")
local String = require("cosmic.string")
local Table = require("lib.table")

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
  local ran, _ = Link.read(row.id .. "/ran")
  local line = String.trim(ran or "")
  if row.name:find("^%+") ~= nil and row.status == "running" and line ~= "" then return line end
  return if row.name ~= "" then row.name else "unnamed" end
end

--- Returns the ids of the windows in each column.
local function layout(): {{string}}
  local out: mut {{string}} = {}
  for _, column in ipairs(assert(Json.decode_array(assert(Link.read("page/layout"))))) do
    local ids: mut {string} = {}
    for _, window in ipairs(Json.array_of((Json.object_of(column) or {})["windows"]) or {}) do
      ids[#ids + 1] = Json.string_of((Json.object_of(window) or {})["id"]) or ""
    end
    out[#out + 1] = ids
  end
  return out
end

local shown = ""
local function draw()
  local by_id: mut {string: Row} = {}
  local hidden: mut {Row} = {}
  for _, row in ipairs(rows()) do
    if row.hidden then hidden[#hidden + 1] = row else by_id[row.id] = row end
  end
  local cells: mut {{string}} = {}
  local function add(place: string, row: Row)
    local name = "`" .. called(row):gsub("`", "'") .. "`"
    cells[#cells + 1] = {
      place,
      -- The name of a window links to it.
      if row.hidden or row.name == "" then name else "[" .. name .. "](<" .. row.name .. ">)" end,
      -- The table takes care of a `|`.
      (row.status:gsub("[^%P|]", "\\%0")),
      (if row.hidden then "[Show](<!show " .. row.id .. ">) " else "" end) .. "[Del](<!del " .. row.id .. ">)",
      -- The person rarely needs it, so it is the part that a phone does not show at once.
      row.id,
    }
  end
  -- Only the first window of a column has the button of the column.
  for n, ids in ipairs(layout()) do
    local place = "[" .. tostring(n) .. "](<!column " .. tostring(n) .. ">)"
    local before = #cells
    for _, id in ipairs(ids) do
      local row = by_id[id]
      if row ~= nil then add(if #cells == before then place else "" end, row) end
    end
    if #cells == before then cells[#cells + 1] = { place } end
  end
  for i, row in ipairs(hidden) do
    add(if i == 1 then "none" else "" end, row)
  end
  local text = Table.text({ "column", "name", "status", "", "id" }, cells)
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
      if kind == "windows" or kind == "status" or kind == "state" or kind == "ended" then draw() end
    end
  end)
  for event in presses do
    if event["kind"] == "press" then
      local what, id = (Json.string_of(event["text"]) or ""):match("^(%l+) (%w+)$")
      -- The window can have closed since the list was drawn.
      if what == "column" and id ~= nil then
        local _, _ = Link.write("page/ctl", "column " .. id)
      elseif what ~= nil and id ~= nil then
        local _, _ = Link.write(id .. "/ctl", what)
      end
      draw()
    end
  end
end)
