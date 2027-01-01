--- A text without a program, which the person sends to an agent.

local Codec = require("cosmic.codec")
local Desk = require("tests.desk")
local Json = require("cosmic.json")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "plumbing.tl", letters = "r" }, { path = "practice", letters = "r" }, { path = "services", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" } }, loopback = { "127.0.0.1" } }

--- An agent that repeats what it hears.
local ECHO <const> = [[
local State = require("lib.state")
local Win = require("lib.win")
assert(Win.write(Win.own .. "/consctl", "fieldon"))
assert(Win.write(Win.own .. "/ctl", "view"))
Win.resumes()
State.idle()
for text in Win.texts() do print("heard " .. text:sub(1, -2)) end
]]

local function test_an_image_for_an_agent_is_named_in_the_next_message()
  Desk.run(function(desk)
    desk:line("page", "Echo")
    desk:status("+Echo", "idle")
    desk:draft("+Echo", "look at")
    desk:write("page/drop", assert(Json.encode({ window = desk:id_of("+Echo"), name = "a shot.png", type = "image/png", data = Codec.base64("\137PNG\0") })))
    desk:wait("the name of the image", function(): true?
      return if desk:window("+Echo").draft!:find("^look at /.*/a%-shot%.png $") ~= nil then true else nil end
    end)
    assert(desk:has("a-shot.png") == nil, desk:picture())
    -- Other files open as before.
    desk:write("page/drop", assert(Json.encode({ window = desk:id_of("+Echo"), name = "notes.txt", data = Codec.base64("words") })))
    desk:text("notes.txt", "words")
  end, { files = { ["apps/Echo/main.tl"] = ECHO } })
end

local function test_a_program_reads_a_picture_of_a_window_and_of_the_page()
  Desk.run(function(desk)
    local id = desk:id_of("home.md")
    desk:line("home.md", "cp /mnt/acme/" .. id .. "/picture one.png; cp /mnt/acme/screens/main/picture all.png; echo done")
    desk:text("+cp", "done")
    assert(desk:file("one.png") == "\137PNG\0\255 " .. id)
    assert(desk:file("all.png") == "\137PNG\0\255 page")
  end)
end

local function test_a_message_with_several_lines_goes_from_the_field_of_the_window()
  Desk.run(function(desk)
    desk:line("page", "Echo")
    desk:status("+Echo", "idle")
    desk:say("+Echo", "one\n\ntwo\n")
    desk:text("+Echo", "heard one\n\ntwo\n")
    assert(desk:window("+Echo").draft == "", desk:picture())
    -- An empty field sends nothing. The words of the tag send the field if there is no line after the bar.
    desk:say("+Echo", " \n")
    desk:draft("+Echo", "three")
    desk:press("+Echo", "Send")
    desk:text("+Echo", "two\nheard three\n")
    -- The page can load again before the person sends the text.
    desk:draft("+Echo", "fo")
    desk:write("page/again", "")
    assert(desk:window("+Echo").draft == "fo", desk:picture())
    local again = Desk.again(desk)
    again:wait("the text of the field", function(): true?
      local part = again:has("+Echo")
      return if part ~= nil and part.draft == "fo" then true else nil end
    end)
    again:say("+Echo", "four")
    again:text("+Echo", "heard four\n")
    again:close()
  end, { files = { ["apps/Echo/main.tl"] = ECHO } })
end

--- A setting says what Enter does in the field for a message, and a window there follows it.
local function test_the_setting_for_enter()
  Desk.run(function(desk)
    desk:line("page", "Echo")
    desk:status("+Echo", "idle")
    local id = desk:id_of("+Echo")
    desk:heard("state", function(said): boolean
      return said.id == id and said.state!.input and said.state!.lines == nil
    end)
    desk:put("settings.tl", "local mine: T = { page = { enter = \"line\" } }\nreturn mine\n")
    desk:heard("state", function(said): boolean
      return said.id == id and said.state!.lines == true
    end)
  end, { files = { ["apps/Echo/main.tl"] = ECHO } })
end

--- Enter sends the whole line to a program that takes lines. With Option, the line runs here, or only the part of it that is selected.
local function test_enter_sends_a_line_and_option_executes_it()
  Desk.run(function(desk)
    desk:line("page", "Echo")
    desk:status("+Echo", "idle")
    desk:line("+Echo", "Show 2 Windows")
    desk:text("+Echo", "heard Show 2 Windows\n")
    desk:line("+Echo", "Map")
    desk:text("+Echo", "heard Map\n")
    desk:bar("+Echo", "New b.txt")
    desk:enter("+Echo", '"runs":true')
    desk:window("b.txt")
    desk:bar("+Echo", "printf one")
    desk:enter("+Echo", '"runs":true')
    desk:text("+printf", "one")
    assert(desk:window("+Echo").body:find("printf", 1, true) == nil, desk:picture())
    -- In the text, a word runs too, and is no message.
    desk:type("+Echo", "pwd")
    desk:ctl("+Echo", "execute 1")
    desk:text("+pwd", desk.home)
  end, { files = { ["apps/Echo/main.tl"] = ECHO } })
end

local function test_the_name_after_the_bar_links_a_text_without_a_program()
  Desk.run(function(desk)
    desk:line("page", "Echo")
    desk:status("+Echo", "idle")
    desk:line("page", "Echo")
    desk:status("+Echo2", "idle")
    desk:line("home.md", "New +Plan")
    desk.focused = ""
    desk:line("+Plan", "+Echo")
    desk:status("+Plan", "to +Echo")
    assert(desk.focused == desk:window("+Plan").id, desk:picture())
    desk:type("+Plan", "hi")
    desk:press("+Plan", "Send")
    desk:text("+Echo", "heard hi\n")
    assert(desk:window("+Echo2").body == "", desk:picture())
    -- Another line still runs there.
    desk:line("+Plan", "New s.md")
    desk:window("s.md")
  end, { files = { ["apps/Echo/main.tl"] = ECHO, ["s.md"] = "two cups\n" } })
end
