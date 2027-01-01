--- The file `event` of a service: a read waits for the next change of an entry.
---
--- TODO: use `Service.changes` of cosmic, which is the same, once bin/cosmic.pin has it (cosmic PR 7344), and delete this module.

local Directory = require("cosmic.directory")
local type Failure = require("cosmic.failure")
local Json = require("cosmic.json")
local Poll = require("cosmic.poll")

--- One line of `event`, and the one after it. A reader holds the last line that it had, so the lines that all readers have had are let go.
local record Event
  line: string
  mut next?: Event
end

local class Changes
  mut last: Event
  happened: Poll.Notifier

  --- Says that `op` happened to the entry `id`. `more` has the other fields of the line.
  function tell(self, id: string, op: string, more: {string: Json.Value})
    local fields: mut {string: Json.Value} = { id = id, op = op }
    for name, value in pairs(more) do
      fields[name] = value
    end
    local event: Event = { line = assert(Json.encode(fields)) .. "\n" }
    self.last.next = event
    self.last = event
    self.happened:notify_all()
  end

  --- Returns the file. Each program that opens it gets the changes from then on.
  function event(self): Directory.File
    return { mode = 0x124, open = function(_: Directory.How): Directory.Open
      local seen, left, gave, gave_at = self.last, "", "", -1
      return { read = function(at: integer, count: integer): (string) | (nil, Failure)
        -- A read at the offset of the last one gives the same again, because that one was cancelled as its reply came.
        if at == gave_at then left = gave .. left end
        gave, gave_at = "", -1
        while left == "" do
          local after = seen.next
          if after ~= nil then
            seen, left = after, after.line
          else
            local woken, why = self.happened:wait()
            if woken == nil then return nil, why end
          end
        end
        gave, gave_at = left:sub(1, count), at
        left = left:sub(count + 1)
        return gave
      end }
    end }
  end
end

local record Made
end

--- Returns the changes of the entries in a folder, with none in them, in a task of [`Poll.run`].
function Made.new(): Changes
  local changes: Changes = { last = { line = "" }, happened = Poll.notifier() }
  return changes
end

return Made
