--- The screen on which the program of the windows draws, by the files in /dev/draw (its README explains them): lines of JSON in both directions
--- ([`Host.Message`] and [`Host.Call`] in lib/host.tl).
---
---     local screen = assert(Screen.open())
---     screen:tell('{"kind":"ready"}')
---     for line in screen:lines() do print(line) end
---     screen:close()

local Failure = require("cosmic.failure")
local Poll = require("cosmic.poll")
local Stream = require("cosmic.stream")
local String = require("cosmic.string")
local sys = require("cosmic.sys")

--- A connection to the screen. Use it in tasks of one [`Poll.run`].
local class Screen
  --- While this is open, the folder of this connection stays.
  ctl: integer
  data: integer
  --- What the writer has not taken yet.
  mut waiting: mut {string}
  came: Poll.Notifier
  mut over: boolean
  mut writing?: Poll.Task

  --- Draws `line`, after all lines before it. This does not wait. All lines of one step of the program go to the screen together.
  function tell(self, line: string)
    self.waiting[#self.waiting + 1] = line .. "\n"
    self.came:notify_all()
  end

  --- Returns an iterator over the lines of the person. It ends when the screen is gone.
  function lines(self): function(): string?
    return Stream.lines(Stream.from_fd(self.data), 64 << 20):each()
  end

  --- Waits until all lines are on the screen, and closes the connection.
  function close(self)
    self.over = true
    self.came:notify_all()
    local writing = self.writing
    if writing ~= nil then local _, _ = writing:join() end
    local _, _ = sys.close(self.data)
    local _, _ = sys.close(self.ctl)
  end

  --- Writes the lines as they come.
  function follow(self)
    local out = Stream.to_fd(self.data)
    while true do
      while #self.waiting == 0 do
        if self.over then return end
        if self.came:wait() == nil then return end
      end
      local all = table.concat(self.waiting)
      self.waiting = {}
      assert(out:write(all))
    end
  end
end

local record Module
  type Screen = Screen
  --- The folder with the files of the screen.
  AT: string
end
Module.AT = "/dev/draw"

--- Connects to the screen, in a task of [`Poll.run`]. Returns nil and a Failure if there is none.
function Module.open(): (Module.Screen) | (nil, Failure)
  local ctl, none, missing = sys.open(Module.AT .. "/clone", sys.O_RDONLY)
  if ctl == nil then return nil, Failure.of_errno(missing, none) end
  local id, unread, number = sys.read(ctl, 64)
  if id == nil then return nil, Failure.of_errno(number, unread) end
  local data, why, errno = sys.open(Module.AT .. "/" .. String.trim(id) .. "/data", sys.O_RDWR)
  if data == nil then return nil, Failure.of_errno(errno, why) end
  local screen: Screen = { ctl = ctl, data = data, waiting = {}, came = Poll.notifier(), over = false, writing = nil }
  screen.writing = Poll.spawn(function() screen:follow() end)
  return screen
end

return Module
