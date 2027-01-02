--- The columns of the page as directories in /mnt/acme (lib/acme.tl), and what its lists say of the columns and the windows.

local type Directory = require("cosmic.directory")
local Failure = require("cosmic.failure")
local Json = require("cosmic.json")
local Lines = require("lib.lines")
local Parts = require("lib.acme_parts")
local State = require("lib.state")
local sys = require("cosmic.sys")

local class AcmeColumns
  page: Parts.Page

  --- Returns the line of a window in `index`.
  function line(self, window: Parts.Window): string
    local where = ""
    for i, column in ipairs(self.page.columns()) do
      for n, id in ipairs(column.windows) do
        if id == window.id then where = tostring(i) .. Lines.letter(n) end
      end
    end
    return Parts.row({ { "id", window.id }, { "name", window.name }, { "place", where }, { "characters", utf8.len(window.body) or #window.body }, { "changed", window.changed }, { "state", window.state }, { "says", window.says }, { "rendered", window.rendered }, { "runs", window.runs }, { "ran", window.ran }, { "from", window.from }, { "tag", window.tag } })
  end

  --- The windows in their order, a line for each.
  function index(self): string
    local out: mut {string} = {}
    local function add(ids: {string})
      for _, id in ipairs(ids) do
        local window = self.page.window(id)
        if window == nil then continue end
        local line = self:line(window)
        out[#out + 1] = line
      end
    end
    for _, column in ipairs(self.page.columns()) do
      add(column.windows)
    end
    add(self.page.hidden())
    return table.concat(out)
  end

  --- The columns in their order: name, state and windows.
  function lines(self): string
    local out: mut {string} = {}
    for i, column in ipairs(self.page.columns()) do
      local has: mut {string: boolean} = {}
      for _, id in ipairs(column.windows) do
        local window = self.page.window(id)
        if window ~= nil then has[window.state] = true end
      end
      local first = ""
      for n = #State.URGENT, 1, -1 do
        if has[State.URGENT[n]!] == true then first = State.URGENT[n]! end
      end
      out[i] = Parts.row({ { "name", column.name }, { "state", first }, { "windows", Json.array(column.windows) } })
    end
    return table.concat(out)
  end

  --- What the screen shows: how many columns and windows the person wants to see, the first column in view, the first window in view of each such
  --- column, and the active window.
  function view(self): string
    local shown = self.page.show()
    local first = ""
    local tops: mut {string: Json.Value} = {}
    for _, column in ipairs(self.page.columns()) do
      local top = column.top
      if top == nil then continue end
      if first == "" then first = column.name end
      local window = column.windows[top]
      if window ~= nil then tops[column.name] = window end
    end
    return Parts.row({ { "show", { columns = shown.columns, windows = shown.windows } }, { "first", first }, { "top", tops }, { "active", self.page.active() } })
  end

  --- Returns the column with a name or a number.
  function column(self, name: string): Parts.Column?
    local all = self.page.columns()
    local n = math.tointeger(tonumber(name))
    if n ~= nil and all[n] ~= nil then return all[n] end
    for _, one in ipairs(all) do
      if one.name == name or one.id == name then return one end
    end
    return nil
  end

  --- Refuses a name that could not be told from another file or from a number.
  function names(self, name: string): (true) | (nil, Failure)
    if name:find("^%a[%w_.-]*$") == nil or name == "ctl" or name == "index" or name == "layout" then
      return nil, Failure.new(name .. ": the name of a column has letters, digits and `_.-`, begins with a letter, and is not ctl, index or layout")
    end
    return true
  end

  --- `columns` as a directory: `mkdir` makes a column, `mv` gives it another name, and `rmdir` removes it, as `Delcol` does.
  function all(self): Directory.File
    local page = self.page
    return {
      names = function(): {string}
        local names: mut {string} = { "ctl", "index", "layout" }
        for _, column in ipairs(page.columns()) do
          names[#names + 1] = column.name
        end
        return names
      end,
      make = function(name: string): (true) | (nil, Failure)
        local ok, why = self:names(name)
        if ok == nil then return nil, why end
        return page.control(nil, "newcol " .. name)
      end,
      remove = function(name: string): (true) | (nil, Failure)
        local column = self:column(name)
        if column == nil then return nil, Failure.new(name .. ": this is no column") end
        return page.control(column.id, "delcol")
      end,
      move = function(from: string, name: string): (true) | (nil, Failure)
        local old = from:match("^columns/([^/]+)$")
        local column = if old ~= nil then self:column(old) else nil end
        if column == nil then return nil, Failure.new(from .. ": this is no column") end
        local ok, why = self:names(name)
        if ok == nil then return nil, why end
        local other = self:column(name)
        if other ~= nil and other.id ~= column.id then
          return nil, Failure.new(name .. ": there is a column with this name")
        end
        return page.control(column.id, "name " .. name)
      end,
    }
  end

  --- Closes the window `id`, as `del` in its `ctl` does.
  function close(self, id: string): (true) | (nil, Failure)
    if self.page.window(id) == nil then return nil, Failure.system(sys.EPERM, id) end
    return self.page.control(id, "del")
  end

  --- A column as a directory: `mv` puts a window below its others, and `rm -r` closes one.
  function one(self, column: Parts.Column): Directory.File
    return {
      names = function(): {string} return { "new", table.unpack(column.windows) } end,
      remove = function(name: string): (true) | (nil, Failure)
        -- The window can be in another column by now.
        for _, id in ipairs(column.windows) do
          if id == name then return self:close(name) end
        end
        return nil, Failure.system(sys.ENOENT, name)
      end,
      move = function(from: string, name: string): (true) | (nil, Failure)
        local id = from:match("[^/]+$") or ""
        if self.page.window(id) == nil then
          return nil, Failure.new(from .. ": this is no window")
        end
        if name ~= id then
          return nil, Failure.new(name .. ": a window keeps its id. Write name " .. name .. " to its ctl")
        end
        return self.page.control(id, "move " .. column.id .. " " .. tostring(#column.windows + 1))
      end,
    }
  end
end

function AcmeColumns.new(page: Parts.Page): AcmeColumns return { page = page } end

return AcmeColumns
