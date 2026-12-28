--- What a view makes of the text of a block: a tree of parts. The parts are data, and here they become HTML, so no view writes markup.
---
--- A part that the person can change says which piece of the text of the block it stands for, by `from` and `was`: what they make of it goes there, so the text
--- always says what shows. A part with a `name` gives its value to a press on a button in the window.

local Html = require("cosmic.html")
local Shown = require("lib.shown")
local String = require("cosmic.string")
local Svg = require("cosmic.svg")

local record Parts
  --- A part, by its `kind`:
  ---
  ---     row, column    their `kids`, beside or below one another
  ---     text           `text`
  ---     words          `text`, a line of Markdown, where an address such as `a.md:5` is a link
  ---     fold           its `kids`, which show once the person opens it, below the line `text`. While the program of the window works and this is the last thing
  ---                    there, the line is `value`. Both are lines of Markdown. With no `kids` it is only that line
  ---     field          a line to type in, after `text`, with `was` in it
  ---     check          a box after `text`, `on` or not
  ---     choice         one of `options`, after `text`: `value`
  ---     meter          `part` of a whole, from 0 to 1, after `text`
  ---     button         `text`, and what a press on it says or runs: `value`
  ---     picture        a picture, as cosmic.svg makes it
  record Node
    kind: string
    text?: string
    name?: string
    value?: string
    on?: boolean
    part?: number
    options?: {string}
    kids?: {Node}
    picture?: Svg.Node
    --- The first byte in the text of the block, and what stands there.
    from?: integer
    was?: string
    --- What is to stand there: for a box when it is off and when it is on, and for a choice for each of its options.
    becomes?: {string}
  end
  --- A piece of the text that the person can change.
  record Field
    name: string
    from: integer
    was: string
  end
  --- A view: from the text of a block to what it shows.
  type View = function(text: string): Node
  html: function(node: Node): string
  values: function(node: Node): {string: string | boolean}
  fields: function(node: Node): {Field}
end

--- `text` for an element or for an attribute.
local function safe(text?: string): string return Html.raw(Html.escape(text or "")) end

--- The attributes that say which piece of the text a part stands for.
local function place(node: Parts.Node): string
  if node.from == nil then return " disabled" end
  return ' data-from="' .. tostring(node.from) .. '" data-was="' .. safe(node.was) .. '" data-name="' .. safe(node.name) .. '"'
end

--- A label and what it is for.
local function labeled(node: Parts.Node, what: string): string
  return "<label><span>" .. safe(node.text) .. "</span>" .. what .. "</label>"
end

function Parts.html(node: Parts.Node): string
  local kids: mut {string} = {}
  for i, kid in ipairs(node.kids or {}) do
    kids[i] = Parts.html(kid)
  end
  local becomes = node.becomes or {}
  if node.kind == "row" or node.kind == "column" then
    return '<div class="' .. (if node.kind == "row" then "row" else "stack" end) .. '">' .. table.concat(kids) .. "</div>"
  elseif node.kind == "text" then
    return "<span>" .. safe(node.text) .. "</span>"
  elseif node.kind == "words" then
    return "<span>" .. Shown.linked_line(node.text or "") .. "</span>"
  elseif node.kind == "fold" then
    local all = "<span>" .. Shown.linked_line(node.text or "") .. "</span>"
    if #kids == 0 then return '<div class="fold">' .. all .. "</div>" end
    return '<details class="fold"><summary><span class="now">' .. Shown.linked_line(node.value or node.text or "") .. '</span><span class="all">' .. Shown.linked_line(node.text or "") .. '</span></summary><div class="stack">' .. table.concat(kids) .. "</div></details>"
  elseif node.kind == "field" then
    return labeled(node, '<input autocomplete="off" spellcheck="false" value="' .. safe(node.was) .. '"' .. place(node) .. ">")
  elseif node.kind == "check" then
    return labeled(node, '<input type="checkbox"' .. (if node.on == true then " checked" else "" end) .. ' data-off="' .. safe(becomes[1]) .. '" data-on="' .. safe(becomes[2]) .. '"' .. place(node) .. ">")
  elseif node.kind == "choice" then
    local all: mut {string} = {}
    for i, one in ipairs(node.options or {}) do
      all[i] = '<label class="pick"><input type="radio" name="' .. tostring(node.from or 0) .. '"' .. (if one == node.value then " checked" else "" end) .. ' data-now="' .. safe(becomes[i]) .. '"' .. place(node) .. "><span>" .. safe(one) .. "</span></label>"
    end
    return '<div class="choice" role="radiogroup" aria-label="' .. safe(node.text) .. '"><span>' .. safe(node.text) .. "</span>" .. table.concat(all) .. "</div>"
  elseif node.kind == "meter" then
    return labeled(node, '<progress value="' .. Svg.num(math.max(0, math.min(1, node.part or 0))) .. '"></progress><span class="amount">' .. safe(node.value) .. "</span>")
  elseif node.kind == "button" then
    return '<a href="!' .. safe(node.value) .. '">' .. safe(node.text) .. "</a>"
  elseif node.kind == "picture" and node.picture ~= nil then
    return Html.raw(Svg.html(node.picture))
  end
  return "<span>" .. safe("no part " .. node.kind) .. "</span>"
end

--- What the parts with a name hold.
function Parts.values(node: Parts.Node): {string: string | boolean}
  local out: mut {string: string | boolean} = {}
  local function walk(one: Parts.Node)
    local name = one.name
    if name ~= nil then
      if one.kind == "check" then
        out[name] = one.on == true
      else
        out[name] = String.trim(one.value or one.was or "")
      end
    end
    for _, kid in ipairs(one.kids or {}) do
      walk(kid)
    end
  end
  walk(node)
  return out
end

--- The pieces of the text that the person can change.
function Parts.fields(node: Parts.Node): {Parts.Field}
  local out: mut {Parts.Field} = {}
  local function walk(one: Parts.Node)
    if one.from ~= nil then
      out[#out + 1] = { name = one.name or "", from = one.from!, was = one.was or "" }
    end
    for _, kid in ipairs(one.kids or {}) do
      walk(kid)
    end
  end
  walk(node)
  return out
end

return Parts
