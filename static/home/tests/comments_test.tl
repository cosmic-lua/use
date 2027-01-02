--- Comments on texts: the command `comment` of `ctl`, and the app Comments (lib/comments.tl).

local Desk = require("tests.desk")
local Host = require("lib.host")
local Json = require("cosmic.json")
local Shown = require("lib.shown")
local String = require("cosmic.string")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "own", letters = "r" }, { path = "plumbing.tl", letters = "r" }, { path = "practice", letters = "r" }, { path = "services", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" } }, loopback = { "127.0.0.1" } }

local TEXT <const> = "# Soup\n\nBuy two cups of beans, and more beans.\n\nCook the beans.\n"

--- Writes a line `comment` for a window or the page. Returns the error, or nil.
local function comment(desk: Desk, name: string, what: {string: Json.Value}): string?
  desk:ctl(name, "comment " .. assert(Json.encode(what)))
  return desk.refused
end

--- Returns the texts of a comment for the page: who, and what.
local function says(one: Host.Remark): string
  local out: mut {string} = {}
  for i, said in ipairs(one.says) do
    out[i] = assert(said.html:match("^<p><b>([^<]+)</b> <time ")) .. ": " .. said.text
  end
  return table.concat(out, "; ")
end

--- Waits until the page has the open comments `all` on the window `name`, with a line for each one.
local function talks(desk: Desk, name: string, all: string): Host.Message
  local id = desk:window(name).id
  return desk:wait("the comments: " .. all, function(): Host.Message?
    for i = #desk.said, 1, -1 do
      local said = desk.said[i]!
      if said.kind == "drawing" and said.id == id then
        local out: mut {string} = {}
        for n, one in ipairs(said.comments or {}) do
          out[n] = says(one)
        end
        return if table.concat(out, "\n") == all then said else nil end
      end
    end
    return nil
  end)
end

--- Returns the id of the comment `n` on the window `name`, as [`talks`] waits for all of them.
local function id_of(desk: Desk, name: string, n: integer, all: string): string
  return talks(desk, name, all).comments![n]!.id
end

local function test_a_text_begins_with_its_writer_and_its_time()
  local AT <const> = "2020-01-02T03:04:05Z"
  local time = '<time datetime="' .. AT .. '" data-short="Jan 2, 2020" data-long="Thursday, January 2, 2020 at 3:04:05 AM UTC" tabindex="0">' .. AT .. "</time>"
  assert(Shown.said("you", AT, "*yes*") == "<p><b>you</b> " .. time .. " <em>yes</em></p>\n", Shown.said("you", AT, "*yes*"))
  local list = Shown.said("+A<b>", AT, "- one")
  assert(String.starts_with(list, "<p><b>+A&lt;b&gt;</b> " .. time .. "</p><ul>"), list)
  assert(Shown.said("you", "", "yes") == "<p><b>you</b> yes</p>\n", Shown.said("you", "", "yes"))
  local old = Shown.said("you", "", "yes", "/n/dump/2026/1231/home/a b.md:3")
  assert(old:find('^<p><b>you</b> <a [^>]*href="[^"]*/n/dump/2026/1231/home/a[^"]*b%.md:3"[^>]*>old text</a> yes</p>') ~= nil, old)
end

local function test_the_page_learns_the_times_of_comments()
  Desk.run(function(desk)
    desk:line("home.md", "plumb s.txt")
    desk:window("s.txt")
    assert(comment(desk, "s.txt", { text = "beans", words = "which?" }) == nil, desk.refused)
    local html = talks(desk, "s.txt", "you: which?").comments![1]!.says[1]!.html
    local at = assert(html:match('datetime="([^"]+)"'))
    desk:ctl("s.txt", "whole " .. at)
    desk:wait("the time", function(): true?
      for _, said in ipairs(desk.said) do
        if said.kind == "times" and (said.times or {})[at] ~= nil then return true end
      end
      return nil
    end)
  end, { files = { ["s.txt"] = "beans\n" } })
end

local function test_a_comment_gets_answers_and_is_closed_and_opened()
  Desk.run(function(desk)
    desk:line("home.md", "plumb s.md")
    desk:window("s.md")
    -- Without a position, it is on the first such words. With one, on those.
    assert(comment(desk, "s.md", { text = "beans", words = "which?" }) == nil, desk.refused)
    local cook = desk:place("s.md", "Cook the beans")
    assert(comment(desk, "s.md", { text = "beans", start = cook + 9, ["end"] = cook + 14, words = "how long?" }) == nil, desk.refused)
    local both = talks(desk, "s.md", "you: which?\nyou: how long?")
    assert(both.comments![2]!.on.from == cook + 9 and both.comments![1]!.says[1]!.html:find("</time> which?</p>", 1, true) ~= nil)
    assert(#both.marks! == 0)
    local first, second = both.comments![1]!.id, both.comments![2]!.id
    assert(comment(desk, "s.md", { id = first, words = "white ones" }) == nil)
    talks(desk, "s.md", "you: which?; you: white ones\nyou: how long?")
    assert(comment(desk, "s.md", { id = first, closed = true }) == nil)
    talks(desk, "s.md", "you: how long?")
    assert(comment(desk, "s.md", { id = first, closed = false }) == nil)
    talks(desk, "s.md", "you: which?; you: white ones\nyou: how long?")
    -- The program knows which comments show only their sign. To show one opens it.
    local function folded(wanted: string)
      desk:wait("folded: " .. wanted, function(): boolean?
        for i = #desk.said, 1, -1 do
          local said = desk.said[i]!
          if said.kind ~= "drawing" or said.id ~= desk:window("s.md").id then continue end
          local out: mut {string} = {}
          for n, one in ipairs(said.comments or {}) do
            out[n] = tostring(one.folded == true)
          end
          return if table.concat(out, " ") == wanted then true else nil end
        end
        return nil
      end)
    end
    assert(comment(desk, "s.md", { id = second, folded = true }) == nil, desk.refused)
    folded("false true")
    assert(comment(desk, "s.md", { id = second, folded = true, all = true }) == nil, desk.refused)
    folded("true true")
    assert(comment(desk, "s.md", { id = second, folded = false, all = true }) == nil, desk.refused)
    folded("false false")
    -- `Undo` of a drawing does not know comments.
    desk:ctl("s.md", "draw")
    desk:press("s.md", "Undo")
    talks(desk, "s.md", "you: which?; you: white ones\nyou: how long?")
    for _, one in ipairs({ { id = "c9", words = "x" }, { text = "peas", words = "x" }, { text = "", words = "x" }, { text = "beans", words = " " } }) do
      local what: {string: Json.Value} = one
      assert(comment(desk, "s.md", what) ~= nil, "it is refused")
    end
  end, { files = { ["s.md"] = TEXT } })
end

local function test_a_comment_follows_its_words_and_stays_after_a_reload()
  Desk.run(function(desk)
    desk:line("home.md", "plumb s.md")
    desk:press("s.md", "Source")
    assert(comment(desk, "s.md", { text = "two cups", words = "enough?" }) == nil, desk.refused)
    desk:type("s.md", "Now:\n" .. TEXT:gsub("two cups ", ""))
    assert(talks(desk, "s.md", "you: enough?").comments![1]!.pale == true)
    desk:press("s.md", "Undo")
    desk:wait("the words", function(): true?
      return if talks(desk, "s.md", "you: enough?").comments![1]!.pale == nil then true else nil end
    end)
    local again = Desk.again(desk)
    talks(again, "s.md", "you: enough?")
    again:close()
  end, { files = { ["s.md"] = TEXT } })
end

local function test_unsent_words_keep_a_closed_comment()
  Desk.run(function(desk)
    desk:line("home.md", "plumb s.md")
    desk:window("s.md")
    assert(comment(desk, "s.md", { text = "beans", words = "which?" }) == nil, desk.refused)
    local id = id_of(desk, "s.md", 1, "you: which?")
    --- Closes the comment as a script does, and returns it as the host gets it then.
    local function closed(all: string): {Host.Remark}
      local after = #desk.said
      desk:line("home.md", "Comments close s.md#" .. id)
      return desk:heard("drawing", function(said): boolean
        local now: mut {string} = {}
        for i, one in ipairs(said.comments or {}) do
          now[i] = says(one)
        end
        return table.concat(now, "\n") == all
      end, after).comments!
    end
    assert(comment(desk, "s.md", { id = id, draft = "the wh" }) == nil)
    local kept = closed("you: which?")
    assert(kept[1]!.closed == true and kept[1]!.draft == "the wh")
    -- The answer opens it again, and is not a draft any more.
    assert(comment(desk, "s.md", { id = id, words = "the white ones" }) == nil)
    local open = talks(desk, "s.md", "you: which?; you: the white ones").comments![1]!
    assert(open.closed == nil and open.draft == nil)
    -- Without words in its field, it goes.
    assert(comment(desk, "s.md", { id = id, draft = "x" }) == nil and comment(desk, "s.md", { id = id, draft = " " }) == nil)
    assert(#closed("") == 0)
    -- So does a comment that is deleted, also when its first letter comes after that.
    assert(comment(desk, "s.md", { text = "beans", words = "how many?" }) == nil, desk.refused)
    local other = id_of(desk, "s.md", 1, "you: how many?")
    local before = #desk.said
    desk:line("home.md", "rm -r /mnt/marks/" .. other)
    desk:heard("drawing", function(said): boolean return #(said.comments or {}) == 0 end, before)
    assert(comment(desk, "s.md", { id = other, draft = "t" }) == nil)
    local late = desk:heard("drawing", function(said): boolean
      return #(said.comments or {}) == 1
    end, before).comments![1]!
    assert(late.closed == true and late.draft == "t" and late.id == other)
    -- It moves with its words, and comes back with them after the person deleted the name in the tag for a moment.
    local from = late.on.from
    before = #desk.said
    desk:type("s.md", "New\n" .. desk:window("s.md").body)
    desk:line("home.md", "Comments add s.md Cook when?")
    local moved = desk:heard("drawing", function(said): boolean
      return #(said.comments or {}) == 2
    end, before).comments!
    assert(moved[1]!.id == other and moved[1]!.on.from == from + 4, tostring(moved[1]!.on.from) .. " " .. tostring(from))
    local window = desk:id_of("s.md")
    assert(comment(desk, "s.md", { id = moved[2]!.id, draft = "so" }) == nil)
    before = #desk.said
    desk:write(window .. "/tag", " | ")
    desk:heard("drawing", function(said): boolean return #(said.comments or {}) == 0 end, before)
    before = #desk.said
    desk:write(window .. "/tag", "s.md | ")
    local again = desk:heard("drawing", function(said): boolean
      return #(said.comments or {}) > 0
    end, before).comments![1]!
    assert(again.id == other and again.draft == "t", again.id)
    -- Words that cannot be added go back into the field.
    assert(comment(desk, "s.md", { id = "c9", words = "lost" }) ~= nil)
    desk:heard("answer", function(said): boolean return said.how == "c9" and said.text == "lost" end)
  end, { files = { ["s.md"] = TEXT } })
end

local function test_a_script_finds_answers_and_closes_comments()
  Desk.run(function(desk)
    desk:line("home.md", "plumb s.md")
    desk:window("s.md")
    assert(comment(desk, "s.md", { text = "two cups", words = "enough?" }) == nil, desk.refused)
    --- Runs a line and returns what it printed.
    local function prints(line: string, words: string): string
      desk:line("home.md", line .. "; echo end")
      desk:text("+" .. (line:match("^%S+") or ""), words)
      return desk:over("+" .. (line:match("^%S+") or "")).body
    end
    -- One on a file that no window shows.
    assert(prints("Comments add food/t.md peas 'fresh ones?'", "end") == "end\n")
    -- Without a folder, the comments on the open windows. With one, also those on the other files below it.
    local open = prints("Comments list", "enough?")
    assert(open:find('^s%.md#%w+ at s%.md:3 on "two cups"\n  the person, 20[^\n]*Z: enough%?\nend\n$') ~= nil, open)
    local all = prints("Comments list .", "fresh ones?")
    assert(all:find("enough?", 1, true) ~= nil and all:find("food/t.md#%w+ at food/t.md:1") ~= nil, all)
    local peas = assert(all:match("food/t.md#%w+"))
    assert(prints("Comments list food", "fresh ones?"):find("enough?", 1, true) == nil)
    assert(prints("Comments answer " .. peas .. " yes, from the garden", "end") == "end\n")
    prints("Comments list food/t.md", "the person, 20")
    prints("Comments list food/t.md", "yes, from the garden")
    assert(prints("Comments close " .. peas, "end") == "end\n")
    assert(prints("Comments list food", "end") == "end\n")
    prints("Comments list --all food", peas .. " (closed)")
    assert(prints("Comments open " .. peas, "end") == "end\n")
    prints("Comments list food", "fresh ones?")
    prints("Comments list foo", "foo: there is no such folder, file or window")
    prints("Comments answer no-name x", "write the name of a comment, such as plan.md#k3x9a7bq")
    prints("Comments close food/t.md#c7", "there is no comment food/t.md#c7")
  end, { files = { ["s.md"] = TEXT, ["food/t.md"] = "Some peas.\n" } })
end

local function test_the_window_shows_the_open_comments_and_follows_them()
  Desk.run(function(desk)
    desk:line("home.md", "plumb s.md")
    desk:window("s.md")
    desk:line("home.md", "Comments")
    desk:text("+Comments", "0 open comments on the open windows")
    assert(comment(desk, "s.md", { text = "two cups", words = "enough?" }) == nil, desk.refused)
    desk:text("+Comments", ">): enough?\n")
    desk:drawn("+Comments", "enough?")
    -- The address opens the comment, and shows its words.
    desk:follow("+Comments", "s.md:3")
    desk:selected("s.md", "two cups")
    desk:text("s.md:3+Comment", "> two cups\n\n**you:** enough?\n")
    desk:say("s.md:3+Comment", "for eight")
    desk:text("+Comments", "for eight (2)")
    desk:text("s.md:3+Comment", "**you:** for eight")
    desk:press("s.md:3+Comment", "Close")
    talks(desk, "s.md", "")
    desk:text("+Comments", "0 open comments")
    desk:follow("+Comments", "1 closed")
    desk:text("+Comments", "for eight (2) · closed")
    -- A closed comment opens too.
    desk:follow("+Comments", "s.md:3")
    desk:text("s.md:3+Comment", "closed, [open again]")
    desk:follow("s.md:3+Comment", "open again")
    talks(desk, "s.md", "you: enough?; you: for eight")
    desk:text("+Comments", "1 open comment on")
    -- A text that no window shows opens at its comment.
    desk:line("home.md", "Comments add food/t.md peas 'fresh ones?'; echo made")
    desk:text("+Comments2", "made")
    desk:press("+Comments2", "Del")
    desk:line("home.md", "Comments food/")
    desk:text("+Comments2", "fresh ones?")
    desk:follow("+Comments2", "food/t.md:1")
    desk:text("food/t.md", "Some peas.")
    desk:text("food/t.md:1+Comment", "fresh ones?")
    assert(desk:commented("food/t.md", "fresh ones?") == "peas")
    desk:selected("food/t.md", "peas")
  end, { files = { ["s.md"] = TEXT, ["food/t.md"] = "Some peas.\n" } })
end

local function test_the_commands_know_whether_words_are_a_comment()
  Desk.run(function(desk)
    local away <const> = ' {"here":false}'
    desk:line("home.md", "plumb s.md")
    -- `Comment` opens a window for the words.
    desk:select("s.md", "two cups")
    desk:ctl("s.md", "key Comment" .. away)
    desk:text("s.md:3+Comment", "> two cups\n")
    assert(#desk:window("s.md").marked == 0, "no comment without words")
    desk:say("s.md:3+Comment", "number 1")
    assert(desk:commented("s.md", "number 1") == "two cups")
    desk:text("s.md:3+Comment", "**you:** number 1")
    -- A host that has the words in the tag can make a comment of them, whichever key ends them.
    for i, word in ipairs({ "Run", "Now" }) do
      desk:select("s.md", "two cups")
      desk:ctl("s.md", "words")
      local id, words = desk:window("s.md").id, "number " .. tostring(i + 1)
      desk:write(id .. "/tag", "s.md Source Get Del | " .. words)
      desk:ctl("s.md", "key " .. word .. ' {"here":true,"fresh":true}')
      assert(desk:commented("s.md", words) == "two cups")
    end
    desk:select("s.md", "two cups")
    desk:comment("s.md", "Edit this")
    assert(desk:commented("s.md", "Edit this") == "two cups")
    desk:wait("the color of the words", function(): true?
      local its = desk:window("s.md").marked[1]
      return if its ~= nil and its.from == 12 and its.to == 20 then true else nil end
    end)
    -- Without a selection, it shows the next one, or says what to do.
    desk:select("s.md", "")
    local shown = #desk.said
    desk:ctl("s.md", "key Comment" .. away)
    local first = id_of(desk, "s.md", 1, "you: number 1\nyou: number 2\nyou: number 3\nyou: Edit this")
    desk:heard("focus", function(said): boolean
      return (desk.parts[said.id or ""] or desk:window("s.md")).tag:find("+Comment", 1, true) ~= nil
    end, shown)
    desk:text("s.md:3+Comment", "number 1")
    assert(first ~= "")
    desk:ctl("home.md", "key Comment" .. away)
    assert(desk.refused == "Comment: select some words first", desk.refused)
    -- Words that cannot be a comment stay in the tag.
    local after = #desk.said
    desk:ctl("home.md", 'key Comment {"here":true,"fresh":true}')
    for i = after + 1, #desk.said do
      assert(desk.said[i]!.how ~= "comment", "the words are gone")
    end
  end, { files = { ["s.md"] = TEXT } })
end

local function test_a_text_without_a_file_has_comments()
  Desk.run(function(desk)
    desk:line("home.md", "+Plan")
    desk:type("+Plan", "first thing")
    desk:select("+Plan", "first")
    desk:comment("+Plan", "why first?")
    assert(desk:commented("+Plan", "why first?") == "first")
  end)
end

local function test_an_open_block_in_a_comment_does_not_take_the_buttons_behind_it()
  Desk.run(function(desk)
    desk:line("home.md", "plumb food/t.md")
    desk:line("home.md", [[Comments add food/t.md "two cups" "$(printf 'enough?\n```\nhalf a block')"; echo end]])
    desk:text("+Comments", "end")
    desk:over("+Comments")
    desk:commented("food/t.md", "enough?\n```\nhalf a block")
    desk:line("home.md", "Comments ./food")
    desk:follow("+Comments", "food/t.md:3")
    desk:text("food/t.md:3+Comment", "**you:** enough?\n```\nhalf a block\n```\n")
  end, { files = { ["food/t.md"] = TEXT } })
end

--- An agent that repeats what it hears.
local ECHO <const> = [[
local State = require("lib.state")
local Win = require("lib.win")
assert(Win.write(Win.own .. "/consctl", "fieldon"))
Win.resumes()
State.idle()
for text in Win.texts() do print("heard " .. text) end
]]

local function test_a_comment_that_names_an_agent_goes_to_it()
  Desk.run(function(desk)
    desk:line("home.md", "Sayer")
    desk:status("+Sayer", "idle")
    desk:line("home.md", "plumb s.md")
    desk:select("s.md", "two cups")
    desk:ctl("s.md", 'key Comment {"here":false}')
    desk:say("s.md:3+Comment", "is this enough?")
    desk:text("s.md:3+Comment", "is this enough?")
    desk:say("s.md:3+Comment", "+Sayer and +Nobody, what do you think?")
    desk:text("+Sayer", "what do you think?")
    local heard = desk:text("+Sayer", "on \"two cups\"").body
    assert(heard:find("is this enough?", 1, true) ~= nil, heard)
    desk:text("s.md:3+Comment", "sent to +Sayer, no window +Nobody takes messages")
    -- Its answer comes to the window of the comment.
    local id = assert(heard:match("Window%.answer%(\"(%w+)\""), heard)
    desk:line("home.md", "Comments answer " .. id .. " yes, for eight")
    desk:text("s.md:3+Comment", "yes, for eight")
  end, { files = { ["s.md"] = TEXT, ["apps/Sayer/main.tl"] = ECHO } })
end

--- A program that reads its texts late. What the person types before that is not lost.
local LATE <const> = [[
local Clock = require("cosmic.clock")
local Env = require("cosmic.env")
local Fs = require("cosmic.fs")
local Win = require("lib.win")
while Fs.stat(Env.get("HOME")! .. "/go") == nil do assert(Clock.sleep(Clock.ms(20))) end
assert(Win.write(Win.own .. "/consctl", "fieldon"))
for text in Win.texts() do print("heard " .. text) end
]]

local function test_the_first_letters_of_a_comment_are_not_lost()
  Desk.run(function(desk)
    desk:line("home.md", "plumb s.md")
    desk:select("s.md", "two cups")
    desk:ctl("s.md", 'key Comment {"here":false}')
    desk:say("s.md:3+Comment", "enough?")
    desk:put("go", "")
    desk:text("s.md:3+Comment", "heard enough?")
  end, { files = { ["s.md"] = TEXT, ["apps/Comment/main.tl"] = LATE } })
end

local function test_close_sends_the_words_in_the_field_first()
  Desk.run(function(desk)
    desk:line("home.md", "plumb s.md")
    desk:select("s.md", "two cups")
    desk:ctl("s.md", 'key Comment {"here":false}')
    desk:text("s.md:3+Comment", "> two cups")
    desk:say("s.md:3+Comment", "a +1 for this")
    -- `+1` is no name of an agent.
    local body = desk:text("s.md:3+Comment", "a +1 for this").body
    assert(body:find("no window", 1, true) == nil, body)
    desk:draft("s.md:3+Comment", "done, for eight")
    desk:press("s.md:3+Comment", "Close")
    desk:line("home.md", "Comments")
    desk:text("+Comments", "1 closed")
    desk:follow("+Comments", "1 closed")
    desk:text("+Comments", "done, for eight (2) · closed")
    -- The same right after a text that was sent, and for a new comment.
    desk:select("s.md", "the beans")
    desk:ctl("s.md", 'key Comment {"here":false}')
    desk:text("s.md:5+Comment", "> the beans")
    desk:say("s.md:5+Comment", "all of them")
    desk:draft("s.md:5+Comment", "or half")
    desk:press("s.md:5+Comment", "Close")
    desk:text("+Comments", "or half (2) · closed")
  end, { files = { ["s.md"] = TEXT } })
end

--- Two comments on one line have two windows with two names. The window of a comment stays when its text goes away.
local function test_a_comment_whose_text_goes_away()
  Desk.run(function(desk)
    desk:line("home.md", "plumb s.md")
    desk:select("s.md", "two cups")
    desk:ctl("s.md", 'key Comment {"here":false}')
    desk:say("s.md:3+Comment", "enough?")
    desk:text("s.md:3+Comment", "enough?")
    desk:select("s.md", "two")
    desk:ctl("s.md", 'key Comment {"here":false}')
    desk:text("s.md:3+Comment2", "> two\n")
    -- The address in the second name leads to the words too.
    local before = #desk.said
    desk:ctl("s.md:3+Comment2", "plumb s.md:3+Comment2")
    desk:heard("show", function(said): boolean return said.id == desk:window("s.md").id end, before)
    desk:press("s.md:3+Comment2", "Close")
    desk:press("s.md", "Del")
    desk:line("home.md", "mv s.md t.md; echo moved")
    desk:text("+mv", "moved")
    desk:say("s.md:3+Comment", "still here")
    desk:text("s.md:3+Comment", "still here")
    desk:text("s.md:3+Comment", "the text is not there any more")
  end, { files = { ["s.md"] = TEXT } })
end

local function test_a_click_on_the_words_of_a_comment_opens_it()
  Desk.run(function(desk)
    desk:line("home.md", "plumb s.md")
    desk:window("s.md")
    assert(comment(desk, "s.md", { text = "two cups", words = "enough?" }) == nil, desk.refused)
    id_of(desk, "s.md", 1, "you: enough?")
    desk:ctl("s.md", "look " .. tostring(desk:place("s.md", "two cups") + 2))
    desk:text("s.md:3+Comment", "**you:** enough?")
    -- Again, it shows the same window. `Del` leaves the comment open.
    desk:ctl("s.md", "look " .. tostring(desk:place("s.md", "two cups") + 2))
    local _, count = desk:picture():gsub("%+Comment ", "")
    assert(count == 1, desk:picture())
    desk:press("s.md:3+Comment", "Del")
    desk:wait("the end of the window", function(): true?
      return if desk:has("s.md:3+Comment") == nil then true else nil end
    end)
    -- Its words are selected now, and a click on them opens it again.
    desk:selected("s.md", "two cups")
    desk:ctl("s.md", "look " .. tostring(desk:place("s.md", "two cups") + 2))
    desk:text("s.md:3+Comment", "enough?")
    -- Its name has the line of the words, also after a change of the text.
    desk:type("s.md", "New\n" .. desk:window("s.md").body)
    desk:text("s.md:4+Comment", "enough?")
    desk:press("s.md:4+Comment", "Del")
    talks(desk, "s.md", "you: enough?")
  end, { files = { ["s.md"] = TEXT } })
end

local function test_a_suggested_edit_is_applied_in_one_step()
  Desk.run(function(desk)
    desk:line("home.md", "plumb s.md")
    desk:press("s.md", "Edit")
    desk:line("home.md", [[Comments suggest s.md 'two cups' 'three cups' 'we are six'; echo made]])
    desk:text("+Comments", "made")
    talks(desk, "s.md", "you: we are six")
    desk:ctl("s.md", "look " .. tostring(desk:place("s.md", "two cups") + 1))
    desk:text("s.md:3+Comment", "> two cups\n\n**instead:**\n\n> three cups\n\n**you:** we are six")
    desk:press("s.md:3+Comment", "Apply")
    desk:text("s.md", "three cups")
    talks(desk, "s.md", "")
    desk:press("s.md", "Undo")
    assert(desk:window("s.md").body == TEXT, desk:window("s.md").body)
    -- It refuses after the words have changed.
    desk:line("home.md", [[Comments suggest s.md 'two cups' ''; echo more]])
    desk:text("+Comments", "more")
    talks(desk, "s.md", "you: I suggest this edit.")
    desk:ctl("s.md", "look " .. tostring(desk:place("s.md", "two cups") + 1))
    desk:text("s.md:3+Comment", "**instead:** nothing")
    local changed = TEXT:gsub("two cups", "2 cups")
    desk:type("s.md", changed)
    desk:press("s.md:3+Comment", "Apply")
    desk:text("s.md:3+Comment", "the words have changed")
    assert(desk:window("s.md").body == changed)
  end, { files = { ["s.md"] = TEXT } })
end

--- The edit is for its own place, and not for other ones with the same words.
local function test_an_edit_does_not_go_to_another_place()
  Desk.run(function(desk)
    desk:line("home.md", "plumb s.md")
    desk:press("s.md", "Edit")
    desk:line("home.md", [[Comments suggest s.md 'two cups' 'three cups' 'we are six'; echo made]])
    desk:text("+Comments", "made")
    talks(desk, "s.md", "you: we are six")
    desk:ctl("s.md", "look " .. tostring(desk:place("s.md", "two cups") + 1))
    desk:text("s.md:3+Comment", "we are six")
    desk:type("s.md", "# Other\n\nWash two cups, please.\n")
    desk:press("s.md:3+Comment", "Apply")
    desk:text("s.md:3+Comment", "the edit does not fit")
    assert(desk:window("s.md").body:find("Wash two cups", 1, true) ~= nil)
    -- A long text without spaces is no reason to refuse.
    local long = ("\u{65e5}"):rep(100)
    desk:type("s.md", long .. "two cups" .. long .. "\n")
    desk:line("home.md", [[Comments suggest s.md 'two cups' 'three cups' 'yes'; echo again]])
    desk:text("+Comments", "again")
    desk:press("s.md:3+Comment", "Del")
    desk:ctl("s.md", "look " .. tostring(desk:place("s.md", "two cups") + 1))
    desk:press(desk:text("s.md:1+Comment", "yes").id, "Apply")
    desk:text("s.md", "three cups")
  end, { files = { ["s.md"] = TEXT } })
end

local function test_a_comment_from_before_the_text_had_a_file()
  Desk.run(function(desk)
    desk:line("home.md", "+Plan")
    desk:type("+Plan", "first thing")
    desk:select("+Plan", "first")
    desk:comment("+Plan", "why first?")
    desk:commented("+Plan", "why first?")
    -- The answer of the program can change the tag first, and then no window has the old name.
    local plan = desk:window("+Plan")
    desk:write(plan.id .. "/tag", "n#1.md Source Get Del Put | ")
    plan.tag = "n#1.md Source Get Del Put | "
    desk:press("n#1.md", "Put")
    desk:wait("the file", function(): true?
      return if desk:file("n#1.md") ~= nil then true else nil end
    end)
    desk:line("home.md", "Comments list 'n#1.md'; echo end")
    local listed = desk:text("+Comments", "why first?").body
    desk:press("+Comments", "Del")
    desk:line("home.md", "Comments close '" .. assert(listed:match("^%S+")) .. "'; echo end")
    assert(desk:text("+Comments", "end").body == "end\n", desk:picture())
  end)
end

local function test_a_mark_on_a_window_that_is_gone_is_closed()
  Desk.run(function(desk)
    desk:line("home.md", [[until echo '{"path": "/mnt/acme/k3x9a7bq/body", "on": {"offset": 0, "quote": "a", "before": "", "after": ""}, "text": "why?"}' > /mnt/marks/new; do sleep 0.1; done 2>/dev/null; until grep -q why /mnt/marks/archive/index; do sleep 0.1; done; echo it is closed]])
    desk:text("+until", "it is closed")
  end)
end

local function test_the_list_has_the_comments_on_a_deleted_text()
  Desk.run(function(desk)
    desk:line("home.md", "Comments add food/t.md 'two cups' enough?; rm food/t.md; Comments list food")
    local all = desk:text("+Comments", "enough?").body
    assert(all:find('on "two cups", which is deleted', 1, true) ~= nil, all)
  end, { files = { ["food/t.md"] = TEXT } })
end
