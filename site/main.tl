--- Makes and checks the site https://use.cosmic.as, from the folder `site` of this repository:
---
--- - `../bin/cosmic main.tl make` puts in ../out the parts of cosmic that the page runs, and the pages of the documentation;
--- - `../bin/cosmic main.tl lay DIR` lays out in DIR the files of the site, with Cloudflare's rules for them, and prints the version;
--- - `../bin/cosmic main.tl keep DIR SITE` adds the version that the page at SITE has now, for people who have it open;
--- - `../bin/cosmic main.tl check` checks the Teal programs of the page, each app as a tree of its own.
---
--- The page and all that it loads lie in a folder named by a hash of their content, their version. So a browser never mixes the files of two
--- versions, and can keep each file. `files.json` in that folder lists the files with their sizes.

local Apps = require("apps")
local Builds = require("builds")
local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Fs = require("cosmic.fs")
local Hash = require("cosmic.hash")
local Http = require("cosmic.http")
local Json = require("cosmic.json")
local Pages = require("pages")
local Poll = require("cosmic.poll")
local Proc = require("cosmic.proc")
local Shape = require("cosmic.shape")
local String = require("cosmic.string")

--- The modules of cosmic that the programs of a start use, beside its main module. A browser loads them, with what they require, before the start and
--- all at once. It loads any other part of cosmic when a program reads it, and the program waits for it. tests/first_load.cjs counts those waits.
local FIRST <const>: {string} = {
  "cmd.cosmic.machine", "cmd.cosmic.verb_list", "cosmic.agent.keys", "cosmic.highlight", "cosmic.markdown", "cosmic.measure", "cosmic.net", "cosmic.regex",
  "cosmic.removed", "cosmic.time", "internal.build.clock", "internal.build.code_identity", "internal.build.link_index", "internal.build.page_tool", "internal.build.run_stamp",
  "internal.build.standalone", "internal.build.work", "internal.cosmic.measure_tables",
}
--- The scripts that the page and its worker load at each start.
local SCRIPTS <const>: {string} = { "app.js", "measure.js", "talk.js", "voice.js", "passkey.mjs", "worker.js", "host.mjs", "keys.mjs", "worker_http.mjs", "lock.js", "github.js", "tailnet.js" }
--- The page, and the folder for the parts of cosmic and the pages of the documentation.
local UI <const>, OUT <const> = "../ui", "../out"
--- The maximum size of a file at Cloudflare.
local FILE_MOST <const> = 25 * 1024 * 1024
--- The files that a browser looks for at the root of the site.
local AT_ROOT <const>: {string: boolean} = { ["app.webmanifest"] = true, ["cosmic.svg"] = true, ["cosmic-192.png"] = true, ["cosmic-512.png"] = true, ["cosmic-square-512.png"] = true, ["sw.js"] = true }
--- The files of the documentation that lie beside those of the page.
local BESIDE <const>: {string} = { "pages.css", "pages.js" }
--- The two `Cross-Origin` lines separate the page from other sites, which a browser requires for memory that workers share. `no-transform` keeps
--- Cloudflare from writing its own script into a page.
local HEADERS <const> = [[
/*
  X-Content-Type-Options: nosniff
  Content-Security-Policy: frame-ancestors 'self'
  Cross-Origin-Opener-Policy: same-origin
  Cross-Origin-Embedder-Policy: require-corp
https://cosmic-desktop.cosmic-as.workers.dev/*
  X-Robots-Tag: noindex
]]
local PAGES <const>: {string} = { "/", "/index.html", "/invite", "/your*", "/try/*", "/docs*", "/errors*", "/guides*", "/help*", "/sign-in*" }

--- Runs this cosmic with `words` and returns its output.
local function ran(words: {string}): string
  local result = assert(Child.run({ assert(Proc.executable()), table.unpack(words) }, { stdout = "capture", timeout_ns = Clock.seconds(120), capture_limit = 64 << 20 }))
  assert(Child.shell_status(result) == 0, "cosmic " .. table.concat(words, " ") .. " failed")
  return result.stdout or ""
end

--- Puts the parts of cosmic and the pages of the documentation in `OUT`.
local function make()
  assert(Fs.remove_tree(OUT))
  assert(Fs.mkdirs(OUT))
  ran({ "pack", "--page", OUT .. "/page", "--first", table.concat(FIRST, ",") })
  -- Only a page that offers itself as a download needs the launcher.
  assert(Fs.remove(OUT .. "/page/launcher.bin"))
  local book = assert(Pages.read(ran({ "docs", "--book" })))
  print(assert(Pages.write(book, OUT .. "/pages")), "pages of documentation")
end

--- Returns a line with a hash and the name of each file in `names`, which are relative to `root`.
local function held(root: string, names: {string}): string
  local out: mut {string} = {}
  for _, name in ipairs(names) do
    out[#out + 1] = Hash.hex_sha256(assert(Fs.read(root .. "/" .. name))) .. "  " .. name
  end
  return table.concat(out, "\n")
end

local function put(path: string, data: string)
  assert(Fs.mkdirs(Fs.dirname(path)))
  assert(Fs.write(path, data))
end

--- Makes the folder of this version in `dir`, unless it is there. Returns its name.
local function version_in(dir: string): string
  local made = assert(Fs.walk(OUT .. "/page"))
  local ours: mut {string} = {}
  for _, name in ipairs((assert(Fs.walk(UI)))) do
    -- The page does not load its tests, nor what a run of them keeps.
    if not String.starts_with(name, "home/tests/") and not String.starts_with(name, "home/o/") then
      ours[#ours + 1] = name
    end
  end
  local version = Hash.hex_sha256(held(UI, ours) .. "\n" .. held(".", BESIDE) .. "\n" .. held(".", { "builds.tl" }) .. "\n" .. held(OUT .. "/page", made)):sub(1, 10)
  local to = dir .. "/" .. version
  if assert(Fs.status(to)).exists then return version end
  -- An interrupted run leaves no folder with the name of a version.
  local making = dir .. ".making"
  assert(Fs.remove_tree(making))
  local sizes: mut {string: integer} = {}
  local function add(as: string, data: string)
    assert(#data <= FILE_MOST, as .. " is too large for Cloudflare")
    put(making .. "/" .. as, data)
    sizes[as] = #data
  end
  local function take(root: string, name: string, as: string)
    add(as, assert(Fs.read(root .. "/" .. name)))
  end
  for _, name in ipairs(ours) do
    if AT_ROOT[name] == nil and name ~= "index.html" and name ~= "sign-in.html" then
      take(UI, name, name)
    end
  end
  for _, name in ipairs(BESIDE) do
    take(".", name, name)
  end
  for _, name in ipairs(made) do
    take(OUT .. "/page", name, if name == "core.wasm" or String.starts_with(name, "program/") then "cosmic/" .. name else name end)
  end
  -- Cloudflare compresses a file with this ending.
  add("cosmic/builds.wasm", Builds.made(UI))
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
  --- Returns `html` with the addresses of its files from the root of the site.
  local function placed(html: string): string
    return (html:gsub('( %l+=")/?([%w_./-]+%.%l+%d*)"', function(before: string, name: string): string?
      if AT_ROOT[name] == true then return before .. "/" .. name .. '"' end
      if assert(Fs.status(dir .. "/" .. version .. "/" .. name)).exists then
        return before .. "/" .. version .. "/" .. name .. '"'
      end
      return nil
    end))
  end
  for name in pairs(AT_ROOT) do
    put(dir .. "/" .. name, assert(Fs.read(UI .. "/" .. name)))
  end
  -- Without these lines, a browser finds each script only when it has read the one that imports it.
  local ahead: mut {string} = {}
  for _, name in ipairs(SCRIPTS) do
    assert(assert(Fs.status(dir .. "/" .. version .. "/" .. name)).exists, name .. " is not in ui/")
    ahead[#ahead + 1] = '<link rel="modulepreload" href="' .. name .. '">\n'
  end
  local index = placed((assert(Fs.read(UI .. "/index.html")):gsub("</head>", table.concat(ahead) .. "%0")))
  put(dir .. "/index.html", index)
  -- An address without a page shows this page too.
  put(dir .. "/404.html", index)
  put(dir .. "/sign-in.html", placed(assert(Fs.read(UI .. "/sign-in.html"))))
  for _, name in ipairs((assert(Fs.walk(OUT .. "/pages")))) do
    local data = assert(Fs.read(OUT .. "/pages/" .. name))
    put(dir .. "/" .. name, if String.ends_with(name, ".html") then placed(data) else data end)
  end
  put(dir .. "/_redirects", assert(Fs.read("_redirects")))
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

local what, dir, from = arg[1], arg[2], arg[3]
if what == "make" then
  make()
elseif what == "lay" and dir ~= nil then
  print(lay(dir))
elseif what == "keep" and dir ~= nil and from ~= nil then
  print(keep(dir, from))
elseif what == "check" then
  assert(Apps.check(UI))
else
  error("usage: main.tl make | lay DIR | keep DIR SITE | check", 0)
end
