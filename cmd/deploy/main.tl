--- Puts the site at Cloudflare, https://use.cosmic.as, as `cmd/site/main.tl lay` laid it out. The workflow `site` runs it.

local Cloudflare = require("cosmic.cloudflare")
local Files = require("site.files")
local Fs = require("cosmic.fs")

return function(argv: {string}): integer
  -- An empty folder would take the place of the site.
  if Fs.read(Files.SITE .. "/index.html") == nil then
    local _, _ = Fs.stderr:write("deploy: " .. Files.SITE .. " holds no site. Run `cmd/site/main.tl make` and `cmd/site/main.tl lay`\n")
    return 5
  end
  -- With HTML handling, Cloudflare redirects `NAME.html` to `NAME`, and a browser refuses a redirected answer from a service worker.
  return Cloudflare.main({ name = "cosmic", workers = { { name = "cosmic-desktop", files = Files.SITE, html_handling = "none", not_found_handling = "404-page" } } }, argv)
end
