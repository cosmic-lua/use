--- `bin/cosmic cmd/pin/main.tl` moves bin/cosmic.pin to the newest prerelease of cosmic if the tests pass with it. The workflow `pin` runs this twice an
--- hour. It commits the pin to a branch `pin/COMMIT`, starts the workflows `site`, `mac` and `ios` there, and waits for them. If they pass, it merges the
--- branch and starts `site` and `mac` on main, because GitHub starts no workflow after a push with the token of a workflow. If one fails,
--- this program fails and the branch stays, so the same prerelease is not tried again. It needs `gh` with a token that can write to the repository and start
--- workflows.

local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Codec = require("cosmic.codec")
local Fs = require("cosmic.fs")
local Proc = require("cosmic.proc")
local Runs = require("cmd.pin.runs")
local String = require("cosmic.string")

local PIN <const> = "bin/cosmic.pin"
local REPOSITORY <const> = "repos/{owner}/{repo}/"

--- The workflows that test a cosmic, and the input that makes each one test and send nothing.
local CHECKS <const>: {string:{string}} = {
  ["site.yml"] = {},
  ["mac.yml"] = {},
  ["ios.yml"] = { "-f", "inputs[what]=build" },
}

--- The time between two looks at the runs, and the longest wait for them. The runs for macOS can wait for a runner.
local PAUSE <const>, LONGEST <const> = Clock.seconds(30), Clock.seconds(2 * 3600)

--- Runs `argv` and returns its output. Raises an error if it fails.
local function output(argv: {string}): string
  local ran = assert(Child.run(argv, { stdout = "capture", timeout_ns = Clock.seconds(120) }))
  assert(Child.shell_status(ran) == 0, table.concat(argv, " ") .. " failed")
  return String.trim(ran.stdout or "")
end

--- Runs `gh api` and returns its output. Raises an error if it fails.
local function api(...: string): string
  return output({ assert(Proc.find("gh")), "api", ... })
end

--- Starts `workflow` on `branch`.
local function start(workflow: string, branch: string, inputs: {string})
  local _ = api("-X", "POST", REPOSITORY .. "actions/workflows/" .. workflow .. "/dispatches", "-f", "ref=" .. branch, table.unpack(inputs))
end

--- Makes the branch `name` from main, with the text `pin` in bin/cosmic.pin.
local function make(name: string, pin: string, commit: string)
  local main = api(REPOSITORY .. "git/ref/heads/main", "--jq", ".object.sha")
  local _ = api("-X", "POST", REPOSITORY .. "git/refs", "-f", "ref=refs/heads/" .. name, "-f", "sha=" .. main)
  local old = api("-X", "GET", REPOSITORY .. "contents/" .. PIN, "-f", "ref=" .. name, "--jq", ".sha")
  local _ = api("-X", "PUT", REPOSITORY .. "contents/" .. PIN, "-f", "branch=" .. name, "-f", "sha=" .. old, "-f", "message=Move cosmic to " .. commit,
    "-f", "content=" .. Codec.base64(pin))
end

--- Waits until the run of each workflow in [`CHECKS`] on `branch` has ended. Returns the addresses of those that did not pass.
local function wait(branch: string): {string}
  local began = Clock.monotonic_ns()
  while true do
    local answer = api("-X", "GET", REPOSITORY .. "actions/runs", "-f", "branch=" .. branch, "-f", "event=workflow_dispatch", "-F", "per_page=100")
    local state = Runs.read(answer, CHECKS)
    if #state.waits == 0 then return state.failed end
    assert(Clock.monotonic_ns() - began < LONGEST, "still no end of " .. table.concat(state.waits, ", "))
    assert(Clock.sleep(PAUSE))
  end
end

return function(argv: {string}): integer
  assert(#argv == 0, "usage: cmd/pin/main.tl")
  local newest = output({ assert(Proc.executable()), "release" }) .. "\n"
  local commit = assert(newest:match("^(%x+)\n"), "cosmic release names no commit")
  if newest == assert(Fs.read(PIN)) then
    print("the pin is the newest prerelease, " .. commit)
    return 0
  end
  local branch = "pin/" .. commit
  -- This lists each branch whose name begins with `branch`, and none is no error.
  if api(REPOSITORY .. "git/matching-refs/heads/" .. branch, "--jq", "length") ~= "0" then
    print("the branch " .. branch .. " exists already, so this prerelease was tried")
    return 0
  end
  make(branch, newest, commit)
  for workflow, inputs in pairs(CHECKS) do
    start(workflow, branch, inputs)
  end
  print("testing " .. branch)
  local failed = wait(branch)
  if #failed > 0 then
    print("cosmic " .. commit .. " needs a change here. These did not pass:\n" .. table.concat(failed, "\n"))
    return 1
  end
  local _ = api("-X", "POST", REPOSITORY .. "merges", "-f", "base=main", "-f", "head=" .. branch, "-f", "commit_message=Move cosmic to " .. commit)
  start("site.yml", "main", {})
  start("mac.yml", "main", {})
  local _ = api("-X", "DELETE", REPOSITORY .. "git/refs/heads/" .. branch)
  print("the pin is now " .. commit)
  return 0
end
