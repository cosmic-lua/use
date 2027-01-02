--- The lines of the files below /mnt/github (github_files.tl): what they say of a pull request, its texts and its checks, and what `event` says of a change.

local Clock = require("cosmic.clock")
local Failure = require("cosmic.failure")
local GithubPulls = require("lib.github_pulls")
local Json = require("cosmic.json")
local Time = require("cosmic.time")

local type Pull = GithubPulls.Pull

local record GithubLines end

--- Returns `why` for a person, who may need to sign in.
function GithubLines.for_person(why: Failure): Failure
  if why.code == 401 then
    return Failure.new("not signed in to GitHub: write github.com to /mnt/factotum/signin, then read that file for the code. In a web page, run GitHub")
  end
  return why
end

--- Returns `object` as a line of JSON.
function GithubLines.line_of(object: {string: Json.Value}): string
  return assert(Json.encode(object)) .. "\n"
end

--- Returns what `index` says of `pull`.
function GithubLines.about(pull: Pull): mut {string: Json.Value}
  local out: mut {string: Json.Value} = {
    id = tostring(pull.number), state = if pull.open then "open" else "closed" end, at = pull.at, changed = pull.changed,
    title = pull.title, draft = pull.draft, head = pull.head, base = pull.base, commit = pull.commit,
  }
  local by, review, checks = pull.by, pull.review, pull.checks
  if by ~= nil then out["by"] = by end
  if review ~= nil then out["review"] = review end
  if checks ~= nil then
    out["checks"] = { failed = checks.failed, pending = checks.pending, passed = checks.passed }
  end
  return out
end

--- Returns what a line of `said` has.
local function said_object(said: GithubPulls.Said): {string: Json.Value}
  local object: mut {string: Json.Value} = { at = said.at, text = said.text }
  local by, review = said.by, said.review
  if by ~= nil then object["by"] = by end
  if review ~= nil then object["review"] = review end
  return object
end

--- Returns the line of `event` that says that `op` was done to `pull`, with the fields of `more`.
function GithubLines.event_line(pull: Pull, op: string, more?: {string: Json.Value}): string
  local object: mut {string: Json.Value} = { id = tostring(pull.number), op = op, at = pull.changed,
    repo = pull.url:match("^https://[^/]+/([^/]+/[^/]+)/") or "" }
  for name, value in pairs(more or {}) do
    object[name] = value
  end
  return GithubLines.line_of(object)
end

function GithubLines.said_lines(said: {GithubPulls.Said}): string
  local out: mut {string} = {}
  for i, each in ipairs(said) do
    out[i] = GithubLines.line_of(said_object(each))
  end
  return table.concat(out)
end

function GithubLines.check_lines(checks: {GithubPulls.Check}): string
  local out: mut {string} = {}
  for i, each in ipairs(checks) do
    local object: mut {string: Json.Value} = { name = each.name, state = each.state }
    local id, result, at, url = each.id, each.result, each.at, each.url
    if id ~= nil then object["id"] = tostring(id) end
    if result ~= nil then object["result"] = result end
    if at ~= nil then object["at"] = at end
    if url ~= nil then object["url"] = url end
    out[i] = GithubLines.line_of(object)
  end
  return table.concat(out)
end

--- Returns the time `ns` in whole seconds, as GitHub writes one.
function GithubLines.time_text(ns: integer): string
  return Time.format_rfc3339((ns // Clock.seconds(1)) * Clock.seconds(1))
end

--- Returns the texts of `now` that `before` does not have.
local function new_texts(before: Pull, now: Pull): {GithubPulls.Said}
  local there: mut {string: boolean} = {}
  local last = ""
  for _, text in ipairs(before.recent) do
    there[text.key] = true
    if text.at > last then last = text.at end
  end
  local out: mut {GithubPulls.Said} = {}
  for _, text in ipairs(now.recent) do
    -- An older text can come back into the newest ones when one after it is deleted.
    if there[text.key] == nil and text.at >= last then out[#out + 1] = text end
  end
  return out
end

--- Returns whether the checks of `now` are worth a line: one more has failed, or the last one has ended.
local function checks_news(before: Pull, now: Pull): boolean
  local checks, old = now.checks, before.checks
  if checks == nil then return false end
  if old == nil or before.commit ~= now.commit then
    return checks.failed > 0 or (checks.pending == 0 and checks.passed > 0)
  end
  return checks.failed > old.failed or (checks.pending == 0 and old.pending > 0)
end

--- Returns the lines of `event` for the change from `before` to `now`.
function GithubLines.news_of(before: Pull, now: Pull): {string}
  local out: mut {string} = {}
  local function add(op: string, more?: {string: Json.Value})
    local line = GithubLines.event_line(now, op, more)
    out[#out + 1] = line
  end
  if now.open and not before.open then add("open") end
  for _, text in ipairs(new_texts(before, now)) do
    add("said", said_object(text))
  end
  if now.commit ~= before.commit then add("pushed", { commit = now.commit }) end
  if now.title ~= before.title or now.edited ~= before.edited or now.base ~= before.base then
    add("edited")
  end
  if now.draft ~= before.draft then add(if now.draft then "draft" else "ready" end) end
  if checks_news(before, now) then add("checks", { checks = GithubLines.about(now)["checks"]! }) end
  if before.open and not now.open then add("closed", { merged = now.merged }) end
  return out
end

return GithubLines
