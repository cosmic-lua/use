--- What /mnt/acme (lib/acme.tl) does with the windows, for the programs that use its files.

local Acme = require("lib.acme")
local Channel = require("cosmic.channel")
local Commands = require("apps.windows.commands")
local Consoles = require("apps.windows.consoles")
local Edit = require("lib.edit")
local Edits = require("apps.windows.edits")
local Failure = require("cosmic.failure")
local Files = require("apps.windows.files")
local Json = require("cosmic.json")
local Layout = require("apps.windows.layout")
local Model = require("apps.windows.model")
local Pictures = require("lib.pictures")
local Start = require("apps.windows.start")
local Texts = require("apps.windows.texts")
local State = require("lib.state")
local String = require("cosmic.string")

local type Part = Model.Part
local parts <const> = Model.parts
local columns <const> = Model.columns
local going <const> = Model.going

local record Serving end

--- Returns what the files of the windows need (lib/acme.tl).
function Serving.acme_page(): Acme.Page
  --- Calls `does` with the window `id`.
  local function with(id: string, does: function(window: Part): (true) | (nil, Failure)): (true) | (nil, Failure)
    local window = parts[id]
    if window == nil or window.windows ~= nil then
      return nil, Failure.new("the window " .. id .. " is closed")
    end
    local ok, why = does(window)
    going.stir()
    if ok == nil then return nil, why end
    return true
  end
  --- Shows a window whose program had not printed anything yet.
  local function comes(window: Part)
    if window.away ~= true or window.quiet == true then Layout.appear(window) end
  end
  return {
    columns = function(): {Acme.Column}
      local out: mut {Acme.Column} = {}
      for i, column in ipairs(columns) do
        local ids: mut {string} = {}
        local top: integer? = nil
        for n, one in ipairs(column.windows or {}) do
          ids[n] = one.id
          if top == nil and going.view:shows(column.id, n) then top = n end
        end
        out[i] = { id = column.id, name = column.name or column.id, windows = ids, top = if going.view:has(i) then top or 1 else nil end }
      end
      return out
    end,
    hidden = function(): {string}
      local out: mut {string} = {}
      for id, one in pairs(parts) do
        if one.waits ~= nil then out[#out + 1] = id end
      end
      table.sort(out)
      return out
    end,
    window = function(id: string): Acme.Window?
      local one = parts[id]
      if one == nil or one.windows ~= nil then return nil end
      local first = one.report
      return { id = id, tag = one.tag, name = Model.name_of(one), body = one.body, changed = one.changed, state = if first ~= nil then first.state else "" end, says = if first ~= nil then State.told(first) else one.status or "" end, ran = one.ran or "", runs = one.running ~= nil, rendered = one.rendered, from = one.asker or "", point = one.console, holds = one.cons ~= nil and one.cons!.hold, field = one.input == true }
    end,
    dot = function(id: string): (Edit.Range) | (nil, Failure)
      -- This asks the host, which knows the selection of this moment.
      local text, why = Files.read(id .. "/sel")
      local window = parts[id]
      if text == nil then return nil, why end
      if window == nil then return nil, Failure.new("the window " .. id .. " is closed") end
      local at = Edits.dot_of(window, "person")
      -- A place that this program showed is not what the person selected.
      return if text == "" then { from = at.from, past = at.from } else at end
    end,
    make = function(column?: string): string
      local window = Layout.new_window(parts[column or ""] or Layout.active_column(), " | ")
      going.stir()
      return window.id
    end,
    control = function(id: string?, line: string, moves?: boolean): (true) | (nil, Failure)
      local part: Part? = if id ~= nil then parts[id] else nil end
      if id ~= nil and part == nil then
        return nil, Failure.new("the window " .. id .. " is closed")
      end
      if part ~= nil and part.windows == nil and Files.opens(line) and (part.away ~= true or part.quiet == true) then
        Layout.appear(part)
      end
      -- The view stays where it is, also if a column or a window comes or moves.
      local view = going.view
      local first, tops, before, acts = view.first, view.tops, going.recently, going.acts
      local ok, why = Commands.control(part, line, "program")
      if moves == true then
        going.stir()
        if ok == nil then return nil, why end
        return true
      end
      local moved = view.first ~= first and parts[first] ~= nil
      if moved then view.first = first end
      for its, top in pairs(tops) do
        if view.tops[its] ~= nil and view.tops[its] ~= top and parts[top] ~= nil and Layout.column_of(parts[top]!).id == its then
          view.tops[its], moved = top, true
        end
      end
      if moved then
        going.shows(nil, true)
        -- While the view was elsewhere, a window there can have become the active one. The person can also have chosen one meanwhile.
        if going.recently ~= before and going.acts == acts and Files.in_view(parts[before]) then
          going.chooses(parts[before]!)
          Files.names(parts[before]!)
        end
      end
      going.stir()
      if ok == nil then return nil, why end
      return true
    end,
    tag = function(id: string, tag: string): (true) | (nil, Failure)
      return with(id, function(_: Part): (true) | (nil, Failure)
        return Files.write(id .. "/tag", tag, false)
      end)
    end,
    replace = function(id: string, from: integer, past: integer, text: string, moves?: function(place: integer): integer): (true) | (nil, Failure)
      return with(id, function(window: Part): (true) | (nil, Failure)
        local cons = window.cons
        local point, ends: integer?, mut {integer} = nil, {}
        if moves ~= nil and window.console ~= nil and cons ~= nil then
          point = moves(window.console!)
          for i, one in ipairs(cons.sent) do
            ends[i] = moves(one.at)
          end
        end
        -- A running program that draws its own window needs no `Undo`.
        local own = Model.prints(window) and window.running ~= nil and window.console == nil
        local ok, why = Files.write(id .. "/body", window.body:sub(1, from - 1) .. text .. window.body:sub(past), false, own)
        if ok == nil then return nil, why end
        if point == nil or cons == nil then return true end
        local same = point == window.console
        window.console = point
        for i, one in ipairs(cons.sent) do
          same = same and one.at == ends[i]
          one.at = ends[i]!
        end
        -- `Undo` would lose the output point within a step that has changes on both sides of it.
        if not same then
          window.steps, window.undone = nil, nil
          Texts.stated(window)
        end
        return true
      end)
    end,
    append = function(id: string, text: string): (true) | (nil, Failure)
      return with(id, function(window: Part): (true) | (nil, Failure)
        if window.input == true then
          if String.trim(text) ~= "" then
            Edits.console_gives(window, (text:gsub("\n+$", "")), nil, false)
          end
          return true
        end
        if window.cons ~= nil then
          comes(window)
          Consoles.sends(window, text)
          return true
        end
        return Files.write(id .. "/body", window.body .. text, false)
      end)
    end,
    early = function(id: string, text: string): boolean
      local window = parts[id]
      if window == nil or (window.cons ~= nil and window.input ~= true) then return false end
      local said = text:gsub("\n+$", "")
      if String.trim(said) == "" or (window.running == nil and window.input ~= true) then
        return true
      end
      if window.input == true then
        Edits.console_gives(window, said, nil, false)
      else
        local early = window.early or {}
        early[#early + 1] = said
        window.early = early
      end
      return true
    end,
    print = function(id: string, text: string): (true) | (nil, Failure)
      return with(id, function(window: Part): (true) | (nil, Failure)
        comes(window)
        Consoles.add_output(window, text)
        going.leads(window)
        return true
      end)
    end,
    take = function(id: string, count: integer): (string, boolean) | (nil, Failure)
      -- After a new start of the program, the texts are for that one.
      local first = if parts[id] ~= nil then parts[id]!.cons else nil end
      while true do
        local window = parts[id]
        local cons = if window ~= nil then window.cons else nil end
        if window == nil or cons == nil or cons ~= first then
          return nil, Failure.new("the window " .. id .. " is closed, or its program has ended")
        end
        if cons.field then
          local text, ends = cons:next(count)
          if text ~= nil then return text, ends end
          local ok, why = cons.news:wait()
          if ok == nil then return nil, why end
          continue
        end
        local point = assert(window.console)
        local taken = cons:take(point, count, function(from: integer, last: integer): string
          return window.body:sub(from, last)
        end)
        if taken ~= nil then
          window.console, going.unkept = point + taken.bytes, true
          if taken.bytes > 0 then
            return window.body:sub(point + 1, point + taken.bytes), taken.ends
          end
          -- The person removed the text before the program read it.
          continue
        end
        local ok, why = cons.news:wait()
        if ok == nil then return nil, why end
      end
    end,
    reads = function(id: string): (function()) | (nil, Failure)
      local window = parts[id]
      if window == nil then return nil, Failure.new("the window " .. id .. " is closed") end
      local cons = Consoles.of(window)
      cons.readers = cons.readers + 1
      comes(window)
      going.stir()
      return function()
        cons.readers = cons.readers - 1
        Consoles.rests(window, cons)
        going.stir()
      end
    end,
    hears = function(id: string): boolean
      local window = parts[id]
      return window ~= nil and (window.console ~= nil or window.input == true)
    end,
    hold = function(id: string, holds: boolean): (true) | (nil, Failure)
      return with(id, function(window: Part): (true) | (nil, Failure)
        if window.cons == nil and not holds then return true end
        local cons = Consoles.of(window)
        cons.hold = holds
        Texts.stated(window)
        Model.offer(window)
        Consoles.rests(window, cons)
        return true
      end)
    end,
    field = function(id: string, field: boolean): (true) | (nil, Failure)
      return with(id, function(window: Part): (true) | (nil, Failure)
        if (window.input == true) == field then return true end
        if field then
          local _ = Consoles.field(window)
          window.input = true
        else
          -- A read that waits for a text ends.
          if window.cons ~= nil then window.cons!:close() end
          window.input, window.cons, window.console = nil, nil, nil
        end
        Texts.stated(window)
        Model.offer(window)
        return true
      end)
    end,
    point = function(id: string, bytes: integer): (true) | (nil, Failure)
      return with(id, function(window: Part): (true) | (nil, Failure)
        if window.cons == nil and window.running == nil then
          return nil, Failure.new("this window has no output point: no program reads its cons")
        end
        if window.input == true then
          return nil, Failure.new("a window has no output point after fieldon: its program shows the texts itself")
        end
        local cons = Consoles.of(window)
        window.console = bytes
        -- What is before the point is no text for the program any more.
        while #cons.sent > 0 and cons.sent[1]!.at <= bytes do table.remove(cons.sent, 1) end
        return true
      end)
    end,
    errors = function(id: string, text: string)
      local _, _ = with(id, function(window: Part): (true) | (nil, Failure)
        Start.trouble(window, text)
        return true
      end)
    end,
    status = function(id: string, text: string): (true) | (nil, Failure)
      return with(id, function(window: Part): (true) | (nil, Failure)
        local report = State.read(text, window.report)
        if report ~= nil then
          going.reported(window, report)
          return true
        end
        return Files.write(id .. "/status", text, false)
      end)
    end,
    values = function(id: string): (string) | (nil, Failure) return Files.read(id .. "/values") end,
    picture = function(id: string): (string) | (nil, Failure)
      return Pictures.take(Model.asks, id)
    end,
    follow = function(id: string): Acme.Events
      local queue: Channel.Queue<string> = Channel.new({ capacity = 1024, overflow = "close" })
      local window = parts[id]
      if window == nil then
        queue:close()
      else
        window.followers[#window.followers + 1] = queue
        for _, event in ipairs(window.waiting or {}) do
          local _, _ = queue:try_send(event)
        end
        window.waiting = nil
      end
      return { queue = queue, close = function()
        queue:close()
        if window == nil then return end
        for i, one in ipairs(window.followers) do
          if one == queue then
            table.remove(window.followers, i)
            window.deaf = math.min(window.deaf or 0, #window.followers)
            break
          end
        end
      end }
    end,
    start = function(line: string, from?: string, column?: string, binds?: string): (string) | (nil, Failure)
      local part = if from ~= nil then parts[from] else Layout.active_column() end
      if part == nil then return nil, Failure.new("from: there is no window " .. from!) end
      going.begun, going.binds = "", binds
      local ok, why = Commands.control(part, if column ~= nil then "start-in " .. column .. " " .. line else "start " .. line end, "program")
      going.binds = nil
      going.stir()
      if ok == nil then return nil, why end
      return going.begun
    end,
    act = function(id: string?, line: string): (true) | (nil, Failure)
      local part: Part? = if id ~= nil then parts[id] else nil end
      if id ~= nil and part == nil then
        return nil, Failure.new("the window " .. id .. " is closed")
      end
      if part ~= nil and part.windows == nil and Files.opens(line) then Layout.appear(part) end
      local ok, why = Commands.control(part, line, "person")
      going.stir()
      if ok == nil then return nil, why end
      return true
    end,
    get = function(path: string): (string) | (nil, Failure) return Files.read(path) end,
    set = function(path: string, text: string): (true) | (nil, Failure)
      local ok, why = Files.write(path, text, false)
      going.stir()
      if ok == nil then return nil, why end
      return true
    end,
    returns = function(id: string, event: {string: Json.Value}): (true) | (nil, Failure)
      local kind, text = Json.string_of(event["kind"]) or "", Json.string_of(event["text"]) or ""
      -- The other events tell what has happened already.
      if kind ~= "press" and kind ~= "line" then return true end
      return with(id, function(window: Part): (true) | (nil, Failure)
        going.returns = true
        local ok, why = Commands.control(window, (if kind == "press" then "press " else "run " end) .. text, "program")
        going.returns = false
        if ok == nil then return nil, why end
        return true
      end)
    end,
    show = function(): Acme.Shown
      return { columns = going.view.count, windows = going.view.rows }
    end,
    active = function(): string
      return if parts[going.recently] ~= nil then going.recently else "" end
    end,
  }
end

return Serving
