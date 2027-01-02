--- What an agent does with and without its window, with a model that the test plays (tests/model.tl).

local Desk = require("tests.desk")
local Fs = require("cosmic.fs")
local Model = require("tests.model")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic", "system" }, grants = { { path = "o/bin", letters = "rx" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "own", letters = "r" }, { path = "plumbing.tl", letters = "r" }, { path = "practice", letters = "r" }, { path = "services", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" } }, loopback = { "127.0.0.1" } }

--- The window of an agent that works goes away, and its program goes on with its tools until the answer is there.
local function test_an_agent_keeps_its_tools_without_its_window()
  Model.run(function(_, role)
    if role == "tool" then return "ok" end
    return Model.sh("echo > begun; while [ ! -e over ]; do sleep 0.1; done; echo > after")
  end, function(desk)
    desk:line("+OpenRouter", "go")
    desk:status("+OpenRouter", "works")
    desk:press("+OpenRouter", "Del")
    assert(desk:has("+OpenRouter") == nil, desk:picture())
    desk:line("home.md", "until [ -e begun ]; do sleep 0.1; done; echo > over; until [ -e after ]; do sleep 0.1; done; echo it went on")
    desk:text("+until", "it went on")
    desk:over("+until")
    -- The index also has the line of this window, which the pattern does not match.
    desk:line("home.md", "until ! grep '[O]penRouter' /mnt/acme/index > /dev/null; do sleep 0.1; done; echo it closed")
    desk:text("+until", "it closed")
  end)
end

--- A window that closes at once, in the middle of an action, takes nothing from the agent.
local function test_an_agent_works_on_when_its_window_closes_at_once()
  Model.run(function(said, role)
    if role == "tool" then return "It " .. said end
    return Model.sh("echo > begun; while [ ! -e over ]; do sleep 0.1; done; echo went on")
  end, function(desk)
    desk:line("+OpenRouter", "go")
    local id = Model.talk_of(desk, "+OpenRouter")
    local window = desk:window("+OpenRouter").id
    desk:line("home.md", "until [ -e begun ]; do sleep 0.1; done; echo del > /mnt/acme/" .. window .. "/ctl; until ! [ -e /mnt/acme/" .. window .. " ]; do sleep 0.1; done; echo > over; cat /mnt/agent/" .. id .. "/cons; echo it ended")
    desk:text("+until", "it ended")
    assert(desk:window("+until").body:find("It went on", 1, true) ~= nil, desk:window("+until").body)
  end)
end

--- The programs of an agent have what the shell of its window has bound, also after that window is gone.
local function test_an_agent_has_the_binds_of_its_window()
  Model.run(function(said, role)
    if role == "tool" then return "It is " .. said end
    return Model.sh("cat one/who.txt")
  end, function(desk)
    desk:line("home.md", "mkdir -p one two; echo first > one/who.txt; echo second > two/who.txt; (bind two one && OpenRouter maker/played)")
    desk:text("+mkdir", "answers here")
    desk:say("+mkdir", "who")
    desk:text("+mkdir", "It is second")
    local id = Model.talk_of(desk, "+mkdir")
    desk:press("+mkdir", "Del")
    desk:line("home.md", "while grep -q loop /mnt/agent/" .. id .. "/status; do sleep 0.02; done; echo who > /mnt/agent/" .. id .. "/cons; cat /mnt/agent/" .. id .. "/cons; echo over")
    desk:text("+while", "over")
    assert(desk:window("+while").body:find("It is second", 1, true) ~= nil, desk:window("+while").body)
  end)
end

--- The programs of an agent belong to the window that sent the last text. If that one closes, they belong to the other one again.
local function test_two_windows_of_one_agent()
  local count = 0
  Model.run(function(said, role)
    if role == "tool" then
      count = count + 1
      return "It " .. tostring(count) .. " is " .. said
    end
    return Model.sh("echo [$winid]")
  end, function(desk)
    desk:line("+OpenRouter", "who")
    local id, first = Model.talk_of(desk, "+OpenRouter"), desk:window("+OpenRouter").id
    desk:text("+OpenRouter", "It 1 is [" .. first .. "]")
    desk:status("+OpenRouter", "done")
    desk:line("home.md", "Agent " .. id)
    desk:text("+Agent", "It 1 is")
    desk:say("+OpenRouter", "who")
    desk:text("+OpenRouter", "It 2 is [" .. first .. "]")
    desk:status("+OpenRouter", "done")
    desk:say("+Agent", "who")
    desk:text("+Agent", "It 3 is [" .. desk:window("+Agent").id .. "]")
    desk:status("+Agent", "done")
    desk:press("+Agent", "Del")
    desk:line("home.md", "until grep -q " .. first .. " /mnt/agent/" .. id .. "/files/window; do sleep 0.02; done; echo who > /mnt/agent/" .. id .. "/cons")
    desk:text("+OpenRouter", "It 4 is [" .. first .. "]")
  end)
end

--- The window of an agent that fails comes back, also after the page started again.
local function test_an_agent_that_fails_brings_its_window_back()
  Model.run(function(_, role)
    return if role == "tool" then "fail this request" else Model.sh("until [ -e over ]; do sleep 0.1; done") end
  end, function(desk)
    desk:line("+OpenRouter", "go")
    desk:status("+OpenRouter", "works")
    desk:press("+OpenRouter", "Del")
    assert(desk:has("+OpenRouter") == nil, desk:picture())
    desk:line("home.md", "echo > over")
    desk:window("+OpenRouter")
    desk:text("+OpenRouter", "The turn failed")
  end)
  Model.run(function() return Model.sh("sleep 100") end, function(desk)
    desk:line("+OpenRouter", "go")
    desk:status("+OpenRouter", "works")
    desk:press("+OpenRouter", "Del")
    local again = Desk.again(desk)
    again:window("+OpenRouter")
  end)
end

local function test_a_program_does_with_the_windows_what_the_shell_can()
  Model.run(function(said, role)
    if role == "tool" then return "Seen: " .. said end
    return Model.runs([[print(Window.selected("home.md"))
print(Window.replace("~/plan.md", "teh", "the"), Window.replace("~/plan.md", "gone", ""))
Window.save("~/plan.md")
local id = Window.run("echo the word is pelican", "jobs")
print(Window.wait(id), Window.text(id))
Window.move("plan.md", "jobs")
for _, one in ipairs(Window.list()) do print(one.name, one.place, one.changed) end
Window.close(id)
print(Window.try("~/apps/Words/main.tl", { "a b", "it's" }), Window.try("~/bad.tl"))
Window.write("~/apps/Fresh/main.tl", 'print("a new app")\n')
print("help " .. Window.try("todo", { "--help" }))
print(Window.try("Fresh"), Window.try("~/apps/Fresh/main.tl"))
Window.write("~/apps/Fresh/main.tl", 'local Win = require("lib.win")\nprint(Win.read("index") is string)\n')
Host.check("/use/apps/Fresh/main.tl")
print("checked", Window.try("/use/apps/Fresh/main.tl"))
local quiet = Window.run("true", "9")
print("quiet " .. Window.wait(quiet))
Window.write("practice/plan.md", "another\n")
print(Window.text("~/plan.md"), pcall(Window.move, "~/plan.md", "two words"))
Window.move("~/plan.md", "4")
local at = Env.get("HOME")! .. "/plan.md"
Fs.write("/mnt/marks/new", Json.encode({ path = at, by = "+Me", shapes = { { kind = "box", on = { quote = "mine" } } } })! .. "\n")!
local marks = Shell.grep('"path":"' .. at .. '"', { "/mnt/marks/index" }, { syntax = "plain" })!
print("marks " .. tostring(#marks))
Fs.remove_tree("/mnt/marks/" .. marks[1]!.text:match('"id":"(%w+)"')!)!
print("left " .. tostring(#Shell.grep('"path":"' .. at .. '"', { "/mnt/marks/index" }, { syntax = "plain" })!))
Window.close(id)]])
  end, function(desk, model)
    desk:line("home.md", "echo open plan.md > /mnt/acme/$winid/ctl")
    desk:window("plan.md")
    desk:type("plan.md", "teh cat and teh dog\nmine\n")
    desk:select("home.md", "text windows")
    desk:line("+OpenRouter", "go")
    desk:text("+OpenRouter", "Seen: ")
    local told = model.told[#model.told]!
    for _, want in ipairs({ "text windows\n2\t0\n", "ended\tthe word is pelican\n", "~/plan.md\t3b\tfalse\n", "quiet ended\n", "help Shows a list of steps", "marks 1\n", "left 0\n", "a new app\n\ta new app\n", "checked\ttrue\n", "mine\n\tfalse\t", "Use one word", "2\ta b\tit's\n", "bad.tl:1:20: ", "there is no such window" }) do
      assert(told:find(want, 1, true) ~= nil, want .. " is not in:\n" .. told)
    end
    assert(desk:file("plan.md") == "the cat and the dog\nmine\n", desk:file("plan.md"))
  end, { files = { ["plan.md"] = "teh cat\n", ["bad.tl"] = "local x: integer = 'a'\nprint(x)\n", ["apps/Words/main.tl"] = 'local _ = require("lib.win")\nprint(#arg, table.unpack(arg))\n' } })
end

local function test_a_program_reads_and_writes_the_windows()
  Model.run(function(said, role)
    if role == "tool" then return "Seen: " .. said end
    if said:find("write", 1, true) ~= nil then
      return Model.runs([[Window.write("~/new/day.md", "one\ntwo\nthree\n")
Window.show("~/new/day.md:2")
print(Window.read("new/day.md", 2))
print(#Window.text("new/day.md"))
Window.read("none.md")]])
    end
    return "ok"
  end, function(desk, model)
    desk:line("+OpenRouter", "write it")
    desk:text("+OpenRouter", "Seen: ")
    desk:text("new/day.md", "two")
    local told = model.told[#model.told]!
    assert(told:find("2\ttwo\n3\tthree\n14\n", 1, true) ~= nil and told:find("none.md", 1, true) ~= nil, told)
    local body = desk:window("+OpenRouter").body
    assert(body:find("```steps\n▸ a test[^\n]*\n  %[✗%][^\n]*none%.md") ~= nil, body)
    local file = assert(Fs.read(desk.home .. "/new/day.md"))
    assert(file == "one\ntwo\nthree\n", file)
  end)
end

local function test_the_name_of_a_window_is_no_line_for_the_model()
  Model.run(function(_, role)
    if role == "tool" then return "Here is **what** I did." end
    return Model.sh("echo one")
  end, function(desk, model)
    desk:line("+OpenRouter", "go")
    desk:text("+OpenRouter", "Here is")
    desk:drawn("+OpenRouter", "<strong>what</strong>")
    assert(desk:window("+OpenRouter").body:find("```steps\n▸ a test", 1, true) ~= nil, desk:picture())
    local asked = #model.told
    desk:press("+OpenRouter", "+Plan")
    desk:window("+Plan")
    desk:press("+OpenRouter", "+Plan")
    assert(#desk:names() == 3 and #model.told == asked, desk:picture())
  end)
end

--- The programs of an agent belong to its window, in the folder where the person started it. Without a window, they belong to none.
local function test_a_conversation_without_a_window()
  Model.run(function(said, role)
    if role == "tool" then return "It is " .. said end
    return Model.sh("echo [$winid]")
  end, function(desk, _)
    desk:line("+OpenRouter", "who")
    desk:text("+OpenRouter", "It is [" .. desk:window("+OpenRouter").id .. "]")
    desk:put("ask.sh", "exec 3<> /mnt/agent/clone\nprintf 'model openrouter/maker/played\\ntools machine\\n' >&3\nread -r id <&3\nexec 3>&-\necho who > /mnt/agent/$id/cons\ncat /mnt/agent/$id/cons\n")
    desk:line("home.md", "sh ask.sh")
    desk:text("+sh", "It is []")
    -- The same conversation after its window is gone.
    local id = Model.talk_of(desk, "+OpenRouter")
    desk:press("+OpenRouter", "Del")
    desk:line("home.md", "while grep -q loop /mnt/agent/" .. id .. "/status; do sleep 0.02; done; echo who > /mnt/agent/" .. id .. "/cons; cat /mnt/agent/" .. id .. "/cons; echo over")
    desk:text("+while", "over")
    assert(desk:window("+while").body:find("It is []", 1, true) ~= nil, desk:window("+while").body)
  end)
end

--- A window whose words named nothing takes a line with other words.
local function test_a_window_that_refused_its_words()
  Model.run(function(said) return "I heard " .. said end, function(desk, model)
    desk:line("home.md", "Agent opuss")
    desk:text("+Agent", "no such conversation")
    desk:over("+Agent")
    desk:bar("+Agent", "Agent openrouter/maker/played")
    desk:enter("+Agent")
    desk:text("+Agent", "answers here")
    assert(#model.told == 0, table.concat(model.told, "|"))
  end)
end

--- What a command printed before is no text for the agent that starts in its window.
local function test_an_agent_in_the_window_of_a_command()
  Model.run(function(said) return "I heard " .. said end, function(desk, model)
    desk:line("home.md", "echo printed before")
    desk:text("+echo", "printed before")
    desk:bar("+echo", "Agent openrouter/maker/played")
    desk:enter("+echo")
    desk:text("+echo", "answers here")
    desk:line("+echo", "one")
    desk:text("+echo", "I heard one")
    assert(#model.told == 1, table.concat(model.told, "|"))
  end)
end
