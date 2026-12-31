--- Where the words of a rendered text are from ([`Host.Places`]). [`cosmic.markdown.page`] finds the places in bytes. This module has the numbers for the host,
--- and the signs with which a view gives the places of its words.
---
--- The HTML of a view has a sign before each run of words from the text of its block: `<@FROM,LONG>`, the first byte of the run there, and its length. No
--- text can contain such a sign, because each `<` of a text is escaped.

local Html = require("cosmic.html")
local Json = require("cosmic.json")
local Lines = require("lib.lines")
local Markdown = require("cosmic.markdown")
local Page = require("cosmic.markdown.page")

local record Places
  --- What stands in a text before the byte `at`: the start or the end of an element.
  record Tag
    at: integer
    html: string
  end
end

--- Returns the sign for `long` bytes of words, which are at the byte `from` of the source.
function Places.sign(from: integer, long: integer): string
  return "<@" .. tostring(from) .. "," .. tostring(long) .. ">"
end

--- Returns `html` without its signs.
function Places.bare(html: string): string return (html:gsub("<@[%d,]+>", "")) end

--- Unescapes `html`, which contains no tags.
function Places.plain(html: string): string
  return (html:gsub("&quot;", '"'):gsub("&#39;", "'"):gsub("&lt;", "<"):gsub("&gt;", ">"):gsub("&amp;", "&"))
end

--- Returns the pieces for the texts `kids`, which stand beside each other, with `tags` between their letters. The tags rise. One inside of letters that stand as a
--- whole for their source, such as the spaces of a tab, comes before them.
function Places.cut(kids: {Markdown.Node}, tags: {Places.Tag}): {Markdown.Piece}
  local out: mut {Markdown.Piece} = {}
  local n, past = 1, 1
  local function tagged(at: integer)
    while tags[n] ~= nil and tags[n]!.at < at do
      table.insert(out, { html = Html.trust(tags[n]!.html) })
      n = n + 1
    end
  end
  for _, kid in ipairs(kids) do
    local text = kid.text or ""
    if #text ~= kid.length then
      tagged(past + #text)
      out[#out + 1] = { node = kid }
    else
      local from = 1
      while from <= #text do
        tagged(past + from)
        local stop = if tags[n] ~= nil then math.min(tags[n]!.at - past, #text) else #text end
        local whole = from == 1 and stop == #text
        out[#out + 1] = { node = if whole then kid else { kind = "text", offset = kid.offset + from - 1, length = stop - from + 1, kids = {}, text = text:sub(from, stop) } end }
        from = stop + 1
      end
    end
    past = past + #text
  end
  tagged(math.maxinteger)
  return out
end

--- Returns the texts of `kids` from the byte `from` of their whole text on, `long` bytes. Letters that stand as a whole for their source come only as a whole.
local function part(kids: {Markdown.Node}, from: integer, long: integer): {Markdown.Node}
  local out: mut {Markdown.Node} = {}
  local at = 1
  for _, kid in ipairs(kids) do
    local text = kid.text or ""
    local first, last = math.max(from - at + 1, 1), math.min(from + long - at, #text)
    if first <= last then
      if first == 1 and last == #text then
        out[#out + 1] = kid
      elseif #text == kid.length then
        out[#out + 1] = { kind = "text", offset = kid.offset + first - 1, length = last - first + 1, kids = {}, text = text:sub(first, last) }
      end
    end
    at = at + #text
  end
  return out
end

--- Returns the pieces for `html`, which a view made for a block with the texts `kids`.
function Places.pieces(html: string, kids: {Markdown.Node}): {Markdown.Piece}
  local out: mut {Markdown.Piece} = {}
  local from, at, left = 1, 0, 0
  local function add(words: string)
    if words ~= "" then table.insert(out, { html = Html.trust(words) }) end
  end
  --- Takes a text between two tags.
  local function text(words: string)
    if left <= 0 then return add(words) end
    local plain = Places.plain(words)
    local its = part(kids, at, math.min(#plain, left))
    local same: mut {string} = {}
    for i, one in ipairs(its) do
      same[i] = one.text or ""
    end
    if table.concat(same) == plain:sub(1, left) then
      for _, one in ipairs(its) do
        out[#out + 1] = { node = one }
      end
      add(Html.raw(Html.escape(plain:sub(left + 1))))
    else
      add(words)
    end
    at, left = at + #plain, left - #plain
  end
  while true do
    local open, close = html:find("%b<>", from)
    if open == nil or close == nil then break end
    text(html:sub(from, open - 1))
    local sign, long = html:match("^<@(%d+),(%d+)>", open)
    if sign ~= nil then
      at, left = math.tointeger(tonumber(sign)) or 1, math.tointeger(tonumber(long)) or 0
    else
      add(html:sub(open, close))
    end
    from = close + 1
  end
  text(html:sub(from))
  return out
end

--- Returns the HTML of the block `block` with a sign for each run. `base` is the number of bytes in the source before the block.
function Places.signed(block: Markdown.Node, draw: Markdown.Draw, base: integer): string
  local out: mut {string} = {}
  for _, piece in ipairs(Markdown.pieces(block, draw)) do
    local its, node = if piece.html ~= nil then Html.raw(piece.html!) else "" end, piece.node
    if node ~= nil and node.kind == "text" and #(node.text or "") == node.length then
      out[#out + 1] = Places.sign(base + node.offset, node.length)
    end
    out[#out + 1] = its
  end
  return table.concat(out)
end

--- The numbers of each block, as long as a page has it.
local known: mut {Page.Block: {integer}} = setmetatable({}, { __mode = "k" })

--- Returns the numbers of `block` for the host ([`Host.Places`]). `source` is the text of the block and all behind it.
function Places.numbers(block: Page.Block, source: string): {integer}
  local old = known[block]
  if old ~= nil then return old end
  local out: mut {integer} = {}
  local shown = block.shown
  local at, from = 1, 1
  --- Returns the units of a part of a text.
  local function units(text: string, first: integer, past: integer): integer
    local its = text:sub(first, past - 1)
    return Lines.units(its, #its)
  end
  for _, run in ipairs(block.runs) do
    out[#out + 1] = units(shown, at, run.at)
    out[#out + 1] = units(source, from, run.from)
    at, from = run.at + run.long, run.from + run.taken
    out[#out + 1] = units(shown, run.at, at)
    out[#out + 1] = if run.whole then units(source, run.from, from) else 0 end
  end
  local numbers = Json.array(out)
  known[block] = numbers
  return numbers
end

return Places
