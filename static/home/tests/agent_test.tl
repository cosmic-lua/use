--- Agents, with a model that the test plays (tests/model.tl).

local Clock = require("cosmic.clock")
local Desk = require("tests.desk")
local Directory = require("cosmic.directory")
local Failure = require("cosmic.failure")
local Files = require("cosmic.agent.srv")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Model = require("tests.model")
local Net = require("cosmic.net")
local Poll = require("cosmic.poll")
local type Runner = require("cosmic.agent.runner")
local Sessions = require("cosmic.agent.sessions")
local String = require("cosmic.string")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic", "system" }, grants = { { path = "o/bin", letters = "rx" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "own", letters = "r" }, { path = "plumbing.tl", letters = "r" }, { path = "practice", letters = "r" }, { path = "services", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" } }, loopback = { "127.0.0.1" } }
local function test_an_agent_calls_a_tool_and_answers()
  Model.run(function(said, role)
    if role == "tool" then return "Seen: home.md:3 and done." end
    if said:find("try it", 1, true) ~= nil then
      return Model.sh("echo out [$FROM]; echo err >&2; exit 3")
    end
    return "ok"
  end, function(desk, model)
    desk:line("+OpenRouter", "try it")
    local window = desk:text("+OpenRouter", "and done.")
    assert(window.body:find("> try it", 1, true) ~= nil and window.body:find("```steps\n", 1, true) ~= nil, window.body)
    local result = model.told[2]!
    -- The folder where the person ran the agent is not for the programs that it runs.
    assert(result:find("out []", 1, true) ~= nil and result:find("err", 1, true) ~= nil and result:find("3", 1, true) ~= nil, result)
    desk:status("+OpenRouter", "done")
  end)
end

--- Returns the id of the conversation that the window `name` shows.
local function talk_of(desk: Desk, name: string): string
  return assert(desk:text(name, "The conversation is /").body:match("The conversation is /%w+/agent/(%w+)"))
end

--- The conversation is in the database of `cosmic agent`, and an agent that starts again continues it.
local function test_an_agent_keeps_its_session()
  Model.run(function(said, role)
    if role == "tool" then return "It printed it." end
    return if said:find("print", 1, true) ~= nil then Model.sh("echo a heron") else "I heard " .. said end
  end, function(desk, model)
    desk:line("+OpenRouter", "print it")
    desk:text("+OpenRouter", "It printed it.")
    desk:status("+OpenRouter", "done")
    -- The id of the session is that of the conversation.
    desk:line("home.md", "cosmic agent show --session " .. talk_of(desk, "+OpenRouter") .. " --full")
    local shown = desk:text("+cosmic", "It printed it.").body
    assert(shown:find("print it", 1, true) ~= nil and shown:find("echo a heron", 1, true) ~= nil, shown)
    local before, tools = model.messages, model.tools
    local again = Desk.again(desk)
    again:line("+OpenRouter", "hello")
    again:text("+OpenRouter", "I heard hello")
    again:status("+OpenRouter", "done")
    -- The last answer and the new words.
    assert(model.messages == before + 2, tostring(model.messages) .. " messages after " .. tostring(before))
    -- The same text of the tools, or the cache of the model misses.
    assert(model.tools == tools, tools .. "\nand then\n" .. model.tools)
    again:line("home.md", "cosmic agent sessions")
    local listed = again:text("+cosmic", "first prompt").body
    assert(select(2, listed:gsub("\n%l%w%w%w%w%w%w%w  %d", "")) == 1, listed)
    -- It is there too while the agent service that the record names is away.
    local record = "/prog/resume/" .. again:id_of("+OpenRouter")
    local text = assert(Fs.read(record)):gsub('"openrouter"', '"still"', 1)
    assert(text:find('"still"', 1, true) ~= nil, text)
    assert(Fs.write(record, text))
    local last = Desk.again(again)
    last:line("+OpenRouter", "hello again")
    last:text("+OpenRouter", "I heard hello again")
    last:close()
  end)
end

--- The system prompt stays the same after a change of the effort and a new start, or the cache of the model misses. `run` knows the kind of the agent.
local function test_the_system_prompt_stays_the_same()
  Model.run(function(said, role)
    if role == "tool" then return "It is " .. said end
    return if said:find("kind", 1, true) ~= nil then Model.sh("echo [$AGENT]") else "I heard " .. said end
  end, function(desk, model)
    desk:line("+OpenRouter", "hello")
    desk:text("+OpenRouter", "I heard hello")
    desk:status("+OpenRouter", "done")
    local system = model.system
    assert(system:find("Your folder is", 1, true) ~= nil, system)
    desk:line("+OpenRouter", "Effort high")
    desk:text("+OpenRouter", "with high effort")
    desk:line("+OpenRouter", "your kind?")
    desk:text("+OpenRouter", "It is [openrouter/maker/played high]")
    desk:status("+OpenRouter", "done")
    assert(model.system == system, model.system)
    local again = Desk.again(desk)
    again:line("+OpenRouter", "back")
    again:text("+OpenRouter", "I heard back")
    again:status("+OpenRouter", "done")
    assert(model.system == system, model.system)
    again:close()
  end)
end

--- A database that this version cannot read goes to another name, and the agents work with a new one.
local function test_agents_without_their_database()
  local file <const> = ".local/share/cosmic/agent/sessions.db"
  Model.run(function(said) return "I heard " .. said end, function(desk, _)
    desk:line("+OpenRouter", "one")
    desk:text("+OpenRouter", "I heard one")
    local folder <const> = desk.home .. "/" .. Fs.dirname(file)
    local olds: mut {string} = {}
    for _, name in ipairs(assert(Fs.list(folder))) do
      if String.starts_with(name, "sessions.db.old-") then
        olds[#olds + 1] = assert(Fs.read(folder .. "/" .. name))
      end
    end
    assert(#olds == 1 and olds[1] == "no database", table.concat(olds, "|"))
  end, { files = { [file] = "no database" } })
end

--- Returns the call of an agent that sends `words` to the window with the name or the id `to`.
local function says(to: string, words: string): Model.Call
  return Model.runs(("Window.say(%q, %q)"):format(to, words))
end

local function test_two_agents_write_to_one_another()
  Model.run(function(said, role)
    if role == "tool" then return "Sent." end
    local from, words = said:match("^From %S+ %(window (%w+)%):\n([^\n]*)")
    if from ~= nil and words ~= nil then
      if words:find("secret", 1, true) ~= nil then return says(from, "It is heron.") end
      return "It says: " .. words
    end
    if said:find("ask it", 1, true) ~= nil then
      return says("+OpenRouter2", "What is the secret word?")
    end
    return "ok"
  end, function(desk, _)
    desk:starts("OpenRouter maker/played")
    desk:status("+OpenRouter2", "idle")
    desk:line("+OpenRouter", "ask it")
    desk:text("+OpenRouter", "It says: It is heron.")
    desk:text("+OpenRouter", "> [+OpenRouter2](<~/+OpenRouter2>): It is heron.")
    desk:text("+OpenRouter2", "What is the secret word?")
    -- The person asked for neither turn.
    desk:status("+OpenRouter", "idle")
    desk:status("+OpenRouter2", "idle")
  end)
end

local function test_an_agent_works_through_three_others()
  local results: mut {string} = {}
  Model.run(function(said, role)
    if role == "tool" then
      local ids: mut {string} = {}
      for id in ("\n" .. said):gmatch("\n(%w%w%w%w%w%w%w%w)%f[\n\0]") do
        ids[#ids + 1] = id
      end
      if #ids == 3 then
        return Model.runs('for n, id in ipairs({ "' .. table.concat(ids, '", "') .. '" }) do Window.say(id, "Subtask " .. tostring(n)) end')
      end
      return "Sent."
    end
    local from, words = said:match("^From %S+ %(window (%w+)%):\n([^\n]*)")
    if from ~= nil and words ~= nil then
      local n = words:match("Subtask (%d)")
      if n ~= nil then return says(from, "Result " .. n) end
      -- Results that come together go into one turn.
      for result in said:gmatch("Result %d") do
        results[#results + 1] = result
      end
      table.sort(results)
      return "So far: " .. table.concat(results, ", ")
    end
    if said:find("three agents", 1, true) ~= nil then
      return Model.sh("for n in 1 2 3; do exec 3<> /mnt/acme/new/ctl; printf 'from %s\\ncolumn 3\\nrun OpenRouter maker/played\\n' $winid >&3; read id <&3; echo $id; exec 3>&-; done; while [ $(grep -c 'OpenRouter[234].*idle' /mnt/acme/index) != 3 ]; do sleep 0.1; done")
    end
    return "Understood."
  end, function(desk, _)
    desk:line("+OpenRouter", "Use three agents for this.")
    desk:text("+OpenRouter", "So far: Result 1, Result 2, Result 3")
    for _, name in ipairs({ "+OpenRouter2", "+OpenRouter3", "+OpenRouter4" }) do
      desk:status(name, "idle")
    end
    -- They take their places in the order of their first words.
    local sorted: mut {string} = {}
    for _, name in ipairs(desk:names()) do
      sorted[#sorted + 1] = name
    end
    table.sort(sorted)
    local names = table.concat(sorted, " ")
    assert(#desk.columns == 3 and #desk.columns[3]! == 3 and names == "+OpenRouter +OpenRouter2 +OpenRouter3 +OpenRouter4 home.md", desk:picture())
    desk:line("+OpenRouter3", "Do it another way.")
    desk:text("+OpenRouter3", "Understood.")
  end)
end

local function test_a_text_is_sent_to_an_agent()
  Model.run(function(said) return "I heard " .. said:sub(-60) end, function(desk, model)
    desk:line("home.md", "+Plan")
    desk:status("+Plan", "to +OpenRouter")
    desk:type("+Plan", "first thing")
    local had = desk:window("+Plan").on
    desk:ctl("+Plan", 'do Run {"here":false}')
    -- What the person types before the page knows that the text has gone belongs to the next message.
    desk:type("+Plan", "first thing, and more", had)
    desk:text("+OpenRouter", "I heard ")
    assert(model.told[#model.told]!:sub(-11) == "first thing", model.told[#model.told]!)
    desk:wait("the next message", function(): true?
      return if desk:window("+Plan").body == ", and more" then true else nil end
    end)
    desk:press("+Plan", "Undo")
    desk:press("+Plan", "Undo")
    desk:text("+Plan", "first thing")
    -- Only what is selected goes.
    desk:type("+Plan", "one two three")
    desk:select("+Plan", "two")
    desk:ctl("+Plan", 'do Now {"here":true}')
    desk:wait("the selection for the model", function(): true?
      return if model.told[#model.told]!:sub(-3) == "two" then true else nil end
    end)
    desk:text("+Plan", "one  three")
  end)
end

--- Changes the first `was` in the list that `name` shows to `now`, as a click on its mark does.
local function marks(desk: Desk, name: string, was: string, now: string)
  local body = desk:text(name, was).body
  local before, block = body:match("^(.*)```todo[^\n]*\n(.-)\n```")
  assert(before ~= nil and block ~= nil, body)
  local _, fences = before:gsub("%f[^\n\0]```", "")
  local from = assert(block:find(was, 1, true))
  desk:ctl(name, "change " .. assert(Json.encode({ block = fences // 2 + 1, from = from, was = was, now = now, name = was:sub(5) })))
end

--- The list of steps stays where it began, with the actions below it. Only the agent changes it.
local function test_an_agent_shows_the_steps_of_its_task()
  local goes = false
  local results = 0
  Model.run(function(_, role)
    local function todo(steps: string): Model.Call
      return Model.runs(("Window.todo(%q)"):format(steps))
    end
    if role == "user" then return todo("[~] Read `a/b\\c`\n[ ] Add\n[ ] Test") end
    results = results + 1
    if results == 1 then return Model.sh("todo '[x] Mine'") end
    if results == 2 then return todo("- [x] Read `a/b\\c`\n- [~] Add\n- [ ] Test") end
    if results == 3 then
      while not goes do
        assert(Clock.sleep(Clock.ms(5)))
      end
      return todo("[x] Read `a/b\\c`\n[x] Add\n[x] Test")
    end
    return "It is done, café ✓."
  end, function(desk, model)
    desk:line("+OpenRouter", "Do it")
    desk:text("+OpenRouter", "▾ 1/3\n  ✓ Read `a/b\\c`\n")
    -- A list of a line that the agent runs goes to the agent.
    assert(model.told[3]!:find("[x] Mine", 1, true) ~= nil, model.told[3]!)
    desk:drawn("+OpenRouter", 'aria-label="working"')
    desk:heard("above", function(said): boolean return said.html == "Add" end)
    goes = true
    local body = desk:text("+OpenRouter", "It is done, café ✓.\n\n```quiet\n").body
    assert(body:find("\n▸ 3 steps done\n", 1, true) ~= nil, body)
    desk:status("+OpenRouter", "done")
    -- The sign of an action opens its code and its output.
    desk:press("+OpenRouter", "output " .. assert(body:match("<!output ([^>]+)>")))
    desk:text("+Output", "Window.todo")
  end)
end

--- The app reads the log of the conversation that the window shows.
local function test_the_context_of_an_agent()
  Model.run(function() return "Which?\n\n```form\nfast: [ ]\n```" end, function(desk)
    desk:line("+OpenRouter", "Do it")
    desk:status("+OpenRouter", "done")
    desk:press("+OpenRouter", "Context")
    desk:text("+Context", "This is the list price")
    -- The word can be typed too, and the agent gets nothing of it.
    desk:press("+Context", "Del")
    desk:line("+OpenRouter", "Context")
    desk:text("+Context", "This is the list price")
    assert(desk:window("+OpenRouter").body:find("> Context", 1, true) == nil, desk:picture())
    desk:text("+Context", "```chart\n")
  end)
end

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
    local id = talk_of(desk, "+OpenRouter")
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
    local id = talk_of(desk, "+mkdir")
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
    local id, first = talk_of(desk, "+OpenRouter"), desk:window("+OpenRouter").id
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

--- Returns the conversations of the person's computer, where `runner` is Claude Code. They are kept in the folder `dir`.
local function computer(dir: string, runner: Runner): Files.Set
  return assert(Files.open({ db = assert(Sessions.open(dir .. "/sessions.db")), cwd = dir, runners = { claude = runner } }))
end

--- Claude Code of the computer works in the folder of its window also if only a bind of the window has that folder.
local function test_an_agent_in_a_folder_of_a_bind()
  Poll.run(function()
    local sockets <const> = assert(Fs.mkdtemp("sockets-"))
    local talks = computer(sockets, { answers = function(turn: Runner.Turn): (true) | (nil, Failure)
      local params: {string: Json.Value} = { protocolVersion = "2025-06-18" }
      local begun = assert(turn:mcp({ jsonrpc = "2.0", id = 1, method = "initialize", params = params }))
      local first = assert(Json.string_of(assert(Json.object_of(begun["result"]))["instructions"]))
      return turn:reply(first:match("Your folder is [^\n]*")!)
    end, tools = { "machine" } })
    local _service <close> = assert(Directory.listen(Net.unix(sockets .. "/agent.sock"), talks.at))
    local _mounted <close> = assert(Directory.mount("/n/agent", Net.unix(sockets .. "/agent.sock")))
    Desk.within(function(desk)
      desk:line("home.md", "mkdir -p one two/sub; (bind two one && cd one/sub && Claude opus)")
      desk:text("+mkdir", "answers at your computer")
      desk:say("+mkdir", "one")
      desk:text("+mkdir", "/one/sub. A name")
    end)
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

local function test_a_script_shows_a_list()
  Model.run(function() return "ok" end, function(desk)
    desk:line("home.md", "printf begins; for n in 1 2; do todo '[x] Build' \"[~] Push $n\" Test; done")
    desk:over("+printf")
    local body = desk:text("+printf", "Push 2").body
    assert(body == "begins\n```todo\n[x] Build\n[~] Push 2\n[ ] Test\n```\n", body)
    desk:drawn("+printf", 'aria-label="waiting: Test"')
    marks(desk, "+printf", "[ ] Test", "[x] Test")
    desk:text("+printf", "[x] Test")
  end)
end

local function test_now_interrupts_a_command_and_a_request()
  local over = false
  Model.run(function(said, role)
    if role == "user" and said:find("sleep", 1, true) ~= nil then
      return Model.runs('print(Window.sh("echo begun; sleep 60; echo over")) Window.write("after.md", "x")')
    end
    -- The model does not answer this until the test is over, so the agent goes on only if it ends the request.
    while said:find("hang", 1, true) ~= nil and not over do
      assert(Clock.sleep(Clock.ms(5)))
    end
    return "ok"
  end, function(desk, model)
    --- Waits until the model hears `text`.
    local function hears(text: string)
      desk:wait("for the model: " .. text, function(): true?
        return if model.told[#model.told]!:find(text, 1, true) ~= nil then true else nil end
      end)
    end
    desk:line("home.md", "+Plan")
    desk:status("+Plan", "to +OpenRouter")
    desk:type("+Plan", "sleep please")
    desk:ctl("+Plan", "send")
    desk:text("+OpenRouter", "a test\n```")
    -- The state can come from a line that the model runs, so it does not say whether the model works.
    desk:write("+OpenRouter/status", "done Built")
    desk:type("+Plan", "do this now")
    desk:ctl("+Plan", "now")
    hears("do this now")
    desk:status("+OpenRouter", "done")
    -- The program does nothing more after the stop.
    assert(desk:file("after.md") == nil)
    desk:type("+Plan", "hang")
    desk:ctl("+Plan", "send")
    hears("hang")
    desk:type("+Plan", "and now this")
    desk:ctl("+Plan", "now")
    hears("and now this")
    desk:status("+OpenRouter", "done")
    -- A setting ends the turn too, and changes the next one.
    desk:type("+Plan", "hang once more")
    desk:ctl("+Plan", "send")
    hears("hang once more")
    desk:type("+Plan", "Effort high")
    desk:ctl("+Plan", "now")
    desk:text("+OpenRouter", "with high effort")
    over = true
    desk:status("+OpenRouter", "idle")
    -- Stop ends the turn, and then the program, which begins again for a line.
    desk:line("+OpenRouter", "sleep again")
    desk:status("+OpenRouter", "works")
    desk:press("+OpenRouter", "Stop")
    desk:text("+OpenRouter", "stopped")
    desk:status("+OpenRouter", "idle")
    desk:press("+OpenRouter", "Stop")
    desk:over("+OpenRouter")
    desk:line("+OpenRouter", "back again")
    hears("back again")
  end)
end

local function test_lines_wait_while_an_agent_works()
  local go = false
  Model.run(function(said)
    while said:find("slow", 1, true) ~= nil and not go do
      assert(Clock.sleep(Clock.ms(5)))
    end
    return "I heard " .. said:sub(-60)
  end, function(desk, model)
    desk:line("+OpenRouter", "slow")
    desk:status("+OpenRouter", "works")
    desk:line("+OpenRouter", "third")
    desk:status("+OpenRouter", "works: 1 waiting")
    go = true
    desk:text("+OpenRouter", "I heard third")
    assert(model.told[#model.told]!:sub(-5) == "third", model.told[#model.told]!)
  end)
end

local function test_a_stop_ends_the_lines_that_wait_too()
  local over = false
  Model.run(function(said)
    while said == "slow" and not over do
      assert(Clock.sleep(Clock.ms(5)))
    end
    return "I heard " .. said:sub(-60)
  end, function(desk, model)
    desk:line("+OpenRouter", "slow")
    desk:status("+OpenRouter", "works")
    desk:wait("the question at the model", function(): true?
      return if #model.told == 1 then true else nil end
    end)
    desk:line("+OpenRouter", "third")
    desk:status("+OpenRouter", "works: 1 waiting")
    desk:press("+OpenRouter", "Stop")
    desk:status("+OpenRouter", "idle")
    -- The person can still read it.
    desk:text("+OpenRouter", "> third")
    desk:line("+OpenRouter", "fourth")
    desk:text("+OpenRouter", "I heard fourth")
    over = true
    assert(#model.told == 2, table.concat(model.told, "\n"))
  end)
end

local function test_lines_wait_for_the_key_in_their_order()
  Model.serves(function(said) return "I heard " .. said end, function(env, _)
    Desk.within(function(desk)
      desk:line("home.md", "OpenRouter maker/played")
      desk:text("+OpenRouter", "needs a key of OpenRouter")
      -- Not by the tag: a line that is typed there before the window clears the last one gets lost.
      desk:say("+OpenRouter", "the first line")
      desk:say("+OpenRouter", "the second line")
      desk:keys({ "openrouter.ai" })
      desk:ctl("+OpenRouter", "typed key:openrouter.ai")
      desk:say("+OpenRouter", "the third line")
      desk:text("+OpenRouter", "the third line")
      local body = desk:window("+OpenRouter").body
      local first, second, third = body:find("the first line", 1, true), body:find("the second line", 1, true), body:find("the third line", 1, true)
      assert(first ~= nil and second ~= nil and third ~= nil and first < second and second < third, body)
    end, { env = env })
  end)
end

local function test_an_agent_works_on_the_comments_that_the_person_gives_it()
  local step = 0
  local home, plan = "", ""
  Model.run(function(said, _)
    step = step + 1
    if step == 1 then
      home, plan = said:match("home%.md#%w+") or "", said:match("practice/plan%.md#%w+") or ""
      return Model.runs('print(Window.change("home.md", "Everything here is text or a file that you can change.", "Everything here is only text."))')
    end
    if step == 2 then
      return Model.runs('Window.answer("' .. home .. '", "I say only that now.", true)')
    end
    if step == 3 then
      return Model.runs('Window.answer("' .. plan .. '", "Which day?")')
    end
    if step == 4 then return Model.runs('print(Window.comments("practice"))') end
    if step == 5 then
      return Model.runs('Window.comment("home.md", "text windows", "nice words")')
    end
    return "Changed."
  end, function(desk, model)
    -- Without comments, the model is not asked.
    desk:press("+OpenRouter", "Work")
    desk:text("+OpenRouter", "There are no open comments on the open windows")
    assert(#model.told == 0, desk:picture())
    desk:select("home.md", "text or a file")
    desk:comment("home.md", "say only")
    desk:commented("home.md", "say only")
    desk:line("home.md", "Comments add practice/plan.md snacks 'which ones?'; echo made")
    desk:over("+Comments")
    -- Typed with a folder, the word gives it those on the files there. Without one, those on the windows.
    desk:line("+OpenRouter", "Work ./")
    desk:text("+OpenRouter", "Changed.")
    local told = model.told[1]!
    assert(told:find('home%.md#%w+ at home%.md:3 on "text or a file"') ~= nil and told:find("the person, 20", 1, true) ~= nil and told:find("say only", 1, true) ~= nil, told)
    assert(plan ~= "" and told:find("which ones?", 1, true) ~= nil, told)
    desk:text("home.md", "Everything here is only text.")
    assert(desk:commented("home.md", "nice words") == "text windows")
    desk:line("home.md", "Comments list --all .; echo end")
    local all = desk:text("+Comments", "Which day?").body
    assert(all:find("%+OpenRouter, 20[^\n]*: I say only that now%.") ~= nil and all:find("%+OpenRouter, 20[^\n]*: Which day%?") ~= nil, all)
    -- A sentence that begins with the word is a message.
    local asked = #model.told
    desk:line("+OpenRouter", "Work is fine")
    desk:wait("the message", function(): true?
      return if #model.told > asked and model.told[asked + 1]!:find("Work is fine", 1, true) ~= nil then true else nil end
    end)
    -- The change can be undone after a new start, and the words of the agent stay.
    local again = Desk.again(desk)
    again:text("+OpenRouter", "Changed.")
    again:press("home.md", "Undo")
    again:text("home.md", "Everything here is text or a file that you can change.")
    again:close()
  end)
end

local function test_an_agent_gets_the_comments_on_its_own_window_and_not_on_that_of_another()
  Model.run(function(_, _) return "Beans are good." end, function(desk, model)
    desk:line("+OpenRouter", "go")
    desk:text("+OpenRouter", "Beans are good.")
    desk:line("home.md", "OpenRouter")
    desk:text("+OpenRouter2", "answers here")
    desk:select("+OpenRouter", "Beans")
    desk:comment("+OpenRouter", "which beans?")
    desk:commented("+OpenRouter", "which beans?")
    local asked = #model.told
    desk:press("+OpenRouter2", "Work")
    desk:text("+OpenRouter2", "no open comments")
    assert(#model.told == asked, desk:picture())
    desk:press("+OpenRouter", "Work")
    desk:wait("the comment", function(): true?
      return if #model.told > asked and model.told[asked + 1]!:find("which beans?", 1, true) ~= nil then true else nil end
    end)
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

--- One question fails, and the program with it. The line of the other task ends with the program, and the answer of the other agent still comes.
local function test_a_program_that_fails_leaves_no_line()
  Model.run(function(said, role)
    if role == "user" then
      return Model.runs([[Poll.run(function()
  Poll.spawn(function() print(Window.sh("echo begun > line.txt; sleep 3; echo over > line.txt")) end)
  while Window.sh("cat line.txt 2>&1") ~= "begun\n" do assert(Clock.sleep(Clock.ms(50))) end
  Window.say("+Nobody", "hello")
end)]])
    end
    return if said:find("+Nobody: there is no such window", 1, true) ~= nil then "It failed." else said end
  end, function(desk, _)
    desk:line("+OpenRouter", "say it")
    desk:text("+OpenRouter", "It failed.")
    assert(Clock.sleep(Clock.seconds(3)))
    assert(desk:file("line.txt") == "begun\n", desk:file("line.txt"))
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

--- A person can type in the tag of an agent that is still starting, also while it adds its own words there.
local function test_the_start_of_an_agent_keeps_the_typed_line()
  local text = assert(Fs.read("apps/Agent/main.tl"))
  -- The start says where it is, and waits there while there is a file `hold`.
  local places: {string: string} = { before = '  assert(Win.write(own .. "/ctl", "stops', words = '  assert(Win.write(own .. "/ctl", "tag "', after = "  local told = Told.new()\n" }
  for name, place in pairs(places) do
    local at = assert(text:find(place, 1, true), name)
    local wait = ('assert(Fs.write(Own.HOME .. "/at", "%s")) while Fs.stat(Own.HOME .. "/hold-%s") ~= nil do assert(Clock.sleep(Clock.ms(1))) end\n'):format(name, name)
    text = text:sub(1, at - 1) .. wait .. text:sub(at)
  end
  local function types(desk: Desk, place: string)
    desk:wait("the start at " .. place, function(): true?
      return if desk:file("at") == place then true else nil end
    end)
    desk:settle()
    desk:bar("+OpenRouter", "typed " .. place)
    desk:settle()
    assert(Fs.remove(desk.home .. "/hold-" .. place))
    desk:wait("the end of the start", function(): true?
      return if desk:file("at") == "after" then true else nil end
    end)
    desk:settle()
    assert(desk:window("+OpenRouter").tag:find(" Work Model Effort Key | typed " .. place, 1, true) ~= nil, desk:picture())
  end
  Model.serves(function(said) return "Heard: " .. said end, function(env)
    Desk.within(function(desk)
      desk:line("home.md", "OpenRouter maker/played")
      types(desk, "words")
      desk:text("+OpenRouter", "answers here")
      desk:close()
      -- The next page starts the agent again with its first line.
      desk:put("hold-before", "")
      assert(Fs.remove(desk.home .. "/at"))
      local again = Desk.again(desk)
      again:line("+OpenRouter", "one")
      types(again, "before")
      again:text("+OpenRouter", "Heard: one")
      again:close()
    end, { files = { ["apps/Agent/main.tl"] = text, ["hold-words"] = "" }, keys = { "openrouter.ai" }, env = env })
  end)
end

--- The program adds `Stop` while the person writes a line and presses Enter. The place of the cursor is then that of `Key`, which would remove the key.
local function test_enter_is_for_the_tag_that_the_person_saw()
  local goes = false
  Model.run(function(said)
    -- While the model works, the tag has `Stop`.
    while not goes do
      assert(Clock.sleep(Clock.ms(5)))
    end
    return "Heard: " .. said
  end, function(desk, _)
    desk:line("+OpenRouter", "first")
    desk:commands("+OpenRouter", "Del Stop Work Model Effort Key")
    desk:bar("+OpenRouter", "go")
    local tag = desk:window("+OpenRouter").tag
    local seen, at = tag:gsub(" Stop", ""), tostring(#tag - #" Stop")
    assert(tag:sub(1, #seen):find("Key$") ~= nil, tag)
    desk:ctl("+OpenRouter", ('enter {"tag":%s,"from":%s,"to":%s,"here":true,"fresh":true}'):format(assert(Json.encode(seen)), at, at))
    goes = true
    desk:text("+OpenRouter", "Heard: go")
    assert(desk:window("+OpenRouter").state!.asks == nil, desk:picture())
  end)
end

local function test_an_agent_asks_for_a_model_and_a_key()
  Desk.run(function(desk)
    desk:line("home.md", "Agent")
    desk:text("+Agent", "Which model?")
    assert(desk:window("+Agent").body:find("Claude Code", 1, true) == nil, desk:picture())
    desk:follow("+Agent", "opus")
    desk:text("+Agent", "needs a key of Anthropic")
    desk:press("+Agent", "Model")
    desk:follow("+Agent", "helium")
    desk:text("+Agent", "needs a key of Google")
    desk:wait("the field for the key", function(): true?
      local asks = desk:window("+Agent").state!.asks
      return if asks ~= nil and asks.host == "generativelanguage.googleapis.com" then true else nil end
    end)
    -- The page keeps the key, and the program gets its name.
    desk:keys({ "generativelanguage.googleapis.com" })
    desk:ctl("+Agent", "typed key:generativelanguage.googleapis.com")
    desk:text("+Agent", "helium answers here")
    assert(desk:window("+Agent").state!.asks == nil, desk:picture())
    desk:press("+Agent", "Effort")
    desk:follow("+Agent", "high")
    desk:text("+Agent", "with high effort")
    desk:press("+Agent", "Model")
    desk:text("+Agent", "Which model?")
    desk:line("+Agent", "gemini-4-neon")
    desk:text("+Agent", "gemini-4-neon answers here by the API of Google, with high effort")
    -- The next ones ask for nothing, and each has a name of its own.
    desk:line("home.md", "Gemini neon low")
    desk:text("+Gemini", "neon answers here by the API of Google, with low effort")
    desk:line("home.md", "Agent")
    desk:text("+Agent2", "gemini-4-neon answers here by the API of Google, with high effort")
    desk:line("home.md", "Agent neon")
    desk:text("+Agent3", "neon answers here by the API of Google")
    -- `Key` has the person delete the key, and the conversation then asks for one.
    desk:press("+Agent", "Key")
    desk:text("+Agent", "Press the button to delete the key for generativelanguage.googleapis.com")
    desk:keys({})
    desk:ctl("+Agent", "forgot key:generativelanguage.googleapis.com")
    desk:text("+Agent", "needs a key of Google")
    -- Without a way to the computer there is no Claude Code. Its window says so, and offers the models that need only a key.
    desk:line("home.md", "Claude")
    desk:text("+Claude", "no way to the **Claude Code** of your computer")
    desk:say("+Claude", "hello there")
    desk:text("+Claude", "Your words wait")
    desk:line("+Claude", "opus")
    desk:text("+Claude", "needs a key of Anthropic")
    desk:keys({ "api.anthropic.com" })
    desk:ctl("+Claude", "typed key:api.anthropic.com")
    desk:text("+Claude", "opus answers here by the API of Anthropic")
    desk:text("+Claude", "> hello there")
  end)
end

--- The computer names the service, and its program does not run.
local function test_a_service_that_is_not_started()
  Poll.run(function()
    local _mounted <close> = assert(Directory.mount("/n/agent", Net.unix(assert(Fs.mkdtemp("sockets-")) .. "/agent.sock")))
    Desk.within(function(desk)
      desk:line("home.md", "Claude opus")
      desk:text("+Claude", "no way to the **Claude Code** of your computer")
    end)
  end)
end

--- The Claude Code of the computer answers in the same window, and a second window shows the same conversation.
local function test_a_service_of_the_computer()
  Poll.run(function()
    local sockets <const> = assert(Fs.mkdtemp("sockets-"))
    local talks = computer(sockets, { answers = function(turn: Runner.Turn): (true) | (nil, Failure)
      if turn.text:find("^may") ~= nil then
        local verdict, why = turn:question("c1", "run", { line = "ls" })
        if verdict == nil then return nil, why end
      end
      return turn:reply("heard " .. turn.text:upper())
    end, tools = { "machine" } })
    local _service <close> = assert(Directory.listen(Net.unix(sockets .. "/agent.sock"), talks.at))
    local _mounted <close> = assert(Directory.mount("/n/agent", Net.unix(sockets .. "/agent.sock")))
    Desk.within(function(desk)
      desk:line("home.md", "Agent")
      desk:text("+Agent", "Claude Code of your computer")
      desk:line("home.md", "Claude opus high")
      desk:text("+Claude", "claude/opus, with high effort, answers at your computer")
      desk:line("+Claude", "one")
      desk:text("+Claude", "heard ONE")
      desk:status("+Claude", "done")
      desk:press("+Claude", "Key")
      desk:text("+Claude", "Your computer uses its own keys")
      desk:line("home.md", "Claude " .. talk_of(desk, "+Claude"))
      desk:text("+Claude2", "heard ONE")
      desk:line("+Claude2", "may I")
      desk:text("+Claude", "May the agent do this?")
      desk:follow("+Claude", "Allow")
      desk:text("+Claude2", "heard MAY I")
      desk:text("+Claude", "heard MAY I")
      assert(desk:window("+Claude").body:find("May the agent", 1, true) == nil, desk:picture())
      -- Nobody touches the windows, and both show what a program sends to the agent.
      local id = talk_of(desk, "+Claude")
      desk:line("home.md", "echo foo > /n/agent/" .. id .. "/cons")
      desk:text("+Claude", "heard FOO")
      desk:text("+Claude2", "heard FOO")
      desk:wait("the same text in both", function(): true?
        return if desk:window("+Claude").body == desk:window("+Claude2").body then true else nil end
      end)
      desk:line("home.md", "ls /n/agent | grep '[0-9]'; echo listed")
      assert(desk:text("+ls", "listed").body == id .. "\nlisted\n", "a word that names nothing began a conversation: " .. desk:picture())
      desk:line("home.md", "Agents")
      assert(desk:text("+Agents", "## your computer").body:find("There are no conversations yet", 1, true) ~= nil, desk:picture())
      desk:press("+Claude2", "Del")
      desk:follow("+Agents", "one")
      assert(desk:has("+Claude2") == nil)
      desk:press("+Claude", "Del")
      desk:follow("+Agents", "one")
      desk:text("+Claude", "The conversation is /n/agent/" .. id)
      desk:press("+Agents", "Del")
      -- A conversation stays with its service.
      desk:line("+Claude", "Model sonnet")
      desk:text("+Claude", "begin a new one for 'sonnet'")
    end)
  end)
end

--- Before the first text, a model of the other kind takes the window to the other conversations.
local function test_a_new_conversation_goes_to_the_computer_and_back()
  Model.serves(function(said, _) return "here " .. said end, function(env)
    local sockets <const> = assert(Fs.mkdtemp("sockets-"))
    local talks = computer(sockets, { answers = function(turn: Runner.Turn): (true) | (nil, Failure)
      return turn:reply("heard " .. turn.text)
    end, tools = { "machine" } })
    local _service <close> = assert(Directory.listen(Net.unix(sockets .. "/agent.sock"), talks.at))
    local _mounted <close> = assert(Directory.mount("/n/agent", Net.unix(sockets .. "/agent.sock")))
    Desk.within(function(desk)
      desk:line("home.md", "Agent maker/played")
      desk:text("+Agent", "openrouter/maker/played answers here")
      desk:line("+Agent", "Model claude/opus")
      desk:text("+Agent", "claude/opus answers at your computer")
      desk:line("+Agent", "Model maker/played")
      desk:text("+Agent", "openrouter/maker/played answers here")
      desk:line("+Agent", "Model claude/opus")
      desk:text("+Agent", "claude/opus answers at your computer")
      desk:line("+Agent", "hello")
      desk:text("+Agent", "heard hello")
      local id = talk_of(desk, "+Agent")
      desk:line("home.md", "Agent " .. id)
      desk:text("+Agent2", "heard hello")
      -- One that got a text from elsewhere stays.
      desk:line("home.md", "Agent maker/played")
      local other = talk_of(desk, "+Agent3")
      desk:line("home.md", "echo from a program > /mnt/agent/" .. other .. "/cons")
      desk:text("+Agent3", "here from a program")
      desk:line("+Agent3", "Model claude/opus")
      desk:text("+Agent3", "begin a new one for 'claude/opus'")
      desk:line("home.md", "rm -r /mnt/agent/" .. other)
      desk:line("home.md", "Context " .. id)
      desk:text("+Context", "There is no answer yet whose tokens are known")
      -- The empty conversations are gone.
      desk:line("home.md", "ls /mnt/agent /n/agent | grep '[0-9]'; echo listed")
      assert(desk:text("+ls", "listed").body == id .. "\nlisted\n", desk:picture())
    end, { keys = { "openrouter.ai" }, env = env })
  end)
end

local function test_a_word_that_names_nothing_is_refused()
  Desk.run(function(desk)
    desk:line("home.md", "Agent acme")
    desk:text("+Agent", "no such conversation, company or model: acme")
    desk:line("home.md", "Claude k3f9a2xq")
    desk:text("+Claude", "Your computer does not answer")
    desk:text("+Claude", "cosmic serve agent")
  end)
end

--- The place of the text that changes counts characters, not bytes.
local function test_a_change_below_other_letters()
  Model.run(function() return "Ein schöner Öltank " .. ("✓"):rep(300) .. "\nline two" end, function(desk, _)
    desk:line("+OpenRouter", "go")
    desk:text("+OpenRouter", "line two")
    desk:status("+OpenRouter", "done")
    desk:press("+OpenRouter", "Effort")
    desk:text("+OpenRouter", "Which effort?")
    desk:press("+OpenRouter", "Model")
    desk:text("+OpenRouter", "Which model?")
    local body = desk:window("+OpenRouter").body
    assert(body:find("✓\nline two\n\n```quiet\n", 1, true) ~= nil and body:find("```\n\n**Which model?**", 1, true) ~= nil and body:find("Which effort", 1, true) == nil, body)
  end)
end

local function test_words_wait_if_the_key_is_gone()
  Model.run(function(said) return "I heard " .. said end, function(desk, _)
    desk:line("+OpenRouter", "hello")
    desk:text("+OpenRouter", "I heard hello")
    desk:keys({})
    desk:line("+OpenRouter", "precious")
    desk:text("+OpenRouter", "Your words wait.")
    desk:keys({ "openrouter.ai" })
    desk:line("+OpenRouter", "more")
    desk:text("+OpenRouter", "I heard precious")
    desk:text("+OpenRouter", "I heard more")
  end)
end

local function test_the_steps_show_while_the_program_runs()
  Model.run(function(_, role)
    if role == "tool" then return "ok" end
    return Model.runs('Window.todo("[~] Alpha") Window.sh("while [ ! -e over ]; do sleep 0.1; done")')
  end, function(desk, _)
    desk:line("+OpenRouter", "go")
    desk:text("+OpenRouter", "● Alpha")
    desk:line("home.md", "echo > over")
    desk:status("+OpenRouter", "done")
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
    local id = talk_of(desk, "+OpenRouter")
    desk:press("+OpenRouter", "Del")
    desk:line("home.md", "while grep -q loop /mnt/agent/" .. id .. "/status; do sleep 0.02; done; echo who > /mnt/agent/" .. id .. "/cons; cat /mnt/agent/" .. id .. "/cons; echo over")
    desk:text("+while", "over")
    assert(desk:window("+while").body:find("It is []", 1, true) ~= nil, desk:window("+while").body)
  end)
end

--- A text that comes before the new window is ready is a message too.
local function test_a_text_for_an_agent_that_starts()
  Model.run(function(said) return "I heard " .. said end, function(desk, _)
    desk:line("home.md", "exec 3<> /mnt/acme/new/ctl; echo 'run OpenRouter maker/played' >&3; read -r id <&3; { echo at once; echo; echo and more; } >> /mnt/acme/$id/body")
    desk:text("+OpenRouter2", "I heard at once\n\nand more")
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

--- An agent of a service gets agent.md and its own names as the instructions of MCP, and all of it fits in what Claude Code reads. It works in the folder of its window.
local function test_the_first_text_of_an_agent_elsewhere()
  Poll.run(function()
    local sockets <const> = assert(Fs.mkdtemp("sockets-"))
    local talks = computer(sockets, { answers = function(turn: Runner.Turn): (true) | (nil, Failure)
      local params: {string: Json.Value} = { protocolVersion = "2025-06-18" }
      local begun = assert(turn:mcp({ jsonrpc = "2.0", id = 1, method = "initialize", params = params }))
      local first = assert(Json.string_of(assert(Json.object_of(begun["result"]))["instructions"]))
      local function runs(code: string): string
        local input: {string: Json.Value} = { code = code, title = "a test" }
        return assert(Json.encode(assert(turn:mcp({ jsonrpc = "2.0", id = 2, method = "tools/call", params = { name = "run", arguments = input } }))))
      end
      if #first > 4096 or first:find("You work with a person", 1, true) == nil then
        return turn:reply(tostring(#first) .. first)
      end
      return turn:reply(first:match("Your conversation is [^\n]*")! .. runs('print(Window.sh("echo [$winid $agentid]; pwd"))'))
    end, tools = { "machine" } })
    local _service <close> = assert(Directory.listen(Net.unix(sockets .. "/agent.sock"), talks.at))
    local _mounted <close> = assert(Directory.mount("/n/agent", Net.unix(sockets .. "/agent.sock")))
    Desk.within(function(desk)
      desk:line("home.md", "practice/plan.md")
      desk:line("practice/plan.md", "Claude opus")
      desk:line("practice/+Claude", "one")
      desk:text("practice/+Claude", "practice\\n")
      desk:text("practice/+Claude", "[" .. desk:window("practice/+Claude").id .. " " .. talk_of(desk, "practice/+Claude") .. "]")
      desk:text("practice/+Claude", "Your conversation is /n/agent/" .. talk_of(desk, "practice/+Claude") .. ". Your folder is ")
    end)
  end)
end

--- An agent asks with a form and a button. Each press sends the words of the button and what the form has then.
local function test_a_press_sends_an_agent_the_values_of_its_form()
  Model.run(function(said)
    if said:find("ask me", 1, true) ~= nil then
      return "Which one?\n\n```form\ndb: (x) Postgres ( ) SQLite\nfast: [ ]\n```\n\n[Answer](<!Answer>)"
    end
    return "It is " .. (if said:find("SQLite", 1, true) ~= nil then "SQLite" else "Postgres" end) .. "."
  end, function(desk, model)
    desk:line("+OpenRouter", "ask me")
    desk:text("+OpenRouter", "<!Answer>")
    desk:drawn("+OpenRouter", "<input")
    desk:follow("+OpenRouter", "Answer")
    desk:text("+OpenRouter", "It is Postgres.")
    assert(model.told[2] == "Answer\n\n- db: Postgres\n- fast: [ ]", model.told[2])
    -- The person changes the same form and presses again.
    desk:ctl("+OpenRouter", 'change {"block":1,"from":5,"was":"(x) Postgres ( ) SQLite","now":"( ) Postgres (x) SQLite","name":"db"}')
    -- The choice stays while the text below it changes, also with what another program printed.
    desk:line("home.md", "echo junk > /mnt/acme/" .. desk:window("+OpenRouter").id .. "/cons")
    desk:text("+OpenRouter", "junk")
    desk:press("+OpenRouter", "Effort")
    desk:text("+OpenRouter", "Which effort?")
    assert(desk:window("+OpenRouter").body:find("(x) SQLite", 1, true) ~= nil, desk:window("+OpenRouter").body)
    assert(desk:window("+OpenRouter").body:find("junk", 1, true) == nil, desk:window("+OpenRouter").body)
    desk:follow("+OpenRouter", "Answer")
    desk:text("+OpenRouter", "It is SQLite.")
    assert(model.told[3] == "Answer\n\n- db: SQLite\n- fast: [ ]", model.told[3])
  end)
end
