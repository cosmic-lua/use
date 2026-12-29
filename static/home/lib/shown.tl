--- Renders Markdown as HTML for the page. An address such as `home.md:5` becomes a link, and a full time shows how long ago it is.

local Clock = require("cosmic.clock")
local Highlight = require("cosmic.highlight")
local Html = require("cosmic.html")
local Markdown = require("cosmic.markdown")
local String = require("cosmic.string")
local Time = require("cosmic.time")

local record Shown
  --- The HTML of a text, and the times that it contains.
  record Page
    html: string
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
--- moment that then disappear.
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
--- colon, because it could be the scheme of an address, so the line gets its colons as `%3A`. The page decodes a line only if all of it can be decoded.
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

--- Returns the HTML of `text`. Markdown makes a link of each image. If `image` returns the path and the version of a file for its address, the page
--- shows the file there.
local function written(text: string, image?: function(address: string): string, string): string
  if (image == nil or text:find("![", 1, true) == nil) and text:find("%]%(<?!") == nil then
    return Html.raw(Markdown.html(text))
  end
  local out: mut {string} = {}
  for _, block in ipairs(Markdown.read(text).blocks) do
    local function draw(node: Markdown.Node, usual: function(node: Markdown.Node): Html.SafeHtml): Html.SafeHtml
      local at = block.offset + node.offset - 1
      if node.kind == "link" and String.starts_with(node.dest or "", "!") then
        return button(node.dest or "", usual(node))
      end
      if image == nil or node.kind ~= "link" or text:sub(at, at) ~= "!" then return usual(node) end
      local path, version = image(node.dest or "")
      if path == "" then return usual(node) end
      local words = text:sub(at, at + node.length - 1):match("^!%[(.-)%]") or ""
      return Html.trust('<img data-file="' .. Html.raw(Html.escape(path)) .. '" data-stamp="' .. version .. '" alt="' .. Html.raw(Html.escape(words)) .. '">')
    end
    out[#out + 1] = Html.raw(Markdown.write(block.node, draw))
  end
  return table.concat(out, "\n")
end

--- Renders a line of Markdown without a paragraph around it.
function Shown.line(text: string): string
  local html = ready(String.trim(written(String.trim(text))))
  return html:match("^<p>(.*)</p>$") or html
end

--- Renders `text` as a page. For a code block, `view` can return the HTML to show in place of the code. For the address of an image, `image`
--- returns the path and the version of its file, or two empty strings.
function Shown.page(text: string, view?: function(name: string, text: string): string?, image?: function(address: string): string, string): Shown.Page
  local html = written(text, image)
  local out: mut {string} = {}
  local times: mut {string} = {}
  -- Do not link an address inside a link, a code block or a time.
  local inside = 0
  local language = ""
  local from = 1
  while true do
    local open, close = html:find("%b<>", from)
    if open == nil or close == nil then break end
    local between, tag = html:sub(from, open - 1), html:sub(open, close)
    out[#out + 1] = if language ~= "" then colored(between, language) elseif inside > 0 then between else linked(between) end
    if tag == "<pre>" and view ~= nil and inside == 0 then
      local _, start, called = html:find('^<code class="language%-([%w_+.-]+)">', close + 1)
      local stop, past = html:find("</code></pre>", (start or close) + 1, true)
      if start ~= nil and called ~= nil and stop ~= nil and past ~= nil then
        local drawn = view(called, plain(html:sub(start + 1, stop - 1)))
        if drawn ~= nil then
          out[#out + 1] = drawn
          from = past + 1
          continue
        end
      end
    end
    local ends, name = tag:match("^<(/?)(%w+)")
    language = if inside > 0 then tag:match('^<code class="language%-([%w_+.-]+)"') or "" else "" end
    if name == "a" then tag = ready(tag) end
    if name == "a" or name == "pre" or name == "time" then
      inside = inside + (if ends == "/" then -1 else 1 end)
    end
    local time = if name == "time" then tag:match('datetime="([^"]*)"') else nil end
    if time ~= nil then
      times[#times + 1] = time
      tag = String.cut(tag, #tag - 1) .. ' data-short="' .. Shown.short(time) .. '" data-long="' .. Shown.long(time) .. '" tabindex="0">'
    end
    out[#out + 1] = tag
    from = close + 1
  end
  out[#out + 1] = html:sub(from)
  return { html = table.concat(out), times = times }
end

--- Renders a line of Markdown with a link for each address in it.
function Shown.linked_line(text: string): string
  local html = String.trim(Shown.page(String.trim(text)).html)
  return html:match("^<p>(.*)</p>$") or html
end

return Shown
