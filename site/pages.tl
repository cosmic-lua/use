--- The pages to read, which show what cosmic says of itself: a book, as `cosmic docs --book` prints it, drawn as HTML.
---
--- A page is text that is there at once: it needs no script and does not load cosmic. Its address with `.md` after it gives
--- its Markdown as it is, for a program. A script, pages.js, only searches: it reads
--- `names.json`, which says where each name is, and it takes a name that has no page of its own (`docs/Csv.decode`) there.

local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Highlight = require("cosmic.highlight")
local Html = require("cosmic.html")
local Json = require("cosmic.json")
local Markdown = require("cosmic.markdown")
local Shape = require("cosmic.shape")

local record Pages
  --- One page, as it is written.
  record Page
    title: string
    --- One sentence on what it is, as Markdown, for a list, a search engine and the preview in a chat.
    about: string
    --- Its text, as Markdown.
    markdown: string
  end

  --- Every page of one cosmic, by its address without the first `/`.
  record Book
    pages: {string: Page}
    --- Where each name is: a symbol, a module, a code, a guide or a verb, and the address of it.
    names: {string: string}
    --- The programs of the examples that run in the page, by the module and the name of each, as in
    --- cosmic.csv.decode.
    programs: {string: string}
    --- Which cosmic it is of, in words.
    version: string
  end
  --- A file of the site.
  record File
    type: string
    data: string
    --- Set where the address has no page.
    lost?: boolean
  end
end

--- The kinds of page, in the order of the line at the top of each.
local KINDS <const>: {{string}} = { { "docs", "Library" }, { "guides", "Guides" }, { "errors", "Errors" }, { "help", "Commands" } }

--- `text` with its first letter large.
local function capital(text: string): string
  return (text:gsub("^%l", string.upper))
end

--- The id that GitHub gives a heading: its letters, digits, `_` and `-`, small, with `-` for each space.
local function slug(heading: string): string
  return (heading:lower():gsub("[^%w_ \128-\255-]", ""):gsub(" ", "-"))
end

--- The book that `text` holds, as `cosmic docs --book` prints it.
function Pages.read(text: string): (Pages.Book) | (nil, Failure)
  return Shape.record_of("Pages.Book"):decode_into(text)
end

--- The characters of `html`, as a browser reads them from what [`Html.escape`] made.
local function plain(html: string): string
  return (html:gsub("<[^>]*>", ""):gsub("&lt;", "<"):gsub("&gt;", ">"):gsub("&quot;", '"'):gsub("&#39;", "'"):gsub("&amp;", "&"))
end

--- `code` with the parts that [`Highlight.spans`] tells apart in classes, which pages.css colors.
local function colored(code: string, language: Highlight.Language): string
  local out: mut {string} = {}
  local done = 1
  for _, span in ipairs(Highlight.spans(code, language)) do
    out[#out + 1] = Html.raw(Html.escape(code:sub(done, span.offset - 1)))
    done = span.offset + span.length
    out[#out + 1] = '<span class="c-' .. span.kind .. '">' .. Html.raw(Html.escape(code:sub(span.offset, done - 1))) .. "</span>"
  end
  out[#out + 1] = Html.raw(Html.escape(code:sub(done)))
  return table.concat(out)
end

--- What a page's Markdown is as HTML, with an id for each heading and the colors of its code.
local function body(markdown: string): string
  local html = Html.raw(Markdown.html(markdown))
  local used: mut {string: boolean} = {}
  html = html:gsub("<(h[1-6])>(.-)</h[1-6]>", function(tag: string, inner: string): string
    -- A symbol's heading has the symbol as its id, and any other what GitHub gives it.
    local symbol = inner:match("^<code>(.*)</code>$")
    local id = if symbol ~= nil then plain(symbol) else slug(plain(inner)) end
    local free, count = id, 0
    while used[free] == true do
      count = count + 1
      free = id .. "-" .. tostring(count)
    end
    used[free] = true
    return "<" .. tag .. ' id="' .. Html.raw(Html.escape(free)) .. '">' .. inner .. "</" .. tag .. ">"
  end)
  return (html:gsub('<pre><code( ?[^>]*)>(.-)</code></pre>', function(class: string, inner: string): string
    local language: Highlight.Language? = "teal"
    if class ~= "" then language = Highlight.language(class:match('language%-([^"]*)') or "") end
    if language == nil then return "<pre><code>" .. inner .. "</code></pre>" end
    return "<pre><code>" .. colored(plain(inner), language) .. "</code></pre>"
  end))
end

--- The page at `address` of `book` as a whole document.
local function document(book: Pages.Book, address: string, page: Pages.Page): string
  local function safe(text: string): string return Html.raw(Html.escape(text)) end
  local about = page.about:gsub("`", "")
  local kind = address:match("^%w+") or ""
  local tops: mut {string} = {}
  for _, one in ipairs(KINDS) do
    tops[#tops + 1] = '<a href="/' .. one[1]! .. '"' .. (if one[1] == kind then ' aria-current="true"' else "" end) .. ">" .. one[2]! .. "</a>"
  end
  return [[<!doctype html>
<html lang="en">
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="referrer" content="no-referrer">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'self'; style-src 'self'; font-src 'self'; img-src 'self' data:; connect-src 'self'; form-action 'none'; base-uri 'none'">
<title>]] .. safe(page.title) .. [[ - cosmic</title>
<meta name="description" content="]] .. safe(about) .. [[">
<meta property="og:site_name" content="cosmic">
<meta property="og:title" content="]] .. safe(page.title) .. [[">
<meta property="og:description" content="]] .. safe(about) .. [[">
<link rel="icon" href="/cosmic-192.png" sizes="192x192">
<link rel="icon" href="/cosmic.svg" sizes="any" type="image/svg+xml">
<link rel="alternate" type="text/markdown" href="/]] .. safe(address) .. [[.md">
<link rel="stylesheet" href="/home/style.css">
<link rel="stylesheet" href="/pages.css">
<header><a class="home" href="/">cosmic</a><nav>]] .. table.concat(tops) .. [[</nav><input id="search" type="search" placeholder="Search" aria-label="Search all names" autocomplete="off" spellcheck="false" hidden><a class="open" href="/">Open cosmic</a>
<ul id="found" hidden></ul></header>
<main class="page">
]] .. body(page.markdown) .. [[</main>
<footer>]] .. safe(capital(book.version)) .. [[. <a href="/]] .. safe(address) .. [[.md">This page as Markdown</a></footer>
<script type="module" src="/pages.js"></script>
</html>
]]
end

--- The file of the site at `path`, without its first `/`: a page, its Markdown, or the names. Nil where `book` has none there.
function Pages.file(book: Pages.Book, path: string): Pages.File?
  if path == "names.json" then
    return { type = "application/json", data = assert(Json.encode(book.names)) }
  end
  local example = book.programs[path:match("^try/(.*)%.txt$") or ""]
  if example ~= nil then return { type = "text/plain; charset=utf-8", data = example } end
  local page = book.pages[path]
  if page ~= nil then
    return { type = "text/html; charset=utf-8", data = document(book, path, page) }
  end
  local source = book.pages[path:match("^(.*)%.md$") or ""]
  if source ~= nil then return { type = "text/markdown; charset=utf-8", data = source.markdown } end
  return nil
end

--- Whether `path`, without its first `/`, is of the pages: the list of a kind, a page of one, or the names.
function Pages.holds(path: string): boolean
  if path == "names.json" or path:find("^try/.*%.txt$") ~= nil then return true end
  local kind = path:match("^(%w+)/") or path:gsub("%.md$", "")
  for _, one in ipairs(KINDS) do
    if one[1] == kind then return true end
  end
  return false
end

--- The file at `path` of `book`, as [`Pages.file`] gives it. A page that `book` has not is the list of its kind, whose
--- script looks for the name; nil and why for any other path.
function Pages.found(book: Pages.Book, path: string): (Pages.File) | (nil, Failure)
  local file = Pages.file(book, path)
  if file ~= nil then return file end
  local list = Pages.file(book, path:match("^(%w+)/") or "")
  if list == nil then return nil, Failure.new(path .. ": there is no such page") end
  return { type = list.type, data = list.data, lost = true }
end

--- Writes the pages of `book` in the folder `folder`, where the rules of _redirects look for them: `docs/cosmic.csv.html`
--- and `text/docs/cosmic.csv.md` for the address docs/cosmic.csv, and in each folder `404.html`, the list of its kind, for the names that have no
--- page. How many pages there are, or nil and why not.
function Pages.write(book: Pages.Book, folder: string): (integer) | (nil, Failure)
  local count = 0
  local function put(path: string, from: string): (true) | (nil, Failure)
    local file = assert(Pages.file(book, from))
    return Fs.write(folder .. "/" .. path, file.data)
  end
  for _, one in ipairs(KINDS) do
    for _, at in ipairs({ one[1]!, "text/" .. one[1]! }) do
      local made, unmade = Fs.mkdirs(folder .. "/" .. at)
      if made == nil then return nil, unmade end
      local wrote, unwritten = put(at .. "/404.html", one[1]!)
      if wrote == nil then return nil, unwritten end
    end
  end
  for address in pairs(book.pages) do
    for from, path in pairs({ [address] = address .. ".html", [address .. ".md"] = (if address:find("/", 1, true) ~= nil then "text/" else "" end) .. address .. ".md" }) do
      local wrote, unwritten = put(path, from)
      if wrote == nil then return nil, unwritten end
    end
    count = count + 1
  end
  local tries, untried = Fs.mkdirs(folder .. "/text/try")
  if tries == nil then return nil, untried end
  for name in pairs(book.programs) do
    local wrote, unwritten = put("text/try/" .. name .. ".txt", "try/" .. name .. ".txt")
    if wrote == nil then return nil, unwritten end
  end
  local wrote, unwritten = put("names.json", "names.json")
  if wrote == nil then return nil, unwritten end
  return count
end

return Pages
