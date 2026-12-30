--- Renders Markdown as HTML for the page. An address such as `home.md:5` becomes a link, and a full time shows how long ago it is.

local Clock = require("cosmic.clock")
local Highlight = require("cosmic.highlight")
local Html = require("cosmic.html")
local Markdown = require("cosmic.markdown")
local Places = require("lib.places")
local String = require("cosmic.string")
local Time = require("cosmic.time")

local record Shown
  --- The HTML of a text, the places of its words in the text ([`Host.Places`]), and the times that it contains.
  record Page
    html: string
    places: {{integer}}
    times: {string}
  end
  --- The person's time zone, which is UTC until the page sends it, and the times that the person clicked to see in full.
  mut zone: Time.Zone
  whole: mut {string: boolean}
end
Shown.zone = Time.UTC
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

--- Returns `text`, which is HTML without tags, with a link for each address.
local function linked(text: string): string
  if text:find(":%d") == nil then return text end
  local out: mut {string} = {}
  local from = 1
  while true do
    local start, last, name = text:find("([%w_.+/~%-]+):%d+", from)
    if start == nil or last == nil or name == nil then break end
    local _, more = text:find("^,%d+", last + 1)
    local stop = more or last
    local before = if start > 1 then text:sub(start - 1, start - 1) else "" end
    if before:find("[:;&#]") == nil and name:find("%a") ~= nil and text:find("^[%w_:]", stop + 1) == nil and text:find("^,%d", stop + 1) == nil then
      local address = text:sub(start, stop)
      out[#out + 1] = text:sub(from, start - 1) .. '<a href="./' .. address .. '" data-open="' .. address .. '">' .. address .. "</a>"
    else
      out[#out + 1] = text:sub(from, stop)
    end
    from = stop + 1
  end
  return table.concat(out) .. text:sub(from)
end

--- Unescapes `html`, which contains no tags.
local function plain(html: string): string
  return (html:gsub("&quot;", '"'):gsub("&#39;", "'"):gsub("&lt;", "<"):gsub("&gt;", ">"):gsub("&amp;", "&"))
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
    local to = plain(safe)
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

--- Adds a `span` with a color class to each token of `html`, the escaped code of a block in `language`.
local function colored(html: string, language: string): string
  local known = Highlight.language(language)
  if known == nil then return html end
  local text = plain(html)
  local out: mut {string} = {}
  local at = 1
  for _, span in ipairs(Highlight.spans(text, known)) do
    out[#out + 1] = Html.raw(Html.escape(text:sub(at, span.offset - 1)))
    at = span.offset + span.length
    out[#out + 1] = '<span class="c-' .. span.kind .. '">' .. Html.raw(Html.escape(text:sub(span.offset, at - 1))) .. "</span>"
  end
  out[#out + 1] = Html.raw(Html.escape(text:sub(at)))
  return table.concat(out)
end

--- Closes the Markdown syntax that is still open in the last lines of `text`, which is still growing. Without this, the page shows characters for a
--- moment that then disappear. The places stay as in `text`, but behind the `[` of a link without its end they are one less.
function Shown.settled(text: string): string
  local open = false
  for line in String.lines(text) do
    if line:match("^%s*```") ~= nil then open = not open end
  end
  if open then return text end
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

--- Returns the HTML of a button, a link whose address `line` starts with `!`. `html` is the link as Markdown writes it. Markdown refuses a line with a
--- colon, because it could be the scheme of an address, so the line gets its colons as `%3A`. A line is decoded only if all of it can be.
--- The `%` of any other line, such as `date +%H:%M`, becomes `%25`, so that the line stays as it is.
local function button(line: string, html: Html.SafeHtml): Html.SafeHtml
  local before, after = Html.raw(html):match('^(<a href=")about:invalid(".*)$')
  if before == nil or after == nil then return html end
  local whole = line:gsub("%%(%x%x)", function(digits: string): string
    return string.char(math.tointeger(tonumber(digits, 16)) or 0)
  end)
  local _, signs = line:gsub("%%", "")
  local _, codes = line:gsub("%%%x%x", "")
  local address = (if signs == codes and utf8.len(whole) ~= nil then line else line:gsub("%%", "%%25") end):gsub(":", "%%3A")
  return Html.trust(before .. Html.raw(Html.escape(address)) .. after)
end

--- Returns the HTML of `text`, with the signs of lib/places.tl. Markdown makes a link of each image. If `image` returns the path and the version of a
--- file for its address, the page shows the file there.
local function written(text: string, image?: function(address: string): string, string): string
  local out: mut {string} = {}
  for _, block in ipairs(Markdown.read(text).blocks) do
    local before = block.offset - 1
    local function draw(node: Markdown.Node, usual: function(node: Markdown.Node): Html.SafeHtml): Html.SafeHtml
      if node.kind == "text" then
        local words = node.text or ""
        return Html.trust(Places.sign(before + node.offset, node.length, #words) .. Html.raw(Html.escape(words)))
      end
      if node.kind ~= "link" then return usual(node) end
      local at = before + node.offset
      if String.starts_with(node.dest or "", "!") then
        return button(node.dest or "", usual(node))
      end
      if image == nil or text:sub(at, at) ~= "!" then return usual(node) end
      local path, version = image(node.dest or "")
      if path == "" then return usual(node) end
      local words = text:sub(at, at + node.length - 1):match("^!%[(.-)%]") or ""
      return Html.trust(Places.sign(at, node.length, 0) .. '<img data-file="' .. Html.raw(Html.escape(path)) .. '" data-stamp="' .. version .. '" alt="' .. Html.raw(Html.escape(words)) .. '">')
    end
    out[#out + 1] = Html.raw(Markdown.write(block.node, draw))
  end
  return table.concat(out)
end

--- Returns `html` without a paragraph around it.
local function inner(html: string): string
  return html:match("^<p>(.*)</p>%s*$") or String.trim(html)
end

--- Renders a line of Markdown without a paragraph around it.
function Shown.line(text: string): string
  return inner(ready(Places.bare(written(String.trim(text)))))
end

--- Returns `drawn`, whose signs count from the start of the text of a code block, with the places of that text. `code` is its HTML with signs.
local function moved(drawn: string, code: string): string
  if drawn:find("<@", 1, true) == nil then return drawn end
  local runs: mut {Places.Mark} = {}
  local at = 1
  for tag, text in code:gmatch("(%b<>)([^<]*)") do
    local run = Places.read(tag)
    if run ~= nil then
      run.at = at
      runs[#runs + 1] = run
    end
    at = at + #plain(text)
  end
  local n = 1
  return (drawn:gsub("<@[%d,]+>", function(tag: string): string
    local its = Places.read(tag)
    if its == nil then return "" end
    if n > 1 and its.from < runs[n]!.at then n = 1 end
    while runs[n + 1] ~= nil and runs[n + 1]!.at <= its.from do
      n = n + 1
    end
    local run = runs[n]
    -- Spaces in place of a tab have no places of their own.
    if run == nil or run.taken ~= run.long or its.from < run.at or its.from + its.taken > run.at + run.long then
      return ""
    end
    return Places.sign(run.from + its.from - run.at, its.taken, its.long)
  end))
end

--- Does the work of [`Shown.page`]. The signs go to `reader`. Without it, they stay in the HTML.
local function paged(text: string, reader?: Places.Reader, view?: function(name: string, text: string): string?, image?: function(address: string): string, string): (string, {string})
  local html = written(text, image)
  local out: mut {string} = {}
  local times: mut {string} = {}
  -- Do not link an address inside a link, a code block or a time.
  local inside = 0
  local language = ""
  local from = 1
  -- The text since the last tag, and the signs in it for a caller without a reader.
  local between = ""
  local marks: mut {Places.Mark} = {}
  while true do
    local open, close = html:find("%b<>", from)
    if open == nil or close == nil then break end
    if open > from then
      local piece = html:sub(from, open - 1)
      between = if between == "" then piece else between .. piece end
      if reader ~= nil then reader:text(piece) end
    end
    from = close + 1
    local tag = html:sub(open, close)
    local mark = if html:byte(open + 1) == 64 then Places.read(tag) else nil end
    if mark ~= nil then
      if reader ~= nil then
        reader:sign(mark.from, mark.taken, mark.long)
      else
        mark.at = #between + 1
        marks[#marks + 1] = mark
      end
      continue
    end
    if between ~= "" or #marks > 0 then
      local its = if language ~= "" then colored(between, language) elseif inside > 0 then between else linked(between) end
      if #marks > 0 then
        its = Places.put(its, marks)
        marks = {}
      end
      out[#out + 1] = its
      between = ""
    end
    if tag == "<pre>" and view ~= nil and inside == 0 then
      local _, start, called = html:find('^<code class="language%-([%w_+.-]+)">', close + 1)
      local stop, past = html:find("</code></pre>", (start or close) + 1, true)
      if start ~= nil and called ~= nil and stop ~= nil and past ~= nil then
        local code = html:sub(start + 1, stop - 1)
        local drawn = view(called, plain(Places.bare(code)))
        if drawn ~= nil then
          local its = moved(drawn, code)
          if reader ~= nil then its = reader:html(its) end
          out[#out + 1] = its
          from = past + 1
          continue
        end
      end
    end
    local ends, name = tag:match("^<(/?)(%w+)")
    if reader ~= nil then reader:tag(tag, ends or "", name or "") end
    language = if inside > 0 then tag:match('^<code class="language%-([%w_+.-]+)"') or "" else "" end
    if name == "a" then tag = ready(tag) end
    if name == "a" or name == "pre" or name == "time" then
      inside = inside + (if ends == "/" then -1 else 1 end)
    end
    local time = if name == "time" then tag:match('datetime="([^"]*)"') else nil end
    if time ~= nil then
      times[#times + 1] = time
      tag = timed(time)
    end
    out[#out + 1] = tag
  end
  out[#out + 1] = html:sub(from)
  return table.concat(out), times
end

--- Renders `text` as a page. For a code block, `view` can return the HTML to show in place of the code, with signs that count from the start of the
--- code. For the address of an image, `image` returns the path and the version of its file, or two empty strings.
function Shown.page(text: string, view?: function(name: string, text: string): string?, image?: function(address: string): string, string): Shown.Page
  local reader = Places.reader(text)
  local html, times = paged(text, reader, view, image)
  return { html = html, places = reader:places(), times = times }
end

--- Renders a text of a comment: who wrote it and how long ago, then the text, in the same line if it begins with a paragraph.
function Shown.said(by: string, at: string, text: string): string
  local html = Shown.page(text).html
  local safe = Html.raw(Html.escape(at))
  local who = "<b>" .. Html.raw(Html.escape(by)) .. "</b> " .. (if at == "" then "" else timed(safe) .. safe .. "</time> " end)
  return if String.starts_with(html, "<p>") then "<p>" .. who .. html:sub(4) else "<p>" .. String.trim(who) .. "</p>" .. html end
end

--- Renders a line of Markdown with a link for each address in it. With `from`, the byte of the line in its text, the HTML has signs.
function Shown.linked_line(text: string, from?: integer): string
  local lead = #(text:match("^%s*") or "")
  local html = inner((paged(String.trim(text))))
  if from == nil or from < 1 then return Places.bare(html) end
  return (html:gsub("<@(%d+)", function(at: string): string
    return "<@" .. tostring((math.tointeger(tonumber(at)) or 1) + from + lead - 1)
  end))
end

return Shown
