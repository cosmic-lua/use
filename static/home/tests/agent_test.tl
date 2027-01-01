--- Agents, with a model that the test plays (tests/model.tl).

local Desk = require("tests.desk")
local Clock = require("cosmic.clock")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Model = require("tests.model")
local Sessions = require("cosmic.agent.sessions")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "practice", letters = "r" }, { path = "services", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" } }, loopback = { "127.0.0.1" } }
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

--- The conversation is in the database of `cosmic agent`, and an agent that starts again continues it.
local function test_an_agent_keeps_its_session()
  Model.run(function(said, role)
    if role == "tool" then return "It printed it." end
    return if said:find("print", 1, true) ~= nil then Model.sh("echo a heron") else "I heard " .. said end
  end, function(desk, model)
    desk:line("+OpenRouter", "print it")
    desk:text("+OpenRouter", "It printed it.")
    desk:status("+OpenRouter", "done")
    -- The id of the session is the id of the window.
    desk:line("home.md", "cosmic agent show --session " .. desk:window("+OpenRouter").id .. " --full")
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
    again:close()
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
    desk:text("+OpenRouter", "It is [openrouter maker/played high]")
    desk:status("+OpenRouter", "done")
    assert(model.system == system, model.system)
    local again = Desk.again(desk)
    again:line("+OpenRouter", "back")
    again:text("+OpenRouter", "I heard back")
    again:status("+OpenRouter", "done")
    assert(model.system == system, model.system)
    -- The model hears of a change also if the program starts again before the next words.
    again:line("+OpenRouter", "Effort low")
    again:text("+OpenRouter", "with low effort")
    -- The program stores the change after it tells the person.
    local file <const> = again.home .. "/.agent-" .. again:window("+OpenRouter").id .. ".talk.json"
    while not assert(Fs.read(file)):find('"effort":"low"', 1, true) do
      assert(Clock.sleep(Clock.ms(5)))
    end
    local last = Desk.again(again)
    last:line("+OpenRouter", "once more")
    last:text("+OpenRouter", "I heard once more")
    assert(model.told[#model.told]!:find("are now: openrouter maker/played low. ", 1, true) ~= nil, model.told[#model.told]!)
    assert(model.system == system, model.system)
    last:close()
  end)
end

--- Without its database, an agent says so and works. If the person deletes the database, the agent begins its session anew.
local function test_an_agent_without_its_session()
  Model.run(function(said) return "I heard " .. said end, function(desk, model)
    local folder <const> = desk.home .. "/.local/share/cosmic/agent"
    assert(Fs.mkdirs(folder))
    assert(Fs.write(folder .. "/sessions.db", "no database"))
    desk:line("+OpenRouter", "one")
    desk:text("+OpenRouter", "This conversation is not stored")
    desk:text("+OpenRouter", "I heard one")
    desk:status("+OpenRouter", "done")
    desk:line("+OpenRouter", "two")
    desk:text("+OpenRouter", "I heard two")
    desk:status("+OpenRouter", "done")
    assert(Fs.remove_tree(folder))
    local again = Desk.again(desk)
    again:line("+OpenRouter", "three")
    again:text("+OpenRouter", "I heard three")
    again:status("+OpenRouter", "done")
    assert(Fs.remove_tree(folder))
    local last = Desk.again(again)
    last:line("+OpenRouter", "four")
    last:text("+OpenRouter", "I heard four")
    -- The system prompt and the words.
    assert(model.messages == 2, tostring(model.messages))
    -- The database breaks while the agent has it open.
    local broken = assert(Sessions.open(folder .. "/sessions.db"))
    assert(broken:exec("ALTER TABLE sessions RENAME TO gone"))
    assert(broken:close())
    last:line("+OpenRouter", "five")
    last:text("+OpenRouter", "This conversation is not stored: ")
    last:text("+OpenRouter", "I heard five")
    last:status("+OpenRouter", "done")
    last:line("+OpenRouter", "six")
    last:text("+OpenRouter", "I heard six")
    last:close()
  end)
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
    desk:text("+OpenRouter", "said to [+OpenRouter2]")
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
    desk:ctl("+Plan", 'key Run {"here":false}')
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
    desk:ctl("+Plan", 'key Now {"here":true}')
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

local function test_an_agent_shows_the_steps_of_its_task()
  local goes = false
  local results = 0
  Model.run(function(said, role)
    local function todo(steps: string): Model.Call
      return Model.runs(("Window.todo(%q)"):format(steps))
    end
    if role == "user" and said:find("Do it", 1, true) ~= nil then
      return todo("[~] Read `a/b\\c`\n[ ] Add\n[ ] Test")
    end
    if role == "user" and said:find("Again", 1, true) ~= nil then return todo("[~] Other") end
    if role == "user" and said:find("list", 1, true) ~= nil then return "I see your change." end
    if role == "user" then return "ok" end
    results = results + 1
    if results == 1 then return Model.sh("todo '[x] Mine'") end
    if results == 2 then return todo("- [x] Read `a/b\\c`\n- [~] Add\n- [ ] Test") end
    while not goes do
      assert(Clock.sleep(Clock.ms(5)))
    end
    return "Done."
  end, function(desk, model)
    desk:line("+OpenRouter", "Do it")
    desk:text("+OpenRouter", "```todo 1\n[x] Read `a/b\\c`\n[~] Add\n[ ] Test\n```")
    -- A list of a line that the agent runs goes to the agent.
    assert(model.told[3]!:find("[x] Mine", 1, true) ~= nil, model.told[3]!)
    desk:drawn("+OpenRouter", 'aria-label="working: Add"')
    -- The model must wait already. Else the request that it gets now has the change, and it ends its turn before `Stop`.
    desk:wait("the next request to the model", function(): true?
      return if results == 3 then true else nil end
    end)
    -- A click changes the step that it names, also if that step has moved.
    desk:ctl("+OpenRouter", "change " .. assert(Json.encode({ block = 2, from = 1, was = "[ ] Test", now = "[x] Test", name = "Test" })))
    desk:text("+OpenRouter", "[x] Read `a/b\\c`\n[~] Add\n[x] Test\n")
    -- The turn stops, so nothing is in progress, and the next turn hears of the click.
    desk:press("+OpenRouter", "Stop")
    desk:text("+OpenRouter", "[x] Read `a/b\\c`\n[ ] Add\n[x] Test\n")
    goes = true
    desk:status("+OpenRouter", "idle")
    desk:line("+OpenRouter", "hello")
    desk:text("+OpenRouter", "I see your change.")
    local told = model.told[#model.told]!
    assert(told:find("The person changed your todo list. It is now:", 1, true) ~= nil and told:find("[x] Test", 1, true) ~= nil, told)
    desk:line("+OpenRouter", "Again")
    desk:text("+OpenRouter", "```todo 2\n[ ] Other\n```")
    -- Without its list, the agent does not take the older one.
    desk:status("+OpenRouter", "done")
    desk:ctl("+OpenRouter", [[edit /^```todo 2/,/^```$/d]])
    desk:line("+OpenRouter", "hello again")
    desk:wait("the news of the list", function(): true?
      return if model.told[#model.told]!:find("The person removed your todo list.", 1, true) ~= nil then true else nil end
    end)
    desk:text("+OpenRouter", "[x] Read `a/b\\c`\n[ ] Add\n[x] Test\n")
  end)
end

local function test_an_agent_hears_of_each_change_of_its_list()
  local goes = false
  Model.run(function(said, role)
    -- The model hears of a change in the result of the tool or in the next message.
    if said:find("The person changed", 1, true) ~= nil then return "I keep it." end
    if role == "tool" then return "Done." end
    if said:find("Do it", 1, true) ~= nil then
      return Model.runs('Window.todo("[x] Test\\n[ ] Fix\\n[~] Test")')
    end
    if said:find("go on", 1, true) ~= nil then
      while not goes do
        assert(Clock.sleep(Clock.ms(5)))
      end
      return Model.runs('Window.todo("[ ] Fix")')
    end
    return "ok"
  end, function(desk, model)
    desk:line("+OpenRouter", "Do it")
    desk:text("+OpenRouter", "```todo 1\n[x] Test\n[ ] Fix\n[ ] Test\n```")
    desk:status("+OpenRouter", "done")
    desk:drawn("+OpenRouter", 'aria-label="waiting: Test"')
    -- A late click on the first of two equal steps does not change the other one.
    desk:ctl("+OpenRouter", "change " .. assert(Json.encode({ block = 2, from = 1, was = "[~] Test", now = "[x] Test", name = "Test" })))
    -- A click at the start of a turn, before the agent writes its next list.
    desk:line("+OpenRouter", "go on")
    desk:status("+OpenRouter", "working")
    marks(desk, "+OpenRouter", "[ ] Fix", "[x] Fix")
    desk:text("+OpenRouter", "[x] Test\n[x] Fix\n[ ] Test\n")
    goes = true
    desk:text("+OpenRouter", "I keep it.")
    desk:status("+OpenRouter", "done")
    -- A click while nothing runs, and then the program starts again.
    desk:drawn("+OpenRouter", 'aria-label="done: Fix"')
    marks(desk, "+OpenRouter", "[ ] Test", "[x] Test")
    desk:press("+OpenRouter", "Stop")
    desk:over("+OpenRouter")
    desk:line("+OpenRouter", "hello")
    desk:wait("the news of the list", function(): true?
      return if model.told[#model.told]!:find("It is now:\n\n[x] Test\n[x] Fix\n[x] Test", 1, true) ~= nil then true else nil end
    end)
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
    desk:text("+OpenRouter", "sleep 60")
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
    desk:status("+OpenRouter", "working")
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
    desk:status("+OpenRouter", "working")
    desk:line("+OpenRouter", "third")
    desk:status("+OpenRouter", "working: 1 waiting")
    go = true
    desk:text("+OpenRouter", "I heard third")
    assert(model.told[#model.told]!:sub(-5) == "third", model.told[#model.told]!)
  end)
end

local function test_a_line_that_waits_comes_after_a_stop()
  local over = false
  Model.run(function(said)
    while said == "slow" and not over do
      assert(Clock.sleep(Clock.ms(5)))
    end
    return "I heard " .. said:sub(-60)
  end, function(desk, model)
    desk:line("+OpenRouter", "slow")
    desk:status("+OpenRouter", "working")
    desk:line("+OpenRouter", "third")
    desk:status("+OpenRouter", "working: 1 waiting")
    desk:press("+OpenRouter", "Stop")
    desk:text("+OpenRouter", "stopped")
    desk:text("+OpenRouter", "I heard third")
    over = true
    assert(model.told[#model.told] == "third", table.concat(model.told, "\n"))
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
    desk:press("+OpenRouter", "Comments")
    desk:text("+OpenRouter", "0 open comments on the open windows")
    assert(#model.told == 0, desk:picture())
    desk:select("home.md", "text or a file")
    desk:comment("home.md", "say only")
    desk:commented("home.md", "say only")
    desk:line("home.md", "Comments add practice/plan.md snacks 'which ones?'; echo made")
    desk:over("+Comments")
    -- Typed with a folder, the word gives it those on the files there. Without one, those on the windows.
    desk:line("+OpenRouter", "Comments ./")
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
    desk:line("+OpenRouter", "Comments are fine")
    desk:wait("the message", function(): true?
      return if #model.told > asked and model.told[asked + 1]!:find("Comments are fine", 1, true) ~= nil then true else nil end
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
    desk:press("+OpenRouter2", "Comments")
    desk:text("+OpenRouter2", "0 open comments")
    assert(#model.told == asked, desk:picture())
    desk:press("+OpenRouter", "Comments")
    desk:wait("the comment", function(): true?
      return if #model.told > asked and model.told[asked + 1]!:find("which beans?", 1, true) ~= nil then true else nil end
    end)
  end)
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
    assert(body:find("started a test\nwrote [~/new/day.md](<~/new/day.md>), 3 lines\nshowed ~/new/day.md:2\nread new/day.md:2,3\nread [new/day.md](<new/day.md>)\n", 1, true) ~= nil, body)
    local file = assert(Fs.read(desk.home .. "/new/day.md"))
    assert(file == "one\ntwo\nthree\n", file)
  end)
end

local function test_an_agent_hears_of_an_undo()
  Model.run(function(said, role)
    if role == "user" and said:find("change it", 1, true) ~= nil then
      return Model.runs([[print(Window.change("home.md", "side by side", "in a row"))]])
    end
    return "Heard: " .. said
  end, function(desk, _)
    desk:line("+OpenRouter", "change it")
    desk:text("+OpenRouter", "Heard: home.md:")
    desk:text("home.md", "in a row")
    desk:press("home.md", "Undo")
    desk:text("home.md", "side by side")
    desk:line("+OpenRouter", "go on")
    desk:text("+OpenRouter", "The person pressed Undo in home.md")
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
    assert(desk:window("+OpenRouter").body:find("```steps\nstarted a test\nran `` echo one ``\n```", 1, true) ~= nil, desk:picture())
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
  local places: {string: string} = { before = '  assert(Win.write(own .. "/ctl", "stops', words = '    assert(Win.write(own .. "/ctl", "tag "', after = "  -- The program can have ended inside a `steps` block." }
  for name, place in pairs(places) do
    local at = assert(text:find(place, 1, true), name)
    local wait = ('assert(Fs.write(Own.HOME .. "/at", "%s")) while Fs.stat(Own.HOME .. "/hold-%s") ~= nil do assert(Clock.sleep(Clock.ms(1))) end\n'):format(name, name)
    text = text:sub(1, at - 1) .. wait .. text:sub(at)
  end
  local function types(desk: Desk, place: string)
    desk:wait("the start at " .. place, function(): true?
      return if desk:file("at") == place then true else nil end
    end)
    desk:bar("+OpenRouter", "typed " .. place)
    desk:settle()
    assert(Fs.remove(desk.home .. "/hold-" .. place))
    desk:wait("the end of the start", function(): true?
      return if desk:file("at") == "after" then true else nil end
    end)
    desk:settle()
    assert(desk:window("+OpenRouter").tag:find(" Comments Model Effort Key | typed " .. place, 1, true) ~= nil, desk:picture())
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
    end, { files = { ["apps/Agent/main.tl"] = text, ["hold-words"] = "", ["keys.json"] = '{"openrouter":"key:openrouter.ai"}' }, env = env })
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
    desk:commands("+OpenRouter", "Del Stop Comments Model Effort Key")
    desk:bar("+OpenRouter", "go")
    local tag = desk:window("+OpenRouter").tag
    local seen, at = tag:gsub(" Stop", ""), tostring(#tag - #" Stop")
    assert(tag:sub(1, #seen):find("Key$") ~= nil, tag)
    desk:ctl("+OpenRouter", ('enter {"tag":%s,"from":%s,"to":%s,"here":true,"fresh":true}'):format(assert(Json.encode(seen)), at, at))
    goes = true
    desk:text("+OpenRouter", "Heard: go")
    assert(desk:file("keys.json") == '{"openrouter":"key:openrouter.ai"}', desk:file("keys.json"))
  end)
end

local function test_an_agent_asks_for_a_model_and_a_key()
  Desk.run(function(desk)
    desk:line("home.md", "Agent")
    desk:text("+Agent", "Which model?")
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
    desk:ctl("+Agent", "typed key:generativelanguage.googleapis.com")
    desk:text("+Agent", "gemini-helium answers here")
    assert(desk:window("+Agent").state!.asks == nil, desk:picture())
    assert(desk:file("keys.json") == '{"gemini":"key:generativelanguage.googleapis.com"}\n', desk:file("keys.json"))
    desk:press("+Agent", "Effort")
    desk:follow("+Agent", "high")
    desk:text("+Agent", "with high effort")
    desk:press("+Agent", "Model")
    desk:line("+Agent", "gemini-4-neon")
    desk:text("+Agent", "gemini-4-neon answers here")
    -- The next ones ask for nothing, and each has a name of its own.
    desk:line("home.md", "Gemini neon low")
    desk:text("+Gemini", "gemini-4-neon answers here by the API of Google, with low effort")
    desk:line("home.md", "Agent")
    desk:text("+Agent2", "gemini-4-neon answers here")
    -- Without a way to the computer there is no Claude Code. Its window says so, and offers the models that need only a key.
    desk:line("home.md", "Claude")
    desk:text("+Claude", "claude/opus** needs Claude Code. This page has no way to your computer.")
    desk:line("+Claude", "hello there")
    desk:text("+Claude", "Your words wait for Claude Code")
    desk:line("+Claude", "opus")
    desk:text("+Claude", "needs a key of Anthropic")
    desk:ctl("+Claude", "typed key:api.anthropic.com")
    desk:text("+Claude", "answers here by the API of Anthropic, with medium effort")
  end)
end

local function test_a_company_that_is_not_there_gives_the_question()
  Desk.run(function(desk)
    desk:line("home.md", "Agent acme")
    desk:text("+Agent", "Which model?")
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
    desk:follow("+OpenRouter", "Answer")
    desk:text("+OpenRouter", "It is SQLite.")
    assert(model.told[3] == "Answer\n\n- db: SQLite\n- fast: [ ]", model.told[3])
  end)
end
