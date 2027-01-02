--- The program that draws the blocks of a text, such as a form or a chart, with the views in /use/views (lib/views.tl).

local Channel = require("cosmic.channel")
local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Fs = require("cosmic.fs")
local Html = require("cosmic.html")
local Json = require("cosmic.json")
local Model = require("apps.windows.model")
local Own = require("lib.own")
local Poll = require("cosmic.poll")
local Proc = require("cosmic.proc")
local Shown = require("lib.shown")
local Texts = require("apps.windows.texts")
local Stream = require("cosmic.stream")
local sys = require("cosmic.sys")

local type Drawn = Model.Drawn
local going <const> = Model.going
local parts <const> = Model.parts
local HOME <const> = Model.HOME
local asked_for <const> = Texts.asked_for

local record Viewing end

--- Runs all views in one program, which is generated here with a `require` for each view. The file `views/NAME.tl` draws the blocks NAME. The
--- program starts with the first block, and restarts if a view changes.
function Viewing.run()
  local ROOT <const> = HOME .. "/.views"
  local running: Child.Handle? = nil
  local each: (function(): string?)? = nil
  local stamp = ""
  --- The error of each view that does not compile, by name.
  local broken: mut {string: string} = {}
  local function start(): (true) | (nil, string)
    assert(Fs.mkdirs(ROOT))
    for _, name in ipairs({ "lib", "views" }) do
      if Fs.lstat(ROOT .. "/" .. name) ~= nil then assert(Fs.remove(ROOT .. "/" .. name)) end
      assert(Fs.symlink(Own.CAME .. "/" .. name, ROOT .. "/" .. name))
    end
    local all: mut {string} = {}
    for name in pairs(Model.views) do
      if broken[name] == nil then
        all[#all + 1] = "  " .. name .. ' = require("views.' .. name .. '"),\n'
      end
    end
    table.sort(all)
    assert(Fs.write(ROOT .. "/main.tl", 'local Views = require("lib.views")\nViews.serve({\n' .. table.concat(all) .. "})\n"))
    -- After the first child with a process group of its own, each wait for any child wakes this program once a second. So only what a person runs has one.
    local handle, why = Child.start({ assert(Proc.executable()), "main.tl" }, { cwd = ROOT, stdin = "stream", stdout = "stream", stderr = "stdout", process_group = false, timeout_ns = Child.FOREVER })
    if handle == nil then return nil, tostring(why) end
    running, each = handle, Stream.lines(assert(handle.stdout_stream), 64 << 20):each()
    return true
  end
  local function ended()
    if running ~= nil then local _, _ = sys.kill(running!.pid, sys.SIGKILL) end
    running, each = nil, nil
  end
  --- Returns the result for one block, or the error.
  local function answer(name: string, text: string): ({string: Json.Value}) | (nil, string)
    for try = 1, 20 do
      if broken[name] ~= nil then return nil, broken[name] or "" end
      local starts = running == nil
      if starts then
        local ok, why = start()
        if ok == nil then return nil, why end
      end
      local handle, next_line = assert(running), assert(each)
      local _, _ = assert(handle.stdin_stream):write(assert(Json.encode({ name = name, text = text, zone = Shown.zone.name })) .. "\n")
      local slow = false
      -- To compile all views can take longer than to draw one, above all on a phone.
      local most = if starts then 60 else 10 end
      local function limit(): Poll.Task
        return Poll.spawn(function()
          if Clock.sleep(Clock.seconds(most)) ~= nil then
            slow = true
            local _, _ = sys.kill(handle.pid, sys.SIGKILL)
          end
        end)
      end
      local late = limit()
      local printed: mut {string} = {}
      while true do
        local line = next_line()
        if line == nil then break end
        local got_it, _ = Json.decode_object(line)
        if got_it ~= nil then
          late:cancel()
          if got_it["ready"] == true then
            most = 10
            late = limit()
            continue
          end
          return got_it
        end
        printed[#printed + 1] = line
      end
      late:cancel()
      ended()
      local said = table.concat(printed, "\n")
      if slow then
        return nil, "views/" .. name .. ".tl: the view was stopped after " .. tostring(most) .. " seconds"
      end
      -- Leave out the view that does not compile, so that the others can draw.
      local found = false
      for bad in said:gmatch("views/([%w_]+)%.tl:%d") do
        if broken[bad] == nil then
          broken[bad], found = said, true
        end
      end
      -- One that ended without a word was stopped with the last page, and starts again.
      if not found and (said ~= "" or try > 1) then return nil, said end
    end
    return nil, "the program of the views did not start"
  end
  --- Reads the names of the views, and a value that changes if a view changes.
  local function look()
    local folder = Own.CAME .. "/views"
    local names, _ = Fs.list(folder)
    local now: mut {string} = {}
    local there: mut {string: boolean} = {}
    for _, file in ipairs(names or {}) do
      local name = file:match("^([%a_][%w_]*)%.tl$")
      local text = if name ~= nil then Fs.read(folder .. "/" .. file) else nil end
      if name ~= nil and text ~= nil then
        there[name] = true
        now[#now + 1] = name .. "\n" .. text
      end
    end
    -- A view also changes with each module that it requires.
    for _, module in ipairs(Own.modules(table.concat(now, "\n") .. '\nrequire("lib.views")')) do
      now[#now + 1] = module
    end
    local all = table.concat(now, "\n")
    if all == stamp then return end
    local first = stamp == ""
    stamp, Model.views, Texts.drawings, Texts.made_count, broken = all, there, {}, 0, {}
    going.stir()
    ended()
    if first then return end
    for _, one in pairs(parts) do
      if one.windows == nil then
        one.recent, one.page = nil, nil
        if one.rendered then Texts.drawn(one) end
      end
    end
  end
  look()
  local looking = Poll.spawn(function()
    Own.follow({ Own.CAME .. "/views", Own.CAME .. "/lib" }, look)
  end)
  local queue: Channel.Queue<true> = Channel.new({ capacity = 1, overflow = "drop_newest" })
  Texts.calls = queue
  -- Draw the blocks that appeared before this program ran.
  for _, one in pairs(parts) do
    if one.windows == nil and one.rendered then Texts.drawn(one) end
  end
  while true do
    local key, one = next(asked_for)
    if key == nil or one == nil then
      local more = queue:receive()
      if more == nil or more == false then break end
      continue
    end
    asked_for[key] = nil
    -- The zone can change before the answer is there.
    local its_key = Shown.zone.name .. "\n" .. one.name .. "\n" .. one.text
    local got_it, why = answer(one.name, one.text)
    local fault = if got_it == nil then why elseif got_it["error"] ~= nil then Json.string_of(got_it["error"]) or "" else nil end
    local its: Drawn = { html = "", values = {}, fields = {}, text = one.text }
    if fault ~= nil or got_it == nil then
      its = { html = '<pre class="fault">' .. Html.raw(Html.escape(tostring(fault))) .. "</pre><pre>" .. Html.raw(Html.escape(one.text)) .. "</pre>", values = {}, fields = {}, text = one.text }
    else
      local fields: mut {{string: Json.Value}} = {}
      for i, field in ipairs(Json.array_of(got_it["fields"]) or {}) do
        fields[i] = Json.object_of(field) or {}
      end
      its = { html = Json.string_of(got_it["html"]) or "", values = Json.object_of(got_it["values"]) or {}, fields = fields, text = one.text }
    end
    Texts.made_count = Texts.made_count + 1
    if Texts.made_count > 1000 then Texts.drawings, Texts.made_count = {}, 1 end
    Texts.drawings[its_key] = its
    local window = parts[one.window]
    if window ~= nil then
      local recent = window.recent or {}
      recent[one.at] = its
      window.recent = recent
      Texts.drawn(window)
    end
  end
  looking:cancel()
  ended()
end

return Viewing
