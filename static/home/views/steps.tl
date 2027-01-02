--- Draws an outline, such as the actions of an agent and the steps of its task. A line has a sign, its words and what it took, and the lines that are
--- farther in belong to it:
---
---     ▾ 1/2
---       ✓ Read the plan
---       ● Check each item
---           [✗](<!output c1>) Read the settings · 1s
---             there is no field `exists`
---
--- `▸` and `▾` begin a line that opens, and say whether it is open at first. `✓`, `●`, `○`, `✗` and `?` are done, in progress, waiting, failed and a
--- question, and `·` keeps the place of a sign. A sign can be a link. The time at the end of a line goes to the right edge. A line without a sign has
--- only words, which are Markdown.

local Parts = require("lib.parts")
local String = require("cosmic.string")

local STATES <const>: {string: string} = { ["✓"] = "done", ["●"] = "working", ["○"] = "waiting", ["✗"] = "failed", ["?"] = "blocked", ["·"] = "none" }

--- A line that can have others below it, and how far in it is.
local record Open
  depth: integer
  kids: mut {Parts.Node}
end

return function(text: string): Parts.Node
  local top: mut {Parts.Node} = {}
  local open: mut {Open} = { { depth = -1, kids = top } }
  local at = 1
  for line in String.lines(text) do
    local start = at
    at = at + #line + 1
    local words = String.trim(line)
    if words == "" then continue end
    local depth = #(line:match("^%s*") or "")
    while #open > 1 and depth <= open[#open]!.depth do
      table.remove(open)
    end
    local begins = start + depth
    local sign, rest = words:match("^([%z\x01-\x7f\xc2-\xf4][\x80-\xbf]*) (.*)$")
    local link: string? = nil
    if sign == "[" or STATES[sign or ""] == nil then
      local linked, to, more = words:match("^%[([^%]]+)%]%(<!([^>]*)>%) ?(.*)$")
      if linked ~= nil and STATES[linked] ~= nil then sign, link, rest = linked, to, more end
    end
    local folds = sign == "▸" or sign == "▾"
    local state = if sign ~= nil then STATES[sign] else nil end
    local its = if (folds or state ~= nil) and rest ~= nil then rest else words end
    local place = begins + #words - #its
    local said, took = its:match("^(.-) · (%d+[smh][ %d smh]*)$")
    local kids: mut {Parts.Node} = {}
    local node: Parts.Node = {
      kind = if folds then "fold" else "line" end,
      text = said or its,
      at = place,
      value = state,
      amount = took,
      ats = if took ~= nil then { place + #its - #took } else nil end,
      link = link,
      on = sign == "▾",
      kids = kids,
    }
    local parent = open[#open]!.kids
    parent[#parent + 1] = node
    open[#open + 1] = { depth = depth, kids = kids }
  end
  return if #top == 1 then top[1]! else { kind = "column", kids = top } end
end
