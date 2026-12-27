--- Serves the desktop from this tree while a person edits it: `cosmic dev.tl [PORT]`, at http://localhost:8088.
---
--- The page comes from the files as they are, and the terminals run the cosmic that runs this. A saved file loads the open page again
--- ([`dev.js`]). Teal of the node behind the page is built first, and what does not compile is shown in the page.
--- `_redirects` and a file that was removed need a start of this too.
---
--- [`dev.js`]: dev.js

local Clock = require("cosmic.clock")
local Defer = require("cosmic.defer")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Mime = require("cosmic.mime")
local Net = require("cosmic.net")
local Programs = require("web.programs")
local Server = require("cosmic.http.server")
local Site = require("web.server")
local String = require("cosmic.string")

local PAGE <const> = "page"
--- Where the modules of the node lie.
local ROOTS <const>: {string} = { "cmd/node", "node" }
--- How often the files are looked at, and how long a page's question waits for a change.
local EVERY_NS <const>, HELD_NS <const> = Clock.ms(200), Clock.seconds(20)

--- What each file under `root` was when it was looked at.
local function looked(root: string, follow: boolean, wanted: function(string): boolean): {string: string}
  local out: mut {string: string} = {}
  for _, name in ipairs(assert(Fs.walk(root, { follow = follow }))) do
    local path = root .. "/" .. name
    if wanted(path) then
      local found = Fs.stat(path)
      if found ~= nil then
        out[path] = ("%d:%d.%09d"):format(found.size, found.mtime, found.mtime_ns)
      end
    end
  end
  return out
end

--- The files of the page.
local function page_files(): {string: string}
  return looked(PAGE, true, function(path: string): boolean
    -- What an editor puts beside a file while it is open.
    local name = Fs.basename(path)
    return not String.starts_with(name, ".") and not String.starts_with(name, "#") and not String.ends_with(name, "~") and name ~= "4913"
  end)
end

--- The modules of the node.
local function module_files(): {string: string}
  local out: mut {string: string} = {}
  for _, root in ipairs(ROOTS) do
    for path, was in pairs(looked(root, false, function(path: string): boolean
      return String.ends_with(path, ".tl") and not String.ends_with(path, "_test.tl")
    end)) do
      out[path] = was
    end
  end
  return out
end

--- The files that are new or another in `now`.
local function moved(before: {string: string}, now: {string: string}): {string}
  local out: mut {string} = {}
  for path, is in pairs(now) do
    if before[path] ~= is then out[#out + 1] = path end
  end
  table.sort(out)
  return out
end

local folder = assert(Fs.mkdtemp("use-dev-"))
local _ <close> = Defer.new(function() local _, _ = Fs.remove_tree(folder) end)
assert(Programs.cosmic(folder))

--- What an open page compares: it loads again where `page` is another, and lays its styles anew where `css` is. `trouble` is what does not compile.
local record Now
  mut page: integer
  mut css: integer
  mut trouble: string
  --- How often `trouble` changed.
  mut troubles: integer
end

--- Numbers of an earlier start of this are never those of this one.
local began = Clock.now_ns() // 1000000
local now: Now = { page = began, css = began, trouble = "", troubles = 0 }

--- Builds the node: whether it is another now.
local function built(): boolean
  local start = Clock.monotonic_ns()
  local ok, why = Programs.node(folder)
  local trouble = if ok == nil then tostring(why) else "" end
  if trouble ~= now.trouble then now.trouble, now.troubles = trouble, now.troubles + 1 end
  print((if ok == nil then "the node is refused\n" .. trouble else "the node is built" end) ..
      " (" .. tostring((Clock.monotonic_ns() - start) // 1000000) .. " ms)")
  return ok ~= nil
end

local page_was, modules_were = page_files(), module_files()
if not built() then error("the node does not build", 0) end
local last = Clock.monotonic_ns()

--- Takes what was saved since the last look.
local function look()
  if Clock.monotonic_ns() - last < EVERY_NS then return end
  local page_is, modules_are = page_files(), module_files()
  local again = false
  for _, path in ipairs(moved(page_was, page_is)) do
    if String.ends_with(path, ".css") then now.css = now.css + 1 else again = true end
  end
  if #moved(modules_were, modules_are) > 0 and built() then again = true end
  page_was, modules_were = page_is, modules_are
  if again then now.page = now.page + 1 end
  last = Clock.monotonic_ns()
end

--- The files that the page has from cosmic.
local MADE <const>: {string: boolean} = { ["core.wasm"] = true, ["launcher.bin"] = true, ["host.mjs"] = true, ["worker_http.mjs"] = true }

local source: Site.Source = {
  database = function(name: string): (string) | (nil, Failure)
    return Fs.read(folder .. "/" .. name .. ".db")
  end,
  book = function(): (string) | (nil, Failure) return Fs.read(folder .. "/book.json") end,
  cosmic = function(): string? return nil end,
  file = function(path: string): (Site.File) | (nil, Failure)
    local data, why = Fs.read(if path == "dev.js" then path elseif MADE[path] == true then folder .. "/" .. path else PAGE .. "/" .. path end)
    if data == nil then return nil, why end
    if path == "index.html" then
      local script = ('<script type="module" src="/dev.js?page=%d&amp;css=%d"></script>\n'):format(now.page, now.css)
      data = data:gsub("<main ", script .. "%0", 1)
    end
    return { type = Mime.of(path), data = data }
  end,
}
local answer = Site.answering(source, print)

--- Answers `/dev/changes` once something is another than the page knows, or after a while.
local function changes(query: string): Server.Reply
  local since = Clock.monotonic_ns()
  while true do
    look()
    local known = ("page=%d&css=%d&troubles=%d"):format(now.page, now.css, now.troubles)
    if known ~= query or Clock.monotonic_ns() - since > HELD_NS then break end
    assert(Clock.sleep(EVERY_NS))
  end
  return { status = 200, headers = { ["Content-Type"] = "application/json", ["Cache-Control"] = "no-store" },
    body = assert(Json.encode({ page = tostring(now.page), css = tostring(now.css), trouble = now.trouble, troubles = now.troubles })) }
end

local port = math.tointeger(tonumber(arg[1] or "8088"))
if port == nil then error("dev.tl [PORT]", 0) end
assert(Server.serve({
  listeners = { Net.tcp("127.0.0.1", port) },
  -- A page that waits for a change holds no stop up.
  grace_ns = 0,
  handle = function(request: Server.Request): Server.Reply
    if request.path == "/dev/changes" then return changes(request.query) end
    -- What was saved while no page was open.
    look()
    return answer(request)
  end,
  on_ready = function()
    print("the desktop is at http://localhost:" .. tostring(port) .. "/, from " .. assert(Fs.absolute(".")) .. " (Ctrl-C stops it)")
  end,
  on_error = print,
}))
