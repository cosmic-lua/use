--- The parts that a view returns for the text of a block. A view returns a tree of parts as data, and this module turns it into HTML, so a view does
--- not write markup.
---
--- A part that the person can change gives its place in the text of the block with `from` and `was`. A change replaces that range, so the text always
--- matches the display. A part with a `name` gives its value to a press on a button in the window.

local Html = require("cosmic.html")
local Places = require("lib.places")
local Shown = require("lib.shown")
local String = require("cosmic.string")
local Svg = require("cosmic.svg")

local record Parts
  --- Some bytes of a text, and the name of their color, such as `comment`: one of the colors `c_NAME` in theme.tl.
  record Span
    offset: integer
    length: integer
    kind: string
  end
  --- A part. Its `kind` decides which fields it uses:
  ---
  ---     row, column    `kids`, side by side or one below another
  ---     text           `text`
  ---     words          `text`, a line of Markdown in which an address such as `a.md:5` is a link
  ---     fold           `text`, a line that shows `kids` when the person opens it. If the program of the window
  ---                    is working and this is the last part, the line is `value`. Both are Markdown. Without
  ---                    `kids`, it is only the line
  ---     field          an input with the label `text` and the value `was`
  ---     check          a checkbox with the label `text`, checked if `on` is true
  ---     step           a line of a list of steps. `text` is Markdown, and `value` is its state: `waiting`, `working`, `done` or
  ---                    `blocked`. It changes as a `check` does
  ---     choice         radio buttons with the label `text`, one for each of `options`; `value` is selected
  ---     meter          a bar with the label `text`, filled to `part`, from 0 to 1
  ---     button         a button with the label `text`; a press sends or runs `value`
  ---     picture        an image from cosmic.svg
  ---     heading        `text`, with `value` after it in small letters
  ---     code           `text` as source code, with the colors of `spans`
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
    --- The colors of `code`, in the order of the text.
    spans?: {Span}
    --- The first byte of `text` in the text of the block, if it has these words. A selection of them is then one of the source. `ats` has the same for
    --- the `value` of a meter, or for each of `options`.
    at?: integer
    ats?: {integer}
    --- The first byte of the range in the text of the block, and its present contents.
    from?: integer
    was?: string
    --- The new contents of the range. For a checkbox: unchecked, then checked. For a choice: one for each option.
    becomes?: {string}
  end
  --- A range of the text that the person can change.
  record Field
    name: string
    from: integer
    was: string
  end
  --- Converts the text of a block to a part.
  type View = function(text: string): Node
  html: function(node: Node): string
  values: function(node: Node): {string: string | boolean}
  fields: function(node: Node): {Field}
end

--- Escapes `text` for an element or an attribute.
local function safe(text?: string): string return Html.raw(Html.escape(text or "")) end

--- Escapes `text`, which the text of the block has at the byte `at`. The sign before it gives its place (lib/places.tl).
local function sourced(text?: string, at?: integer): string
  local its = text or ""
  return if at == nil or at < 1 or its == "" then safe(its) else Places.sign(at, #its) .. safe(its) end
end

--- Returns the text of `code` with its colors.
local function painted(node: Parts.Node): string
  local text, at = node.text or "", node.at
  local out: mut {string} = {}
  local past = 1
  local function add(from: integer, to: integer)
    local words = sourced(text:sub(from, to), if at ~= nil then at + from - 1 else nil end)
    out[#out + 1] = words
  end
  for _, span in ipairs(node.spans or {}) do
    add(past, span.offset - 1)
    past = span.offset + span.length
    local color = safe(span.kind)
    out[#out + 1] = '<span class="c-' .. color .. '">'
    add(span.offset, past - 1)
    out[#out + 1] = "</span>"
  end
  add(past, #text)
  return table.concat(out)
end

--- Returns the attributes that give the range of the text for a part.
local function place(node: Parts.Node): string
  if node.from == nil then return " disabled" end
  return ' data-from="' .. tostring(node.from) .. '" data-was="' .. safe(node.was) .. '" data-name="' .. safe(node.name) .. '"'
end

--- Returns `what` with the label of the part.
local function labeled(node: Parts.Node, what: string): string
  return "<label><span>" .. sourced(node.text, node.at) .. "</span>" .. what .. "</label>"
end

--- Returns the HTML of a part, with signs for the words that have a place (lib/places.tl).
function Parts.html(node: Parts.Node): string
  local kids: mut {string} = {}
  for i, kid in ipairs(node.kids or {}) do
    kids[i] = Parts.html(kid)
  end
  local becomes = node.becomes or {}
  if node.kind == "row" or node.kind == "column" then
    return '<div class="' .. (if node.kind == "row" then "row" else "stack" end) .. '">' .. table.concat(kids) .. "</div>"
  elseif node.kind == "text" then
    return "<span>" .. sourced(node.text, node.at) .. "</span>"
  elseif node.kind == "words" then
    return "<span>" .. Shown.linked_line(node.text or "", node.at) .. "</span>"
  elseif node.kind == "fold" then
    local all = "<span>" .. Shown.linked_line(node.text or "", node.at) .. "</span>"
    if #kids == 0 then return '<div class="fold">' .. all .. "</div>" end
    return '<details class="fold"><summary><span class="now">' .. Shown.linked_line(node.value or node.text or "") .. '</span><span class="all">' .. Shown.linked_line(node.text or "") .. '</span></summary><div class="stack">' .. table.concat(kids) .. "</div></details>"
  elseif node.kind == "field" then
    return labeled(node, '<input autocomplete="off" spellcheck="false" value="' .. safe(node.was) .. '"' .. place(node) .. ">")
  elseif node.kind == "check" then
    return labeled(node, '<input type="checkbox"' .. (if node.on == true then " checked" else "" end) .. ' data-off="' .. safe(becomes[1]) .. '" data-on="' .. safe(becomes[2]) .. '"' .. place(node) .. ">")
  elseif node.kind == "step" then
    local state = node.value or "waiting"
    return '<div class="step" data-state="' .. safe(state) .. '"><input type="checkbox" aria-label="' .. safe(state .. ": " .. (node.text or "")) .. '" title="' .. safe(state) .. '"' .. (if node.on == true then " checked" else "" end) .. ' data-off="' .. safe(becomes[1]) .. '" data-on="' .. safe(becomes[2]) .. '"' .. place(node) .. "><span>" .. Shown.linked_line(node.text or "", node.at) .. "</span></div>"
  elseif node.kind == "choice" then
    local all: mut {string} = {}
    for i, one in ipairs(node.options or {}) do
      all[i] = '<label class="pick"><input type="radio" name="' .. tostring(node.from or 0) .. '"' .. (if one == node.value then " checked" else "" end) .. ' data-now="' .. safe(becomes[i]) .. '"' .. place(node) .. "><span>" .. sourced(one, (node.ats or {})[i]) .. "</span></label>"
    end
    return '<div class="choice" role="radiogroup" aria-label="' .. safe(node.text) .. '"><span>' .. sourced(node.text, node.at) .. "</span>" .. table.concat(all) .. "</div>"
  elseif node.kind == "meter" then
    return labeled(node, '<progress value="' .. Svg.num(math.max(0, math.min(1, node.part or 0))) .. '"></progress><span class="amount">' .. sourced(node.value, (node.ats or {})[1]) .. "</span>")
  elseif node.kind == "button" then
    return Shown.pressed(node.value or "") .. safe(node.text) .. "</a>"
  elseif node.kind == "heading" then
    return "<h3>" .. sourced(node.text, node.at) .. (if node.value ~= nil then " <small>" .. safe(node.value) .. "</small>" else "" end) .. "</h3>"
  elseif node.kind == "code" then
    return "<pre><code>" .. painted(node) .. "</code></pre>"
  elseif node.kind == "picture" and node.picture ~= nil then
    return Html.raw(Svg.html(node.picture))
  end
  return "<span>" .. safe("there is no part " .. node.kind) .. "</span>"
end

--- Returns the values of the named parts.
function Parts.values(node: Parts.Node): {string: string | boolean}
  local out: mut {string: string | boolean} = {}
  local function walk(one: Parts.Node)
    local name = one.name
    -- A step has a name only to find it again.
    if name ~= nil and one.kind ~= "step" then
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

--- Returns the ranges of the text that the person can change.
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
