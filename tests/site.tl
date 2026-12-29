--- Answers with the site (`cosmic cmd/site make`) as Cloudflare does.

local Fs = require("cosmic.fs")
local Server = require("cosmic.http.server")
local String = require("cosmic.string")

--- The site.
local SITE <const> = "o/site"

local TYPES <const>: {string: string} = {
  html = "text/html; charset=utf-8", js = "text/javascript", mjs = "text/javascript", css = "text/css", wasm = "application/wasm",
  json = "application/json", woff2 = "font/woff2", png = "image/png", svg = "image/svg+xml", webmanifest = "application/manifest+json", md = "text/markdown; charset=utf-8",
}

--- Reads the rules of `_redirects`: for each the parts of its address, where it goes, and the status.
local record Move
  from: {string}
  to: string
  status: integer
end

local function moves(): {Move}
  local out: mut {Move} = {}
  for line in String.lines(assert(Fs.read(SITE .. "/_redirects"))) do
    local from, to, status = line:match("^(/%S*) (%S+) (%d+)$")
    if from ~= nil and to ~= nil then
      out[#out + 1] = { from = String.split(from, "/"), to = to, status = assert(math.tointeger(tonumber(status))) }
    end
  end
  return out
end

--- Returns the address that `move` gives to the path of `parts`, or nil if it is not for that path.
local function moved(move: Move, parts: {string}): string?
  if #move.from ~= #parts then return nil end
  local to = move.to
  for i, part in ipairs(move.from) do
    local head, name, tail = part:match("^(~?):(%a+)(.*)$")
    if name == nil then
      if part ~= parts[i] then return nil end
    else
      if parts[i] == "" or not String.starts_with(parts[i]!, head!) or not String.ends_with(parts[i]!, tail!) then
        return nil
      end
      to = to:gsub(":" .. name, (parts[i]!:sub(#head! + 1, #parts[i]! - #tail!):gsub("%%", "%%%%")))
    end
  end
  return to
end

--- Reads the rules of `_headers` for paths: the path, whether longer ones count too, and the headers.
local record Rule
  path: string
  more: boolean
  add: mut {{string}}
end

local function rules(): {Rule}
  local out: mut {Rule} = {}
  for line in String.lines(assert(Fs.read(SITE .. "/_headers"))) do
    local name, value = line:match("^%s+([^:]+):%s*(.*)$")
    if name ~= nil then
      local add = out[#out]!.add
      add[#add + 1] = { name, value! }
    elseif line ~= "" then
      out[#out + 1] = { path = (line:gsub("%*$", "")), more = String.ends_with(line, "*"), add = {} }
    end
  end
  return out
end

local record Site
end

--- Returns the function that answers for a path with the site, by its own rules.
function Site.answers(): function(asked: string): Server.Reply
  local goes, adds = moves(), rules()
  local function file(name: string): string?
    local there = Fs.stat(SITE .. name)
    return if there ~= nil and there.kind == "file" then SITE .. name else nil end
  end
  return function(asked: string): Server.Reply
    local headers: mut {string: string} = {}
    for _, rule in ipairs(adds) do
      if rule.path == asked or (rule.more and String.starts_with(rule.path, "/") and String.starts_with(asked, rule.path)) then
        for _, one in ipairs(rule.add) do
          headers[one[1]!] = one[2]!
        end
      end
    end
    local name = asked
    for _, move in ipairs(goes) do
      local to = moved(move, String.split(asked, "/"))
      if to ~= nil then
        if move.status > 300 then
          headers["Location"] = to
          return { status = move.status, headers = headers }
        end
        name = to
        break
      end
    end
    local found = file(name)
    local sent = found or file((name:gsub("/[^/]*$", "")) .. "/404.html") or assert(file("/404.html"))
    headers["Content-Type"] = TYPES[sent:match("%.(%w+)$") or ""] or "text/plain; charset=utf-8"
    return { status = if found ~= nil then 200 else 404 end, headers = headers, body = assert(Fs.read(sent)) }
  end
end

return Site
