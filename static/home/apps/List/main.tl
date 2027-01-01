--- Lists all windows in a table, by column, with links to go to a window and to close it: run `List` in any tag.

local Json = require("cosmic.json")
local Poll = require("cosmic.poll")
local String = require("cosmic.string")
local Table = require("lib.table")
local Win = require("lib.win")

local own = Win.own

--- Returns the label of a window. For a running program, this is the line that started it.
local function called(row: Win.Row): string
  local line = row.ran
  if row.name:find("^%+") ~= nil and row.runs and row.state == "" and line ~= "" then
    return line
  end
  return if row.name ~= "" then row.name else "unnamed" end
end

--- Returns what the program of a window does, in the words of the page.
local function status(row: Win.Row): string
  local word = if row.state ~= "" then row.state elseif row.runs and row.says == "" then "running" else "" end
  return word .. (if word ~= "" and row.says ~= "" then ": " else "" end) .. row.says
end

--- Returns the ids of the windows in each column.
local function layout(): {{string}}
  local out: mut {{string}} = {}
  for line in String.lines(String.trim(assert(Win.read("columns/index")))) do
    local ids: mut {string} = {}
    for _, id in ipairs(Json.array_of(assert(Json.decode_object(line))["windows"]) or {}) do
      ids[#ids + 1] = Json.string_of(id) or ""
    end
    out[#out + 1] = ids
  end
  return out
end

local shown = ""
local function draw()
  local by_id: mut {string: Win.Row} = {}
  local hidden: mut {Win.Row} = {}
  for _, row in ipairs(assert(Win.all())) do
    if row.id == own then continue end
    if row.place == "" then hidden[#hidden + 1] = row else by_id[row.id] = row end
  end
  local cells: mut {{string}} = {}
  local function add(place: string, row: Win.Row)
    local name = "`" .. called(row):gsub("`", "'") .. "`"
    local cell: {string} = {
      place,
      -- The name of a window links to it.
      if row.place == "" or row.name == "" then name else "[" .. name .. "](<" .. row.name .. ">)" end,
      -- The table takes care of a `|`.
      (status(row):gsub("[^%P|]", "\\%0")),
      (if row.place == "" then "[Show](<!show " .. row.id .. ">) " else "" end) .. "[Del](<!del " .. row.id .. ">)",
      -- The person rarely needs it, so it is the part that a phone does not show at once.
      row.id,
    }
    cells[#cells + 1] = cell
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
  assert(Win.write(own .. "/body", text))
end

-- If a list is already open, show it instead of a second one.
for _, row in ipairs(assert(Win.all())) do
  if row.name == "+List" and row.id ~= own and row.runs then
    assert(Win.act(row.id, "show"))
    return
  end
end

local events = Win.every()
local presses = Win.events()
Win.resumes()
Poll.run(function()
  assert(Win.write(own .. "/ctl", "view"))
  draw()
  Poll.spawn(function()
    for event in events do
      local op = Json.string_of(event["op"])
      if op == "new" or op == "del" or op == "move" or op == "state" then draw() end
    end
  end)
  for event in presses do
    if event["kind"] == "press" then
      local what, id = (Json.string_of(event["text"]) or ""):match("^(%l+) (%w+)$")
      -- The window can have closed since the list was drawn.
      if what == "column" and id ~= nil then
        local _, _ = Win.act("page", "column " .. id)
      elseif what ~= nil and id ~= nil then
        if what == "show" then
          local _, _ = Win.act(id, what)
        else
          local _, _ = Win.write(id .. "/ctl", what)
        end
      end
      draw()
    end
  end
end)
