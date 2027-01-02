--- Questions of the program of the windows to its host, such as what the clipboard has. A question is a message of lib/host.tl with a number `n`, and its
--- kind is one of [`ABOUT`]. The host answers each question once: it writes a JSON object with the same `n` to `page/answer`. If it cannot do what the
--- question asks, the object has the reason in `error`. Answers can come in another order than their questions.

local Clock = require("cosmic.clock")
local Failure = require("cosmic.failure")
local type Host = require("lib.host")
local Json = require("cosmic.json")
local Poll = require("cosmic.poll")

--- What the questions of one kind are about.
local record About
  what: string
  --- The time that an answer can take, in nanoseconds.
  patience: integer
end

--- The kinds of messages that are questions.
local ABOUT <const>: {string: About} = {
  info = { what = "the facts about itself", patience = Clock.seconds(3) },
  screen = { what = "a picture", patience = Clock.seconds(30) },
  sel = { what = "the selection", patience = Clock.seconds(3) },
  -- If the browser wants a press, the page waits less for it (static/snarf.js).
  snarf = { what = "the clipboard", patience = Clock.seconds(90) },
}

--- An answer of the host: its fields by name.
local type Answer = {string: Json.Value}

--- A question that waits for its answer.
local record Asked
  mut answer?: Answer
  came: Poll.Notifier
  took?: function(answer: Answer)
end

--- All questions to one host.
local class Asks
  tell: function(message: Host.Message)
  --- The task that takes the lines of the host. It cannot wait for an answer that it must take itself.
  mut takes?: Coroutine
  waiting: mut {integer: Asked}
  mut last: integer

  --- Sends `message` with a number, and returns the answer. An answer with an `error` is a Failure. `took` gets any other answer as soon as it comes,
  --- before the next line of the host.
  function ask(self, message: Host.Message, took?: function(answer: Answer)): (Answer) | (nil, Failure)
    local about = assert(ABOUT[message.kind])
    if coroutine.running() == self.takes then
      return nil, Failure.new("a window cannot wait for " .. about.what .. ". Use a command, such as cat")
    end
    self.last = self.last + 1
    local n = self.last
    local asked: Asked = { answer = nil, came = Poll.notifier(), took = took }
    self.waiting[n] = asked
    self.tell({ ...message, n = n })
    local came, why = asked.came:wait(about.patience)
    self.waiting[n] = nil
    local answer = asked.answer
    if answer == nil then
      if came == nil and why.kind == "cancelled" then return nil, why end
      return nil, Failure.new("the page did not answer for " .. about.what)
    end
    local refused = Json.string_of(answer["error"])
    if refused ~= nil then return nil, Failure.new(refused) end
    return answer
  end

  --- Takes an answer of the host. Nobody waits any more for one that comes too late.
  function answers(self, line: string): (true) | (nil, Failure)
    local answer, why = Json.decode_object(line)
    if answer == nil then return nil, why end
    local asked = self.waiting[Json.integer_of(answer["n"]) or 0]
    if asked == nil or asked.answer ~= nil then return true end
    asked.answer = answer
    if asked.took ~= nil and answer["error"] == nil then asked.took!(answer) end
    asked.came:notify_all()
    return true
  end
end

local record Module
  type Asks = Asks
end

--- Makes the questions to the host that gets the messages of `tell`.
function Module.new(tell: function(message: Host.Message)): Module.Asks
  return { tell = tell, takes = nil, waiting = {}, last = 0 }
end

return Module
