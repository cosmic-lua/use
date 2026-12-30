--- Windows in which a person writes texts for an agent: the app Say, and what any app gets that writes `compose` and `fixed` (apps/windows/main.tl).

local Desk = require("tests.desk")
local Json = require("cosmic.json")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "practice", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" }, { path = "words.tl", letters = "r" } }, loopback = { "127.0.0.1" } }

--- An agent that repeats what it hears, with a button for `Say`.
local ECHO <const> = [[
local Json = require("cosmic.json")
local Link = require("lib.link")
local State = require("lib.state")
local own = Link.own
local events = assert(Link.follow(own))
assert(Link.write(own .. "/ctl", "input"))
State.idle()
for event in events do
  local text = Json.string_of(event["text"]) or ""
  if event["kind"] == "press" and text == "Say" then assert(Link.run("Say")) end
  if event["kind"] == "line" then
    assert(Link.write(own .. "/add", (Json.string_of(event["of"]) or "tag") .. (if event["now"] == true then " now" else "" end) .. ": " .. text .. "\n"))
  end
end
]]
--- Another program with a text of the person, which does not know agents.
local PAD <const> = [[
local Json = require("cosmic.json")
local Link = require("lib.link")
local events = assert(Link.follow(Link.own))
assert(Link.write(Link.own .. "/ctl", "compose\nfixed 5"))
for event in events do
  if event["kind"] == "press" and event["text"] == "Fail" then error("no") end
  if event["kind"] == "press" then assert(Link.write(Link.own .. "/add", "pressed " .. (Json.string_of(event["text"]) or "") .. "\n")) end
end
]]
local FILES <const>: {string: string | false} = { ["apps/Echo/main.tl"] = ECHO, ["apps/Pad/main.tl"] = PAD, ["s.md"] = "two cups\n" }

--- Starts an agent, and waits until it is there.
local function echo(desk: Desk, name: string)
  desk:line("page", "Echo")
  desk:status(name, "idle")
end

--- Presses `Say` in the window of an agent while `+Say` is open, and waits until that `Say` has done all its work: the cursor comes last.
local function says(desk: Desk, from: string)
  desk.focused = ""
  desk:press(from, "Say")
  desk:wait("the cursor", function(): true?
    return if desk.focused == desk:window("+Say").id then true else nil end
  end)
end

--- Waits until the tag of a window has `line` after its bar.
local function names(desk: Desk, name: string, line: string)
  desk:wait(name .. " with | " .. line, function(): true?
    local part = desk:has(name)
    return if part ~= nil and (part.tag:match("|%s*(.-)%s*$")) == line then true else nil end
  end)
end

--- Returns the height of a window: its share of the 650 pixels of its column.
local function height(desk: Desk, name: string): number
  local id, sum, mine = desk:window(name).id, 0.0, 0.0
  for i = #desk.said, 1, -1 do
    for _, column in ipairs(desk.said[i]!.columns or {}) do
      sum, mine = 0, 0
      for _, one in ipairs(column.windows) do
        if one.seen then sum = sum + one.size end
        if one.id == id then mine = one.size end
      end
      if mine > 0 then return (mine / sum) * (desk.height - 50) end
    end
  end
  error(name .. " is in no layout")
end

--- Waits until a window is that high, to a pixel or two.
local function high(desk: Desk, name: string, wanted: number)
  desk:wait(name .. " of the height " .. tostring(wanted), function(): true?
    return if math.abs(height(desk, name) - wanted) < 2 then true else nil end
  end)
end

--- The height of a window of `lines` lines, with the tag of the desk and the theme that comes with cosmic.
local function of_lines(lines: number): number return 34 + 29 + lines * 14 * 1.4 end

local function test_a_text_goes_to_the_agent_that_the_tag_names()
  Desk.run(function(desk)
    echo(desk, "+Echo")
    echo(desk, "+Echo2")
    desk:press("+Echo", "Say")
    names(desk, "+Say", "+Echo")
    local id = desk:window("+Say").id
    -- It is right below its agent, and the cursor goes there.
    desk:wait("the place", function(): true?
      for _, column in ipairs(desk.columns) do
        for n, one in ipairs(column) do
          if one == desk:window("+Echo").id and column[n + 1] == id then return true end
        end
      end
      return nil
    end)
    desk:wait("the cursor", function(): true?
      return if desk.focused == id then true else nil end
    end)
    desk:status("+Say", "to +Echo")
    desk:commands("+Say", "View Del Send Now Comments")
  end, { files = FILES })
end

local function test_a_text_is_written_and_sent()
  Desk.run(function(desk)
    echo(desk, "+Echo")
    desk:line("page", "Say")
    names(desk, "+Say", "+Echo")
    -- Three lines high, also after the text grows and the column changes.
    high(desk, "+Say", of_lines(3))
    desk:types("+Say", "# one\ntwo\n\nfour\nfive\nsix")
    high(desk, "+Say", of_lines(3))
    local id = desk:window("+Say").id
    desk:heard("colors", function(said): boolean
      return said.id == id and (said.colors or {})["heading"] ~= nil
    end)
    desk:ctl("+Say", 'key Run {"from":0,"to":0,"here":false}')
    desk:text("+Echo", "+Say: # one\ntwo\n\nfour\nfive\nsix\n")
    assert(desk:window("+Say").body == "", desk:picture())
    names(desk, "+Say", "+Echo")
    desk:press("+Say", "Undo")
    desk:text("+Say", "# one")
    desk:select("+Say", "two")
    desk:ctl("+Say", 'key Now {"from":0,"to":0,"here":false}')
    desk:text("+Echo", "+Say now: two\n")
    -- Enter in the tag runs nothing, and a command leaves the name there.
    desk.focused = ""
    desk:line("+Say", "+Echo")
    assert(desk.focused == id, desk:picture())
    names(desk, "+Say", "+Echo")
    desk:line("+Say", "Collapse")
    names(desk, "+Say", "+Echo")
    desk:line("+Say", "Share")
    high(desk, "+Say", of_lines(3))
    desk:line("+Say", "ls")
    assert(desk.focused == id and desk:has("+ls") == nil, desk:picture())
    desk:status("+Say", "ls takes no text")
    -- The person gives it another height, which stays.
    desk:ctl("+Say", "divide " .. tostring(650 - 300))
    high(desk, "+Say", 300)
    desk:line("page", "echo hi")
    desk:text("+echo2", "hi")
    high(desk, "+Say", 300)
  end, { files = FILES })
end

local function test_a_second_say_goes_to_the_open_window()
  Desk.run(function(desk)
    echo(desk, "+Echo")
    echo(desk, "+Echo2")
    desk:line("page", "Say +Echo2")
    names(desk, "+Say", "+Echo2")
    desk:wait("the cursor", function(): true?
      return if desk.focused == desk:window("+Say").id then true else nil end
    end)
    desk:types("+Say", "a draft")
    says(desk, "+Echo")
    names(desk, "+Say", "+Echo2")
    -- The text does not go to another agent if its agent is gone.
    desk:press("+Echo2", "Del")
    desk:status("+Say", "+Echo2 takes no text")
    desk:press("+Say", "Send")
    desk:text("+Errors", "Send: +Echo2 takes no text")
    assert(desk:window("+Say").body == "a draft" and desk:window("+Echo").body == "", desk:picture())
    says(desk, "+Echo")
    names(desk, "+Say", "+Echo")
    assert(desk:window("+Say").body == "a draft" and desk:has("+Say2") == nil, desk:picture())
    -- Capitals do not matter. Words of a comment are no name, and they stay.
    desk:bar("+Say", "+echo")
    desk:status("+Say", "to +Echo")
    desk:line("page", "Echo")
    desk:status("+Echo2", "idle")
    says(desk, "+Echo2")
    names(desk, "+Say", "+echo")
    -- A window that has all the space gives some to the text.
    desk:press("+Errors", "Del")
    desk:ctl("+Echo", "size all")
    high(desk, "+Say", 34)
    says(desk, "+Echo")
    high(desk, "+Say", of_lines(3))
    -- Without a name, the text goes nowhere.
    desk:bar("+Say", "")
    desk:press("+Say", "Send")
    desk:text("+Errors", "Send: write the name of an agent")
    -- An id is a name too.
    desk:bar("+Say", desk:window("+Echo").id)
    desk:status("+Say", "to +Echo")
    desk:press("+Say", "Send")
    desk:text("+Echo", "+Say: a draft\n")
    -- `Tidy` leaves the window there, and it stays without an agent.
    desk:press("+Echo", "Del")
    desk:press("page", "Tidy")
    desk:window("+Say")
  end, { files = FILES })
end

local function test_say_without_an_agent_says_so()
  Desk.run(function(desk)
    desk:line("home.md", "Say")
    desk:text("+Say", "Say: there is no agent.")
    -- A line uses the window again only after its program has ended.
    desk:over("+Say")
    desk:line("home.md", "Say +Nobody")
    desk:text("+Say", "Say: +Nobody is no agent on this page")
    desk:over("+Say")
    -- The same window is then free for an agent that is there. It is in another folder.
    desk:line("home.md", "cd practice; Echo")
    desk:status("practice/+Echo", "idle")
    desk:line("home.md", "Say practice/+Echo")
    names(desk, "+Say", "practice/+Echo")
    assert(desk:window("+Say").body == "", desk:picture())
  end, { files = FILES })
end

local function test_the_comments_come_into_the_text()
  Desk.run(function(desk)
    echo(desk, "+Echo")
    desk:line("page", "Say")
    names(desk, "+Say", "+Echo")
    desk:press("+Say", "Comments")
    desk:status("+Say", "done: There are no open comments")
    desk:line("home.md", "win plumb s.md")
    desk:ctl("s.md", 'comment {"text":"cups","words":"enough?"}')
    desk:types("+Say", "Look:")
    desk:press("+Say", "Comments")
    local text = desk:text("+Say", "enough?").body
    assert(text:find("^Look:\n\nThe open comments:\n\ns.md#c1 at s.md:1 on \"cups\"\n") ~= nil, text)
    assert(desk:window("+Echo").body == "", desk:picture())
    -- `Undo` takes only the comments back.
    desk:press("+Say", "Undo")
    desk:wait("the text before", function(): true?
      return if desk:window("+Say").body == "Look:" then true else nil end
    end)
    desk:press("+Say", "Redo")
    desk:text("+Say", "enough?")
    -- The page starts again: the text is there, and the program starts again for a press.
    local again = Desk.again(desk)
    assert(again:window("+Say").body == text, again:picture())
    names(again, "+Say", "+Echo")
    high(again, "+Say", of_lines(3))
    again:press("+Say", "Comments")
    again:wait("the comments twice", function(): true?
      return if select(2, again:window("+Say").body:gsub("enough%?", "")) == 2 then true else nil end
    end)
    names(again, "+Say", "+Echo")
    assert(again:has("+Say2") == nil and select(2, again:window("+Say").tag:gsub("Comments", "")) == 1, again:picture())
    -- The text still goes to the agent, which starts again for it.
    again:press("+Say", "Send")
    again:text("+Echo", "+Say: Look:")
    assert(again:window("+Say").body == "", again:picture())
    again:close()
  end, { files = FILES })
end

local function test_a_comment_on_the_text_does_not_change_its_receiver()
  Desk.run(function(desk)
    -- `Docs` takes lines and is no agent.
    desk:line("home.md", "Docs string")
    desk:status("+Docs", "idle")
    desk:line("page", "Say")
    desk:text("+Say", "Say: there is no agent.")
    desk:over("+Say")
    echo(desk, "+Echo")
    echo(desk, "+Echo2")
    desk:line("+Echo2", "hi")
    desk:text("+Echo2", "tag: hi")
    desk:line("home.md", "Say")
    names(desk, "+Say", "+Echo")
    desk:types("+Say", "two cups")
    desk:select("+Say", "cups")
    desk:ctl("+Say", 'words {"id":null}')
    desk:bar("+Say", "why")
    desk:status("+Say", "to +Echo")
    desk:line("home.md", "win cat +Say/to; echo ok")
    desk:text("+win", desk:window("+Echo").id .. "ok")
    -- If the agent goes now, another one gets the text, and the words of the comment stay.
    desk:press("+Echo", "Del")
    desk:press("+Echo2", "Say")
    desk:status("+Say", "to +Echo2")
    names(desk, "+Say", "why")
    says(desk, "+Echo2")
    desk:press("+Say", "Send")
    desk:text("+Echo2", "+Say")
  end, { files = FILES })
end

local function test_errors_of_the_program_stay_out_of_the_text()
  Desk.run(function(desk)
    desk:line("page", "Pad")
    desk:commands("+Pad", "View Del Send Now")
    desk:types("+Pad", "a draft")
    desk:write(desk:window("+Pad").id .. "/tag", "+Pad Del Fail | ")
    desk:press("+Pad", "Fail")
    desk:text("+Errors", "exit 1")
    assert(desk:window("+Pad").body == "a draft", desk:picture())
  end, { files = FILES })
end

local function test_any_app_can_leave_its_text_to_the_person()
  Desk.run(function(desk)
    echo(desk, "+Echo")
    echo(desk, "+Echo2")
    desk:line("page", "Pad")
    desk:commands("+Pad", "View Del Send Now")
    high(desk, "+Pad", of_lines(5))
    -- Tab writes the names of the windows that take text, and of no others.
    local id = desk:window("+Pad").id
    local function tab(typed: string, wanted: string)
      desk:bar("+Pad", typed)
      desk:ctl("+Pad", "complete " .. assert(Json.encode({ at = #desk:window("+Pad").tag, tag = desk:window("+Pad").tag, how = "next" })))
      names(desk, "+Pad", wanted)
    end
    tab("+E", "+Echo")
    assert(desk:window("+Pad").status:find("+Echo2", 1, true) ~= nil and desk:window("+Pad").status:find("+Pad", 1, true) == nil, desk:picture())
    tab("+Echo2", "+Echo2")
    tab(desk:window("+Echo2").id:sub(1, 4), desk:window("+Echo2").id)
    desk:type("+Pad", "hi")
    desk:press("+Pad", "Send")
    desk:text("+Echo2", "+Pad: hi\n")
    -- A press on a word of its tag goes to the app, also if it has ended.
    desk:write(id .. "/tag", "+Pad Del Send Now Sum | +Echo")
    desk:press("+Pad", "Sum")
    desk:text("+Pad", "pressed Sum\n")
    desk:press("+Pad", "Stop")
    desk:over("+Pad")
    desk:press("+Pad", "Sum")
    desk:text("+Pad", "pressed Sum\npressed Sum\n")
    desk:ctl("+Pad", "fixed 2")
    high(desk, "+Pad", of_lines(2))
    desk:ctl("+Pad", "fixed 0")
    assert(desk.refused == "fixed: write a number of lines from 1 to 100, such as fixed 3", desk.refused)
  end, { files = FILES })
end

local function test_the_name_after_the_bar_links_a_text_without_a_program()
  Desk.run(function(desk)
    echo(desk, "+Echo")
    echo(desk, "+Echo2")
    desk:line("home.md", "New +Plan")
    desk.focused = ""
    desk:line("+Plan", "+Echo")
    names(desk, "+Plan", "+Echo")
    assert(desk.focused == desk:window("+Plan").id, desk:picture())
    desk:type("+Plan", "hi")
    desk:press("+Plan", "Send")
    desk:text("+Echo", "+Plan: hi\n")
    -- Another line still runs there.
    desk:line("+Plan", "New s.md")
    desk:window("s.md")
  end, { files = FILES })
end
