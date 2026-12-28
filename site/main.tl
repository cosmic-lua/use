--- Makes and checks the site https://use.cosmic.as, from the folder `site` of this repository:
---
--- - `../bin/cosmic main.tl make` puts in ../out the parts of cosmic that the page runs, and the pages of the documentation;
--- - `../bin/cosmic main.tl lay DIR` lays out in DIR the files of the site, with Cloudflare's rules for them, and prints the version;
--- - `../bin/cosmic main.tl keep DIR SITE` adds the version that the page at SITE has now, for people who have it open;
--- - `../bin/cosmic main.tl digest` prints a hash of ../out, to compare two of them;
--- - `../bin/cosmic main.tl check` checks the Teal programs of the page, each app as a tree of its own.
---
--- The page and all that it loads lie in a folder named by a hash of their content, their version. So a browser never mixes the files of two
--- versions, and can keep each file. `files.json` in that folder lists the files with their sizes.

local Apps = require("apps")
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

--- The page, and the folder for the parts of cosmic and the pages of the documentation.
local UI <const>, OUT <const> = "../ui", "../out"
--- The maximum size of a file at Cloudflare.
local FILE_MOST <const> = 25 * 1024 * 1024
--- The files that a browser looks for at the root of the site.
local AT_ROOT <const>: {string: boolean} = { ["app.webmanifest"] = true, ["icon-192.png"] = true, ["icon-512.png"] = true, ["sw.js"] = true }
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
local PAGES <const>: {string} = { "/", "/index.html", "/invite", "/your*", "/try/*", "/docs*", "/errors*", "/guides*", "/help*" }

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
  ran({ "pack", "--page", OUT .. "/page" })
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
    if not String.starts_with(name, "home/tests/") and not String.starts_with(name, "home/o/") then ours[#ours + 1] = name end
  end
  local version = Hash.hex_sha256(held(UI, ours) .. "\n" .. held(".", BESIDE) .. "\n" .. held(OUT .. "/page", made)):sub(1, 10)
  local to = dir .. "/" .. version
  if assert(Fs.status(to)).exists then return version end
  -- An interrupted run leaves no folder with the name of a version.
  local making = dir .. ".making"
  assert(Fs.remove_tree(making))
  local sizes: mut {string: integer} = {}
  local function take(root: string, name: string, as: string)
    local data = assert(Fs.read(root .. "/" .. name))
    assert(#data <= FILE_MOST, name .. " is too large for Cloudflare")
    put(making .. "/" .. as, data)
    sizes[as] = #data
  end
  for _, name in ipairs(ours) do
    if AT_ROOT[name] == nil and name ~= "index.html" then take(UI, name, name) end
  end
  for _, name in ipairs(BESIDE) do
    take(".", name, name)
  end
  for _, name in ipairs(made) do
    take(OUT .. "/page", name, if name == "core.wasm" or String.starts_with(name, "program/") then "cosmic/" .. name else name end)
  end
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
  local index = placed(assert(Fs.read(UI .. "/index.html")))
  put(dir .. "/index.html", index)
  -- An address without a page shows this page too.
  put(dir .. "/404.html", index)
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
elseif what == "digest" then
  print("program=" .. Hash.hex_sha256(held(OUT, (assert(Fs.walk(OUT))))))
elseif what == "check" then
  assert(Apps.check(UI))
else
  error("usage: main.tl make | lay DIR | keep DIR SITE | digest | check", 0)
end
