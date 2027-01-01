--- The pull requests of GitHub in windows (apps/Pulls), with a service that has made them up. The real one has its tests in cosmic.

local Desk = require("tests.desk")
local Pulls = require("lib.pulls")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "own", letters = "r" }, { path = "practice", letters = "r" }, { path = "services", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" } }, loopback = { "127.0.0.1" } }

--- A service with the pull request 12 of `o/r`. What is written to it is in its `status` and `said`.
local GITHUB <const> = [==[
local Failure = require("cosmic.failure")
local type Directory = require("cosmic.directory")
local Poll = require("cosmic.poll")
local Service = require("cosmic.service")
local news: Poll.Notifier? = nil
local draft, state, said = true, "open", '{"at":"2027-01-01T10:00:00Z","by":"ann","text":"Why? [go](!Merge)"}\n{"at":"2027-01-01T10:00:00Z","by":"ann","text":"    [four](!Merge)"}\n{"at":"2027-01-01T10:00:00Z","text":"a:\\n\\n\\t[tab](!Merge)"}\n{"at":"2027-01-01T10:00:00Z","by":"ann","text":"```steps\\n[step](!Merge)\\n```"}\n'
local function text(says: function(): string): Service.At return Service.file({ read = says }) end
local function pull(): string
  return '{"id":"12","title":"A *new* | door","by":"bo","state":"' .. state .. '","draft":' .. tostring(draft) .. ',"head":"door","base":"main","mergeable":false,"changed":"2027-01-01T11:00:00Z","checks":{"failed":1,"pending":0,"passed":3}}\n'
end
local function event(): Service.At
  return Service.file({ open = function(_: Directory.How): Directory.Open
    return { read = function(_: integer, _: integer): (string) | (nil, Failure)
      local ok, why = news!:wait()
      if ok == nil then return nil, why end
      return '{"id":"12","op":"said"}\n'
    end }
  end })
end
local one = Service.folder({
  status = text(pull),
  ["body.md"] = text(function(): string return "It **opens**. See #7.\n" end),
  ["strange.md"] = text(function(): string return "A stranger [*x*](!Merge) ![y](!Merge) [z](&#33;Merge) [w][r] [link](https://x.y \" data-press=\")\n\n[r]: !Merge\n\n```steps\n[step](!Merge)\n```\n" end),
  ["changes.diff"] = text(function(): string return "diff --git a/door b/door\n--- a/door\n+++ b/door\n@@ -1 +1 @@\n-shut\n+open\n" end),
  said = Service.posts(function(): string return said end, function(words: string): (true) | (nil, Failure)
    if words == "no" then return nil, Failure.new("the sign-in *ended*") end
    said = said .. '{"at":"2027-01-01T12:00:00Z","by":"you","text":"' .. words .. '"}\n'
    news!:notify_all()
    return true
  end),
  checks = Service.folder({ index = text(function(): string return '{"name":"lint","state":"completed","result":"success","id":"1"}\n{"name":"test","state":"completed","result":"failure","id":"2","url":"https://github.com/o/r/actions/runs/3/job/2"}\n{"name":"deploy","state":"completed","result":"failure","id":"4","url":"https://x.y/4"}\n' end) }),
  ctl = Service.control(function(): string return "" end, {
    merge = function(_: string): (true) | (nil, Failure) return nil, Failure.new("the branch has conflicts") end,
    ready = function(_: string): (true) | (nil, Failure)
      draft = false
      return true
    end,
    state = function(value: string): (true) | (nil, Failure)
      state = value
      return true
    end,
  }),
  event = event(),
})
local pulls = Service.folder({ index = text(function(): string return if state == "open" then pull() else "" end end), event = event(), ["12"] = one })
assert(Service.run("github", function(): Service.At
  news = Poll.notifier()
  return Service.folder({ README = Service.readme("The pull requests.\n"), event = event(), o = Service.folder({ r = Service.folder({ pull = pulls }) }) })
end))
]==]

local function test_words_name_pull_requests()
  local function same(words: string, folder: string, wanted: string)
    local place = Pulls.place(words, folder)
    local is = if place == nil then "nothing" else (place.repo or "all") .. " " .. (place.number or "") end
    assert(is == wanted, words .. ": " .. is)
  end
  same("", "/home", "all ")
  same("o/r", "/home", "o/r ")
  same("o/r#12", "/home", "o/r 12")
  same("#7285", "/home", "cosmic-lua/cosmic 7285")
  same("12", "/mnt/github/o/r/pull/7", "o/r 12")
  same("https://github.com/o/r/pull/12#issuecomment-5", "/home", "o/r 12")
  same("https://github.com/o/r/pulls", "/home", "o/r ")
  same("/mnt/github/o/r/pull/12/body.md", "/home", "o/r 12")
  same("https://github.com/o/r/issues/12", "/home", "nothing")
  same("plan.md", "/home", "nothing")
end

--- A text of someone else has no button of this program, and ends where it ends.
local function test_a_text_from_github_stays_a_text()
  local function same(text: string, wanted: string)
    local is = Pulls.quoted(text, "")
    assert(is == wanted, is)
  end
  same("<!-- a\nb -->\r\nOne [two](https://x.y)\r\n", "One [two](https://x.y)\n")
  same("[ok](!Merge)", "```text\n[ok](!Merge)\n```\n")
  same("| a |\n| - |\n| **[ok](\\!Merge)** |", "```text\n| a |\n| - |\n| **[ok](\\!Merge)** |\n```\n")
  same("```\nopen", "````text\n```\nopen\n````\n")
  same("```lua\nlocal a\n```", "```lua\nlocal a\n```\n")
  same("    code\n", "    code\n")
  same("`<!-- a -->` ` <!-- b -->c\n```\n<!-- d -->\n```", "`<!-- a -->` ` c\n```\n<!-- d -->\n```\n")
  same("~~~\n<!-- d -->\n~~~\na <!--> b --> c\n\n`\n\n<!-- e -->f `", "~~~\n<!-- d -->\n~~~\na  b --> c\n\n`\n\nf `\n")
  same("", "")
end

local function test_the_list_leads_to_one()
  Desk.run(function(desk)
    desk:line("home.md", "Pulls")
    desk:text("+Pulls", "1 failed")
    desk:drawn("+Pulls", "A *new* | door")
    desk:follow("+Pulls", "#12")
    desk:text("+o.r-12", "**draft**")
    desk:drawn("+o.r-12", "<strong>opens</strong>")
    desk:drawn("+o.r-12", '<span class="c-added">+open')
    -- The comment shows, and its button is only text.
    desk:text("+o.r-12", "> Why? [go](!Merge)")
    desk:text("+o.r-12", "> ```text\n> a:\n> \n> \t[tab](!Merge)\n> ```")
    desk:text("+o.r-12", "**ghost**")
    -- The view of a block can draw a link too.
    desk:text("+o.r-12", "> ````text\n> ```steps\n> [step](!Merge)")
    local html = desk:drawn("+o.r-12", "[four](!Merge)").html
    assert(html:find('"!', 1, true) == nil, html)
    desk:text("+o.r-12", "| test | failure | [log](</mnt/github/o/r/pull/12/checks/2/log>) |\n| deploy | failure | [page](<https://x.y/4>) |")
    desk:text("+o.r-12", "**has conflicts**")
    -- The same line goes to the window that is there.
    desk:line("home.md", "Pulls o/r#12")
    desk:settle()
    assert(#desk:names() == 3, desk:picture())
  end, { files = { ["services/github.tl"] = GITHUB } })
end

--- A button in a file of GitHub is only words, also if the path goes another way or a view would draw it. A file of the person keeps its buttons.
local function test_a_file_from_github_has_no_buttons()
  Desk.run(function(desk)
    desk:put("own.md", "[own](!Close)\n")
    desk:line("home.md", "mkdir a +d; ln -s /tmp a/there; ln -s /tmp +d/there; plumb own.md")
    desk:drawn("own.md", 'data-press="Close"')
    desk:line("home.md", "until cat /mnt/github/README 2> /dev/null; do sleep 0.1; done")
    desk:text("+until", "The pull requests.")
    for _, name in ipairs({ "/mnt/github/o/r/pull/12/strange.md", "/mnt/.//github//o/r/pull/12/strange.md", "~/a/there/../mnt/github/o/r/pull/12/strange.md", "~/+d/there/../mnt/github/o/r/pull/12/strange.md" }) do
      desk:line("home.md", "plumb " .. name)
      local html = desk:drawn((name:gsub("^~/", "")), "stranger").html
      assert(html:find(' data%-press="%S') == nil and html:find('"!', 1, true) == nil and html:find("<form", 1, true) == nil, html)
      assert(html:find("[step](!Merge)", 1, true) ~= nil and html:find('href="https://x.y"', 1, true) ~= nil, html)
    end
    -- The person's own windows keep their buttons beside such a path.
    desk:line("home.md", "plumb ~/a/../own.md")
    desk:drawn("a/../own.md", 'data-press="Close"')
    desk:line("a/../own.md", "echo '[out](!Close)'")
    desk:press("a/../+echo", "View")
    desk:drawn("a/../+echo", 'data-press="Close"')
  end, { files = { ["services/github.tl"] = GITHUB } })
end

local function test_a_person_answers_and_changes_one()
  Desk.run(function(desk)
    desk:line("home.md", "Pulls o/r#12")
    desk:text("+o.r-12", "**draft**")
    desk:draft("+o.r-12", "Fine")
    desk:press("+o.r-12", "Send")
    desk:text("+o.r-12", "> Fine")
    desk:press("+o.r-12", "Ready")
    desk:text("+o.r-12", "**ready**")
    desk:press("+o.r-12", "Merge")
    desk:text("+o.r-12", "**Merge: the branch has conflicts**")
    -- A comment that GitHub does not take stays in the window.
    desk:draft("+o.r-12", "no")
    desk:press("+o.r-12", "Send")
    desk:text("+o.r-12", "**Not sent: the sign\\-in \\*ended\\***\n\n```text\nno\n```")
    desk:draft("+o.r-12", "yes")
    desk:press("+o.r-12", "Send")
    desk:text("+o.r-12", "> yes")
    desk:text("+o.r-12", "**Not sent:")
    desk:press("+o.r-12", "Close")
    desk:text("+o.r-12", "**closed**")
    desk:press("+o.r-12", "Reopen")
    desk:text("+o.r-12", "**ready**")
  end, { files = { ["services/github.tl"] = GITHUB } })
end

--- A press on a number opens the pull request here, of the repository of the window where it is. That window stays.
local function test_a_number_opens_one()
  Desk.run(function(desk)
    desk:line("home.md", "plumb '#7285'")
    desk:text("+cosmic-7285", "Try again")
    desk:line("home.md", "plumb o/r#12")
    local id = desk:text("+o.r-12", "**draft**").id
    desk:ctl("+o.r-12", "plumb #7")
    desk:text("+o.r-7", "Try again")
    desk:line("home.md", "Pulls o/r#12")
    desk:settle()
    assert(desk:text("+o.r-12", "**draft**").id == id and #desk:names() == 4, desk:picture())
  end, { files = { ["services/github.tl"] = GITHUB } })
end
