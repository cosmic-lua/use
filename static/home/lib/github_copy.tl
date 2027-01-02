--- The copy of what GitHub has of pull requests, in an SQLite database, and what asks GitHub for more (github_files.tl).

local Clock = require("cosmic.clock")
local Defer = require("cosmic.defer")
local type Directory = require("cosmic.directory")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Github = require("cosmic.github")
local GithubLines = require("lib.github_lines")
local GithubPulls = require("lib.github_pulls")
local Json = require("cosmic.json")
local Poll = require("cosmic.poll")
local Shape = require("cosmic.shape")
local Sqlite = require("cosmic.sqlite")
local Time = require("cosmic.time")

--- What stands for the person's token. [`cosmic.factotum.srv`] has the secret.
local TOKEN <const> = "key:api.github.com"
--- How old what is read can be.
local FRESH <const> = Clock.seconds(15)
--- How long GitHub may take for one request.
local ANSWER <const> = Clock.seconds(30)
--- The longest answer that is read, such as a job log.
local MOST <const> = 64 * 1024 * 1024
--- How long a closed pull request that nobody reads stays in the database.
local KEPT <const> = Clock.hours(24 * 30)

--- The time between two questions for changes: while there are some, and when there was none for [`QUIET`].
local OFTEN <const>, SELDOM <const>, QUIET <const> = Clock.seconds(60), Clock.minutes(5), Clock.minutes(10)
--- How far the clock of this machine can be from GitHub's.
local SKEW <const> = Clock.minutes(5)

--- The schema, one step for each version ([`Sqlite.Handle.migrate`]). `object` is a [`GithubPulls.Pull`] and `detail` a
--- [`GithubPulls.Detail`]. `seen` is when `detail` came, and `fresh` is that time too, or 0 if it changed since then.
--- `listed` and `fresh` of a repository are the same for the list of its open pull requests. `diff_of` names the commits
--- that `diff` is the change of. `given` has the repositories that the person gave the app, as `owner/name`.
local STEPS <const>: {Sqlite.Migration} = { [[
CREATE TABLE repositories (name TEXT PRIMARY KEY, object TEXT NOT NULL, listed INTEGER NOT NULL,
  fresh INTEGER NOT NULL) STRICT, WITHOUT ROWID;
CREATE TABLE pulls (repository TEXT NOT NULL, number INTEGER NOT NULL, open INTEGER NOT NULL, object TEXT NOT NULL,
  detail TEXT, seen INTEGER NOT NULL DEFAULT 0, fresh INTEGER NOT NULL DEFAULT 0, diff_of TEXT, diff BLOB,
  PRIMARY KEY (repository, number)) STRICT;
CREATE TABLE given (name TEXT PRIMARY KEY) STRICT, WITHOUT ROWID;
]] }

--- What a program writes to `new`.
local record Draft
  head: string
  title: string
  body?: string
  base?: string
  draft?: boolean
end

local type Pull = GithubPulls.Pull
local type Detail = GithubPulls.Detail
local type Repository = GithubPulls.Repository
local PULL <const> = Shape.record_of("Pull")
local DETAIL <const> = Shape.record_of("Detail")
local DRAFT <const> = Shape.record_of("Draft"):strict()
local REPOSITORY <const> = Shape.record_of("Repository")

--- A request that is under way, for all who need its result.
local record Flight
  mut done: boolean
  mut why?: Failure
  ended: Poll.Notifier
  mut task?: Poll.Task
  --- When it began, a time of [`Clock.monotonic_ns`].
  began: integer
end

--- A program that has an `event` open.
local record Watch
  --- The repositories that it waits for, by name.
  names: {string: Github.Repository}
  --- The pull request that it waits for, or nil for all.
  number?: integer
  --- The lines that it has not read.
  lines: mut {string}
  --- Why GitHub refused the last question for a repository, by its name. The next read fails with it.
  whys: mut {string: Failure}
  more: Poll.Notifier
end

--- What asks GitHub for the changes in a repository while a program waits for them.
local record Asker
  task: Poll.Task
  --- Told when something has changed, because the next question comes sooner then.
  stir: Poll.Notifier
end

--- Returns whether what came at `ns` must be asked for again. A time to come is from a clock that was set back.
local function is_old(ns: integer): boolean
  local age = Clock.now_ns() - ns
  return age < 0 or age >= FRESH
end

--- Returns whether GitHub gave no answer, so that the copy is the best there is.
local function unreachable(why: Failure): boolean
  local code = why.code
  return code ~= nil and (code == 429 or code >= 500)
end

--- Returns the name of a pull request here.
local function key_of(name: string, number: integer): string
  return ("%s#%d"):format(name, number)
end

--- The copy of what GitHub has, and what asks GitHub for more.
local class Copy
  --- What [`Copy.open`] takes.
  record Options
    --- The token, if it is not the name of the one that factotum has. A test or a CI job gives one.
    token?: string
    --- The database: `github.db` in the folder `cosmic` of [`Fs.state_dir`] if nil.
    path?: string
    --- Sends a request: [`Http.request`] if nil. A test gives its own.
    request?: Github.Request
  end

  client: GithubPulls.Client
  db: Sqlite.Handle
  --- The requests that are under way, by what they are for.
  flights: mut {string: Flight}
  --- When a change of a pull request was done last, by its name and number, and of any one in a repository, by its name.
  --- What was asked before that is older.
  written: mut {string: integer}
  --- Held while GitHub makes a change, so that the answers come in the order of the changes.
  changing: Poll.Lock
  --- The programs that have an `event` open, and what asks GitHub for changes meanwhile, for each repository.
  watches: mut {Watch}
  askers: mut {string: Asker}
  --- When a repository was changed last, as far as it is known here.
  stirred: mut {string: integer}
  --- When GitHub said which repositories the person gave the app.
  mut given_at: integer
  --- The text of the file `status` at the top, and when GitHub said so.
  mut person: string
  mut person_at: integer

  --- Runs `work`, or waits for its result if another task has started it under the same name. It goes on when the task
  --- that waits is cancelled, because the others need its result.
  function once(self, name: string, work: function(): (true) | (nil, Failure)): (true) | (nil, Failure)
    local flight = self.flights[name]
    -- What was asked before a change does not have it. So that one ends first, and then GitHub is asked again.
    while flight ~= nil and flight.began < (self.written[name] or 0) do
      local woken, why = flight.ended:wait()
      if woken == nil then return nil, why end
      flight = self.flights[name]
    end
    if flight == nil then
      local started: Flight = { done = false, why = nil, ended = Poll.notifier(), task = nil, began = Clock.monotonic_ns() }
      self.flights[name], flight = started, started
      started.task = Poll.spawn(function()
        local ran, raised = pcall(function()
          local done, why = work()
          if done == nil then started.why = why end
        end)
        if not ran then started.why = Failure.new(tostring(raised)) end
        self.flights[name] = nil
        started.done = true
        started.ended:notify_all()
      end)
    end
    while not flight.done do
      local woken, why = flight.ended:wait()
      if woken == nil then return nil, why end
    end
    local why = flight.why
    if why ~= nil then return nil, why end
    return true
  end

  --- Puts `pull` in the copy, and `detail` if it is known. GitHub was asked at `asked`, a time of [`Clock.monotonic_ns`].
  --- Does nothing if the copy has a later state: a change can overtake the answer to a question, and one server of GitHub
  --- can be behind another. Returns the lines of `event` for what is new, which are for [`Copy.tell`] once it is all stored.
  function keep(self, name: string, asked: integer, pull: Pull, detail?: Detail): ({string}) | (nil, Failure)
    local row, unread = self.db:one("SELECT object FROM pulls WHERE repository = ?1 AND number = ?2", { name, { integer = pull.number } })
    if row == nil and unread ~= nil then return nil, unread end
    local before = if row ~= nil then row:text(1) else nil end
    local old = if before ~= nil then assert(Shape.decode_into(before, PULL.spec)) else nil end
    local overtaken = asked < (self.written[key_of(name, pull.number)] or asked)
    if old ~= nil and (overtaken or old.changed > pull.changed) then
      if detail == nil then return {} end
      -- What is older is better than nothing. The next read asks again.
      local put, unput = self.db:run("UPDATE pulls SET detail = ?3, seen = ?4, fresh = 0 WHERE repository = ?1 AND number = ?2 AND detail IS NULL",
        { name, { integer = pull.number }, assert(Json.encode_any(detail)), { integer = Clock.now_ns() } })
      if put == nil then return nil, unput end
      return {}
    end
    local news: {string} = {}
    if old ~= nil then
      news = GithubLines.news_of(old, pull)
    elseif pull.open then
      local listed, unlisted = self:listed(name)
      if listed == nil then return nil, unlisted end
      -- Each one that was open at the last list is in the copy. So this one is new, or it was closed then.
      if listed > 0 then
        local new = assert(Time.parse_rfc3339(pull.at)) > listed - SKEW
        -- Its checks can have ended before the first question.
        local lines: mut {string} = { GithubLines.event_line(pull, if new then "new" else "open" end) }
        for _, line in ipairs(GithubLines.news_of({ ...pull, checks = nil }, pull)) do
          lines[#lines + 1] = line
        end
        news = lines
      end
    end
    local object = assert(Json.encode_any(pull))
    local open = if pull.open then 1 else 0 end
    if detail ~= nil then
      local put, unput = self.db:run([[INSERT INTO pulls (repository, number, open, object, detail, seen, fresh) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?6)
        ON CONFLICT DO UPDATE SET open = ?3, object = ?4, detail = ?5, seen = ?6, fresh = ?6]],
        { name, { integer = pull.number }, { integer = open }, object, assert(Json.encode_any(detail)), { integer = Clock.now_ns() } })
      if put == nil then return nil, unput end
      return news
    end
    if before == object then return news end
    local put, unput = self.db:run([[INSERT INTO pulls (repository, number, open, object) VALUES (?1, ?2, ?3, ?4)
      ON CONFLICT DO UPDATE SET open = ?3, object = ?4, fresh = 0]], { name, { integer = pull.number }, { integer = open }, object })
    if put == nil then return nil, unput end
    return news
  end

  --- Brings the open pull requests of `repo` into the copy, and the state of those that are no longer open.
  function list(self, name: string, repo: Github.Repository): (true) | (nil, Failure)
    local asked = Clock.monotonic_ns()
    local listed, why = self.client:list(repo)
    if listed == nil then return nil, why end
    local there: mut {integer: boolean} = {}
    for _, pull in ipairs(listed.pulls) do
      there[pull.number] = true
    end
    local open, unread = self.db:map("SELECT number FROM pulls WHERE repository = ?1 AND open = 1", { name },
      function(row: Sqlite.Row): integer return row:integer(1) end)
    if open == nil then return nil, unread end
    local gone: mut {integer} = {}
    for _, number in ipairs(open) do
      if there[number] == nil then
        gone[#gone + 1], there[number] = number, true
      end
    end
    -- A program can also wait for one that is closed.
    for _, each in ipairs(self.watches) do
      local number = each.number
      if number ~= nil and each.names[name] ~= nil and there[number] == nil then
        gone[#gone + 1], there[number] = number, true
      end
    end
    local closed, unasked = self.client:some(repo, gone)
    if closed == nil then return nil, unasked end
    local news: mut {{string}} = {}
    local numbers: mut {integer} = {}
    local stored, unstored = self.db:transact(function(): (true) | (nil, Failure)
      for _, pulls in ipairs({ listed.pulls, closed }) do
        for _, pull in ipairs(pulls) do
          local kept, unkept = self:keep(name, asked, pull)
          if kept == nil then return nil, unkept end
          news[#news + 1], numbers[#numbers + 1] = kept, pull.number
        end
      end
      local now = Clock.now_ns()
      local fresh = if asked < (self.written[name] or asked) then 0 else now end
      return self.db:run("INSERT OR REPLACE INTO repositories (name, object, listed, fresh) VALUES (?1, ?2, ?3, ?4)",
        { name, assert(Json.encode_any(listed.repository)), { integer = now }, { integer = fresh } })
    end)
    if stored == nil then return nil, unstored end
    for i, lines in ipairs(news) do
      self:tell(name, numbers[i]!, lines)
    end
    return true
  end

  --- Returns when the open pull requests of the repository `name` were listed last, and when that list was sure last. Each
  --- is 0 for never.
  function listed(self, name: string): (integer, integer) | (nil, Failure)
    local row, why = self.db:one("SELECT listed, fresh FROM repositories WHERE name = ?1", { name })
    if row ~= nil then return row:integer(1), row:integer(2) end
    if why ~= nil then return nil, why end
    return 0, 0
  end

  --- Returns the open pull requests of `repo`.
  function open_pulls(self, name: string, repo: Github.Repository): ({Pull}) | (nil, Failure)
    local listed, fresh = self:listed(name)
    if listed == nil then return nil, fresh end
    if is_old(fresh) then
      local done, why = self:once(name, function(): (true) | (nil, Failure)
        return self:list(name, repo)
      end)
      if done == nil and (listed == 0 or not unreachable(why)) then return nil, why end
    end
    return self.db:map("SELECT object FROM pulls WHERE repository = ?1 AND open = 1 ORDER BY number", { name },
      function(row: Sqlite.Row): Pull return assert(Shape.decode_into(row:text(1), PULL.spec)) end)
  end

  --- Returns what the copy has of the pull request `number`, when that came, and when it was sure last. Returns false if it
  --- has nothing.
  function kept(self, name: string, number: integer): (Detail | false, integer, integer) | (nil, Failure)
    local row, why = self.db:one("SELECT detail, seen, fresh FROM pulls WHERE repository = ?1 AND number = ?2 AND detail IS NOT NULL",
      { name, { integer = number } })
    if row ~= nil then
      return assert(Shape.decode_into(row:text(1), DETAIL.spec)), row:integer(2), row:integer(3)
    end
    if why ~= nil then return nil, why end
    return false, 0, 0
  end

  --- Returns all that is known of the pull request `number` of `repo`, and when GitHub said so.
  function detail(self, name: string, repo: Github.Repository, number: integer): (Detail, integer) | (nil, Failure)
    local old, old_seen, fresh = self:kept(name, number)
    if old == nil then return nil, old_seen end
    if old ~= false and not is_old(fresh) then return old, old_seen end
    local done, why = self:once(key_of(name, number), function(): (true) | (nil, Failure)
      local asked = Clock.monotonic_ns()
      local detail, unasked = self.client:one(repo, number)
      if detail == nil then return nil, unasked end
      local news, unkept = self:keep(name, asked, detail.pull, detail)
      if news == nil then return nil, unkept end
      self:tell(name, number, news)
      return true
    end)
    if done == nil then
      if old ~= false and unreachable(why) then return old, old_seen end
      return nil, why
    end
    local now, seen = self:kept(name, number)
    if now == nil then return nil, seen end
    if now == false then
      return nil, Failure.new("the copy of the pull request is gone: read the file again")
    end
    return now, seen
  end

  --- Makes the next read of the pull request `number` ask GitHub.
  function age(self, name: string, number: integer): (true) | (nil, Failure)
    return self.db:run("UPDATE pulls SET fresh = 0 WHERE repository = ?1 AND number = ?2", { name, { integer = number } })
  end

  --- Says that the pull request `number` may have changed now, or that there may be one more if it is nil. The next read
  --- of it and of the list asks GitHub.
  function doubt(self, name: string, number?: integer): (true) | (nil, Failure)
    local now = Clock.monotonic_ns()
    self.written[name] = now
    self:stir(name)
    if number ~= nil then
      self.written[key_of(name, number)] = now
      local aged, unaged = self:age(name, number)
      if aged == nil then return nil, unaged end
    end
    return self.db:run("UPDATE repositories SET fresh = 0 WHERE name = ?1", { name })
  end

  --- Runs the mutation `mutation` with `input`, and puts the pull request as it is then in the copy. Returns its number.
  --- `of` is the number if it is known before.
  function change(self, name: string, repo: Github.Repository, of: integer?, mutation: string, input: {string: Json.Value}): (integer) | (nil, Failure)
    local held, unheld = self.changing:acquire()
    if held == nil then return nil, unheld end
    local _held <close> = Defer.new(function() self.changing:release() end)
    local number, why: integer?, Failure? = nil, nil
    -- What is sent cannot be taken back, so the copy must hear of it also if the program ends.
    Poll.shielded(function()
      local detail, whole = self.client:change(repo, mutation, input)
      if detail == nil then
        -- GitHub can have the change if only its answer was lost.
        why = whole
        local _, _ = self:doubt(name, of)
        return
      end
      local now = Clock.monotonic_ns()
      self.written[key_of(name, detail.pull.number)] = now
      local news, unkept = self:keep(name, now, detail.pull, if whole then detail else nil end)
      if news == nil then
        why = unkept
        return
      end
      self:tell(name, detail.pull.number, news)
      if not whole then
        local doubted, undoubted = self:doubt(name, detail.pull.number)
        if doubted == nil then
          why = undoubted
          return
        end
      end
      number = detail.pull.number
    end)
    local made, failed = number, why
    if made == nil then return nil, failed or Failure.new("the change was cut off") end
    return made
  end

  --- Changes the pull request `number` as `change` does. `input` is what the mutation takes beside its id.
  function change_one(self, name: string, repo: Github.Repository, number: integer, mutation: string, input?: {string: Json.Value}): (true) | (nil, Failure)
    local detail, unread = self:detail(name, repo, number)
    if detail == nil then return nil, unread end
    local all: mut {string: Json.Value} = { [if mutation == "addComment" then "subjectId" else "pullRequestId" end] = detail.pull.key }
    for field, value in pairs(input or {}) do
      all[field] = value
    end
    local done, why = self:change(name, repo, number, mutation, all)
    if done == nil then return nil, why end
    return true
  end

  --- Returns what is known of the repository, as it was listed last.
  function repository(self, name: string, repo: Github.Repository): (Repository) | (nil, Failure)
    local pulls, why = self:open_pulls(name, repo)
    if pulls == nil then return nil, why end
    local row, unread = self.db:one("SELECT object FROM repositories WHERE name = ?1", { name })
    if row == nil then
      return nil, unread or Failure.new("the copy of the repository is gone: try again")
    end
    return assert(Shape.decode_into(row:text(1), REPOSITORY.spec))
  end

  --- Opens the pull request that the JSON `text` describes, and returns its number.
  function begin(self, name: string, repo: Github.Repository, text: string): (integer) | (nil, Failure)
    local draft, unfit = Shape.decode_into(text, DRAFT.spec)
    if draft == nil then
      return nil, Failure.within(unfit, "new takes {\"head\":BRANCH,\"title\":TEXT} with body, base and draft if needed")
    end
    local repository, why = self:repository(name, repo)
    if repository == nil then return nil, why end
    return self:change(name, repo, nil, "createPullRequest", { repositoryId = repository.key, headRefName = draft.head,
      baseRefName = draft.base or repository.branch, title = draft.title, body = draft.body or "", draft = draft.draft == true })
  end

  --- Merges the pull request `number`. Its newest commit must begin with `commit`, which is "" for any.
  function merge(self, name: string, repo: Github.Repository, number: integer, commit: string): (true) | (nil, Failure)
    local repository, why = self:repository(name, repo)
    if repository == nil then return nil, why end
    local input: mut {string: Json.Value} = { mergeMethod = repository.method }
    if commit ~= "" then
      local aged, unaged = self:age(name, number)
      if aged == nil then return nil, unaged end
      local detail, unread = self:detail(name, repo, number)
      if detail == nil then return nil, unread end
      local newest = detail.pull.commit
      if newest:sub(1, #commit) ~= commit:lower() then
        return nil, Failure.new(("the newest commit is %s, not %s: look at the change again"):format(newest, commit))
      end
      input["expectedHeadOid"] = newest
    end
    return self:change_one(name, repo, number, "mergePullRequest", input)
  end

  --- Runs the failed jobs of the pull request `number` again.
  function rerun(self, name: string, repo: Github.Repository, number: integer): (true) | (nil, Failure)
    local aged, unaged = self:age(name, number)
    if aged == nil then return nil, unaged end
    local detail, unread = self:detail(name, repo, number)
    if detail == nil then return nil, unread end
    local refused = detail.pull.checks_why
    if refused ~= nil then
      return nil, Failure.new("GitHub does not give the checks: " .. refused)
    end
    local runs: mut {integer: boolean} = {}
    for _, check in ipairs(detail.checks) do
      local run = check.run
      if run ~= nil and runs[run] == nil and GithubPulls.failed(check) then
        runs[run] = true
        local done, why = self.client:rerun(repo, run)
        local doubted, undoubted = self:doubt(name, number)
        if done == nil then return nil, why end
        if doubted == nil then return nil, undoubted end
      end
    end
    if next(runs) == nil then
      return nil, Failure.new("no job of GitHub Actions has failed on the last commit")
    end
    return true
  end

  --- Returns the change of the pull request as a patch. It stays the same while the two commits do.
  function diff(self, name: string, repo: Github.Repository, number: integer): (string) | (nil, Failure)
    local detail, why = self:detail(name, repo, number)
    if detail == nil then return nil, why end
    local of = detail.base_commit .. ".." .. detail.pull.commit
    local row, unread = self.db:one("SELECT diff FROM pulls WHERE repository = ?1 AND number = ?2 AND diff_of = ?3",
      { name, { integer = number }, of })
    if row ~= nil then return row:bytes(1) end
    if unread ~= nil then return nil, unread end
    local diff, unasked = Github.pull_diff(self.client.token, repo, number, self.client.opts)
    if diff == nil then return nil, unasked end
    local kept, unkept = self.db:run("UPDATE pulls SET diff = ?3, diff_of = ?4 WHERE repository = ?1 AND number = ?2",
      { name, { integer = number }, Sqlite.blob(diff), of })
    if kept == nil then return nil, unkept end
    return diff
  end

  --- Says that the repository `name` changes now, so that the next question of an [`Asker`] comes soon.
  function stir(self, name: string)
    self.stirred[name] = Clock.monotonic_ns()
    local asker = self.askers[name]
    if asker ~= nil then asker.stir:notify_all() end
  end

  --- Gives `lines` to each program that waits for the pull request `number`.
  function tell(self, name: string, number: integer, lines: {string})
    if #lines == 0 then return end
    self:stir(name)
    for _, each in ipairs(self.watches) do
      if each.names[name] ~= nil and (each.number == nil or each.number == number) then
        table.move(lines, 1, #lines, #each.lines + 1, each.lines)
        each.more:notify_all()
      end
    end
  end

  --- Returns whether a program waits for the repository `name`.
  function watched(self, name: string): boolean
    for _, each in ipairs(self.watches) do
      if each.names[name] ~= nil then return true end
    end
    return false
  end

  --- Asks GitHub for the changes in `repo` until the task is cancelled. `stir` is that of its [`Asker`].
  function asks(self, name: string, repo: Github.Repository, stir: Poll.Notifier)
    local asked = Clock.monotonic_ns()
    self.stirred[name] = asked
    while true do
      local now = Clock.monotonic_ns()
      local quiet = now - (self.stirred[name] or 0) >= QUIET
      local due = asked + (if quiet then SELDOM else OFTEN end)
      if due > now then
        local _, ended = stir:wait(due - now)
        if ended ~= nil and ended.kind == "cancelled" then return end
      else
        local done, why = self:once(name, function(): (true) | (nil, Failure)
          return self:list(name, repo)
        end)
        if done == nil and why.kind == "cancelled" then return end
        asked = Clock.monotonic_ns()
        local refused = if done == nil and not unreachable(why) then GithubLines.for_person(why) else nil end
        for _, each in ipairs(self.watches) do
          if each.names[name] ~= nil then
            if done ~= nil then each.whys[name] = nil end
            if refused ~= nil then
              each.whys[name] = refused
              each.more:notify_all()
            end
          end
        end
      end
    end
  end

  --- Opens an `event` for the repositories `names`, or for the pull request `number` of one. It begins with what GitHub
  --- says now.
  function watch(self, names: {string: Github.Repository}, number?: integer): (Directory.Open) | (nil, Failure)
    for name, repo in pairs(names) do
      local pulls, why = self:open_pulls(name, repo)
      if pulls == nil then return nil, GithubLines.for_person(why) end
      if number ~= nil then
        local detail, unread = self:detail(name, repo, number)
        if detail == nil then return nil, GithubLines.for_person(unread) end
      end
    end
    local watch: Watch = { names = names, number = number, lines = {}, whys = {}, more = Poll.notifier() }
    self.watches[#self.watches + 1] = watch
    for name, repo in pairs(names) do
      if self.askers[name] == nil then
        local stir = Poll.notifier()
        self.askers[name] = { task = Poll.spawn(function() self:asks(name, repo, stir) end), stir = stir }
      end
    end
    local rest, last, last_at = "", "", -1
    return {
      read = function(at: integer, count: integer): (string) | (nil, Failure)
        -- A read at the same offset as the last did not get what that gave.
        if at == last_at then rest = last .. rest end
        last, last_at = "", -1
        while rest == "" do
          local line = table.remove(watch.lines, 1)
          local of, trouble = next(watch.whys)
          if line ~= nil then
            rest = line
          elseif of ~= nil and trouble ~= nil then
            watch.whys[of] = nil
            return nil, trouble
          else
            local woken, why = watch.more:wait()
            if woken == nil then return nil, why end
          end
        end
        last, last_at = rest:sub(1, count), at
        rest = rest:sub(count + 1)
        return last
      end,
      close = function(_: boolean): true
        for i, each in ipairs(self.watches) do
          if each == watch then
            table.remove(self.watches, i)
            break
          end
        end
        for name in pairs(names) do
          local asker = self.askers[name]
          if asker ~= nil and not self:watched(name) then
            asker.task:cancel()
            self.askers[name] = nil
          end
        end
        return true
      end,
    }
  end

  --- Ends all tasks, and closes the database.
  function close(self): (true) | (nil, Failure)
    for _, asker in pairs(self.askers) do
      asker.task:cancel()
    end
    for _, flight in pairs(self.flights) do
      local task = flight.task
      if task ~= nil then task:cancel() end
    end
    -- A change that is under way has to come into the copy.
    Poll.shielded(function() assert(self.changing:acquire()) end)
    return self.db:close()
  end

  --- Returns the repositories that the person gave the app, as `owner/name`.
  function repositories(self): ({string}) | (nil, Failure)
    local asked, why: true?, Failure? = true, nil
    if is_old(self.given_at) then
      asked, why = self:once("", function(): (true) | (nil, Failure)
        local names, unasked = self.client:repositories()
        if names == nil then return nil, unasked end
        local kept, unkept = self.db:transact(function(): (true) | (nil, Failure)
          local cleared, uncleared = self.db:run("DELETE FROM given")
          if cleared == nil then return nil, uncleared end
          for _, name in ipairs(names) do
            local put, unput = self.db:run("INSERT OR IGNORE INTO given (name) VALUES (?1)", { name })
            if put == nil then return nil, unput end
          end
          return true
        end)
        if kept == nil then return nil, unkept end
        self.given_at = Clock.now_ns()
        return true
      end)
    end
    local names, unread = self.db:map("SELECT name FROM given ORDER BY name", {}, function(row: Sqlite.Row): string
      return row:text(1)
    end)
    if names == nil then return nil, unread end
    if why ~= nil and asked == nil and ((#names == 0 and self.given_at == 0) or not unreachable(why)) then
      return nil, GithubLines.for_person(why)
    end
    return names
  end

  --- Returns the file `status` at the top.
  function status(self): (string) | (nil, Failure)
    if is_old(self.person_at) then
      local login, left = self.client:person()
      if login == nil then
        if self.person_at > 0 and unreachable(left) then return self.person end
        return nil, left
      end
      self.person_at = Clock.now_ns()
      self.person = GithubLines.line_of({ login = login, left = left, seen = GithubLines.time_text(self.person_at) })
    end
    return self.person
  end
end

--- Opens the copy, in a task of [`Poll.run`]. Makes the database if it is missing. Returns nil and a Failure if it cannot
--- be opened.
function Copy.open(how?: Copy.Options): (Copy) | (nil, Failure)
  local given: Copy.Options = how or {}
  local path = given.path
  if path == nil then
    local folder, why = Fs.state_dir("cosmic")
    if folder == nil then return nil, why end
    path = folder .. "/github.db"
  end
  -- A web page has no memory that two programs share, so only a database for one program can have a write-ahead log there.
  local db, unopened = Sqlite.open(path, { writable = true, exclusive = true, busy_timeout_ns = Clock.seconds(5), mode = 0x180, wal = true, synchronous = "normal" })
  if db == nil then return nil, unopened end
  local version, old = db:migrate(STEPS)
  if version == nil then
    local _, _ = db:close()
    return nil, old
  end
  local cleared, uncleared = db:run("DELETE FROM pulls WHERE open = 0 AND seen < ?1", { { integer = Clock.now_ns() - KEPT } })
  if cleared == nil then
    local _, _ = db:close()
    return nil, uncleared
  end
  return {
    client = GithubPulls.client(given.token or TOKEN, { timeout_ns = ANSWER, max_bytes = MOST, request = given.request }),
    db = db, flights = {}, written = {}, changing = Poll.lock("the files of pull requests need a task of Poll.run"),
    watches = {}, askers = {}, stirred = {}, given_at = 0, person = "", person_at = 0,
  }
end

return Copy
