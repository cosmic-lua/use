local Json = require("cosmic.json")
local Runs = require("cmd.pin.runs")

local WANTED <const>: {string:{string}} = { ["site.yml"] = {}, ["mac.yml"] = {} }

local function answer(...: {string:string | integer}): string
  return assert(Json.encode({ workflow_runs = { ... } }))
end

local function run(file: string, status: string, conclusion?: string, attempt?: integer): {string:string | integer}
  local one: mut {string:string | integer} = { id = 7, run_attempt = attempt or 1, path = ".github/workflows/" .. file, status = status, html_url = "https://example.com/" .. file }
  if conclusion ~= nil then one["conclusion"] = conclusion end
  return one
end

local function test_a_workflow_with_no_run_yet_is_waited_for()
  local state = Runs.read(answer(run("site.yml", "completed", "success")), WANTED)
  assert(table.concat(state.waits, " ") == "mac.yml" and #state.failed == 0)
end

local function test_a_run_that_goes_on_is_waited_for()
  local state = Runs.read(answer(run("site.yml", "in_progress"), run("mac.yml", "queued")), WANTED)
  assert(table.concat(state.waits, " ") == "mac.yml site.yml")
end

local function test_a_run_that_did_not_pass_has_failed()
  local state = Runs.read(answer(run("site.yml", "completed", "cancelled", 2), run("mac.yml", "completed", "success")), WANTED)
  assert(#state.waits == 0 and #state.again == 0 and table.concat(state.failed, " ") == "https://example.com/site.yml")
end

local function test_a_first_attempt_that_did_not_pass_runs_again()
  local state = Runs.read(answer(run("site.yml", "completed", "failure"), run("mac.yml", "completed", "success")), WANTED)
  assert(#state.waits == 0 and #state.failed == 0 and #state.again == 1 and state.again[1] == 7)
end

local function test_the_newest_run_of_a_workflow_counts()
  local state = Runs.read(answer(run("site.yml", "completed", "success"), run("site.yml", "completed", "failure"), run("mac.yml", "completed", "success")), WANTED)
  assert(#state.waits == 0 and #state.failed == 0)
end
