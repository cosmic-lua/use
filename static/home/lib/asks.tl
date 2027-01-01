--- Questions of the program of the windows to its host, such as what the clipboard has. A question is a message of lib/host.tl with a number `n`. The host
--- writes its answer, a JSON object with the same `n`, to a file such as `page/snarf`.

local Failure = require("cosmic.failure")
local type Host = require("lib.host")
local Json = require("cosmic.json")
local Poll = require("cosmic.poll")

--- A question that waits for its answer.
local record Asked
  mut answer?: {string: Json.Value}
  came: Poll.Notifier
end

--- The questions of one kind.
local class Asks
  tell: function(message: Host.Message)
  --- What they are about, such as `the clipboard`.
  about: string
  --- The time that an answer can take, in nanoseconds.
  patience: integer
  --- The task that takes the lines of the host. It cannot wait for an answer that it must take itself.
  takes: Coroutine
  waiting: mut {integer: Asked}
  mut last: integer

  --- Sends `message` with a number, and returns the answer. An answer with an `error` is a Failure.
  function ask(self, message: Host.Message): ({string: Json.Value}) | (nil, Failure)
    if coroutine.running() == self.takes then
      return nil, Failure.new("a window cannot wait for " .. self.about .. ". Use a command, such as cat")
    end
    self.last = self.last + 1
    local n = self.last
    local asked: Asked = { answer = nil, came = Poll.notifier() }
    self.waiting[n] = asked
    self.tell({ ...message, n = n })
    local came, why = asked.came:wait(self.patience)
    self.waiting[n] = nil
    local answer = asked.answer
    if answer == nil then
      if came == nil and why.kind == "cancelled" then return nil, why end
      return nil, Failure.new("the page did not answer for " .. self.about)
    end
    local refused = Json.string_of(answer["error"])
    if refused ~= nil then return nil, Failure.new(refused) end
    return answer
  end

  --- Takes an answer of the host.
  function answers(self, line: string)
    local answer, _ = Json.decode_object(line)
    if answer == nil then return end
    local asked = self.waiting[Json.integer_of(answer["n"]) or 0]
    if asked == nil then return end
    asked.answer = answer
    asked.came:notify_all()
  end
end

local record Module
  type Asks = Asks
end

--- Makes the questions about `about`. The task that calls this must be the one that takes the lines of the host.
function Module.new(tell: function(message: Host.Message), about: string, patience: integer): Module.Asks
  return { tell = tell, about = about, patience = patience, takes = coroutine.running(), waiting = {}, last = 0 }
end

return Module
