--- What a page shows of a Markdown text: HTML, where each address such as `home.md:5` is a link, and each time that is written in full shows how long ago it is.

local Clock = require("cosmic.clock")
local Highlight = require("cosmic.highlight")
local Html = require("cosmic.html")
local Markdown = require("cosmic.markdown")
local String = require("cosmic.string")
local Time = require("cosmic.time")

local record Shown
  --- A text as HTML, and the times in it.
  record Page
    html: string
    times: {string}
  end
  --- The zone of the person, UTC until the page says it, and the times that a click has shown whole.
  mut zone: Time.Zone
  whole: mut {string: boolean}
end
Shown.zone = Time.UTC
Shown.whole = {}

local DAYS <const>: {string} = { "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday" }
local MONTHS <const>: {string} = { "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December" }

--- The whole of the time `text`, on the calendar of the person.
function Shown.long(text: string): string
  local at, _ = Time.parse_rfc3339(text)
  if at == nil then return text end
  local its = Time.civil(at, Shown.zone)
  local hour = (its.hour + 11) % 12 + 1
  return ("%s, %s %d, %d at %d:%02d:%02d %s %s"):format(assert(DAYS[its.weekday]), assert(MONTHS[its.month]), its.day, its.year, hour, its.minute, its.second, if its.hour < 12 then "AM" else "PM" end, its.abbreviation)
end

--- How long ago the time `text` is, or how long until then: `now`, `5m ago`, `in 3h`, and a date where that is over a week.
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

--- `text`, a piece of HTML with no tag in it, with a link for each address.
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

--- The text that `html` with no tag in it stands for.
local function plain(html: string): string
  return (html:gsub("&quot;", '"'):gsub("&#39;", "'"):gsub("&lt;", "<"):gsub("&gt;", ">"):gsub("&amp;", "&"))
end

--- `html`, the escaped text of a block of code in `language`, with a `span` for each part that has a color.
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

--- What a line of Markdown shows, with no paragraph around it.
function Shown.line(text: string): string
  local html = String.trim(Html.raw(Markdown.html(String.trim(text))))
  return html:match("^<p>(.*)</p>$") or html
end

--- `text`, which still grows, with what is begun in its last lines ended, so that no sign shows for a moment and then turns into something else.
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
  -- Signs alone in a line may become a heading, a list or a rule.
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

--- What the page shows of `text`. A block of code whose language `view` knows shows as the HTML that `view` gives for it.
function Shown.page(text: string, view?: function(name: string, text: string): string?): Shown.Page
  local html = Html.raw(Markdown.html(text))
  local out: mut {string} = {}
  local times: mut {string} = {}
  -- In a link, in a block of code and in a time stands no address.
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
    if name == "a" or name == "pre" or name == "time" then
      inside = inside + (if ends == "/" then -1 else 1 end)
    end
    local time = if name == "time" then tag:match('datetime="([^"]*)"') else nil end
    if time ~= nil then
      times[#times + 1] = time
      tag = String.cut(tag, #tag - 1) .. ' data-short="' .. Shown.short(time) .. '" title="' .. Shown.long(time) .. '">'
    end
    out[#out + 1] = tag
    from = close + 1
  end
  out[#out + 1] = html:sub(from)
  return { html = table.concat(out), times = times }
end

--- What a line of Markdown shows, with a link for each address in it.
function Shown.linked_line(text: string): string
  local html = String.trim(Shown.page(String.trim(text)).html)
  return html:match("^<p>(.*)</p>$") or html
end

return Shown
