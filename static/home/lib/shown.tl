--- Renders Markdown as HTML for the page. An address such as `home.md:5` becomes a link, and a full time shows how long ago it is.

local Clock = require("cosmic.clock")
local Highlight = require("cosmic.highlight")
local Host = require("lib.host")
local Html = require("cosmic.html")
local Json = require("cosmic.json")
local Lines = require("lib.lines")
local Markdown = require("cosmic.markdown")
local Pages = require("cosmic.markdown.page")
local Places = require("lib.places")
local String = require("cosmic.string")
local Time = require("cosmic.time")

local record Shown
  --- A rendered text, and the times that it contains.
  record Page
    read: Pages.Page
    times: {string}
    --- Whether its buttons are only words.
    plain?: boolean
  end
  --- The path of an image, and the version of its contents.
  record Image
    path: string
    stamp: string
  end
  --- How a page shows a block of code and an image in its own way.
  record Ways
    --- The languages for which there is a view.
    views?: {string: boolean}
    --- Returns the HTML to show in place of the code `text`, with the signs of lib/places.tl, which count from the start of `text`.
    view?: function(name: string, text: string): string
    --- Returns the file for the address of an image, or nil if the page shows a link.
    image?: function(address: string): Image?
    --- Shows a button as its words only, for a text that a stranger wrote.
    plain?: boolean
  end
  --- What changed on a page, as in the message `html` of lib/host.tl.
  record Change
    from: integer
    gone?: integer
    --- The units of the text before the first block.
    ahead: integer
    blocks: {Host.Block}
  end
  --- The person's time zone, which is UTC until the page sends it, and the times that the person clicked to see in full.
  mut zone: Time.Zone
  --- Whether the page sent the zone.
  mut zoned: boolean
  whole: mut {string: boolean}
end
Shown.zone, Shown.zoned = Time.UTC, false
Shown.whole = {}

local DAYS <const>: {string} = { "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday" }
local MONTHS <const>: {string} = { "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December" }

--- Formats the time `text` in full, in the person's time zone.
function Shown.long(text: string): string
  local at, _ = Time.parse_rfc3339(text)
  if at == nil then return text end
  local its = Time.civil(at, Shown.zone)
  local hour = (its.hour + 11) % 12 + 1
  return ("%s, %s %d, %d at %d:%02d:%02d %s %s"):format(assert(DAYS[its.weekday]), assert(MONTHS[its.month]), its.day, its.year, hour, its.minute, its.second, if its.hour < 12 then "AM" else "PM" end, its.abbreviation)
end

--- Formats the time `text` relative to now: `now`, `5m ago` or `in 3h`. Returns a date if the distance is more than a week.
function Shown.short(text: string): string
  if Shown.whole[text] == true then return Shown.long(text) end
  local at, _ = Time.parse_rfc3339(text)
  if at == nil then return text end
  local away = (Clock.now_ns() - at) // 1000000000
  local size = math.abs(away)
  if size < 60 then return "now" end
  if size < 7 * 86400 then
    local count = if size < 3600 then tostring(size // 60) .. "m" elseif size < 86400 then tostring(size // 3600) .. "h" else tostring(size // 86400) .. "d" end
    return if away < 0 then "in " .. count else count .. " ago" end
  end
  local its, now = Time.civil(at, Shown.zone), Time.civil(Clock.now_ns(), Shown.zone)
  return assert(MONTHS[its.month]):sub(1, 3) .. " " .. tostring(its.day) .. (if its.year == now.year then "" else ", " .. tostring(its.year) end)
end

--- Returns the element for the time `text`: the short form, with the full one behind it.
local function timed(text: string): string
  return '<time datetime="' .. text .. '" data-short="' .. Shown.short(text) .. '" data-long="' .. Shown.long(text) .. '" tabindex="0">'
end

--- Adds the start and the end of a link to `tags` for each address in `text`.
local function linked(tags: mut {Places.Tag}, text: string)
  if text:find(":%d") == nil then return end
  local from = 1
  while true do
    local start, last, name = text:find("([%w_.+/~%-]+):%d+", from)
    if start == nil or last == nil or name == nil then break end
    local _, more = text:find("^,%d+", last + 1)
    local stop = more or last
    local before = if start > 1 then text:sub(start - 1, start - 1) else "" end
    if before:find("[:;&#]") == nil and name:find("%a") ~= nil and text:find("^[%w_:]", stop + 1) == nil and text:find("^,%d", stop + 1) == nil then
      local address = text:sub(start, stop)
      tags[#tags + 1] = { at = start, html = '<a href="./' .. address .. '" data-open="' .. address .. '">' }
      tags[#tags + 1] = { at = stop + 1, html = "</a>" }
    end
    from = stop + 1
  end
end

--- Returns `address` without its escapes, as one line. If a part of it is no escape, as in `100%.md`, it stays as it is.
local function decoded(address: string): string
  local whole, codes = address:gsub("%%(%x%x)", function(digits: string): string
    return string.char(math.tointeger(tonumber(digits, 16)) or 0)
  end)
  local _, signs = address:gsub("%%", "")
  return (((if signs == codes and utf8.len(whole) ~= nil then whole else address end):gsub("%s*\n%s*", " ")))
end

--- Returns the start of a link that presses the command `line`.
function Shown.pressed(line: string): string
  return '<a href="!' .. Html.raw(Html.escape(line)) .. '" data-press="' .. Html.raw(Html.escape(decoded(line))) .. '">'
end

--- Adds to each link of `html` what a click on it does: the command that it presses, or the address that it opens.
local function ready(html: string): string
  return (html:gsub('<a href="([^"]*)"', function(safe: string): string
    local to = Places.plain(safe)
    if String.starts_with(to, "!") then
      return '<a href="' .. safe .. '" data-press="' .. Html.raw(Html.escape(decoded(to:sub(2)))) .. '"'
    end
    if to:find("^https?:") == nil and to:find("^mailto:") == nil then
      local path = to:match("^[^#]*") or ""
      to = decoded((path:gsub("^%./", ""))) .. to:sub(#path + 1)
    end
    return '<a href="' .. safe .. '" data-open="' .. Html.raw(Html.escape(to)) .. '"'
  end))
end

--- Adds the start and the end of a `span` with a color class to `tags` for each token of `text`, code in `language`.
local function colored(tags: mut {Places.Tag}, text: string, language: string)
  local known = Highlight.language(language)
  if known == nil then return end
  for _, span in ipairs(Highlight.spans(text, known)) do
    tags[#tags + 1] = { at = span.offset, html = '<span class="c-' .. span.kind .. '">' }
    tags[#tags + 1] = { at = span.offset + span.length, html = "</span>" }
  end
end

--- Closes the Markdown syntax that is still open in the last lines of `text`, which is still growing. Without this, the page shows characters for a
--- moment that then disappear. The places stay as in `text`, but behind the `[` of a link without its end they are one less.
function Shown.settled(text: string): string
  local open = false
  for line in String.lines(text) do
    if line:match("^%s*```") ~= nil then open = not open end
  end
  -- A block whose last line is its end is complete, also without a line break after it.
  if open or text:match("[^\n]*$")!:match("^%s*```+%s*$") ~= nil then return text end
  local from = 1
  while true do
    local _, past = text:find("\n\n", from, true)
    if past == nil then break end
    from = past + 1
  end
  -- A line that contains only markup characters can still become a heading, a list or a rule.
  local last = text:sub(from):gsub("[^\n]*$", function(line: string): string
    return if line:find("^[%s%-=*_#>`~+]+$") ~= nil then "" else line end
  end):gsub("%s+$", "")
  last = last:gsub("%[([^%]\n]*)%]%([^)\n]*$", "%1")
  local _, ticks = last:gsub("`+", "")
  if ticks % 2 == 1 then
    local bare, count = last:gsub("`+$", "")
    return text:sub(1, from - 1) .. (if count > 0 then bare else last .. (last:match(".*[^`](`+)") or last:match("^(`+)") or "`") end)
  end
  last = last:gsub("%*+$", function(signs: string): string
    local _, before = String.cut(last, #last - #signs):gsub("`[^`]*`", ""):gsub("%*%*", "")
    return if before % 2 == 1 and #signs == 2 then signs else "" end
  end)
  local _, stars = last:gsub("`[^`]*`", ""):gsub("%*%*", "")
  return text:sub(1, from - 1) .. last .. (if stars % 2 == 1 then "**" else "" end)
end

--- Returns the start of a button, a link whose address `line` starts with `!`. `rest` is the tag as Markdown writes it, from the end of the address on.
--- Markdown refuses a line with a colon, because it could be the scheme of an address, so the line gets its colons as `%3A`. A line is decoded only if all
--- of it can be. The `%` of any other line, such as `date +%H:%M`, becomes `%25`, so that the line stays as it is.
local function button(line: string, rest: string): string
  local whole = line:gsub("%%(%x%x)", function(digits: string): string
    return string.char(math.tointeger(tonumber(digits, 16)) or 0)
  end)
  local _, signs = line:gsub("%%", "")
  local _, codes = line:gsub("%%%x%x", "")
  local address = (if signs == codes and utf8.len(whole) ~= nil then line else line:gsub("%%", "%%25") end):gsub(":", "%%3A")
  return '<a href="' .. Html.raw(Html.escape(address)) .. rest
end

--- Returns the start of the link `node`.
local function anchor(node: Markdown.Node): string
  local line = node.dest or ""
  local html = Html.raw(Markdown.write({ kind = "link", offset = 1, length = 0, kids = {}, dest = line, title = node.title })):gsub("</a>$", "")
  local rest = if String.starts_with(line, "!") then html:match('^<a href="about:invalid(".*)$') else nil end
  return ready(if rest ~= nil then button(line, rest) else html end)
end

--- Returns how the page draws the nodes of one block. With `short`, an address in the text is no link, and a time stays as Markdown writes it.
local function drawing(ways?: Shown.Ways, short?: boolean): Markdown.Draw
  -- The pieces of the texts with an address in them, and the nodes whose texts were looked at.
  local cut: mut {Markdown.Node: {Markdown.Piece}} = {}
  local seen: mut {Markdown.Node: boolean} = {}
  local function look(node: Markdown.Node)
    seen[node] = true
    if node.kind == "link" or node.kind == "code" or node.kind == "code_block" or node.kind == "time" then
      return
    end
    -- Texts that stand beside each other are one: `a\_b.md:5` has two.
    local beside: mut {Markdown.Node} = {}
    local function joined()
      if #beside == 0 then return end
      local words: mut {string} = {}
      for i, one in ipairs(beside) do
        words[i] = one.text or ""
      end
      local tags: mut {Places.Tag} = {}
      linked(tags, table.concat(words))
      if #tags > 0 then
        for _, one in ipairs(beside) do
          cut[one] = {}
        end
        cut[beside[1]!] = Places.cut(beside, tags)
      end
      beside = {}
    end
    for _, kid in ipairs(node.kids) do
      if kid.kind == "text" then
        beside[#beside + 1] = kid
      else
        joined()
        look(kid)
      end
    end
    joined()
  end
  --- Returns the pieces for `kids` between the tags `first` and `last`.
  local function around(first: string, kids: {Markdown.Piece}, last: string): {Markdown.Piece}
    local out: mut {Markdown.Piece} = { { html = Html.trust(first) } }
    for _, piece in ipairs(kids) do
      out[#out + 1] = piece
    end
    out[#out + 1] = { html = Html.trust(last) }
    return out
  end
  local function all(kids: {Markdown.Node}): {Markdown.Piece}
    local out: mut {Markdown.Piece} = {}
    for i, kid in ipairs(kids) do
      out[i] = { node = kid }
    end
    return out
  end
  return function(node: Markdown.Node): {Markdown.Piece}?
    local kind = node.kind
    if kind == "text" then return cut[node] end
    if short ~= true and not (seen[node] == true) then look(node) end
    if kind == "link" then
      if ways ~= nil and ways.image ~= nil and node.alt ~= nil and not String.starts_with(node.dest or "", "!") then
        local file = ways.image!(node.dest or "")
        if file ~= nil then
          return { { node = node, html = Html.trust('<img data-file="' .. Html.raw(Html.escape(file.path)) .. '" data-stamp="' .. file.stamp .. '" alt="' .. Html.raw(Html.escape(node.alt)) .. '">') } }
        end
      end
      local first = anchor(node)
      if ways ~= nil and ways.plain == true and first:find('^<a href="[^"]*" data%-press=') ~= nil then
        return all(node.kids)
      end
      return around(first, all(node.kids), "</a>")
    elseif kind == "time" and short ~= true then
      return around(timed(Html.raw(Html.escape(node.text or ""))), all(node.kids), "</time>")
    elseif kind == "code_block" and node.language ~= nil then
      local name, text = node.language!, node.text or ""
      if ways ~= nil and ways.view ~= nil and (ways.views or {})[name] == true then
        return Places.pieces(ways.view!(name, text), node.kids)
      end
      local tags: mut {Places.Tag} = {}
      colored(tags, text, name)
      if #tags > 0 then
        return around('<pre><code class="language-' .. Html.raw(Html.escape(name)) .. '">', Places.cut(node.kids, tags), "</code></pre>\n")
      end
    end
    return nil
  end
end

--- What a block contains that can look different without a change of its text.
local record Holds
  times: {string}
  names: {string}
  images: boolean
end

local holdings: mut {Markdown.Node: Holds} = setmetatable({}, { __mode = "k" })

--- Returns what the block `node` contains.
local function holds(node: Markdown.Node): Holds
  local known = holdings[node]
  if known ~= nil then return known end
  local times: mut {string} = {}
  local names: mut {string} = {}
  local images = false
  local function walk(one: Markdown.Node)
    if one.kind == "time" then
      times[#times + 1] = one.text or ""
    elseif one.kind == "code_block" then
      if one.language ~= nil then names[#names + 1] = one.language! end
    elseif one.kind ~= "text" then
      images = images or one.alt ~= nil
      for _, kid in ipairs(one.kids) do
        walk(kid)
      end
    end
  end
  walk(node)
  local its: Holds = { times = times, names = names, images = images }
  holdings[node] = its
  return its
end

--- Renders `text` as a page. If `before` is the page of an earlier text, only the blocks that changed are read and drawn, and those with a time, an image or
--- a view.
function Shown.page(text: string, ways?: Shown.Ways, before?: Shown.Page): Shown.Page
  local views: {string: boolean} = if ways ~= nil then ways.views or {} else {} end
  local plain = ways ~= nil and ways.plain == true
  local read = Pages.read(text, if before ~= nil and before.plain == plain then before.read else nil end, drawing(ways), function(block: Pages.Block): boolean
    local its = holds(block.node)
    if #its.times > 0 or its.images then return true end
    for _, name in ipairs(its.names) do
      if views[name] == true then return true end
    end
    return false
  end)
  local times: mut {string} = {}
  for _, block in ipairs(read.blocks) do
    for _, time in ipairs(holds(block.node).times) do
      times[#times + 1] = time
    end
  end
  return { read = read, times = times, plain = plain }
end

--- Returns `html`, with signs for its words, as the page of a window whose whole text is `text`.
function Shown.entire(html: string, text: string): Shown.Page
  local words: Markdown.Node = { kind = "text", offset = 1, length = #text, kids = {}, text = text }
  local node: Markdown.Node = { kind = "code_block", offset = 1, length = #text, kids = { words }, text = text }
  return { read = Pages.whole(text, node, function(_: Markdown.Node): {Markdown.Piece}?
    return Places.pieces(html, { words })
  end), times = {} }
end

--- Returns the number of bytes of the text from the start of the block number `n` to the start of the next one.
local function size(page: Pages.Page, n: integer): integer
  local all = page.document.blocks
  local later = all[n + 1]
  return (if later ~= nil then later.offset else #page.document.text + 1 end) - all[n]!.offset
end

--- Returns what a host with the page `before` must change to show `page`, or nil if it has the page of the same text. Without `before`, these are all blocks.
function Shown.change(page: Shown.Page, before?: Shown.Page): Shown.Change?
  local its = page.read
  local text, blocks, offsets = its.document.text, its.blocks, its.document.blocks
  local old = if before ~= nil then before.read else nil end
  local count = if old ~= nil then #old.blocks else 0 end
  local ahead = if #offsets > 0 then offsets[1]!.offset - 1 else 0 end
  --- Returns whether the block `n` is the old block `m`, with as many bytes to the next one.
  local function same(n: integer, m: integer): boolean
    if old == nil then return false end
    local one, other = blocks[n]!, old.blocks[m]!
    if size(its, n) ~= size(old, m) then return false end
    if one == other then return true end
    if one.shown ~= other.shown or Html.raw(one.html) ~= Html.raw(other.html) then return false end
    local source, was = text:sub(offsets[n]!.offset, offsets[n]!.offset + size(its, n) - 1), old.document.text:sub(old.document.blocks[m]!.offset, old.document.blocks[m]!.offset + size(old, m) - 1)
    return table.concat(Places.numbers(one, source), ",") == table.concat(Places.numbers(other, was), ",") and Lines.units(source, #source) == Lines.units(was, #was)
  end
  local from, last, gone = 1, #blocks, count
  while from <= last and from <= gone and same(from, from) do from = from + 1 end
  while last >= from and gone >= from and same(last, gone) do last, gone = last - 1, gone - 1 end
  if old ~= nil and last < from and gone < from and old.document.text == text then
    return nil
  end
  local out: mut {Host.Block} = {}
  for n = from, last do
    local source = text:sub(offsets[n]!.offset, offsets[n]!.offset + size(its, n) - 1)
    out[#out + 1] = { html = Html.raw(blocks[n]!.html), places = Places.numbers(blocks[n]!, source), size = Lines.units(source, #source) }
  end
  return { from = from, gone = if old ~= nil then gone - from + 1 else nil end, ahead = Lines.units(text, ahead), blocks = Json.array(out) }
end

--- Renders `text` as the HTML of a page. The words of the HTML have no places.
function Shown.html(text: string, ways?: Shown.Ways): string
  local out: mut {string} = {}
  for i, block in ipairs(Markdown.read(text).blocks) do
    out[i] = Html.raw(Markdown.write(block.node, drawing(ways)))
  end
  return table.concat(out)
end

--- Returns `html` without a paragraph around it.
local function inner(html: string): string
  return html:match("^<p>(.*)</p>%s*$") or String.trim(html)
end

--- Renders a line of Markdown without a paragraph around it.
function Shown.line(text: string): string
  local out: mut {string} = {}
  for i, block in ipairs(Markdown.read(String.trim(text)).blocks) do
    out[i] = Html.raw(Markdown.write(block.node, drawing(nil, true)))
  end
  return inner(table.concat(out))
end

--- Renders a text of a comment: who wrote it and how long ago, then the text, in the same line if it begins with a paragraph.
--- `old` is the address of a link to the text that the comment was about.
function Shown.said(by: string, at: string, text: string, old?: string): string
  local html = Shown.html(text)
  local safe = Html.raw(Html.escape(at))
  local who = "<b>" .. Html.raw(Html.escape(by)) .. "</b> " .. (if at == "" then "" else timed(safe) .. safe .. "</time> " end) .. (if old ~= nil then Shown.line("[old text](<" .. old .. ">)") .. " " else "" end)
  return if String.starts_with(html, "<p>") then "<p>" .. who .. html:sub(4) else "<p>" .. String.trim(who) .. "</p>" .. html end
end

--- Renders a line of Markdown with a link for each address in it. With `from`, the byte of the line in its text, the HTML has the signs of lib/places.tl.
function Shown.linked_line(text: string, from?: integer): string
  local line = String.trim(text)
  if from == nil or from < 1 then return inner(Shown.html(line)) end
  local lead = #(text:match("^%s*") or "")
  local out: mut {string} = {}
  for i, block in ipairs(Markdown.read(line).blocks) do
    out[i] = Places.signed(block.node, drawing(), from + lead + block.offset - 2)
  end
  return inner(table.concat(out))
end

return Shown
