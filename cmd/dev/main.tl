--- Serves the page from this tree while a person or an agent edits it: `bin/cosmic cmd/dev [PORT]`, from the root of this repository.
---
--- The files are served as they are, without a version. dev.js in the page follows this server. A saved stylesheet takes the place of the old one.
--- A saved app, view or text of the home folder goes to the running page, and the windows that use it show the new one. Any other saved file loads the page again. The Teal of the page is checked beside that, and the page shows its faults.
---
--- After a change in `cmd/dev/`, in `site/` or of cosmic, this makes what depends on it and starts itself again. With COSMIC_TOOL, that cosmic can be one of a
--- checkout: a change of its Teal builds it too, and `bin/zig build` there is enough after a change of its C.

local Apps = require("site.apps")
local Builds = require("site.builds")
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
local STYLES <const>: {string: boolean} = { [Files.UI .. "/style.css"] = true, [Files.UI .. "/pages.css"] = true }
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
end

--- Returns nil if a folder went away meanwhile.
local function looked(root: string?): Look?
  local files: mut {string: string} = {}
  local folders: mut {string: boolean} = {}
  local function add(path: string)
    local found = Fs.stat(path)
    if found ~= nil then
      files[path] = ("%d %d.%09d"):format(found.size, found.mtime, found.mtime_ns)
    end
  end
  local function each(folder: string, wanted: function(string): boolean): boolean
    folders[folder] = true
    local names = Fs.walk(folder, { skip = function(name: string, _base: string, kind: Fs.Kind): boolean
      if folder == Files.UI and Files.beside(name) then return true end
      if kind == "dir" then folders[folder .. "/" .. name] = true end
      return false
    end })
    for _, name in ipairs(names or {}) do
      if wanted(name) and not Files.stray(name) then
        add(folder .. "/" .. name)
      end
    end
    return names ~= nil
  end
  for _, folder in ipairs({ Files.UI, "cmd/dev", "site" }) do
    if not each(folder, function(_name: string): boolean return true end) then return nil end
  end
  if root ~= nil then
    for _, name in ipairs(COSMIC) do
      if not each(root .. "/" .. name, function(file: string): boolean
        return file:find("%.m?js$") ~= nil or (String.ends_with(file, ".tl") and not String.ends_with(file, "_test.tl"))
      end) then return nil end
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
  return { files = files, folders = list }
end

--- The apps and files of the home folder that other programs use too, so the page loads again after a change.
local WHOLE <const>: {string: boolean} = { windows = true, Agent = true, win = true, ["agent.md"] = true, ["start.sh"] = true }

--- Returns the name in the home folder of the file at `path` if the running page can take a new version of it, or nil.
local function home_name(path: string): string?
  local name = path:match("^" .. Files.UI .. "/home/(.+)$")
  if name == nil or String.starts_with(name, "lib/") or WHOLE[name:match("^apps/(%w+)/") or name] == true then
    return nil
  end
  return name
end

--- Whether the file at `path` belongs to this program.
local function ours(path: string): boolean
  return String.starts_with(path, "cmd/dev/") or String.starts_with(path, "site/")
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

--- What a page compares with what it has: it loads again if `page` differs, and loads its stylesheets again if `css` differs. `home` has the
--- number of the last change of each file of the home folder that changed since the page began, by its name. `trouble` has the faults to show.
local record Now
  mut page: integer
  mut css: integer
  mut home: mut {string: integer}
  mut trouble: string
end

--- Serves the page at `port` of this computer until the person stops it. With port 0 the system chooses one.
local function serve(port: integer)
  local root = checkout()
  local look = assert(looked(root), "a folder of the page went away")
  if not Made.current() then
    print("making the parts of cosmic")
    Made.make()
  end

  -- The numbers of an earlier start never equal these.
  local began = Clock.now_ns() // 1000000
  local now: Now = { page = began, css = began, home = {}, trouble = "" }
  --- The faults of the programs of the page, and those of `site/` or of cosmic.
  local ui_trouble, own_trouble = "", ""
  local rules = Rules.read(Files.REDIRECTS)
  --- The files of the page, or nil after a change, until a page asks for one.
  local held: {string: string}? = nil
  local function files(): {string: string}
    held = held or Files.held()
    return held!
  end
  --- How many files of the home folder changed since the start.
  local came = 0
  local hub = Sse.new_hub({ replay = 0 })
  local again = false
  local headers: mut {string: string} = {}
  for name, value in Files.HEADERS:gmatch("\n  ([%w-]+): ([^\n]+)") do
    headers[name] = value
  end

  local function told(): Sse.Event
    return Sse.json("now", { page = tostring(now.page), css = tostring(now.css), home = now.home, trouble = now.trouble })
  end
  local function tell()
    now.trouble = own_trouble .. ui_trouble
    hub:publish("now", told())
  end

  --- Returns the file here for `name` of the site, or nil.
  local function file_of(name: string): string?
    local here = files()[name]
    if here ~= nil then return here end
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
      local script = ('<script type="module" src="/dev/dev.js?page=%d&amp;css=%d&amp;came=%d"></script>\n'):format(now.page, now.css, came)
      local html = assert(Fs.read(shown)):gsub('<link rel="icon"', script .. "%0", 1)
      local all: mut {string: string} = { ["Content-Type"] = "text/html; charset=utf-8", ["Cache-Control"] = "no-store" }
      for name, value in pairs(headers) do
        all[name] = value
      end
      return { status = if path == nil then 404 else 200 end, headers = all, body = html }
    end
    -- The address of a part of cosmic ends with its hash.
    return Web.file(req, shown, { headers = headers, cache_control = if String.starts_with(to, "/program/") and req.query_string ~= "" then "max-age=31536000, immutable" else "no-cache" end })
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
      Web.get("/home.js", function(_: Web.Request): Web.Response
        local all: mut {string: string} = { ["Content-Type"] = "text/javascript; charset=utf-8", ["Cache-Control"] = "no-cache" }
        for name, value in pairs(headers) do
          all[name] = value
        end
        return { status = 200, headers = all, body = Files.home() }
      end),
      Web.get("/builds.wasm", function(_: Web.Request): Web.Response
        -- cosmic keeps what it compiled, so this compiles only what changed. The page shows a fault itself.
        local file = Files.OUT .. "/builds"
        local ok, _ = pcall(Builds.make, Files.UI, file)
        local all: mut {string: string} = { ["Content-Type"] = "application/wasm", ["Cache-Control"] = "no-store" }
        for name, value in pairs(headers) do
          all[name] = value
        end
        return { status = if ok then 200 else 500 end, headers = all, body = if ok then assert(Fs.read(file)) else "" end }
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

      --- Whether this must start itself again, and whether the parts of cosmic must be made before that.
      local own, cosmic = false, false
      --- Acts on the files in `paths`, which changed.
      local function took(paths: {string})
        local teal, page = false, false
        for _, path in ipairs(paths) do
          print("changed: " .. path)
          if STYLES[path] == true then
            now.css = now.css + 1
          elseif home_name(path) ~= nil and Fs.stat(path) ~= nil and held ~= nil and held![path:sub(#Files.UI + 2)] ~= nil then
            came = came + 1
            now.home[home_name(path)!] = came
            if String.ends_with(path, ".tl") then teal = true end
          elseif String.starts_with(path, Files.UI .. "/") then
            page = true
            if String.ends_with(path, ".tl") then teal = true end
          elseif path == SCRIPT then
            page = true
          else
            own = true
            if path == "site/made.tl" or path == "site/pages.tl" or path == "site/theme.tl" or not ours(path) then
              cosmic = true
            end
          end
        end
        if own then
          own_trouble = refused({ "check" })
          if own_trouble == "" and cosmic then
            own_trouble = refused({ "cmd/site", "make" })
          end
          if own_trouble == "" then
            -- A program saved since the check can have a fault, and would not start. The next turn checks it.
            local is = looked(root)
            for _, path in ipairs(if is ~= nil then changed(look.files, is.files) else { "site/" } end) do
              if ours(path) then return end
            end
            again = true
            server:stop()
            return
          end
          print(own_trouble)
        end
        if page then
          held = nil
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
            local is: Look? = nil
            repeat
              if Clock.sleep(SETTLE_NS) == nil then return end
              is = looked(root)
            until is ~= nil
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
  if again then error(tostring(Proc.exec({ TOOL, "cmd/dev", tostring(port) }))) end
end

return function(argv: {string}): integer
  local port = math.tointeger(tonumber(argv[1] or "8190"))
  if port == nil or #argv > 1 then
    local _, _ = Fs.stderr:write("usage: cmd/dev [PORT]\n")
    return 2
  end
  serve(port)
  return 0
end
