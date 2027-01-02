--- The files of the windows that the host reads and writes.

local Acts = require("lib.acts")
local Arranging = require("apps.windows.arranging")
local Clock = require("cosmic.clock")
local Commands = require("apps.windows.commands")
local Edits = require("apps.windows.edits")
local Failure = require("cosmic.failure")
local Forms = require("apps.windows.forms")
local Json = require("cosmic.json")
local Layout = require("apps.windows.layout")
local Lines = require("lib.lines")
local Model = require("apps.windows.model")
local Shown = require("lib.shown")
local Snarf = require("lib.snarf")
local Start = require("apps.windows.start")
local String = require("cosmic.string")
local Texts = require("apps.windows.texts")
local Time = require("cosmic.time")
local Updates = require("lib.updates")

local type Part = Model.Part
local parts <const> = Model.parts
local columns <const> = Model.columns
local going <const> = Model.going
local MOST <const> = Model.MOST
local sizes <const> = Layout.sizes

--- What reads and writes them.
local record Files
end

--- Resolves the path of a file of the page (false), a column or a window.
local function find(path: string): (Part | false, string) | (nil, Failure)
  local id, file = path:match("^(%w+)/(%a+)$")
  if id == "page" and file ~= nil then return false, file end
  local part = if id ~= nil then parts[id] else nil end
  if part == nil or file == nil then return nil, Failure.new(path .. ": there is no such file") end
  return part, file
end

--- Returns the content of the file `path`.
function Files.read(path: string): (string) | (nil, Failure)
  local part, file = find(path)
  if part == nil then return nil, file end
  if part == false then
    if file == "tag" then
      return Model.page_tag
    elseif file == "layout" then
      return assert(Json.encode_any(going.layout())) .. "\n"
    elseif file == "status" then
      return going.status
    elseif file == "info" then
      local answer, why = Model.asks:ask({ kind = "info" })
      if answer == nil then return nil, why end
      return assert(Json.encode(Json.object_of(answer["facts"]) or {})) .. "\n"
    end
  elseif part.windows == nil and file == "sel" then
    -- The host does not know a hidden window.
    if part.waits ~= nil then return "" end
    -- The answer counts from the moment when it comes. The person can select something else before this task goes on.
    local answer, why = Model.asks:ask({ kind = "sel", id = part.id }, function(answer: {string: Json.Value})
      Commands.selects(part, Json.object_of(answer["dot"]) or {}, Json.integer_of(answer["on"]))
    end)
    if answer == nil then return nil, why end
    -- A place that this program shows, such as that of a link, is not what the person selected.
    local its = part.selected
    return if its == nil or its["jumped"] == true or String.trim(Json.string_of(its["text"]) or "") == "" then "" else Edits.quoted_of(part, its) end
  elseif part.windows == nil and file == "values" then
    -- Wait until a view has read the whole text, then return the values of the forms.
    for _ = 1, 400 do
      if part.awaits ~= true or Clock.sleep(Clock.ms(5)) == nil then break end
    end
    part.awaits = false
    return assert(Json.encode(Forms.values_in(part) or {})) .. "\n"
  end
  return nil, Failure.new(path .. ": cannot be read")
end

--- Whether a window is on the page and in view.
function Files.in_view(window: Part?): boolean
  if window == nil or window.windows ~= nil or window.waits ~= nil then return false end
  local column = Layout.column_of(window)
  return going.view:has(Layout.index_of_part(columns, column)) and going.view:shows(column.id, Layout.index_of_part(column.windows or {}, window))
end

--- Tells the page that `window` is the active one.
function Files.names(window: Part)
  going.named = window.id
  Model.tell({ kind = "active", id = window.id })
end

--- Tells a new page which window was the active one. On a phone, only that one is in view.
function Files.told_active()
  local last = parts[going.recently]
  if Files.in_view(last) then Files.names(last!) end
end

--- Returns whether a line of `ctl` needs its window on the page.
function Files.opens(line: string): boolean
  local act = Acts.of(line)
  return act == nil or act.off ~= true
end

--- Writes `data` to a path. `person` is true if the page made the change and already shows it. `on` is then the number of the last update of the body
--- that the page had. `own` says that the program of the window draws it, so the person cannot undo that.
function Files.write(path: string, data: string, person: boolean, own?: boolean, on?: integer, lines?: integer, cursor?: integer): (true) | (nil, Failure)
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
    local zone, _ = Time.zone(Json.string_of(said["zone"]) or Shown.zone.name)
    if zone ~= nil and zone.name ~= Shown.zone.name then
      Shown.zone = zone
      for _, one in pairs(parts) do
        if #(one.times or {}) > 0 or #(one.blocks or {}) > 0 then Texts.drawn(one) end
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
  -- This is no act of the person, so the active window stays the same.
  if person and path == "page/answer" then return Model.asks:answers(data) end
  if person and path == "page/copied" then return Snarf.copied(data) end
  if path == "page/drop" then return Start.dropped(data) end
  if person and path == "page/came" then return going.came(data) end
  --- The first byte and the length of new text in a body that someone other than the person changed.
  local new_at, new_bytes = 0, 0
  local part, file = find(path)
  if part == nil then return nil, file end
  if part ~= false and file ~= "status" and file ~= "marks" and (file ~= "ctl" or Files.opens(data)) and (part.away ~= true or part.quiet == true) then
    Layout.appear(part)
    if own == true then going.leads(part) end
  end
  -- `where` also comes when a text scrolls by itself, and the person can move a window while they are in another one.
  local act = if file == "ctl" then Acts.of(data) else nil end
  local stays = act ~= nil and act.stays == true
  if person and part ~= false and file ~= "where" and not stays then
    if part.windows ~= nil then Layout.active = part.id else going.chooses(part) end
  end
  -- A host asks for a picture by itself. The cursor that leaves a tag is an act of the person.
  if person and file ~= "where" and (act == nil or act.name == "leaves" or (act.name ~= "picture" and not stays)) then
    going.acts = going.acts + 1
  end
  if file == "ctl" then
    for line in String.lines(data) do
      local ok, why = Commands.control(if part == false then nil else part end, line, if person then "person" else "program" end, on)
      if ok == nil then
        local its = Acts.of(line)
        if person and (its == nil or its.stays ~= true) then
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
      Texts.told_status(part)
      going.log(part, "state")
      Start.happened(part, { kind = "status", text = data })
    end
    return true
  elseif file == "tag" then
    Commands.tag(if part == false then nil else part end, data, if person then "person" else "program" end)
    return true
  elseif part == false then
    if file == "layout" then
      return Arranging.lay(data)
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
      Texts.remember(part, body, person)
    end
    if person and part.console ~= nil then
      Edits.console_typed(part, body, lines)
      if going.completing ~= nil and going.completing!.id == part.id and going.completing!.body then
        going.completed()
      end
    else
      Texts.console_moved(part, body)
      part.body = body
    end
    if person then Texts.tabbed(part) end
    if person and part.sheet ~= nil then part.sheet!:follow(body) end
    if person then going.remarked(part) end
    if person and part.sections ~= nil then
      Texts.outline_of(part)
      if cursor ~= nil then
        local bytes, more = Lines.byte(data, cursor), Updates.difference(data, body)
        bytes = if more.at <= bytes then bytes + #more.now - #more.was else bytes end
        Texts.outline_open(part, bytes)
        -- A change at the start of the line below a closed section can add or remove a line break in it.
        Texts.outline_open(part, bytes - 1)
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
    Texts.sent_body(part)
    Texts.drawn(part)
  end
  if person then Texts.colored(part) end
  if new_at > 0 then Start.light(part, new_at, new_bytes) end
  if person or own ~= true then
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

return Files
