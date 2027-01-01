--- The files of the windows: those that the host reads and writes, and /mnt/acme (lib/acme.tl).

local Acme = require("lib.acme")
local Channel = require("cosmic.channel")
local Clock = require("cosmic.clock")
local Codec = require("cosmic.codec")
local Commands = require("apps.windows.commands")
local Edit = require("lib.edit")
local Edits = require("apps.windows.edits")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Layout = require("apps.windows.layout")
local Lines = require("lib.lines")
local Model = require("apps.windows.model")
local Own = require("lib.own")
local Settings = require("lib.settings")
local Shown = require("lib.shown")
local Snarf = require("lib.snarf")
local Start = require("apps.windows.start")
local State = require("lib.state")
local String = require("cosmic.string")
local Time = require("cosmic.time")
local Updates = require("lib.updates")

local type Part = Model.Part
local parts <const> = Model.parts
local columns <const> = Model.columns
local going <const> = Model.going
local MOST <const> = Model.MOST
local WORDS <const> = Model.WORDS
local sizes <const> = Layout.sizes

--- What reads and writes them.
local record Files
end

--- A part and its share in a layout.
local record Row
  --- Nil for a column that is gone.
  part?: Part
  --- The name of a column that is gone.
  name?: string
  --- Whether the page showed the column.
  seen?: boolean
  --- The number of windows that a column shows, if it has one of its own.
  rows?: integer
  size: number
  windows: {Row}
end

--- Arranges the columns and windows according to `text`, a layout that a program read before:
--- - A window that is gone is left out. A column that is gone comes back if one of its windows is still there.
--- - A window that came since then stays in its column. If that is not a column of the layout, the window moves to the last one, and its column closes.
function Files.lay(text: string): (true) | (nil, Failure)
  local rows, why = Json.decode_array(text)
  if rows == nil then return nil, why end
  local seen: mut {string: boolean} = {}
  --- Returns the part of a row and its share. The part is `false` if it is gone.
  local function read(row: Json.Value, column: boolean): (Part | false, number) | (nil, Failure)
    local one = Json.object_of(row) or {}
    local id, size = Json.string_of(one["id"]) or "", Json.number_of(one["size"]) or 0
    local part = parts[id]
    local gone = part == nil or part.waits ~= nil
    if (not gone and (part!.windows ~= nil) ~= column) or seen[id] == true or not (size > 0) then
      return nil, Failure.new("layout: " .. id .. " occurs twice, has no size, or is no " .. (if column then "column" else "window" end))
    end
    seen[id] = true
    if gone then return false, size end
    return part!, size
  end
  local all: mut {Row} = {}
  for _, row in ipairs(rows) do
    local column, size = read(row, true)
    if column == nil then return nil, size end
    local windows: mut {Row} = {}
    local its = Json.object_of(row) or {}
    for _, one in ipairs(Json.array_of(its["windows"]) or {}) do
      local window, share = read(one, false)
      if window == nil then return nil, share end
      if window ~= false then
        windows[#windows + 1] = { part = window, size = share, windows = {}, seen = (Json.object_of(one) or {})["seen"] == true }
      end
    end
    if column ~= false then
      all[#all + 1] = { part = column, size = size, windows = windows, seen = its["seen"] == true, rows = Json.integer_of(its["rows"]) }
    elseif #windows > 0 then
      all[#all + 1] = { name = Json.string_of(its["name"]), size = size, windows = windows, seen = its["seen"] == true, rows = Json.integer_of(its["rows"]) }
    end
  end
  --- The windows that the layout does not name, and their columns.
  local others: mut {{Part}} = {}
  for _, column in ipairs(columns) do
    for _, window in ipairs(column.windows or {}) do
      if seen[window.id] ~= true then others[#others + 1] = { window, column } end
    end
  end
  if #all == 0 then
    return nil, Failure.new("layout: none of its columns and windows is on the page now")
  end
  local before = { table.unpack(columns) }
  local back: mut {Part} = {}
  local first, widths: string, mut {number} = "", {}
  local tops: mut {string: string} = {}
  local rows_of: mut {string: integer} = {}
  while #columns > 0 do table.remove(columns) end
  for _, one in ipairs(all) do
    local column = one.part
    if column == nil then
      column = Layout.new_column(true)
      -- Another column can have the name by now.
      if one.name ~= nil and going.column(one.name!) == nil then column.name = one.name end
      back[#back + 1] = column
    end
    columns[#columns + 1] = column
    if one.rows ~= nil then rows_of[column.id] = one.rows! end
    if one.seen == true then
      widths[#widths + 1] = one.size
      if #widths == 1 then first = column.id end
    end
    local windows = assert(column.windows)
    while #windows > 0 do table.remove(windows) end
    local had, has = 0.0, 0.0
    for _, each in ipairs(one.windows) do
      had, has = had + assert(each.part).size, has + each.size
    end
    for _, each in ipairs(one.windows) do
      local window = assert(each.part)
      if math.abs((window.size / had) - (each.size / has)) > 0.001 then
        going.view.given[column.id] = nil
      end
      if each.seen == true and tops[column.id] == nil then tops[column.id] = window.id end
      window.size = each.size
      windows[#windows + 1] = window
    end
  end
  for _, one in ipairs(others) do
    Layout.put_in(if seen[one[2]!.id] == true then one[2]! else assert(columns[#columns]) end, one[1]!)
  end
  for _, column in ipairs(before) do
    if seen[column.id] ~= true then
      parts[column.id] = nil
      for _, one in pairs(parts) do
        if one.waits == column.id then one.waits = columns[#columns]!.id end
      end
    end
  end
  going.view.own = rows_of
  going.follow()
  going.view:take(first, widths)
  for column, id in pairs(tops) do
    going.view.tops[column] = id
  end
  Layout.laid()
  for _, column in ipairs(back) do
    Layout.told(column)
  end
  return true
end

--- Resolves the path of a file of the page (false), a column or a window.
local function find(path: string): (Part | false, string) | (nil, Failure)
  local id, file = path:match("^(%w+)/(%a+)$")
  if id == "page" and file ~= nil then return false, file end
  local part = if id ~= nil then parts[id] else nil end
  if part == nil or file == nil then return nil, Failure.new(path .. ": there is no such file") end
  return part, file
end

--- Returns a picture of a window or of the page as it is on the screen now, as a PNG.
local function picture(id: string, window?: Part): (string) | (nil, Failure)
  if window ~= nil and window.waits ~= nil then
    return nil, Failure.new("the window " .. id .. " is hidden. Write `show` to its ctl first")
  end
  going.pictures[id] = nil
  Model.tell({ kind = "shot", id = if window ~= nil then id else nil end })
  -- The first picture takes longer, because the page reads its fonts.
  for _ = 1, 1000 do
    if going.pictures[id] ~= nil or Clock.sleep(Clock.ms(10)) == nil then break end
  end
  local answer = going.pictures[id]
  going.pictures[id] = nil
  if answer == nil then return nil, Failure.new("no page that can make a picture is open") end
  local what, wrong = Json.decode_object(answer)
  if what == nil then return nil, wrong end
  local data = Json.string_of(what["data"])
  if data == nil then
    return nil, Failure.new("the page cannot make the picture: " .. (Json.string_of(what["fault"]) or ""))
  end
  return Codec.unbase64(data)
end

local function read(path: string): (string) | (nil, Failure)
  local part, file = find(path)
  if part == nil then return nil, file end
  if file == "picture" and (part == false or part.windows == nil) then
    return picture(if part == false then "page" else part.id end, if part == false then nil else part end)
  end
  if part == false then
    if file == "tag" then
      return Model.page_tag
    elseif file == "layout" then
      return assert(Json.encode_any(going.layout())) .. "\n"
    elseif file == "status" then
      return going.status
    elseif file == "info" then
      going.info = nil
      Model.tell({ kind = "info" })
      for _ = 1, 300 do
        if going.info ~= nil or Clock.sleep(Clock.ms(10)) == nil then break end
      end
      local info = going.info
      if info == nil then return nil, Failure.new("the host does not say how it is") end
      return info .. "\n"
    end
  elseif part.windows == nil and file == "sel" then
    -- The host does not know a hidden window.
    if part.waits ~= nil then return "" end
    part.choosing = true
    Model.tell({ kind = "sel", id = part.id })
    for _ = 1, 300 do
      if part.choosing ~= true or Clock.sleep(Clock.ms(10)) == nil then break end
    end
    if part.choosing == true then
      return nil, Failure.new(path .. ": the host does not say what is selected")
    end
    -- A place that this program shows, such as that of a link, is not what the person selected.
    local its = part.selected
    return if its == nil or its["jumped"] == true or String.trim(Json.string_of(its["text"]) or "") == "" then "" else Edits.quoted_of(part, its) end
  elseif part.windows == nil and file == "values" then
    -- Wait until a view has read the whole text, then return the values of the forms.
    for _ = 1, 400 do
      if part.awaits ~= true or Clock.sleep(Clock.ms(5)) == nil then break end
    end
    part.awaits = false
    return assert(Json.encode(Commands.values_in(part) or {})) .. "\n"
  end
  return nil, Failure.new(path .. ": cannot be read")
end

--- Whether a window is on the page and in view.
local function in_view(window: Part?): boolean
  if window == nil or window.windows ~= nil or window.waits ~= nil then return false end
  local column = Layout.column_of(window)
  return going.view:has(Layout.index_of_part(columns, column)) and going.view:shows(column.id, Layout.index_of_part(column.windows or {}, window))
end

--- Tells the page that `window` is the active one.
local function names(window: Part)
  going.named = window.id
  Model.tell({ kind = "active", id = window.id })
end

--- The commands of a host after which the active window stays the same, or this program names it. If one fails because something else has changed the
--- layout since, the person gets no error: the host has the new layout.
local QUIET <const>: {string: boolean} = { move = true, drop = true, divide = true, first = true, dot = true, next = true, previous = true, leaves = true }

--- Writes `data` to a path. `person` is true if the page made the change and already shows it. `on` is then the number of the last update of the body
--- that the page had. `own` says that the program of the window draws it, so the person cannot undo that.
function Files.write(path: string, data: string, person: boolean, own?: boolean, on?: integer, lines?: integer, cursor?: integer): (true) | (nil, Failure)
  if person and path == "page/again" then
    -- The page has loaded again and needs the whole state. This program continues from its state in the last page (worker.js).
    -- If this program has changed, the page loads again and starts the new one.
    if Own.source("windows") ~= going.source then
      going.keep()
      Model.tell({ kind = "restart" })
      return true
    end
    local _ = going.dress(Own.text("theme.tl"))
    going.strip()
    going.signed = ""
    Layout.laid(nil, true)
    going.completing = nil
    if going.picking ~= nil then
      local _, _ = going.pick(parts[going.picking!.id], "gone")
    end
    for _, part in pairs(parts) do
      if part.waits ~= nil then continue end
      -- The search is off in a new page.
      part.finds, part.line = nil, nil
      Layout.told(part)
      if part.windows == nil then Model.told_status(part) end
    end
    Model.changed({ kind = "tag", id = "page", text = Model.page_tag })
    Model.worded("page", Model.page_tag)
    Model.tell({ kind = "status", id = "page", html = Shown.line(going.passing or going.status) })
    going.keys()
    -- The new page does not know which window was the active one. On a phone, only that one is in view.
    if in_view(parts[going.recently]) then names(parts[going.recently]!) end
    Model.tell({ kind = "ready" })
    return true
  end
  if person and path == "page/room" then
    local said, why = Json.decode_object(data)
    if said == nil then return nil, why end
    sizes.page = Json.number_of(said["width"]) or 0
    local least = Json.number_of(said["least"])
    if least ~= nil then
      local view = going.view
      local single = said["single"] == true
      if view.width ~= sizes.page or view.least ~= least or view.single ~= single then
        local was = Json.encode_any(going.layout())
        local last = parts[going.recently]
        local mine = if last ~= nil and last.windows == nil and last.waits == nil then Layout.index_of_part(columns, Layout.column_of(last)) else 0 end
        local seen = view:has(mine)
        view.width, view.least, view.single = sizes.page, least, single
        view:settle()
        for _, column in ipairs(columns) do
          local _ = view:reveal(column.id, going.recently)
        end
        -- The column of the person stays in view when the page gets narrow.
        if seen and not view:has(mine) then view.first = view.columns[mine - view:fits() + 1]! end
        if Json.encode_any(going.layout()) ~= was then going.shows() end
      end
    end
    Shown.zoned = Shown.zoned or said["zone"] ~= nil
    local zone, _ = Time.zone(Json.string_of(said["zone"]) or Shown.zone.name)
    if zone ~= nil and zone.name ~= Shown.zone.name then
      Shown.zone = zone
      for _, one in pairs(parts) do
        if #(one.times or {}) > 0 or #(one.blocks or {}) > 0 then Model.drawn(one) end
        if #(one.said or {}) > 0 then going.drawn(one) end
      end
    end
    for _, row in ipairs(Json.array_of(said["parts"]) or {}) do
      local one = Json.object_of(row) or {}
      local id, height = Json.string_of(one["id"]) or "", Json.number_of(one["height"])
      if height ~= nil then
        -- A page that is very low has no room for a column.
        if height > 0 then sizes.columns[id] = height end
      else
        sizes.windows[id] = { tag = Json.number_of(one["tag"]) or MOST.tag, text = Json.number_of(one["text"]) or 0, high = Json.number_of(one["high"]), most = Json.number_of(one["most"]) }
      end
    end
    return true
  end
  local pictured = if person then path:match("^(%w+)/picture$") else nil end
  if pictured ~= nil then
    going.pictures[pictured] = data
    return true
  end
  if person and path == "page/info" then
    going.info = data
    return true
  end
  if person and path == "page/snarf" then
    if going.snarf ~= nil then going.snarf!.answers(data) end
    return true
  end
  if person and path == "page/copied" then return Snarf.copied(data) end
  -- The answer to `sel`. It is no act of the person, so the active window stays the same.
  local chosen = if person then parts[path:match("^(%w+)/sel$") or ""] else nil end
  if chosen ~= nil then
    going.shown = on
    return going.selects(chosen, data)
  end
  Model.by_person = person
  if path == "page/drop" then return Start.dropped(data) end
  if person and path == "page/came" then return going.came(data) end
  --- The first byte and the length of new text in a body that someone other than the person changed.
  local new_at, new_bytes = 0, 0
  local part, file = find(path)
  if part == nil then return nil, file end
  if part ~= false and file ~= "status" and file ~= "marks" and (file ~= "ctl" or going.opens(data)) and (part.away ~= true or part.quiet == true) then
    Layout.appear(part)
    if own == true then going.leads(part) end
  end
  -- `where` also comes when a text scrolls by itself, and the person can move a window while they are in another one.
  if person and part ~= false and file ~= "where" and (file ~= "ctl" or QUIET[data:match("^%l*") or ""] == nil) then
    if part.windows ~= nil then Layout.active = part.id else going.chooses(part) end
  end
  -- A host asks for a picture by itself. The cursor that leaves a tag is an act of the person.
  local act = data:match("^%l*") or ""
  if person and file ~= "where" and (file ~= "ctl" or act == "leaves" or (act ~= "picture" and QUIET[act] == nil)) then
    going.acts = going.acts + 1
  end
  if file == "ctl" then
    going.shown = on
    for line in String.lines(data) do
      local ok, why = Commands.control(if part == false then nil else part end, line)
      if ok == nil then
        if person and QUIET[line:match("^%l*") or ""] == nil then
          Start.trouble(if part == false then Layout.in_view(#columns) else part end, tostring(why))
        end
        return nil, why
      end
    end
    return true
  elseif file == "status" then
    if part == false and person then
      going.notice(data)
      return true
    end
    if part == false then
      going.status, going.passing, going.noticed = data, nil, going.noticed + 1
    else
      part.status = data
    end
    if part == false and going.completing ~= nil and going.completing!.id == "page" then
      return true
    end
    if part == false then
      Model.tell({ kind = "status", id = "page", html = Shown.line(data) })
    else
      Model.told_status(part)
      going.log(part, "state")
      Start.happened(part, { kind = "status", text = data })
    end
    return true
  elseif file == "tag" then
    local tag = data:gsub("\n.*$", "")
    if part == false then
      Model.page_tag = tag
    else
      -- The line from before the change can return.
      local _ = going.typing(part)
      -- A program can change the name of a window that shows no file, such as `+echo`, to that of a file.
      if not person and part.windows == nil and Model.prints(part) and Fs.basename(part.holds or "+"):sub(1, 1) == "+" then
        part.holds = Model.name_of(part)
      end
      local before = Model.name_of(part)
      part.tag = tag
      -- The new name of a window names its folder. The program of a console says which one it has.
      if part.windows == nil and part.console == nil and Model.name_of(part) ~= before then
        part.folder = nil
      end
    end
    local its = if part == false then "page" else part.id end
    if going.completing ~= nil and going.completing!.id == its and not going.completing!.body and going.completing!.tag ~= tag then
      going.completed()
    end
    local mine = if part == false then nil else part end
    if person then
      going.typed(mine)
      going.picks(mine)
    else
      local line = Model.right_of(tag)
      going.typing(mine):put(String.trim(line))
    end
  elseif part == false then
    if file == "layout" then
      return Files.lay(data)
    end
    return nil, Failure.new(path .. ": cannot be written")
  elseif part.windows == nil and file == "where" and person then
    part.where = data
    going.unkept = true
    return true
  elseif part.windows == nil and file == "draft" and person then
    part.draft = data
    going.unkept = true
    return true
  elseif part.windows == nil and file == "marks" then
    part.marks = data
    going.remarked(part)
    return true
  elseif part.windows == nil and file == "body" then
    if String.as_utf8(data) ~= data then
      return nil, Failure.new(path .. ": the text is not valid UTF-8")
    end
    local body = data
    if person then
      part.updates = part.updates or Updates.new()
      body = part.updates!:typed(data, part.body, on)
    end
    part.old = nil
    if part.body == body then return true end
    part.tinted = nil
    -- A program that draws its own window does not need this.
    local its = Updates.difference(part.body, body)
    local at, now = its.at, its.now
    if own == true then
      part.steps, part.undone = nil, nil
    else
      Model.remember(part, body, person)
    end
    if person and part.console ~= nil then
      Edits.console_typed(part, body, lines)
      if going.completing ~= nil and going.completing!.id == part.id and going.completing!.body then
        going.completed()
      end
    else
      Model.console_moved(part, body)
      part.body = body
    end
    if person and part.sheet ~= nil then part.sheet!:follow(body) end
    if person then going.remarked(part) end
    if person and part.sections ~= nil then
      Model.outline_of(part)
      if cursor ~= nil then
        local bytes, more = Lines.byte(data, cursor), Updates.difference(data, body)
        bytes = if more.at <= bytes then bytes + #more.now - #more.was else bytes end
        Model.outline_open(part, bytes)
        -- A change at the start of the line below a closed section can add or remove a line break in it.
        Model.outline_open(part, bytes - 1)
      end
    end
    part.old = nil
    if not person and own ~= true and data ~= "" then new_at, new_bytes = at, #now end
    if not Model.prints(part) then
      part.changed = true
    end
    Model.offer(part)
  else
    return nil, Failure.new(path .. ": cannot be written")
  end
  going.unkept = true
  if not person then
    if part ~= false and file == "body" then
      Model.sent_body(part)
      Model.drawn(part)
    else
      Model.tell({ kind = "tag", id = if part == false then "page" else part.id end, text = data })
    end
  end
  if file == "tag" then
    Model.worded(if part == false then "page" else part.id end, if part == false then Model.page_tag else part.tag end, if part ~= false and part.windows == nil then part else nil end)
  end
  if part ~= false and (person or file == "tag") then Model.colored(part) end
  if part ~= false and new_at > 0 then Start.light(part, new_at, new_bytes) end
  if part ~= false and part.windows == nil and (person or own ~= true) then
    Start.happened(part, { kind = file, typed = person })
  end
  return true
end

going.writes = function(path: string, data: string): (true) | (nil, Failure)
  return Files.write(path, data, false)
end

--- Decodes the call in a line. Returns an empty table if there is none.
function Files.called(line: string): {string: Json.Value}
  local call, _ = Json.decode_object(line)
  return call or {}
end

--- Returns what the files of the windows need (lib/acme.tl).
function Files.acme_page(): Acme.Page
  --- Calls `does` with the window `id`.
  local function with(id: string, does: function(window: Part): (true) | (nil, Failure)): (true) | (nil, Failure)
    local window = parts[id]
    if window == nil or window.windows ~= nil then
      return nil, Failure.new("the window " .. id .. " is closed")
    end
    Model.by_person = false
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
      local text, why = read(id .. "/sel")
      local window = parts[id]
      if text == nil then return nil, why end
      if window == nil then return nil, Failure.new("the window " .. id .. " is closed") end
      Model.by_person = true
      local at = Edits.dot_of(window)
      Model.by_person = false
      -- A place that this program showed is not what the person selected.
      return if text == "" then { from = at.from, past = at.from } else at end
    end,
    make = function(column?: string): string
      local window = Layout.new_window(parts[column or ""] or Layout.active_column(), " | ")
      going.stir()
      return window.id
    end,
    control = function(id: string?, line: string): (true) | (nil, Failure)
      Model.by_person = false
      local part: Part? = if id ~= nil then parts[id] else nil end
      if id ~= nil and part == nil then
        return nil, Failure.new("the window " .. id .. " is closed")
      end
      if part ~= nil and part.windows == nil and going.opens(line) and (part.away ~= true or part.quiet == true) then
        Layout.appear(part)
      end
      -- The view stays where it is, also if a column or a window comes or moves.
      local view = going.view
      local first, tops, before, acts = view.first, view.tops, going.recently, going.acts
      local ok, why = Commands.control(part, line)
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
        if going.recently ~= before and going.acts == acts and in_view(parts[before]) then
          going.chooses(parts[before]!)
          names(parts[before]!)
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
    short = function(path: string): string
      local name = Start.short(Model.place(path))
      -- A word of the tags is no name.
      return if WORDS[name] == true then "~/" .. name else name end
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
          Model.stated(window)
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
          Model.console_sends(window, text)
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
        Model.add_output(window, text)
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
      local cons = Model.console_of(window)
      cons.readers = cons.readers + 1
      comes(window)
      going.stir()
      return function()
        cons.readers = cons.readers - 1
        Model.console_rests(window, cons)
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
        local cons = Model.console_of(window)
        cons.hold = holds
        Model.stated(window)
        Model.offer(window)
        Model.console_rests(window, cons)
        return true
      end)
    end,
    field = function(id: string, field: boolean): (true) | (nil, Failure)
      return with(id, function(window: Part): (true) | (nil, Failure)
        if (window.input == true) == field then return true end
        if field then
          local _ = Model.console_field(window)
          window.input = true
        else
          -- A read that waits for a text ends.
          if window.cons ~= nil then window.cons!:close() end
          window.input, window.cons, window.console = nil, nil, nil
        end
        Model.stated(window)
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
        local cons = Model.console_of(window)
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
    values = function(id: string): (string) | (nil, Failure) return read(id .. "/values") end,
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
    start = function(line: string, from?: string, column?: string): (string) | (nil, Failure)
      Model.by_person = false
      local part = if from ~= nil then parts[from] else Layout.active_column() end
      if part == nil then return nil, Failure.new("from: there is no window " .. from!) end
      going.begun = ""
      local ok, why = Commands.control(part, if column ~= nil then "start-in " .. column .. " " .. line else "start " .. line end)
      going.stir()
      if ok == nil then return nil, why end
      return going.begun
    end,
    act = function(id: string?, line: string): (true) | (nil, Failure)
      Model.by_person = true
      local part: Part? = if id ~= nil then parts[id] else nil end
      if id ~= nil and part == nil then
        return nil, Failure.new("the window " .. id .. " is closed")
      end
      if part ~= nil and part.windows == nil and going.opens(line) then Layout.appear(part) end
      local ok, why = Commands.control(part, line)
      going.stir()
      if ok == nil then return nil, why end
      return true
    end,
    get = function(path: string): (string) | (nil, Failure) return read(path) end,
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
        local ok, why = Commands.control(window, (if kind == "press" then "press " else "run " end) .. text)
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
    bring = function(id: string)
      going.bring(id)
      going.stir()
    end,
    setting = function(name: string, n: integer): (true) | (nil, Failure)
      return Settings.set("page", name, n)
    end,
  }
end

return Files
