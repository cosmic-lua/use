--- Signs in to GitHub: run `GitHub` in any tag. The page asks GitHub for a code and shows it here, and you enter it at github.com. The browser keeps
--- the token outside the machine. Programs send `key:api.github.com` in its place, which is the value of `GITHUB_TOKEN`.

local Clock = require("cosmic.clock")
local GithubDevice = require("cosmic.github_device")
local GithubSignIn = require("cosmic.agent.github_sign_in")
local Json = require("cosmic.json")
local Link = require("lib.link")

local own = Link.own
local NAME <const> = "key:api.github.com"

local function show(text: string)
  assert(Link.write(own .. "/body", text .. "\n"))
end

local function start()
  show("GitHub makes a code...")
  assert(Link.write(own .. "/ctl", "github"))
end

--- Shows who is signed in. Returns false if nobody is.
local function signed_in(): boolean
  local who, why = GithubDevice.login(NAME, { timeout_ns = Clock.seconds(30) })
  if who ~= nil then
    show("You are signed in to GitHub as **" .. who .. "**.\n\n" ..
        "- `cosmic git` clones, pushes and opens pull requests as you, and so do programs and agents.\n" ..
        "- GitHub allows this only for the repositories that you choose: [choose repositories](" .. GithubSignIn.INSTALL .. ").\n" ..
        "- To end the access, revoke it [at GitHub](https://github.com/settings/apps/authorizations).\n\n[Sign in again](!again)")
    return true
  end
  if why.code == 401 then return false end
  show("**GitHub did not answer:** " .. tostring(why) .. "\n\n[Try again](!again)")
  return true
end

local events = assert(Link.follow(own))
assert(Link.write(own .. "/ctl", "view"))
if not signed_in() then start() end
for event in events do
  local text = Json.string_of(event["text"]) or ""
  if event["kind"] == "press" and text == "again" then
    start()
  elseif event["kind"] == "github" then
    local code, address = text:match("^code (%S+) (%S+)$")
    local why = text:match("^failed (.*)$")
    if code ~= nil and address ~= nil then
      show("Enter this code at [" .. address:gsub("^https://", "") .. "](" .. address .. "):\n\n# " .. code .. "\n\nThis window shows when you are signed in. The code is valid for 15 minutes.")
    elseif why ~= nil then
      show("**The sign-in did not finish.** " .. why .. ".\n\n[Try again](!again)")
    elseif text == "done" and not signed_in() then
      show("**GitHub refused the new token.**\n\n[Try again](!again)")
    end
  end
end
