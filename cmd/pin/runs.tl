--- Reads the answer of GitHub about the runs of workflows, for cmd/pin/main.tl.

local Shape = require("cosmic.shape")

local record Runs
  --- The state of the runs of a branch.
  record State
    --- The names of the files of the workflows whose run has not started or not ended.
    waits: {string}
    --- The addresses of the runs that ended and did not pass.
    failed: {string}
  end
end

local record Run
  path: string
  status: string
  conclusion?: string
  html_url: string
end
local record Answer
  workflow_runs: {Run}
end
local ANSWER <const> = Shape.record_of("Answer")

--- Returns the state of the newest run of each workflow in the keys of `wanted`. `answer` is what GitHub gives for the runs of a branch, with the newest first.
function Runs.read(answer: string, wanted: {string:{string}}): Runs.State
  local newest: mut {string:Run} = {}
  for _, run in ipairs(assert(ANSWER:decode_into(answer)).workflow_runs) do
    local file = run.path:match("^%.github/workflows/([^@]+)") or run.path
    if newest[file] == nil then newest[file] = run end
  end
  local waits, failed: mut {string}, mut {string} = {}, {}
  for file in pairs(wanted) do
    local run = newest[file]
    if run == nil or run.status ~= "completed" then
      waits[#waits + 1] = file
    elseif run.conclusion ~= "success" then
      failed[#failed + 1] = run.html_url
    end
  end
  table.sort(waits)
  table.sort(failed)
  return { waits = waits, failed = failed }
end

return Runs
