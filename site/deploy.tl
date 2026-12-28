--- Puts the site at Cloudflare, https://use.cosmic.as, from the folder `../site-out`, where `main.tl lay` lays it out. The workflow `site` runs it.

local Cloudflare = require("cosmic.cloudflare")
local Fs = require("cosmic.fs")

--- The folder with the site.
local FILES <const> = "../site-out"

return function(argv: {string}): integer
  -- An empty folder would take the place of the site.
  if Fs.read(FILES .. "/index.html") == nil then
    local _, _ = Fs.stderr:write("deploy: " .. FILES .. " holds no site. Run `main.tl make` and `main.tl lay " .. FILES .. "`\n")
    return 5
  end
  -- With HTML handling, Cloudflare redirects `NAME.html` to `NAME`, and a browser refuses a redirected answer from a service worker.
  return Cloudflare.main({ name = "cosmic", workers = { { name = "cosmic-desktop", files = FILES, html_handling = "none", not_found_handling = "404-page" } } }, argv)
end
