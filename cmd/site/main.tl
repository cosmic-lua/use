--- Makes and checks the site https://use.cosmic.as, from the root of this repository:
---
--- - `bin/cosmic cmd/site make` makes in o/site all files of the site, with Cloudflare's rules for them;
--- - `bin/cosmic cmd/site check` checks the Teal programs of the page.
---
--- `cosmic pack --page --app` writes the parts of cosmic there, and what the page needs to start without a network: `files.json`, the list of the files
--- with their hashes, and the service worker `offline.js`, which keeps these files in the browser of each visitor. A later load gets only the files
--- whose hash changed.

local Apps = require("site.apps")
local Builds = require("site.builds")
local Commit = require("site.commit")
local Files = require("site.files")
local Fs = require("cosmic.fs")
local Made = require("site.made")

--- The maximum size of a file at Cloudflare.
local FILE_MOST <const> = 25 * 1024 * 1024
--- Cloudflare's rules for the headers. `no-transform` keeps Cloudflare from writing its own script into a page.
local HEADERS <const> = Files.HEADERS .. [[
https://cosmic-desktop.cosmic-as.workers.dev/*
  X-Robots-Tag: noindex
]]
local PAGES <const>: {string} = { "/", "/index.html", "/~*", "/invite", "/your*", "/try/*", "/docs*", "/errors*", "/guides*", "/help*", "/sign-in*" }

--- The apps that can use the passkeys of this site, by the id of their team at Apple and their own. Apple's servers read this file, and give it to the Macs
--- and iPhones that have the app.
local APPS <const> = '{"webcredentials":{"apps":["5843679PR7.as.cosmic.app"]}}\n'

local function put(path: string, data: string)
  assert(Fs.mkdirs(Fs.dirname(path)))
  assert(Fs.write(path, data))
end

--- Makes the site.
local function make()
  if not Made.current() then Made.make() end
  -- A run that fails keeps what an earlier one made.
  local making = Files.SITE .. ".making"
  assert(Fs.remove_tree(making))
  for _, name in ipairs(Files.page()) do
    put(making .. "/" .. name, assert(Fs.read(Files.UI .. "/" .. name)))
  end
  local html = assert(Fs.read(Files.UI .. "/index.html"))
  local commit = Commit.now()
  if commit ~= nil then
    local count: integer
    html, count = html:gsub("<title>", '<meta name="commit" content="' .. commit .. '">\n%0', 1)
    assert(count == 1, "index.html has no title")
    put(making .. "/index.html", html)
  end
  put(making .. "/home.js", Files.home())
  -- An address without a page shows this page too.
  put(making .. "/404.html", html)
  put(making .. "/theme.css", assert(Fs.read(Files.OUT .. "/page/theme.css")))
  local pages = Files.OUT .. "/pages"
  for _, name in ipairs((assert(Fs.walk(pages)))) do
    put(making .. "/" .. name, assert(Fs.read(pages .. "/" .. name)))
  end
  -- Cloudflare compresses a file with this ending.
  Builds.make(Files.UI, making .. "/builds.wasm")
  put(making .. "/_redirects", assert(Fs.read(Files.REDIRECTS)))
  local headers: mut {string} = { HEADERS }
  for _, page in ipairs(PAGES) do
    headers[#headers + 1] = page .. "\n  Cache-Control: public, max-age=0, must-revalidate, no-transform\n"
  end
  -- Cloudflare compresses text only if its type says so, and does not know the type of a .tl file.
  for _, folder in ipairs({ "apps", "lib", "views" }) do
    headers[#headers + 1] = "/home/" .. folder .. "/*\n  Content-Type: text/plain; charset=utf-8\n"
  end
  put(making .. "/.well-known/apple-app-site-association", APPS)
  headers[#headers + 1] = "/.well-known/apple-app-site-association\n  Content-Type: application/json\n"
  put(making .. "/_headers", table.concat(headers))
  -- A browser does not keep the documentation, which is larger than the page and its programs are.
  local online: mut {string} = { "404.html" }
  for _, name in ipairs((assert(Fs.list(pages)))) do
    online[#online + 1] = name
  end
  Made.pack(making, { "--app", "--online", table.concat(online, ",") })
  for _, name in ipairs((assert(Fs.walk(making)))) do
    assert(assert(Fs.stat(making .. "/" .. name)).size <= FILE_MOST, name .. " is too large for Cloudflare")
  end
  assert(Fs.remove_tree(Files.SITE))
  assert(Fs.rename(making, Files.SITE))
end

return function(argv: {string}): integer
  local what = argv[1]
  if what == "make" and #argv == 1 then
    make()
  elseif what == "check" and #argv == 1 then
    local ok, why = Apps.check()
    if ok == nil then
      print(why)
      return 1
    end
  else
    local _, _ = Fs.stderr:write("usage: cmd/site make | check\n")
    return 2
  end
  return 0
end
