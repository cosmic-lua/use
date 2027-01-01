--- The marks on all texts, as a program that follows them has read them last. It looks for those of one text without a wait.

local Clock = require("cosmic.clock")
local type Failure = require("cosmic.failure")
local Json = require("cosmic.json")
local Pins = require("lib.pins")

--- The marks on a text that has none. It is always the same list, so that a reader sees that nothing changed.
local NONE <const>: {Pins.Mark} = {}

--- The marks as a program read them last. One that was closed or deleted since is here with the state `closed`.
local class Store
  all: mut {string: Pins.Mark}
  --- The marks on each path. A change puts a new list there.
  paths: mut {string: {Pins.Mark}}
  --- The number of the last read of each mark, and of all reads. Two tasks can read one mark, and the answers can come in another order.
  asked: mut {string: integer}
  mut count: integer
  --- Called after each change, with the path of the text.
  told: function(path: string)

  --- Returns the marks on the text `path`.
  function on(self, path: string): {Pins.Mark}
    return self.paths[path] or NONE
  end

  --- Returns the mark `id` if it is open.
  function open(self, id: string): Pins.Mark?
    local its = self.all[id]
    return if its ~= nil and its.state == "open" then its else nil end
  end

  --- Stores `mark` in the place of the one before it. Returns whether that is a change.
  function put(self, mark: Pins.Mark): boolean
    local was = self.all[mark.id]
    if was ~= nil and Json.encode_any(was) == Json.encode_any(mark) then return false end
    local out: mut {Pins.Mark} = {}
    local known = false
    for i, one in ipairs(self:on(mark.path)) do
      known = known or one.id == mark.id
      out[i] = if one.id == mark.id then mark else one end
    end
    if not known then out[#out + 1] = mark end
    self.all[mark.id], self.paths[mark.path] = mark, out
    return true
  end

  --- Stores that the mark `id` is closed or deleted.
  function gone(self, id: string)
    -- An answer that is on its way is older than this.
    self.count = self.count + 1
    self.asked[id] = self.count
    local its = self:open(id)
    if its == nil then return end
    local _ = self:put({ id = id, path = its.path, state = "closed", at = its.at, by = its.by, on = its.on, shapes = its.shapes, said = its.said })
    self.told(its.path)
  end

  --- Reads the mark `id` again.
  function look(self, id: string): (true) | (nil, Failure)
    self.count = self.count + 1
    local number = self.count
    local mark, why = Pins.one(id)
    if mark == nil then return nil, why end
    if (self.asked[id] or 0) > number then return true end
    self.asked[id] = number
    -- The event of a change that this program made tells nothing new.
    if self:put(mark) then self.told(mark.path) end
    return true
  end

  --- Follows the marks until this task is cancelled.
  function follow(self)
    Pins.follow(function(id?: string, op?: string)
      if id ~= nil then
        if op == "del" then self:gone(id) else local _, _ = self:look(id) end
        return
      end
      self.count = self.count + 1
      local number = self.count
      local all = Pins.all("open")
      while all == nil do
        if Clock.sleep(Clock.seconds(1)) == nil then return end
        all = Pins.all("open")
      end
      --- Returns whether a later read of the mark has come already.
      local function newer(its: string): boolean return (self.asked[its] or 0) > number end
      local there, paths: mut {string: boolean}, mut {string: boolean} = {}, {}
      for _, mark in ipairs(all) do
        there[mark.id] = true
        if newer(mark.id) then continue end
        -- Also without a change: a window can have closed while the service was away.
        local _ = self:put(mark)
        paths[mark.path] = true
      end
      for path in pairs(paths) do
        self.told(path)
      end
      local lost: mut {string} = {}
      for had in pairs(self.all) do
        if there[had] == nil and not newer(had) then lost[#lost + 1] = had end
      end
      for _, had in ipairs(lost) do
        self:gone(had)
      end
    end)
  end
end

local record Module
  type Store = Store
  --- Returns an empty store. `told` gets the path of each text whose marks change.
  new: function(told: function(path: string)): Store
end

function Module.new(told: function(path: string)): Store
  return { all = {}, paths = {}, asked = {}, count = 0, told = told }
end

return Module
