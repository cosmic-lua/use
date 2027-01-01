--- Signs in to GitHub: run `GitHub` in any tag. It shows a code, and you enter it at github.com. Programs then send `key:api.github.com` in place of the
--- token, which is outside the machine. It is the value of `GITHUB_TOKEN`.

local Clock = require("cosmic.clock")
local Failure = require("cosmic.failure")
local GithubDevice = require("cosmic.github_device")
local Services = require("lib.services")

--- Where a person chooses the repositories that this page can use.
local INSTALL <const> = "https://github.com/apps/use-cosmic-as/installations/new"

Services.window("GitHub", function(token: string): (string) | (nil, Failure)
  local who, why = GithubDevice.login(token, { timeout_ns = Clock.seconds(30) })
  if who == nil then
    -- Without a token the answer is also 403, if others at this address have used up what GitHub gives to an address.
    if why.code == 401 or why.code == 403 then return "" end
    return nil, why
  end
  return "You are signed in to GitHub as **" .. who .. "**.\n\n" ..
    "- `cosmic git` clones, pushes and opens pull requests as you, and so do programs and agents.\n" ..
    "- GitHub allows this only for the repositories that you choose: [choose repositories](" .. INSTALL .. ").\n" ..
    "- To end the access, revoke it [at GitHub](https://github.com/settings/apps/authorizations)."
end)
