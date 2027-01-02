--- The pull requests of GitHub as files, for [`Directory.serve`]: a program reads them with `cat`, changes them with `echo`, and needs no client. The
--- path is the address at GitHub with another start, so https://github.com/cosmic-lua/cosmic/pull/7285 is
--- `cosmic-lua/cosmic/pull/7285/`.
---
---     cat /mnt/github/README                                 what each file is
---     cat /mnt/github/cosmic-lua/cosmic/pull/index           the open pull requests, a line of JSON for each
---     cat /mnt/github/cosmic-lua/cosmic/pull/7285/body.md    the description of one
---     echo 'Good.' >> /mnt/github/cosmic-lua/cosmic/pull/7285/said
---                                                            adds a comment
---
--- [`GithubFiles.open`] makes the files, and [`GithubFiles.run`] serves them until a signal comes.
---
--- The service never has the person's token. It sends the name `key:api.github.com`, and [`cosmic.factotum.srv`] puts the
--- token in its place where the connection leaves the machine.
---
--- `OWNER/REPO/pull` is a folder of conversations as [`cosmic.service.conversations`] has them, so a program that knows
--- comments works with pull requests too.
---
--- What GitHub said last is in an SQLite database. A file that is opened within 15 seconds of that is read from there, and so
--- is one while GitHub cannot be reached. The database can be deleted at any time.

local Copy = require("lib.github_copy")
local type Directory = require("cosmic.directory")
local Failure = require("cosmic.failure")
local Github = require("cosmic.github")
local GithubLines = require("lib.github_lines")
local GithubPulls = require("lib.github_pulls")
local Json = require("cosmic.json")
local Service = require("cosmic.service")
local String = require("cosmic.string")

--- The file `README`.
local README <const> = [[
The pull requests of GitHub: read, open, change, answer and merge them.

# Files

    status                     a JSON object: `login` is the person, and `left` is how many points GitHub gives this
                               person until the hour ends. Most requests cost 1 of 5000
    event                      a read waits for the next change in any repository that `ls` shows
    OWNER/REPO/pull/index      a JSON object on a line for each open pull request, oldest first
    OWNER/REPO/pull/new        takes a pull request as JSON and opens it. If the file stays open, a read then gives its
                               number. `head` is a branch that is pushed, and `title` is needed too. `body`, `base` and
                               `draft` can be there. `base` is the default branch if it is missing
    OWNER/REPO/pull/event      a read waits for the next change in the repository
    OWNER/REPO/pull/NUMBER/    a pull request. The listing has only the open ones, but each number works

In the folder of a pull request:

    status          a JSON object. It has what `index` has, and also `merged`, `mergeable`, `url` and `seen`, the time when
                    GitHub said this
    title           the title. A write changes it
    body.md         the description, in Markdown. A write changes it
    changes.diff    the change as a patch
    said            the conversation: a JSON object on a line for each comment and each review with a text, with `at`, `by`
                    and `text`. Comments on lines of the change are not here. What a program writes until it closes the
                    file is one more comment, with `>` and with `>>`
    checks/index    a JSON object on a line for each check on the last commit, with `id`, `name`, `state` and `result`
    checks/ID/log   the output of a job of GitHub Actions, once it has ended
    ctl             takes one command on each line. A read gives the lines for what is so now
    event           a read waits for the next change of the pull request

# The lines of ctl

    state closed    closes the pull request
    state open      opens it again
    draft           makes it a draft
    ready           makes it ready for review
    merge           merges the newest commit, in the way that GitHub's button has for this person and repository
    merge COMMIT    merges only if that is the newest commit. The first characters of it are enough
    rerun           runs the failed jobs of GitHub Actions again

A write returns once GitHub has the change, and what is read after that has it too. It fails with GitHub's words if GitHub
refuses. Who can write to these files acts as the person who is signed in.

`ls` shows the repositories that the person gave the GitHub app. Others work by their path, if the person can read them.

In `status` and `index`, `state` is `open` or `closed`, and `checks` has the numbers of checks that are `failed`, `pending`
and `passed`. A field is missing if GitHub does not say, such as `mergeable` while it works that out.

What is read is at most 15 seconds old. If GitHub cannot be reached, it is what GitHub said last, and `seen` in `status` has
the time.

# The lines of event

Each line is a JSON object with `repo`, `id`, which is the number, and `op`:

    new       the pull request was opened
    said      someone wrote a comment or a review. `by` and `text` are as in `said`
    pushed    it has another last commit, `commit`
    edited    it has another title, description or base
    ready     it is ready for review
    draft     it is a draft again
    checks    a check has failed, or all checks are done. `checks` has the numbers
    closed    it was closed. `merged` says if it was merged
    open      it was opened again

To miss nothing, open `event` first and then read the files. What changes here, `event` gives at once. For the rest, the
service asks GitHub once a minute while a program has an `event` open, and every 5 minutes after 10 minutes without a
change. What changes and changes back between two questions is left out.

If GitHub cannot be reached, a read waits on. If GitHub refuses, as after the end of a sign-in, the read fails, and the next
one waits again. The `event` at the top is for the repositories that `ls` shows when it is opened, and it does not open if
one of them cannot be read.

Each request needs a sign-in to GitHub. Without one, each read and write fails with a text that says how to sign in.

The code is not here: get it with `cosmic git`.

# Examples

    grep '"draft":false' OWNER/REPO/pull/index
    cat OWNER/REPO/pull/7285/body.md OWNER/REPO/pull/7285/changes.diff
    grep '"result":"failure"' OWNER/REPO/pull/7285/checks/index
    echo rerun > OWNER/REPO/pull/7285/ctl
    echo 'Rename `near` first.' >> OWNER/REPO/pull/7285/said
    exec 3<> OWNER/REPO/pull/new
    echo '{"head":"my-branch","title":"sh: a shorter prompt","body":"...","draft":true}' >&3
    read number <&3
    exec 3< OWNER/REPO/pull/7285/event
    grep -q '"merged":true' OWNER/REPO/pull/7285/status || grep -m1 '"merged":true' <&3
]]

local type Detail = GithubPulls.Detail

local record GithubFiles
  --- What [`GithubFiles.open`] takes.
  type Options = Copy.Options

  --- The files while they are open.
  record Open
    --- The folder, for [`Service.run`] or [`Service.folder`].
    at: Service.At
    --- Ends what asks GitHub, and closes the database. The files cannot be read after that.
    close: function(): (true) | (nil, Failure)
  end
end

--- Returns a file that only gives the text that `reads` returns.
local function text_file(reads: function(): (string) | (nil, Failure)): Service.At
  return Service.file({ read = function(): (string) | (nil, Failure)
    local text, why = reads()
    if text == nil then return nil, GithubLines.for_person(why) end
    return text
  end })
end

--- Returns a file `event`, which `opens` opens.
local function event_file(opens: function(): (Directory.Open) | (nil, Failure)): Service.At
  return Service.file({ mode = 0x124, open = function(_: Directory.How): (Directory.Open) | (nil, Failure)
    return opens()
  end })
end

--- Returns the files of the checks of a pull request, which `detail_of` returns.
local function checks_folder(copy: Copy, repo: Github.Repository, detail_of: function(): (Detail) | (nil, Failure)): Service.At
  --- Returns the checks, or a Failure if GitHub does not let the app read them.
  local function checks(): ({GithubPulls.Check}) | (nil, Failure)
    local detail, why = detail_of()
    if detail == nil then return nil, why end
    local refused = detail.pull.checks_why
    if refused ~= nil then
      return nil, Failure.new("GitHub does not give the checks: " .. refused)
    end
    return detail.checks
  end
  return Service.folder({
    index = text_file(function(): (string) | (nil, Failure)
      local all, why = checks()
      if all == nil then return nil, why end
      return GithubLines.check_lines(all)
    end),
  }, {
    names = function(): ({string}) | (nil, Failure)
      local all, why = checks()
      if all == nil then return nil, GithubLines.for_person(why) end
      local out: mut {string} = {}
      for _, check in ipairs(all) do
        local id = check.id
        if id ~= nil and check.run ~= nil then out[#out + 1] = tostring(id) end
      end
      return out
    end,
    find = function(text: string): Service.At?
      local id = math.tointeger(tonumber(text:match("^%d+$")))
      if id == nil then return nil end
      return Service.folder({ log = text_file(function(): (string) | (nil, Failure)
        local log, why = Github.job_log(copy.client.token, repo, id, copy.client.opts)
        if log == nil and why.code == 404 then
          return nil, Failure.new("GitHub has no log of this check: the job has not ended, or it is no job of GitHub Actions, or the log is too old")
        end
        if log == nil then return nil, why end
        return log
      end) })
    end,
  })
end

--- The lines of `ctl` that are one mutation.
local CHANGES <const>: {string: string} = {
  closed = "closePullRequest", open = "reopenPullRequest", draft = "convertPullRequestToDraft", ready = "markPullRequestReadyForReview",
}

--- Returns the folder of the pull request `number`.
local function pull_folder(copy: Copy, name: string, repo: Github.Repository, number: integer): Service.At
  --- Returns what reads the text that `says` makes of the detail.
  local function told(says: function(detail: Detail, seen: integer): string): function(): (string) | (nil, Failure)
    return function(): (string) | (nil, Failure)
      local detail, seen = copy:detail(name, repo, number)
      if detail == nil then return nil, GithubLines.for_person(seen) end
      return says(detail, seen)
    end
  end
  --- Changes the pull request by the mutation `mutation`.
  local function change(mutation: string, input?: {string: Json.Value}): (true) | (nil, Failure)
    local done, why = copy:change_one(name, repo, number, mutation, input)
    if done == nil then return nil, GithubLines.for_person(why) end
    return true
  end
  return Service.folder({
    status = text_file(told(function(detail: Detail, seen: integer): string
      local object = GithubLines.about(detail.pull)
      object["merged"], object["url"], object["seen"] = detail.pull.merged, detail.pull.url, GithubLines.time_text(seen)
      local mergeable = detail.mergeable
      if mergeable ~= nil then object["mergeable"] = mergeable end
      return GithubLines.line_of(object)
    end)),
    title = Service.file({
      read = told(function(detail: Detail): string return detail.pull.title .. "\n" end),
      write = function(text: string): (true) | (nil, Failure)
        return change("updatePullRequest", { title = String.trim(text) })
      end,
    }),
    ["body.md"] = Service.file({
      read = told(function(detail: Detail): string return detail.body end),
      write = function(text: string): (true) | (nil, Failure)
        return change("updatePullRequest", { body = text })
      end,
    }),
    ["changes.diff"] = text_file(function(): (string) | (nil, Failure)
      return copy:diff(name, repo, number)
    end),
    said = Service.posts(told(function(detail: Detail): string
      return GithubLines.said_lines(detail.said)
    end), function(text: string): (true) | (nil, Failure)
      if text:find("%S") == nil then return true end
      -- The dot keeps the spaces at the start, which can be code in Markdown.
      return change("addComment", { body = String.trim("." .. text):sub(2) })
    end),
    ctl = Service.control(told(function(detail: Detail): string
      return (if detail.pull.open then "state open\n" else "state closed\n" end) .. (if detail.pull.draft then "draft\n" else "ready\n" end)
    end), {
      state = function(value: string): (true) | (nil, Failure)
        if value ~= "closed" and value ~= "open" then
          return nil, Failure.new("use: state closed, or state open")
        end
        return change(CHANGES[value]!)
      end,
      draft = Service.bare(function(verb: string): (true) | (nil, Failure)
        return change(CHANGES[verb]!)
      end),
      ready = Service.bare(function(verb: string): (true) | (nil, Failure)
        return change(CHANGES[verb]!)
      end),
      merge = function(commit: string): (true) | (nil, Failure)
        if commit:find("^%x*$") == nil then
          return nil, Failure.new("use: merge, or merge COMMIT")
        end
        local done, why = copy:merge(name, repo, number, commit)
        if done == nil then return nil, GithubLines.for_person(why) end
        return true
      end,
      rerun = Service.bare(function(_: string): (true) | (nil, Failure)
        local done, why = copy:rerun(name, repo, number)
        if done == nil then return nil, GithubLines.for_person(why) end
        return true
      end),
    }),
    event = event_file(function(): (Directory.Open) | (nil, Failure)
      return copy:watch({ [name] = repo }, number)
    end),
    checks = checks_folder(copy, repo, function(): (Detail) | (nil, Failure)
      local detail, why = copy:detail(name, repo, number)
      if detail == nil then return nil, why end
      return detail
    end),
  })
end

--- Returns the folder `pull` of a repository.
local function pulls_folder(copy: Copy, name: string, repo: Github.Repository): Service.At
  return Service.folder({
    index = text_file(function(): (string) | (nil, Failure)
      local pulls, why = copy:open_pulls(name, repo)
      if pulls == nil then return nil, why end
      local out: mut {string} = {}
      for i, pull in ipairs(pulls) do
        out[i] = GithubLines.line_of(GithubLines.about(pull))
      end
      return table.concat(out)
    end),
    new = Service.exchange(function(text: string): (Service.Log) | (nil, Failure)
      local number, why = copy:begin(name, repo, text)
      if number == nil then return nil, GithubLines.for_person(why) end
      local answer = Service.log()
      answer:append(("%d\n"):format(number))
      answer:finish()
      return answer
    end, function(): Service.Log? return nil end),
    event = event_file(function(): (Directory.Open) | (nil, Failure)
      return copy:watch({ [name] = repo })
    end),
  }, {
    names = function(): ({string}) | (nil, Failure)
      local pulls, why = copy:open_pulls(name, repo)
      if pulls == nil then return nil, GithubLines.for_person(why) end
      local out: mut {string} = {}
      for i, pull in ipairs(pulls) do
        out[i] = tostring(pull.number)
      end
      return out
    end,
    -- A path asks nothing of GitHub, so a number that is no pull request fails when its files are read.
    find = function(text: string): Service.At?
      local number = math.tointeger(tonumber(text:match("^[1-9]%d*$")))
      return if number ~= nil then pull_folder(copy, name, repo, number) else nil end
    end,
  })
end

--- Returns the folder of the person or organization `owner`.
local function owner_folder(copy: Copy, owner: string): Service.At
  return Service.folder({}, {
    names = function(): ({string}) | (nil, Failure)
      local all, why = copy:repositories()
      if all == nil then return nil, why end
      local out: mut {string} = {}
      for _, full in ipairs(all) do
        local its, name = full:match("^([^/]+)/(.+)$")
        if its ~= nil and name ~= nil and its:lower() == owner:lower() then out[#out + 1] = name end
      end
      return out
    end,
    find = function(name: string): Service.At?
      local repo, _ = Github.repository("https://github.com/" .. owner .. "/" .. name)
      -- An address can end with .git or not, but a folder has one name.
      if repo == nil or repo.name ~= name then return nil end
      -- GitHub takes a name in any case for the same one.
      return Service.folder({ pull = pulls_folder(copy, (owner .. "/" .. name):lower(), repo) })
    end,
  })
end

--- Opens the files, in a task of [`Poll.run`]. Makes the database if it is missing. Returns nil and a Failure if it cannot
--- be opened.
function GithubFiles.open(how?: GithubFiles.Options): (GithubFiles.Open) | (nil, Failure)
  local copy, unopened = Copy.open(how)
  if copy == nil then return nil, unopened end
  return {
    at = Service.folder({
      README = Service.readme(README),
      status = text_file(function(): (string) | (nil, Failure) return copy:status() end),
      event = event_file(function(): (Directory.Open) | (nil, Failure)
        local all, why = copy:repositories()
        if all == nil then return nil, why end
        local names: mut {string: Github.Repository} = {}
        for _, full in ipairs(all) do
          local repo, _ = Github.repository("https://github.com/" .. full)
          if repo ~= nil then names[full:lower()] = repo end
        end
        return copy:watch(names)
      end),
    }, {
      names = function(): ({string}) | (nil, Failure)
        local all, why = copy:repositories()
        if all == nil then return nil, why end
        local out: mut {string} = {}
        local there: mut {string: boolean} = {}
        for _, full in ipairs(all) do
          local owner = full:match("^[^/]+") or full
          if there[owner] == nil then out[#out + 1] = owner end
          there[owner] = true
        end
        return out
      end,
      find = function(owner: string): Service.At?
        return if owner:find("^%w[%w_-]*$") ~= nil then owner_folder(copy, owner) else nil end
      end,
    }),
    close = function(): (true) | (nil, Failure) return copy:close() end,
  }
end

--- Serves the files as the service `name` until a signal comes ([`Service.run`]).
function GithubFiles.run(name: string): (true) | (nil, Failure)
  local open: mut {GithubFiles.Open} = {}
  return Service.run(name, function(): (Service.At) | (nil, Failure)
    local files, why = GithubFiles.open()
    if files == nil then return nil, why end
    open[1] = files
    return files.at
  end, function()
    for _, files in ipairs(open) do
      local _, _ = files.close()
    end
  end)
end

return GithubFiles
