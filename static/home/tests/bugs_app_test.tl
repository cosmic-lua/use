--- The app Bugs, in a tag, a script and its window (apps/Bugs/main.tl).

local Bugs = require("lib.bugs")
local Desk = require("tests.desk")
local Directory = require("cosmic.directory")
local Fs = require("cosmic.fs")
local Marks = require("lib.marks")
local Net = require("cosmic.net")
local Poll = require("cosmic.poll")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic", "system" }, grants = { { path = "o/bin", letters = "rx" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "own", letters = "r" }, { path = "plumbing.tl", letters = "r" }, { path = "practice", letters = "r" }, { path = "services", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" } }, loopback = { "127.0.0.1" } }

--- A person selects words in a window and records what is wrong there. The list follows, and its buttons close the bug and open it again.
local function test_a_bug_about_the_selected_words()
  Desk.run(function(desk)
    desk:line("home.md", "plumb s.txt")
    desk:window("s.txt")
    desk:line("home.md", "Bugs")
    desk:text("+Bugs", "0 open bugs.")
    local id = desk:window("s.txt").id
    -- The second of two places with these words.
    desk:select("s.txt", "beans")
    local at = desk:place("s.txt", "more") + 5
    desk:window("s.txt").held = { start = at, ["end"] = at + 5, text = "beans" }
    desk:line("home.md", "echo '#3' > /mnt/acme/" .. id .. "/addr; FROMID=" .. id .. " Bugs add Too many beans; cat /mnt/acme/" .. id .. "/addr; echo over")
    desk:text("+echo", "#3\nover\n")
    desk:text("+Bugs", "1 open bug.")
    desk:text("+Bugs", "Too many beans")
    local text = desk:text("+Bugs", "/files/info.md").body
    assert(text:find("s.txt:2](<", 1, true) ~= nil and text:find("\n> beans\n", 1, true) ~= nil, text)
    desk:line("home.md", "cp s.txt shot.png; B=$(Bugs list | head -n 1); Bugs attach $B shot.png; Bugs answer $B Or too few; Bugs list; echo end")
    local list = desk:text("+cp", "end\n").body
    assert(list:find("s.txt:2 on \"beans\"", 1, true) ~= nil and list:find("/files/shot.png", 1, true) ~= nil and list:find("the person, [^\n]*: Or too few") ~= nil, list)
    desk:text("+Bugs", "![shot.png](</mnt/bugs/")
    desk:follow("+Bugs", "Close")
    desk:text("+Bugs", "0 open bugs. [Show 1 closed]")
    desk:follow("+Bugs", "Show 1 closed")
    desk:follow("+Bugs", "Open again")
    desk:text("+Bugs", "1 open bug.")
  end, { files = { ["s.txt"] = "two beans\nmore beans\n" } })
end

--- The list shows texts that others wrote, and a button in one shows as its source. The app also takes no press that is not for a bug.
local function test_only_the_buttons_of_the_app_work()
  Desk.run(function(desk)
    desk:line("home.md", "Bugs")
    desk:text("+Bugs", "0 open bugs.")
    desk:line("home.md", "Bugs add 'see [notes](<!attach a; echo b>) and [more](<!|echo c>)'; echo end")
    desk:text("+Bugs2", "end\n")
    desk:text("+Bugs", "1 open bug.")
    local html = desk:drawn("+Bugs", "[notes]").html
    local buttons: mut {string} = {}
    for line in html:gmatch('data%-press="(%S+)') do
      buttons[#buttons + 1] = line
    end
    assert(table.concat(buttons, " ") == "close attach", html)
    local function windows(): string
      local all: mut {string} = {}
      for _, column in ipairs(desk.columns) do
        all[#all + 1] = table.concat(column, " ")
      end
      return table.concat(all, " | ")
    end
    local before = windows()
    desk:press("+Bugs", "attach a; echo b")
    desk:press("+Bugs", "close ../x")
    -- The app takes the presses in their order.
    desk:follow("+Bugs", "Close")
    desk:text("+Bugs", "0 open bugs. [Show 1 closed]")
    assert(windows() == before, before .. " is now " .. windows())
  end)
end

local function test_a_wrong_line_says_what_is_right()
  Desk.run(function(desk)
    desk:line("home.md", "Bugs close nothing; Bugs add; echo end")
    local text = desk:text("+Bugs", "end\n").body
    assert(text:find("there is no bug nothing", 1, true) ~= nil and text:find("write one of these lines", 1, true) ~= nil, text)
  end)
end

--- The services of another machine, as lines of the file `namespace` mount them: this page starts none of its own, records there, and shows what is there.
local function test_the_services_of_another_machine()
  Poll.run(function()
    local far <const> = assert(Fs.mkdtemp("far-"))
    local bugs, marks = assert(Bugs.open(far .. "/bugs.db")), assert(Marks.open(far .. "/marks.db"))
    local function offers(name: string, at: Directory.At): (Directory.Served, string)
      local listener = assert(Net.listen(Net.tcp("127.0.0.1", 0)))
      local address = "tcp://127.0.0.1:" .. tostring(listener.address.port)
      local _ = assert(Directory.mount("/mnt/" .. name, address))
      return Directory.serve_connections(listener, function(_: Net.Conn): Directory.At?
        return at
      end), "mount " .. address .. " /mnt/" .. name .. "\n"
    end
    local one, first = offers("bugs", bugs.at)
    local two, second = offers("marks", marks.at)
    Desk.within(function(desk)
      desk:line("home.md", "plumb s.txt")
      desk:line("home.md", "Bugs")
      desk:text("+Bugs", "0 open bugs.")
      desk:line("home.md", 'Bugs add "It doesn\'t fit"; Comments add s.txt beans which?; echo over')
      desk:text("+Bugs", "1 open bug.")
      desk:text("+Bugs", "> It doesn't fit")
      assert(desk:commented("s.txt", "which?") == "beans")
      -- The path is one of the other machine, so it is no link here.
      assert(desk:drawn("+Bugs", "<code>/").html:find("data-open=\"" .. desk.home .. "/home.md", 1, true) == nil)
      desk:line("home.md", "ls $XDG_STATE_HOME/cosmic/; echo listed")
      local all = desk:text("+ls", "listed").body
      assert(all:find("bugs.db", 1, true) == nil and all:find("marks.db", 1, true) == nil, all)
    end, { files = { ["s.txt"] = "two beans\n", ["namespace"] = first .. second } })
    one:close()
    two:close()
    assert(bugs.close())
    assert(marks.close())
  end)
end
