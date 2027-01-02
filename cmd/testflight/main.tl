--- `bin/cosmic cmd/testflight/main.tl` starts an upload to TestFlight of each app that changed since its last upload. The workflow `testflight` runs this
--- each day. The uploads are runs of the workflows `ios` and `mac`, so each build number stays higher than the last one, and a build that Apple refuses
--- makes its own run fail. It needs `gh` with a token that can start workflows, and the whole history of git.

local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Proc = require("cosmic.proc")
local String = require("cosmic.string")

local record App
  workflow: string
  --- The input that makes the workflow send the app.
  input: string
  --- The name that the workflow gives to a run that sends the app.
  title: string
  --- What the app is made of, for git.
  paths: {string}
end

--- What both apps are made of. cmd/mac/message.tl makes a file of them from static/home/tests/swift.tl, so only the tests themselves are left out.
local SHARED <const>: {string} = { "mac", "cmd/mac", "cmd/machine", "bin/cosmic.pin", ".github/workflows/machine.yml", "site/builds.tl", "site/commit.tl", "static/boot.tl", "static/lock.tl", "static/tailnet.tl", "static/fonts", "static/home", ":!static/home/tests/*_test.tl" }

local APPS <const>: {App} = {
  { workflow = "ios.yml", input = "inputs[what]=upload", title = "ios to TestFlight", paths = { "ios", "cmd/ios", ".github/workflows/ios.yml" } },
  { workflow = "mac.yml", input = "inputs[upload]=true", title = "mac to TestFlight", paths = { "cmd/ios/testflight.tl", ".github/workflows/mac.yml" } },
}

--- Runs `gh api` and returns what it printed.
local function api(...: string): string
  local ran = assert(Child.run({ assert(Proc.find("gh")), "api", ... }, { stdout = "capture", timeout_ns = Clock.seconds(60) }))
  assert(Child.shell_status(ran) == 0, "gh api failed")
  return String.trim(ran.stdout or "")
end

--- Returns the commit of the last upload that passed, or "" if there is none in the newest 100 runs.
local function sent(app: App): string
  return api("-X", "GET", "repos/{owner}/{repo}/actions/workflows/" .. app.workflow .. "/runs", "-f", "event=workflow_dispatch", "-f", "status=success", "-F", "per_page=100",
    "--jq", "[.workflow_runs[] | select(.display_title == \"" .. app.title .. "\") | .head_sha][0] // \"\"")
end

--- Whether the app differs between `commit` and this tree. A commit that git does not have, such as one of a branch that is gone, counts as different.
local function changed(app: App, commit: string): boolean
  local argv: mut {string} = { assert(Proc.find("git")), "diff", "--quiet", commit, "HEAD", "--" }
  for _, paths in ipairs({ SHARED, app.paths }) do
    for _, path in ipairs(paths) do
      argv[#argv + 1] = path
    end
  end
  return Child.shell_status(assert(Child.run(argv, { timeout_ns = Clock.seconds(60) }))) ~= 0
end

return function(argv: {string}): integer
  assert(#argv == 0, "usage: cmd/testflight/main.tl")
  for _, app in ipairs(APPS) do
    local commit = sent(app)
    if commit ~= "" and not changed(app, commit) then
      print(app.workflow .. ": no change since the upload of " .. commit)
    else
      local _ = api("-X", "POST", "repos/{owner}/{repo}/actions/workflows/" .. app.workflow .. "/dispatches", "-f", "ref=main", "-F", app.input)
      print(app.workflow .. ": started an upload. The last one was of " .. (if commit ~= "" then commit else "no known commit" end))
    end
  end
  return 0
end
