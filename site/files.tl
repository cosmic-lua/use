--- The files of the site: where each lies in this repository, and where in the site. Paths here begin at the root of the repository.

local Fs = require("cosmic.fs")
local Hash = require("cosmic.hash")

local record Files
  --- The page.
  UI: string
  --- What [`site.made`] makes: the parts of cosmic in `page`, and the pages of the documentation in `pages`.
  OUT: string
  --- The site as `cmd/site/main.tl lay` lays it out.
  SITE: string
  --- Cloudflare's rules for addresses.
  REDIRECTS: string
  --- The files that a browser looks for at the root of the site.
  AT_ROOT: {string: boolean}
  --- The pages of the site that lie in [`Files.UI`]. They are not in the folder of a version, because their addresses stay.
  PAGES: {string: boolean}
  --- Cloudflare's rules for the headers of all files.
  HEADERS: string
end

Files.UI, Files.OUT, Files.SITE, Files.REDIRECTS = "static", "o/parts", "o/site", "site/_redirects"
Files.AT_ROOT = { ["app.webmanifest"] = true, ["cosmic.svg"] = true, ["cosmic-glyph.svg"] = true, ["cosmic-192.png"] = true, ["cosmic-512.png"] = true, ["cosmic-square-512.png"] = true, ["sw.js"] = true }
Files.PAGES = { ["index.html"] = true, ["sign-in.html"] = true }
-- The two `Cross-Origin` lines separate the page from other sites, which a browser requires for memory that workers share.
Files.HEADERS = [[
/*
  X-Content-Type-Options: nosniff
  Content-Security-Policy: frame-ancestors 'self'
  Cross-Origin-Opener-Policy: same-origin
  Cross-Origin-Embedder-Policy: require-corp
]]

--- Returns true for the folders in [`Files.UI`] that hold the tests of the page and what a run of them keeps.
function Files.beside(name: string): boolean
  return name == "home/tests" or name == "home/o"
end

--- Returns the names of the files of the page. Its tests, and what a run of them keeps, are not among them.
function Files.page(): {string}
  return (assert(Fs.walk(Files.UI, { skip = function(name: string): boolean
    return Files.beside(name)
  end })))
end

--- Returns the files that lie beside app.js in the site, which are all except those at the root and the pages: the path here of each, by its name there.
function Files.held(): {string: string}
  local out: mut {string: string} = {}
  for _, name in ipairs(Files.page()) do
    if Files.AT_ROOT[name] == nil and Files.PAGES[name] == nil then
      out[name] = Files.UI .. "/" .. name
    end
  end
  for _, name in ipairs((assert(Fs.walk(Files.OUT .. "/page")))) do
    local program = name == "core.wasm" or name:find("^program/") ~= nil
    out[if program then "cosmic/" .. name else name end] = Files.OUT .. "/page/" .. name
  end
  return out
end

--- Returns `html` with the addresses of its files from the root of the site. Those in `held` lie in the folder `folder`, such as `/` or `/VERSION/`.
function Files.placed(html: string, held: {string: string}, folder: string): string
  return (html:gsub('( %l+=")/?([%w_./-]+%.%l+%d*)"', function(before: string, name: string): string?
    if Files.AT_ROOT[name] == true then return before .. "/" .. name .. '"' end
    if held[name] ~= nil then return before .. folder .. name .. '"' end
    return nil
  end))
end

--- Returns a line with the hash of each file in `held` and its name.
function Files.hashes(held: {string: string}): string
  local lines: mut {string} = {}
  for name, path in pairs(held) do
    lines[#lines + 1] = name .. "  " .. Hash.hex_sha256(assert(Fs.read(path)))
  end
  table.sort(lines)
  return table.concat(lines, "\n")
end

return Files
