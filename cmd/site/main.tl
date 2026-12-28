--- Makes and checks the site https://use.cosmic.as, from the root of this repository:
---
--- - `bin/cosmic cmd/site/main.tl make` puts in o/parts the parts of cosmic that the page runs, and the pages of the documentation;
--- - `bin/cosmic cmd/site/main.tl lay` lays out in o/site the files of the site, with Cloudflare's rules for them, and prints the version;
--- - `bin/cosmic cmd/site/main.tl keep SITE` adds the version that the page at SITE has now, for people who have it open;
--- - `bin/cosmic cmd/site/main.tl check` checks the Teal programs of the page.
---
--- The page and all that it loads lie in a folder named by a hash of their content, their version. So a browser never mixes the files of two
--- versions, and can keep each file. `files.json` in that folder lists the files with their sizes.

local Apps = require("site.apps")
local Builds = require("site.builds")
local Clock = require("cosmic.clock")
local Files = require("site.files")
local Fs = require("cosmic.fs")
local Hash = require("cosmic.hash")
local Http = require("cosmic.http")
local Json = require("cosmic.json")
local Made = require("site.made")
local Poll = require("cosmic.poll")
local Shape = require("cosmic.shape")
local String = require("cosmic.string")

--- The maximum size of a file at Cloudflare.
local FILE_MOST <const> = 25 * 1024 * 1024
--- Cloudflare's rules for the headers. `no-transform` keeps Cloudflare from writing its own script into a page.
local HEADERS <const> = Files.HEADERS .. [[
https://cosmic-desktop.cosmic-as.workers.dev/*
  X-Robots-Tag: noindex
]]
local PAGES <const>: {string} = { "/", "/index.html", "/invite", "/your*", "/try/*", "/docs*", "/errors*", "/guides*", "/help*", "/sign-in*" }
--- The scripts that the page and its worker load at each start.
local SCRIPTS <const>: {string} = { "app.js", "measure.js", "talk.js", "voice.js", "passkey.mjs", "worker.js", "host.mjs", "keys.mjs", "worker_http.mjs", "lock.js", "github.js", "tailnet.js" }

local function put(path: string, data: string)
  assert(Fs.mkdirs(Fs.dirname(path)))
  assert(Fs.write(path, data))
end

--- Makes the folder of this version in `dir`, unless it is there. Returns its name.
local function version_in(dir: string): string
  local held = Files.held()
  -- A change of the files outside the folder is a new version too, so that a browser stores them again.
  local all: mut {string: string} = { ["builds.tl"] = "site/builds.tl" }
  for name in pairs(Files.PAGES) do
    all[name] = Files.UI .. "/" .. name
  end
  for name in pairs(Files.AT_ROOT) do
    all[name] = Files.UI .. "/" .. name
  end
  for name, path in pairs(held) do
    all[name] = path
  end
  local version = Hash.hex_sha256(Files.hashes(all)):sub(1, 10)
  local to = dir .. "/" .. version
  if assert(Fs.status(to)).exists then return version end
  -- An interrupted run leaves no folder with the name of a version.
  local making = dir .. ".making"
  assert(Fs.remove_tree(making))
  local sizes: mut {string: integer} = {}
  local function add(name: string, data: string)
    assert(#data <= FILE_MOST, name .. " is too large for Cloudflare")
    put(making .. "/" .. name, data)
    sizes[name] = #data
  end
  for name, path in pairs(held) do
    add(name, assert(Fs.read(path)))
  end
  -- Cloudflare compresses a file with this ending.
  add("cosmic/builds.wasm", Builds.made(Files.UI))
  put(making .. "/files.json", assert(Json.encode(sizes)))
  assert(Fs.rename(making, to))
  return version
end

--- Writes Cloudflare's rules for the headers of the site in `dir`, with a rule for each version there.
local function write_headers(dir: string)
  local out: mut {string} = { HEADERS }
  for _, page in ipairs(PAGES) do
    out[#out + 1] = page .. "\n  Cache-Control: public, max-age=0, must-revalidate, no-transform\n"
  end
  for _, name in ipairs((assert(Fs.list(dir)))) do
    if name:find("^" .. ("%x"):rep(10) .. "$") ~= nil then
      out[#out + 1] = "/" .. name .. "/*\n  Cache-Control: public, max-age=31536000, immutable\n"
      -- Cloudflare compresses text only if its type says so, and does not know the type of a .tl file.
      for _, folder in ipairs({ "apps", "lib", "views" }) do
        out[#out + 1] = "/" .. name .. "/home/" .. folder .. "/*\n  Content-Type: text/plain; charset=utf-8\n"
      end
    end
  end
  assert(Fs.write(dir .. "/_headers", table.concat(out)))
end

--- Lays out the site in `dir`. Returns its version.
local function lay(dir: string): string
  assert(Fs.mkdirs(dir))
  local version = version_in(dir)
  local held, folder = Files.held(), "/" .. version .. "/"
  for name in pairs(Files.AT_ROOT) do
    put(dir .. "/" .. name, assert(Fs.read(Files.UI .. "/" .. name)))
  end
  -- Without these lines, a browser finds each script only when it has read the one that imports it.
  local ahead: mut {string} = {}
  for _, name in ipairs(SCRIPTS) do
    assert(held[name] ~= nil, name .. " is not a file of the page")
    ahead[#ahead + 1] = '<link rel="modulepreload" href="' .. name .. '">\n'
  end
  local index = Files.placed((assert(Fs.read(Files.UI .. "/index.html")):gsub("</head>", table.concat(ahead) .. "%0")), held, folder)
  put(dir .. "/index.html", index)
  -- An address without a page shows this page too.
  put(dir .. "/404.html", index)
  put(dir .. "/sign-in.html", Files.placed(assert(Fs.read(Files.UI .. "/sign-in.html")), held, folder))
  for _, name in ipairs((assert(Fs.walk(Files.OUT .. "/pages")))) do
    local data = assert(Fs.read(Files.OUT .. "/pages/" .. name))
    put(dir .. "/" .. name, if String.ends_with(name, ".html") then Files.placed(data, held, folder) else data end)
  end
  put(dir .. "/_redirects", assert(Fs.read(Files.REDIRECTS)))
  write_headers(dir)
  return version
end

--- Adds to `dir` the version that the site at `site` has now. Returns its name.
local function keep(dir: string, site: string): string
  local function got(name: string): string
    local reply = assert(Http.get(site .. name, { timeout_ns = Clock.seconds(60) }))
    assert(reply.status == 200, name .. ": " .. tostring(reply.status))
    return reply.body
  end
  local version = assert(got(""):match('src="/(%x%x%x%x%x%x%x%x%x%x)/app%.js"'), "the page at " .. site .. " names no version")
  local to, making = dir .. "/" .. version, dir .. ".before"
  if assert(Fs.status(to)).exists then return version end
  assert(Fs.remove_tree(making))
  local text = got(version .. "/files.json")
  put(making .. "/files.json", text)
  local sizes = assert(Shape.decode_into(text, Shape.map(Shape.integer)))
  local left: mut {string} = {}
  for name in pairs(sizes) do
    left[#left + 1] = name
  end
  Poll.within(function()
    local tasks: mut {Poll.Task} = {}
    for _ = 1, 8 do
      tasks[#tasks + 1] = Poll.spawn(function()
        for name in function(): string? return table.remove(left) end do
          local data = got(version .. "/" .. name)
          assert(#data == sizes[name], name .. " did not arrive complete")
          assert(Fs.within(making .. "/" .. name, making) and name:find("..", 1, true) == nil, name .. " is outside the folder")
          put(making .. "/" .. name, data)
        end
      end)
    end
    for _, task in ipairs(tasks) do
      assert(task:join())
    end
  end)
  assert(Fs.rename(making, to))
  write_headers(dir)
  return version
end

return function(argv: {string}): integer
  local what, from = argv[1], argv[2]
  if what == "make" and #argv == 1 then
    Made.make()
  elseif what == "lay" and #argv == 1 then
    print(lay(Files.SITE))
  elseif what == "keep" and from ~= nil and #argv == 2 then
    print(keep(Files.SITE, from))
  elseif what == "check" and #argv == 1 then
    local ok, why = Apps.check()
    if ok == nil then
      print(why)
      return 1
    end
  else
    local _, _ = Fs.stderr:write("usage: cmd/site/main.tl make | lay | keep SITE | check\n")
    return 2
  end
  return 0
end
