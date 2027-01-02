--- The questions to the host (lib/asks.tl): their numbers, and the one way of their answers.

local Asks = require("lib.asks")
local type Host = require("lib.host")
local Clock = require("cosmic.clock")
local Json = require("cosmic.json")
local Poll = require("cosmic.poll")
local Test = require("cosmic.test")

Test.policy{}

local function is(got: string, wanted: string) assert(got == wanted, got) end

local function test_each_answer_goes_to_the_question_with_its_number()
  Poll.run(function()
    local said: mut {Host.Message} = {}
    local asks = Asks.new(function(message: Host.Message) said[#said + 1] = message end)
    asks.takes = coroutine.running()
    local got: mut {string} = {}
    local function ask(message: Host.Message)
      local answer, why = asks:ask(message, function(_: {string: Json.Value})
        got[#got + 1] = "took"
      end)
      local line = message.kind .. " " .. (if answer ~= nil then assert(Json.string_of(answer["data"])) else tostring(why) end)
      got[#got + 1] = line
    end
    local tasks = { Poll.spawn(function() ask({ kind = "sel", id = "a" }) end), Poll.spawn(function()
      ask({ kind = "screen" })
    end), Poll.spawn(function() ask({ kind = "sel", id = "b" }) end) }
    while #said < 3 do assert(Clock.sleep(Clock.ms(1))) end
    local function answer(n: integer, rest: string)
      assert(asks:answers(('{"n":%d,%s}'):format(assert(said[n]!.n), rest)))
    end
    answer(3, [["data":"of b"]])
    -- `took` has each answer before the next line of the host.
    is(table.concat(got, ", "), "took")
    answer(3, [["data":"again"]])
    answer(2, [["error":"no picture"]])
    assert(asks:answers([[{"n":99,"data":"of nobody"}]]))
    answer(1, [["data":"of a"]])
    for _, task in ipairs(tasks) do
      assert(task:join())
    end
    table.sort(got)
    is(table.concat(got, ", "), "screen no picture, sel of a, sel of b, took, took")
    assert(asks:answers("{") == nil)
  end)
end

local function test_an_answer_that_comes_after_its_question_has_ended()
  Poll.run(function()
    local n, took = 0, false
    local asks = Asks.new(function(message: Host.Message) n = assert(message.n) end)
    local ended = ""
    local task = Poll.spawn(function()
      local _, why = asks:ask({ kind = "sel", id = "a" }, function(_: {string: Json.Value})
        took = true
      end)
      ended = tostring(why)
    end)
    while n == 0 do assert(Clock.sleep(Clock.ms(1))) end
    task:cancel()
    while ended == "" do assert(Clock.sleep(Clock.ms(1))) end
    assert(asks:answers(('{"n":%d}'):format(n)))
    assert(not took and next(asks.waiting) == nil, ended)
  end)
end

local function test_the_task_that_takes_the_answers_cannot_ask()
  Poll.run(function()
    local asks = Asks.new(function(_: Host.Message) error("no message goes out") end)
    asks.takes = coroutine.running()
    local answer, why = asks:ask({ kind = "snarf", how = "types" })
    assert(answer == nil)
    is(tostring(why), "a window cannot wait for the clipboard. Use a command, such as cat")
  end)
end
