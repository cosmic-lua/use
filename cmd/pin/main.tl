--- `bin/cosmic cmd/pin/main.tl` moves bin/cosmic.pin to the newest prerelease of cosmic if the tests pass with it. The workflow `pin` runs this after
--- each change that lands here, and by a schedule. It commits the pin to a branch `pin/COMMIT`, starts the workflows `site`, `mac` and `ios` there, and waits for them. If they pass, it merges the
--- branch and starts `site` and `mac` on main, because GitHub starts no workflow after a push with the token of a workflow. If one fails twice,
--- this program fails and the branch stays, so the same prerelease is not tried again. After any other error it deletes the branch, and the next run
--- tries again. It needs `gh` with a token that can write to the repository and start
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

--- The time between two looks at the runs.
local PAUSE <const> = Clock.seconds(30)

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

--- Deletes the branch `name`.
local function delete(name: string)
  local _ = api("-X", "DELETE", REPOSITORY .. "git/refs/heads/" .. name)
end

--- Makes the branch `name` from main, with the text `pin` in bin/cosmic.pin. Returns its commit.
local function make(name: string, pin: string, commit: string): string
  local main = api(REPOSITORY .. "git/ref/heads/main", "--jq", ".object.sha")
  local old = api("-X", "GET", REPOSITORY .. "contents/" .. PIN, "-f", "ref=" .. main, "--jq", ".sha")
  local _ = api("-X", "POST", REPOSITORY .. "git/refs", "-f", "ref=refs/heads/" .. name, "-f", "sha=" .. main)
  return api("-X", "PUT", REPOSITORY .. "contents/" .. PIN, "-f", "branch=" .. name, "-f", "sha=" .. old, "-f", "message=Move cosmic to " .. commit,
    "-f", "content=" .. Codec.base64(pin), "--jq", ".commit.sha")
end

--- Waits until the run of each workflow in [`CHECKS`] that tests the commit `head` has ended. Returns the addresses of those that did not pass.
--- The jobs that failed run a second time, so that a test that fails only sometimes does not stop the move. If GitHub does not answer
--- about the runs, it asks again after the pause.
local function wait(head: string): {string}
  local started: mut {integer:boolean} = {}
  while true do
    local answered, answer = pcall(function(): string
      return api("-X", "GET", REPOSITORY .. "actions/runs", "-f", "head_sha=" .. head, "-f", "event=workflow_dispatch", "-F", "per_page=100")
    end)
    if answered then
      local state = Runs.read(answer, CHECKS)
      if #state.waits == 0 and #state.again == 0 then return state.failed end
      for _, id in ipairs(state.again) do
        -- GitHub can show the first attempt for a moment after this.
        if started[id] == nil then
          local _ = api("-X", "POST", REPOSITORY .. "actions/runs/" .. tostring(id) .. "/rerun-failed-jobs")
          started[id] = true
        end
      end
    else
      print(answer)
    end
    assert(Clock.sleep(PAUSE))
  end
end

--- Tests `pin` on a new branch `branch`, and merges it if all tests pass. Returns the addresses of the runs that did not pass.
local function try(branch: string, pin: string, commit: string): {string}
  local head = make(branch, pin, commit)
  for workflow, inputs in pairs(CHECKS) do
    start(workflow, branch, inputs)
  end
  print("testing " .. branch)
  local failed = wait(head)
  if #failed == 0 then
    local _ = api("-X", "POST", REPOSITORY .. "merges", "-f", "base=main", "-f", "head=" .. branch, "-f", "commit_message=Move cosmic to " .. commit)
  end
  return failed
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
  local tried, failed = pcall(try, branch, newest, commit)
  if not tried then
    local deleted, _ = pcall(delete, branch)
    error(tostring(failed) .. (if deleted then "" else "\nThe branch " .. branch .. " is still there. Delete it, or this prerelease is not tried again." end), 0)
  end
  if #failed > 0 then
    print("cosmic " .. commit .. " needs a change here. These did not pass:\n" .. table.concat(failed, "\n"))
    return 1
  end
  -- If one of these fails, no later run starts it: start it by hand.
  start("site.yml", "main", {})
  start("mac.yml", "main", {})
  -- Those of earlier prereleases that failed have no more use.
  for name in api(REPOSITORY .. "git/matching-refs/heads/pin", "--jq", ".[].ref"):gmatch("refs/heads/(pin/%S+)") do
    delete(name)
  end
  print("the pin is now " .. commit)
  return 0
end
