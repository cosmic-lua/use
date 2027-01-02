--- Lines that wait for an agent, and texts that interrupt it, with a model that the test plays (tests/model.tl).

local Clock = require("cosmic.clock")
local Desk = require("tests.desk")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Model = require("tests.model")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic", "system" }, grants = { { path = "o/bin", letters = "rx" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "own", letters = "r" }, { path = "plumbing.tl", letters = "r" }, { path = "practice", letters = "r" }, { path = "services", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" } }, loopback = { "127.0.0.1" } }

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

--- A text that comes before the new window is ready is a message too.
local function test_a_text_for_an_agent_that_starts()
  Model.run(function(said) return "I heard " .. said end, function(desk, _)
    desk:line("home.md", "exec 3<> /mnt/acme/new/ctl; echo 'run OpenRouter maker/played' >&3; read -r id <&3; { echo at once; echo; echo and more; } >> /mnt/acme/$id/body")
    desk:text("+OpenRouter2", "I heard at once\n\nand more")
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
