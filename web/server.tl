--- The site, as cmd/use and [`dev.tl`] serve it: which file answers an address, and the programs that the page runs.
---
--- A program is a bare core for wasm, which all of them share, and a database in parts ([`web.parts`]).
--- @tree

local Failure = require("cosmic.failure")
local Pages = require("web.pages")
local Server = require("cosmic.http.server")

local record Site
  --- What is served at a path.
  record File
    type: string
    data: string
    gzip?: string
    --- Set where the path has no page, and this says so.
    lost?: boolean
  end
  --- Where the site comes from.
  record Source
    --- The file of the page, or of a program in its folder, at a path, or nil and why there is none.
    file: function(path: string): (File) | (nil, Failure)
    --- What the pages to read are made of ([`Pages.read`]). It is asked for once.
    book: function(): (string) | (nil, Failure)
  end
  --- Where a person finds the page served at `shown`.
  named: function(shown: string): string
  --- What answers a request. `say` takes each line of trouble.
  answering: function(source: Source, say: function(line: string)): function(Server.Request): Server.Reply
end

local type File = Site.File

--- The address of this machine that a page is at by name: a browser gives a passkey to a page with a name alone, and keeps
--- the files of the two apart.
local LOOPBACK <const> = "^127%.0%.0%.1(:?%d*)$"

function Site.named(shown: string): string
  return (shown:gsub(LOOPBACK, "localhost%1"))
end

--- What gives each file, from `source`: the pages to read are read once.
local function files(source: Site.Source): function(path: string): (File) | (nil, Failure)
  local pages: Pages.Book? = nil
  return function(path: string): (File) | (nil, Failure)
    if Pages.holds(path) then
      local book, why = pages, nil
      if book == nil then
        local text, unread = source.book()
        if text == nil then return nil, unread end
        book, why = Pages.read(text)
        if book == nil then return nil, why end
        pages = book
      end
      local text, none = Pages.found(book, path)
      if text == nil then return nil, none end
      return { type = text.type, data = text.data, lost = text.lost }
    end
    return source.file(path)
  end
end

--- Whether the page of the desktop answers an address, by the rules that the published site has too (`_redirects` beside the page). It reads its own address:
--- /your/NAME opens a scene of node/story.tl, /invite the window that asks for an invite to the store, and /try/NAME an example.
local function answered(source: Site.Source): function(address: string): boolean
  local patterns: mut {string} = {}
  for address in assert(source.file("_redirects")).data:gmatch("\n(%S+) /index%.html 200") do
    patterns[#patterns + 1] = "^" .. address:gsub("%-", "%%-"):gsub(":%w+", "[^/]+") .. "$"
  end
  return function(address: string): boolean
    for _, pattern in ipairs(patterns) do
      if address:find(pattern) ~= nil then return true end
    end
    return false
  end
end

function Site.answering(source: Site.Source, say: function(line: string)): function(Server.Request): Server.Reply
  local file, is_page = files(source), answered(source)
  return function(request: Server.Request): Server.Reply
    if request.method ~= "GET" and request.method ~= "HEAD" then
      return { status = 405, headers = { ["Allow"] = "GET, HEAD" }, body = "" }
    end
    local path = request.path:sub(2)
    if is_page(request.path) and not Pages.holds(path) then
      local host = request.headers["host"] or ""
      if Site.named(host) ~= host then
        local asked = if request.query == "" then path else path .. "?" .. request.query end
        return { status = 307, headers = { ["Location"] = "http://" .. Site.named(host) .. "/" .. asked, ["Cache-Control"] = "no-store" }, body = "" }
      end
      path = "index.html"
    end
    local found, why = file(path)
    if found == nil then
      say(tostring(why))
      return { status = 404, headers = { ["Content-Type"] = "text/plain" }, body = "not found\n" }
    end
    local headers: mut {string: string} = { ["Content-Type"] = found.type, ["Cache-Control"] = "no-cache",
      ["X-Content-Type-Options"] = "nosniff", ["Vary"] = "Accept-Encoding" }
    local zipped = found.gzip
    if zipped ~= nil and Server.encoding(request.headers["accept-encoding"], { "gzip" }) == "gzip" then
      headers["Content-Encoding"] = "gzip"
      return { status = 200, headers = headers, body = zipped }
    end
    return { status = if found.lost == true then 404 else 200 end, headers = headers, body = found.data }
  end
end

return Site
