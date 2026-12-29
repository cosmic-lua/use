--- The files of the site: where each lies in this repository, and where in the site. Paths here begin at the root of the repository.

local Fs = require("cosmic.fs")
local Json = require("cosmic.json")

local record Files
  --- The page.
  UI: string
  --- What [`site.made`] makes: the parts of cosmic in `page`, and the pages of the documentation in `pages`.
  OUT: string
  --- The site as `cmd/site make` makes it.
  SITE: string
  --- Cloudflare's rules for addresses.
  REDIRECTS: string
  --- Cloudflare's rules for the headers of all files.
  HEADERS: string
end

Files.UI, Files.OUT, Files.SITE, Files.REDIRECTS = "static", "o/parts", "o/site", "site/_redirects"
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

--- Returns true for a file that an editor or the system puts beside others, such as `.main.tl.swp`.
function Files.stray(name: string): boolean
  local base = Fs.basename(name)
  return base:find("^[.#]") ~= nil or base:find("~$") ~= nil or base == "4913"
end

--- Returns the names of the files of the page. Its tests, and what a run of them keeps, are not among them.
function Files.page(): {string}
  return (assert(Fs.walk(Files.UI, { skip = function(name: string): boolean
    return Files.beside(name) or Files.stray(name)
  end })))
end

--- Returns `home.js`, a module with the names of all files of the home folder, which the page takes to its disk. It is made and not stored, so a new
--- file needs no change of a list.
function Files.home(): string
  local names: mut {string} = {}
  for _, name in ipairs(Files.page()) do
    local its = name:match("^home/(.+)$")
    if its ~= nil then names[#names + 1] = its end
  end
  return "export const HOME_FILES = " .. assert(Json.encode(Json.array(names))) .. ";\n"
end

--- Returns the files that the page can load: the path here of each, by its name in the site. The pages of the documentation are not among them.
function Files.held(): {string: string}
  local out: mut {string: string} = {}
  for _, name in ipairs(Files.page()) do
    out[name] = Files.UI .. "/" .. name
  end
  for _, name in ipairs((assert(Fs.walk(Files.OUT .. "/page")))) do
    out[name] = Files.OUT .. "/page/" .. name
  end
  return out
end

return Files
