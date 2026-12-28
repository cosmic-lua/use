--- Serves the page from this tree while a person or an agent edits it: `bin/cosmic cmd/dev/main.tl [PORT]`, from the root of this repository.
---
--- The files are served as they are, without a version. dev.js in the page follows this server. A saved stylesheet takes the place of the old one,
--- and any other saved file loads the page again. The Teal of the page is checked beside that, and the page shows its faults.
---
--- After a change in `cmd/dev/`, in `site/` or of cosmic, this makes what depends on it and starts itself again. With COSMIC_TOOL, that cosmic can be one of a
--- checkout: a change of its Teal builds it too, and `bin/zig build` there is enough after a change of its C.

local Apps = require("site.apps")
local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Env = require("cosmic.env")
local Files = require("site.files")
local Fs = require("cosmic.fs")
local Made = require("site.made")
local Net = require("cosmic.net")
local Poll = require("cosmic.poll")
local Proc = require("cosmic.proc")
local Rules = require("site.rules")
local Sse = require("cosmic.web.sse")
local String = require("cosmic.string")
local Watch = require("cosmic.watch")
local Web = require("cosmic.web")

--- The launcher. It runs the cosmic of the pin, or the one that COSMIC_TOOL names.
local TOOL <const>, PIN <const> = "bin/cosmic", "bin/cosmic.pin"
--- The folders of a checkout of cosmic that its tool and the page are built from.
local COSMIC <const>: {string} = { "cmd", "cosmic", "internal", "js", "lang" }
--- What the server adds to each page.
local SCRIPT <const> = "cmd/dev/static/dev.js"
--- The stylesheets that a page of the site links.
local STYLES <const>: {string: boolean} = { [Files.UI .. "/style.css"] = true, [Files.UI .. "/home/style.css"] = true, [Files.UI .. "/pages.css"] = true }
--- An editor writes a file in more than one step. This is how long the server waits for the rest.
local SETTLE_NS <const> = Clock.ms(10)

--- Returns the folder of the checkout whose cosmic runs here, or nil.
local function checkout(): string?
  local tool = Env.get("COSMIC_TOOL")
  if tool == nil then return nil end
  local root = Fs.dirname(Fs.dirname(tool))
  return if Fs.stat(root .. "/build.zig") ~= nil then root else nil end
end

--- What a look at the files found: the size and the time of each file, and the folders to watch.
local record Look
  files: {string: string}
  folders: {string}
  --- The time of the newest file of the checkout of cosmic, in seconds.
  newest: integer
end

local function looked(root: string?): Look
  local files: mut {string: string} = {}
  local folders: mut {string: boolean} = {}
  local newest = 0
  local function add(path: string): integer
    local found = Fs.stat(path)
    if found == nil then return 0 end
    files[path] = ("%d %d.%09d"):format(found.size, found.mtime, found.mtime_ns)
    return found.mtime
  end
  local function each(folder: string, wanted: function(string): boolean): integer
    local last = 0
    folders[folder] = true
    for _, name in ipairs((assert(Fs.walk(folder)))) do
      local path, base = folder .. "/" .. name, Fs.basename(name)
      folders[Fs.dirname(path)] = true
      -- The others are what an editor puts beside an open file.
      if wanted(name) and base:find("^[.#]") == nil and base:find("~$") == nil and base ~= "4913" then
        last = math.max(last, add(path))
      end
    end
    return last
  end
  local function any(_name: string): boolean return true end
  each(Files.UI, any)
  each("cmd/dev", any)
  each("site", any)
  if root ~= nil then
    for _, name in ipairs(COSMIC) do
      newest = math.max(newest, each(root .. "/" .. name, function(file: string): boolean
        return file:find("%.m?js$") ~= nil or (String.ends_with(file, ".tl") and not String.ends_with(file, "_test.tl"))
      end))
    end
  end
  for _, path in ipairs({ PIN, assert(Proc.executable()) }) do
    folders[Fs.dirname(path)] = true
    add(path)
  end
  local list: mut {string} = {}
  for folder in pairs(folders) do
    list[#list + 1] = folder
  end
  table.sort(list)
  return { files = files, folders = list, newest = newest }
end

--- Returns the files that are new, changed or gone.
local function changed(before: {string: string}, now: {string: string}): {string}
  local out: mut {string} = {}
  for path, is in pairs(now) do
    if before[path] ~= is then out[#out + 1] = path end
  end
  for path in pairs(before) do
    if now[path] == nil then out[#out + 1] = path end
  end
  table.sort(out)
  return out
end

--- Runs the cosmic of the launcher with `words`. Returns what it printed if it failed, or "".
local function refused(words: {string}): string
  local result, why = Child.run({ TOOL, table.unpack(words) }, { stdout = "capture", stderr = "stdout", timeout_ns = Clock.seconds(600) })
  if result == nil then return tostring(why) end
  return if Child.shell_status(result) == 0 then "" else result.stdout or "" end
end

--- What a page compares with what it has: it loads again if `page` differs, and loads its stylesheets again if `css` differs. `trouble` has the
--- faults to show.
local record Now
  mut page: integer
  mut css: integer
  mut trouble: string
end

--- Serves the page at `port` of this computer until the person stops it. With port 0 the system chooses one.
local function serve(port: integer)
  local root = checkout()
  local look = looked(root)
  local at = Made.at()
  if at == nil or at < look.newest then
    print("making the parts of cosmic")
    Made.make()
  end

  -- The numbers of an earlier start never equal these.
  local began = Clock.now_ns() // 1000000
  local now: Now = { page = began, css = began, trouble = "" }
  --- The faults of the programs of the page, and those of `site/` or of cosmic.
  local ui_trouble, own_trouble = "", ""
  local held, rules = Files.held(), Rules.read(Files.REDIRECTS)
  local hub = Sse.new_hub({ replay = 0 })
  local again = false
  local headers: mut {string: string} = {}
  for name, value in Files.HEADERS:gmatch("\n  ([%w-]+): ([^\n]+)") do
    headers[name] = value
  end

  local function told(): Sse.Event
    return Sse.json("now", { page = tostring(now.page), css = tostring(now.css), trouble = now.trouble })
  end
  local function tell()
    now.trouble = own_trouble .. ui_trouble
    hub:publish("now", told())
  end

  --- Returns the file here for `name` of the site, or nil.
  local function file_of(name: string): string?
    if Files.AT_ROOT[name] == true or name == "index.html" then return Files.UI .. "/" .. name end
    if held[name] ~= nil then return held[name] end
    local page = Files.OUT .. "/pages/" .. name
    local found = Fs.stat(page)
    return if found ~= nil and found.kind == "file" then page else nil end
  end

  local function answer(req: Web.Request): Web.Response
    local led = Rules.led(rules, "/" .. table.concat(req.segments, "/") .. (if req.trailing and #req.segments > 0 then "/" else "" end))
    local to = led.to
    if led.status ~= 200 then return Web.redirect(to, { status = led.status }) end
    local path = file_of(to:sub(2))
    -- An address without a page shows 404.html of its folder, or else the page itself.
    local shown = path or file_of(((Fs.dirname(to) .. "/404.html"):gsub("^/+", ""))) or (Files.UI .. "/index.html")
    if String.ends_with(shown, ".html") then
      local script = ('<script type="module" src="/dev/dev.js?page=%d&amp;css=%d"></script>\n'):format(now.page, now.css)
      local html = Files.placed(assert(Fs.read(shown)), held, "/"):gsub('<link rel="icon"', script .. "%0", 1)
      local all: mut {string: string} = { ["Content-Type"] = "text/html; charset=utf-8", ["Cache-Control"] = "no-store" }
      for name, value in pairs(headers) do
        all[name] = value
      end
      return { status = if path == nil then 404 else 200 end, headers = all, body = html }
    end
    -- The address of a part of cosmic ends with its hash.
    return Web.file(req, shown, { headers = headers, cache_control = if String.starts_with(to, "/cosmic/") and req.query_string ~= "" then "max-age=31536000, immutable" else "no-cache" end })
  end

  local app = Web.app({
    builtin = false,
    trailing_slash = "strict",
    hubs = { hub },
    routes = {
      Web.get("/dev/dev.js", function(req: Web.Request): Web.Response
        return Web.file(req, SCRIPT, { headers = headers })
      end),
      Web.get("/dev/events", function(req: Web.Request): Web.Response
        return Sse.EventStream(req, assert(hub:subscribe({ "now" })), { retry_ms = 200, initial = { told() } })
      end),
      Web.get("/", answer),
      Web.get("/*path", answer),
    },
  })

  --- Checks the programs of the page, at the start and after each `wake`.
  local function checking(wake: Poll.Notifier, due: function(): boolean)
    while true do
      while due() do
        local start = Clock.monotonic_ns()
        local ok, why = Apps.check()
        ui_trouble = if ok == nil then tostring(why) else "" end
        print((if ok == nil then ui_trouble .. "\nthe programs of the page have faults" else "the programs of the page are checked" end) ..
            (" (%d ms)"):format((Clock.monotonic_ns() - start) // 1000000))
        if own_trouble .. ui_trouble ~= now.trouble then tell() end
      end
      if wake:wait() == nil then return end
    end
  end

  assert(Web.serve(app, { server = {
    listeners = { Net.tcp("127.0.0.1", port) },
    grace_ns = 0,
    on_ready = function(addresses: {Net.Address}, server: Net.Server)
      port = assert(addresses[1]).port or port
      print("the page is at http://localhost:" .. tostring(port) .. "/")
      local wake, due = Poll.notifier(), true
      local checks = Poll.spawn(function()
        checking(wake, function(): boolean
          local is = due
          due = false
          return is
        end)
      end)

      --- Acts on the files in `paths`, which changed.
      local function took(paths: {string})
        local own, cosmic, teal, page = false, false, false, false
        for _, path in ipairs(paths) do
          print("changed: " .. path)
          if STYLES[path] == true then
            now.css = now.css + 1
          elseif String.starts_with(path, Files.UI .. "/") then
            page = true
            if String.ends_with(path, ".tl") then teal = true end
          elseif path == SCRIPT then
            page = true
          else
            own = true
            if path == "site/made.tl" or path == "site/pages.tl" or (not String.starts_with(path, "cmd/dev/") and not String.starts_with(path, "site/")) then
              cosmic = true
            end
          end
        end
        if own then
          own_trouble = refused({ "check" })
          if own_trouble == "" and cosmic then
            own_trouble = refused({ "cmd/site/main.tl", "make" })
          end
          if own_trouble == "" then
            again = true
            server:stop()
            return
          end
          print(own_trouble)
        end
        if page then
          held = Files.held()
          now.page = now.page + 1
        end
        tell()
        if teal then
          due = true
          wake:notify_all()
        end
      end

      local follow = Poll.spawn(function()
        while true do
          local watch <close> = assert(Watch.open(look.folders))
          -- What changed before the watch began counts too.
          repeat
            assert(Clock.sleep(SETTLE_NS))
            local is = looked(root)
            local paths, same = changed(look.files, is.files), table.concat(is.folders, "\n") == table.concat(look.folders, "\n")
            look = is
            if #paths > 0 then took(paths) end
          until again or not same or watch:wait() == nil
          if again or app:stopping() then return end
        end
      end)
      app:on_stop(function()
        checks:cancel()
        follow:cancel()
      end)
    end,
  } }))
  if again then error(tostring(Proc.exec({ TOOL, "cmd/dev/main.tl", tostring(port) }))) end
end

return function(argv: {string}): integer
  local port = math.tointeger(tonumber(argv[1] or "8190"))
  if port == nil or #argv > 1 then
    local _, _ = Fs.stderr:write("usage: cmd/dev/main.tl [PORT]\n")
    return 2
  end
  serve(port)
  return 0
end
