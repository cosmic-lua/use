--- Comments on texts: their file, the command `comment` of `ctl`, and the app Comments (lib/comments.tl).

local Desk = require("tests.desk")
local Drawing = require("lib.drawing")
local Host = require("lib.host")
local Json = require("cosmic.json")
local Shown = require("lib.shown")
local String = require("cosmic.string")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "practice", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" }, { path = "words.tl", letters = "r" } }, loopback = { "127.0.0.1" } }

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
          out[n] = one.id .. " " .. says(one)
        end
        return if table.concat(out, "\n") == all then said else nil end
      end
    end
    return nil
  end)
end

local function test_the_file_has_the_comments_as_a_person_reads_them()
  local from = assert(TEXT:find("two cups", 1, true))
  local mark = Drawing.comment({}, TEXT, from, from + 9, { at = "2026-12-29T05:00:00Z", text = "enough <for> ten?" })
  local more: {Drawing.Mark} = { { id = mark.id, kind = "comment", on = mark.on, closed = true, says = { mark.says![1]!, { at = "2026-12-29T05:01:00Z", by = "+Claude", text = "Yes.\nFor eleven." } } } }
  local svg = assert(Drawing.write(more, TEXT, "s.md"))
  assert(svg:find("“two cups”", 1, true) ~= nil and svg:find("enough &lt;for&gt; ten?", 1, true) ~= nil, svg)
  local again = assert(Drawing.read(svg, TEXT))
  assert(#again == 1 and again[1]!.on.text == "two cups" and again[1]!.closed == true)
  local said = again[1]!.says!
  assert(#said == 2 and said[1]!.by == nil and said[1]!.text == "enough <for> ten?" and said[2]!.by == "+Claude" and said[2]!.text == "Yes.\nFor eleven.", svg)
end

local function test_a_text_begins_with_its_writer_and_its_time()
  local AT <const> = "2020-01-02T03:04:05Z"
  local time = '<time datetime="' .. AT .. '" data-short="Jan 2, 2020" data-long="Thursday, January 2, 2020 at 3:04:05 AM UTC" tabindex="0">' .. AT .. "</time>"
  assert(Shown.said("you", AT, "*yes*") == "<p><b>you</b> " .. time .. " <em>yes</em></p>\n", Shown.said("you", AT, "*yes*"))
  local list = Shown.said("+A<b>", AT, "- one")
  assert(String.starts_with(list, "<p><b>+A&lt;b&gt;</b> " .. time .. "</p><ul>"), list)
  assert(Shown.said("you", "", "yes") == "<p><b>you</b> yes</p>\n", Shown.said("you", "", "yes"))
end

local function test_the_page_learns_the_times_of_comments()
  Desk.run(function(desk)
    desk:line("home.md", "win plumb s.txt")
    desk:window("s.txt")
    assert(comment(desk, "s.txt", { text = "beans", words = "which?" }) == nil, desk.refused)
    local html = talks(desk, "s.txt", "c1 you: which?").comments![1]!.says[1]!.html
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
    desk:line("home.md", "win plumb s.md")
    desk:window("s.md")
    -- Without a position, it is on the first such words. With one, on those.
    assert(comment(desk, "s.md", { text = "beans", words = "which?" }) == nil, desk.refused)
    local cook = desk:place("s.md", "Cook the beans")
    assert(comment(desk, "s.md", { text = "beans", start = cook + 9, ["end"] = cook + 14, words = "how long?" }) == nil, desk.refused)
    local both = talks(desk, "s.md", "c1 you: which?\nc2 you: how long?")
    assert(both.comments![2]!.on.from == cook + 9 and both.comments![1]!.says[1]!.html:find("</time> which?</p>", 1, true) ~= nil)
    assert(#both.marks! == 0)
    assert(comment(desk, "s.md", { id = "c1", words = "white ones" }) == nil)
    talks(desk, "s.md", "c1 you: which?; you: white ones\nc2 you: how long?")
    assert(comment(desk, "s.md", { id = "c1", closed = true }) == nil)
    talks(desk, "s.md", "c2 you: how long?")
    assert(desk:file("s.md.marks.svg")!:find("white ones", 1, true) ~= nil)
    assert(comment(desk, "s.md", { id = "c1", closed = false }) == nil)
    talks(desk, "s.md", "c1 you: which?; you: white ones\nc2 you: how long?")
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
    assert(comment(desk, "s.md", { id = "c2", folded = true }) == nil, desk.refused)
    folded("false true")
    assert(comment(desk, "s.md", { id = "c2", folded = true, all = true }) == nil, desk.refused)
    folded("true true")
    assert(comment(desk, "s.md", { id = "c1", words = "" }) == nil, desk.refused)
    folded("false true")
    assert(comment(desk, "s.md", { id = "c2", folded = false, all = true }) == nil, desk.refused)
    folded("false false")
    -- A host that shows no groups takes an answer in the tag.
    desk:line("s.md", "in the tag", true, "c2")
    talks(desk, "s.md", "c1 you: which?; you: white ones\nc2 you: how long?; you: in the tag")
    -- `Undo` of a drawing does not know comments.
    desk:ctl("s.md", "draw")
    desk:press("s.md", "Undo")
    talks(desk, "s.md", "c1 you: which?; you: white ones\nc2 you: how long?; you: in the tag")
    for _, one in ipairs({ { id = "c9", words = "x" }, { text = "peas", words = "x" }, { text = "", words = "x" }, { text = "beans", words = " " } }) do
      local what: {string: Json.Value} = one
      assert(comment(desk, "s.md", what) ~= nil, "it is refused")
    end
  end, { files = { ["s.md"] = TEXT } })
end

local function test_a_comment_follows_its_words_and_stays_after_a_reload()
  Desk.run(function(desk)
    desk:line("home.md", "win plumb s.md")
    desk:press("s.md", "Edit")
    assert(comment(desk, "s.md", { text = "two cups", words = "enough?" }) == nil, desk.refused)
    desk:type("s.md", "Now:\n" .. TEXT:gsub("two cups ", ""))
    assert(talks(desk, "s.md", "c1 you: enough?").comments![1]!.pale == true)
    desk:press("s.md", "Undo")
    desk:wait("the words", function(): true?
      return if talks(desk, "s.md", "c1 you: enough?").comments![1]!.pale == nil then true else nil end
    end)
    local again = Desk.again(desk)
    talks(again, "s.md", "c1 you: enough?")
    again:close()
  end, { files = { ["s.md"] = TEXT } })
end

local function test_unsent_words_keep_a_closed_comment()
  Desk.run(function(desk)
    desk:line("home.md", "win plumb s.md")
    desk:window("s.md")
    assert(comment(desk, "s.md", { text = "beans", words = "which?" }) == nil, desk.refused)
    --- Closes the comment as a script does, and returns it as the host gets it then.
    local function closed(all: string): {Host.Remark}
      local after = #desk.said
      desk:line("home.md", "Comments close s.md#c1")
      return desk:heard("drawing", function(said): boolean
        local now: mut {string} = {}
        for i, one in ipairs(said.comments or {}) do
          now[i] = says(one)
        end
        return table.concat(now, "\n") == all
      end, after).comments!
    end
    assert(comment(desk, "s.md", { id = "c1", draft = "the wh" }) == nil)
    local kept = closed("you: which?")
    assert(kept[1]!.closed == true and kept[1]!.draft == "the wh")
    -- The answer opens it again, and is not a draft any more.
    assert(comment(desk, "s.md", { id = "c1", words = "the white ones" }) == nil)
    local open = talks(desk, "s.md", "c1 you: which?; you: the white ones").comments![1]!
    assert(open.closed == nil and open.draft == nil)
    -- Without words in its field, it goes.
    assert(comment(desk, "s.md", { id = "c1", draft = "x" }) == nil and comment(desk, "s.md", { id = "c1", draft = " " }) == nil)
    assert(#closed("") == 0)
    -- So does a comment whose file is gone, also when its first letter comes after that.
    assert(comment(desk, "s.md", { text = "beans", words = "how many?" }) == nil, desk.refused)
    talks(desk, "s.md", "c2 you: how many?")
    local before = #desk.said
    desk:line("home.md", "rm s.md.marks.svg")
    desk:heard("drawing", function(said): boolean return #(said.comments or {}) == 0 end, before)
    assert(comment(desk, "s.md", { id = "c2", draft = "t" }) == nil)
    local late = desk:heard("drawing", function(said): boolean
      return #(said.comments or {}) == 1
    end, before).comments![1]!
    assert(late.closed == true and late.draft == "t" and late.id == "c2")
    -- It moves with its words, and comes back with them after the person deleted the name in the tag for a moment.
    local from = late.on.from
    before = #desk.said
    desk:type("s.md", "New\n" .. desk:window("s.md").body)
    desk:line("home.md", "Comments add s.md Cook when?")
    local moved = desk:heard("drawing", function(said): boolean
      return #(said.comments or {}) == 2
    end, before).comments!
    assert(moved[1]!.id == "c3" and moved[2]!.id == "c2" and moved[2]!.on.from == from + 4, tostring(moved[2]!.on.from) .. " " .. tostring(from))
    local id = desk:id_of("s.md")
    assert(comment(desk, "s.md", { id = moved[1]!.id, draft = "so" }) == nil)
    before = #desk.said
    desk:write(id .. "/tag", " | ")
    desk:heard("drawing", function(said): boolean return #(said.comments or {}) == 0 end, before)
    before = #desk.said
    desk:write(id .. "/tag", "s.md | ")
    local again = desk:heard("drawing", function(said): boolean
      return #(said.comments or {}) > 0
    end, before).comments![1]!
    assert(again.id == moved[1]!.id and again.draft == "so", again.id)
    -- Words that cannot be added go back into the field.
    assert(comment(desk, "s.md", { id = "c9", words = "lost" }) ~= nil)
    desk:heard("answer", function(said): boolean return said.how == "c9" and said.text == "lost" end)
  end, { files = { ["s.md"] = TEXT } })
end

local function test_a_script_finds_answers_and_closes_comments()
  Desk.run(function(desk)
    desk:line("home.md", "win plumb s.md")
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
    assert(desk:file("food/t.md.marks.svg")!:find("fresh ones?", 1, true) ~= nil)
    -- Without a folder, the comments on the open windows. With one, also those on the other files below it.
    local open = prints("Comments list", "enough?")
    assert(open:find('^s%.md#c1 at s%.md:3 on "two cups"\n  the person, 20[^\n]*Z: enough%?\nend\n$') ~= nil, open)
    local all = prints("Comments list .", "fresh ones?")
    assert(all:find("enough?", 1, true) ~= nil and all:find("food/t.md#c1 at food/t.md:1", 1, true) ~= nil, all)
    assert(prints("Comments list food", "fresh ones?"):find("enough?", 1, true) == nil)
    assert(prints("Comments answer food/t.md#c1 yes, from the garden", "end") == "end\n")
    prints("Comments list food/t.md", "the person, 20")
    prints("Comments list food/t.md", "yes, from the garden")
    assert(prints("Comments close food/t.md#c1", "end") == "end\n")
    assert(prints("Comments list food", "end") == "end\n")
    prints("Comments list --all food", "food/t.md#c1 (closed)")
    assert(prints("Comments open food/t.md#c1", "end") == "end\n")
    prints("Comments list food", "fresh ones?")
    prints("Comments list foo", "foo: there is no such folder, file or window")
    prints("Comments answer nothing x", "write the name of a comment, such as plan.md#c3")
    prints("Comments close food/t.md#c7", "there is no comment c7 on food/t.md")
  end, { files = { ["s.md"] = TEXT, ["food/t.md"] = "Some peas.\n" } })
end

local function test_the_window_shows_the_open_comments_and_follows_them()
  Desk.run(function(desk)
    desk:line("home.md", "win plumb s.md")
    desk:window("s.md")
    desk:line("home.md", "Comments")
    desk:text("+Comments", "0 open comments on the open windows")
    assert(comment(desk, "s.md", { text = "two cups", words = "enough?" }) == nil, desk.refused)
    desk:text("+Comments", "> two cups")
    desk:drawn("+Comments", "enough?")
    desk:follow("+Comments", "s.md:3")
    desk:selected("s.md", "two cups")
    -- `Answer` goes to the comment on the page.
    local after = #desk.said
    desk:follow("+Comments", "Answer")
    desk:heard("answer", function(said): boolean return said.how == "c1" end, after)
    assert(comment(desk, "s.md", { id = "c1", words = "for eight" }) == nil)
    desk:text("+Comments", "for eight")
    desk:follow("+Comments", "Close")
    talks(desk, "s.md", "")
    desk:text("+Comments", "0 open comments")
    desk:follow("+Comments", "Show 1 closed")
    desk:text("+Comments", "for eight")
    desk:follow("+Comments", "Open again")
    talks(desk, "s.md", "c1 you: enough?; you: for eight")
    desk:text("+Comments", "1 open comment on")
  end, { files = { ["s.md"] = TEXT } })
end

local function test_the_commands_know_whether_words_are_a_comment()
  Desk.run(function(desk)
    local away <const> = ' {"here":false}'
    desk:line("home.md", "win plumb s.md")
    -- `Comment` asks for the words, and the words go to the comment, whichever key ends them.
    for i, word in ipairs({ "Comment", "Run", "Now" }) do
      -- After a comment, nothing is selected.
      desk:select("s.md", "two cups")
      local after = #desk.said
      desk:ctl("s.md", "key Comment" .. away)
      desk:heard("mode", function(said): boolean
        return said.how == "comment" and said.jump == true
      end, after)
      local id, words = desk:window("s.md").id, "number " .. tostring(i)
      desk:write(id .. "/tag", "s.md Edit Get Del | " .. words)
      desk:ctl("s.md", "key " .. word .. ' {"here":true,"fresh":true}')
      assert(desk:commented("s.md", words) == "two cups")
    end
    desk:select("s.md", "two cups")
    desk:comment("s.md", "Edit this")
    assert(desk:commented("s.md", "Edit this") == "two cups")
    desk:wait("the color of the words", function(): true?
      local its = desk:window("s.md").marked[1]
      return if its ~= nil and its.from == 12 and its.to == 20 and its.text == "two cups" then true else nil end
    end)
    -- Without a selection, it shows the next one, or says what to do.
    desk:select("s.md", "")
    local shown = #desk.said
    desk:ctl("s.md", "key Comment" .. away)
    desk:heard("answer", function(said): boolean return said.how == "c1" end, shown)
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

local function test_a_text_under_a_new_name_takes_its_comments_along()
  Desk.run(function(desk)
    desk:line("home.md", "win plumb s.md")
    desk:select("s.md", "two cups")
    desk:comment("s.md", "enough?")
    desk:commented("s.md", "enough?")
    desk:write(desk:window("s.md").id .. "/tag", "new.md Edit Get Del | ")
    desk:window("s.md").tag = "new.md Edit Get Del | "
    desk:press("new.md", "Put")
    assert(desk:commented("new.md", "enough?") == "two cups")
    assert(desk:file("new.md.marks.svg") ~= nil and desk:file("s.md.marks.svg") ~= nil)
  end, { files = { ["s.md"] = TEXT } })
end

local function test_a_damaged_file_of_marks_does_not_hide_the_others()
  Desk.run(function(desk)
    desk:line("home.md", "win plumb food/t.md")
    desk:line("home.md", [[Comments add food/t.md "two cups" "$(printf 'enough?\n```\nhalf a block')"; echo end]])
    desk:text("+Comments", "end")
    desk:over("+Comments")
    desk:commented("food/t.md", "enough?\n```\nhalf a block")
    desk:line("home.md", "Comments ./food")
    -- The damaged file is named, and an open block in a comment does not take the buttons behind it.
    desk:text("+Comments", "> Cannot read food/s.md.marks.svg: ")
    desk:text("+Comments", "> enough?\n> ```\n> half a block")
    desk:line("home.md", "Comments list food")
    desk:text("+Comments2", "cannot read food/s.md.marks.svg: ")
  end, { files = { ["food/t.md"] = TEXT, ["food/s.md"] = TEXT, ["food/s.md.marks.svg"] = "<svg><g" } })
end
