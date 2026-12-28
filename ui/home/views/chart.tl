--- Draws a bar for each line that has a name and a number, such as `Monday 12`, or `Monday,12` in CSV. It ignores a line without a number.

local Parts = require("lib.parts")
local String = require("cosmic.string")
local Svg = require("cosmic.svg")

local HIGH <const>, STEP <const>, WIDE <const> = 90, 64, 44

local record Row
  name: string
  words: string
  size: number
end

return function(text: string): Parts.Node
  local rows: mut {Row} = {}
  local least, most = 0.0, 0.0
  for line in String.lines(text) do
    local name, words = line:match("^(.-)[,%s]%s*(-?[%d.]+)%s*$")
    local size = tonumber(words or "")
    if name ~= nil and words ~= nil and size ~= nil then
      rows[#rows + 1] = { name = String.trim(name), words = words, size = size }
      least, most = math.min(least, size), math.max(most, size)
    end
  end
  local scale = if most > least then HIGH / (most - least) else 0 end
  local zero = 18 + most * scale
  local all: mut {Svg.Node} = {}
  for i, row in ipairs(rows) do
    local x, high = (i - 1) * STEP, math.abs(row.size) * scale
    local top = if row.size < 0 then zero else zero - high end
    all[#all + 1] = Svg.el("g", nil, Svg.rect(x + (STEP - WIDE) / 2, top, WIDE, high, { class = "bar" }),
      Svg.text(x + STEP / 2, if row.size < 0 then top + high + 14 else top - 5 end, row.words, { class = "at" }),
      Svg.text(x + STEP / 2, HIGH + 48, row.name, { class = "at" }))
  end
  local width = math.max(#rows, 1) * STEP
  return { kind = "picture", picture = Svg.svg(width, HIGH + 56, { class = "chart" }, Svg.line(0, zero, width, zero, { class = "axis" }), Svg.all(all)) }
end
