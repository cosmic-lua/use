--- Runs programs in the windows: a line of the shell, its output, its state in the tag, and its next start.

local Acts = require("lib.acts")
local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Consoles = require("apps.windows.consoles")
local Env = require("cosmic.env")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Layout = require("apps.windows.layout")
local Lines = require("lib.lines")
local Model = require("apps.windows.model")
local Own = require("lib.own")
local Poll = require("cosmic.poll")
local Proc = require("cosmic.proc")
local Speed = require("lib.speed")
local State = require("lib.state")
local Start = require("apps.windows.start")
local Texts = require("apps.windows.texts")
local String = require("cosmic.string")
local Apps = require("lib.apps")

local type Part = Model.Part
local HOME <const> = Model.HOME
local parts <const> = Model.parts
local going <const> = Model.going

local record Running end

--- Returns `name`, with a number if a program runs in another window with that name, or takes lines there. So each program has a different name.
local function free_name(name: string): string
  local free, count = name, 1
  while true do
    local there = Start.called_so(free, HOME)
    if there == nil or (there.input ~= true and there.console == nil and there.running == nil) then
      return free
    end
    count = count + 1
    free = name .. tostring(count)
  end
end

--- Returns the variables of a line of the shell in the folder `cwd`, for the window `id`.
function Running.shell_env(cwd: string, id: string, from: string): mut {string: string}
  local env = Env.all()
  env["PWD"], env["winid"], env["FROMID"], env["COMMANDS"] = cwd, id, from, Apps.functions()
  return env
end

--- Returns what the shell with the variables `env` runs before its line: the functions for the apps, then `binds`. The line does not run without these,
--- because it would use other files than the person wants. If `waits` is true, the shell tries each second until these work: after the page loads again, a
--- service can come later.
function Running.before(env: {string: string}, binds: string, waits?: boolean): string
  local line = Apps.bound(binds)
  if line == "" then return assert(env["COMMANDS"]) end
  return assert(env["COMMANDS"]) .. (if waits == true then "(" .. line .. ") || until (" .. line .. ") 2> /dev/null; do sleep 1; done; " else "" end) ..
    "{ " .. line .. "; } || exit; "
end

--- Keeps the time in the tag of a window right while its program works.
local function clocked(window: Part)
  local now = window.report
  local since = if now ~= nil then now.since else nil end
  if since == nil then return end
  -- A task can sleep for an hour, so each work gets its own.
  local all = window.clocked or {}
  if all[since] == true then return end
  window.clocked, all[since] = all, true
  Poll.spawn(function()
    local woke = false
    while parts[window.id] == window do
      local first = window.report
      if first == nil or first.since ~= since then break end
      if woke then Texts.told_status(window) end
      woke = true
      local text, left = State.worked(first, Clock.now_ns())
      if text == nil or Clock.sleep(left) == nil then break end
    end
    all[since] = nil
  end)
end

going.stated = function(window: Part)
  local first = window.report
  Texts.told_status(window)
  clocked(window)
  going.log(window, "state")
  Start.happened(window, { kind = "state", state = if first ~= nil then first.state else "" end, text = if first ~= nil then State.words(first) else "" end })
end

going.reported = function(window: Part, report: State.Report)
  window.report = report
  -- A program that waits for the person needs a place on the page. So does one that failed after the person closed its window.
  if report.state == "waits" or (window.leaving == true and report.state == "failed") then
    Layout.appear(window)
  end
  if window.leaving == true and report.state ~= "works" then
    Start.close(window)
    return
  end
  going.stated(window)
end

--- Starts the program of `window` again there, as `its` says.
function Running.again(window: Part, its: Model.Resumes)
  window.resumes = nil
  -- A program that ran in a shell goes on in one.
  local inner = (window.ran or ""):match("^%S+") == "win" and not Apps.has(its.line:match("^%S+") or "")
  if not inner then
    Running.shell(window, window.ran or its.line, "program", nil, nil, nil, its)
    return
  end
  -- What the program had bound is not for the shell around it.
  local all, own = window.rebinds or "", window.binds or ""
  local more = if all == own then "" elseif own ~= "" and String.starts_with(all, own .. " && ") then all:sub(#own + 5) else all end
  -- The service of a mount can come later.
  local line = if more ~= "" then "(until { " .. Apps.bound(more) .. "; } 2> /dev/null; do sleep 1; done; " .. its.line .. ")" else its.line end
  Running.shell(window, window.ran or its.line, "program", nil, nil, nil, { line = "win", folder = its.folder, inner = line, binds = own })
end

--- Runs `line` in the shell. The output gets its own window. Up in the tag of that window brings back the line, so that the person can run it again.
---
--- `cd DIR && ls` runs `ls` in the folder DIR, so that its window belongs to that folder. With `again`, the
--- program of the window `from` starts again there by that line, and `typed` stays the line of the window. The shell first binds what
--- `going.binds` says, or else what the window `from` has bound.
function Running.shell(from: Part, typed: string, who: Acts.Who, apart?: boolean, values?: {string: Json.Value}, input?: string, again?: Model.Resumes)
  local line, cwd_before = typed, from.folder or Start.folder_of(from)
  local cwd = if again ~= nil then again.folder else cwd_before end
  while again == nil do
    local to, rest = Lines.moved(line)
    if to == nil then break end
    local path = Lines.path(Model.place(to, cwd .. "/"))
    local there, _ = Fs.status(path)
    -- The shell reports a folder that is missing.
    if there == nil or not there.is_dir then break end
    line, cwd_before, cwd = rest, cwd, path
  end
  local bound = (if again ~= nil then again.binds or from.rebinds else going.binds end) or from.binds or ""
  local moves = cwd ~= (from.folder or Start.folder_of(from))
  -- A word needs no window, unless it prints something.
  local quiet = Apps.quiet(line:match("^%S+") or "")
  local called = Start.short(((if cwd:find("[%s|]") ~= nil then Start.folder_of(from) else cwd end):gsub("/$", "")) .. "/+" .. (line:match("^[%w_.-]+") or "sh"))
  -- Reuse a window whose program has ended if it ran the same line, or a line with the same first word.
  local known: Part? = nil
  for _, one in pairs(parts) do
    if Model.name_of(one) ~= called or not Start.is_over(one) then
      continue
    end
    if one.ran == line then
      known = one
      break
    elseif apart ~= true then
      known = one
    end
  end
  local window = if again ~= nil then from
    elseif from.windows == nil and Model.prints(from) and apart ~= true and not moves and not quiet then from
    elseif known ~= nil then known
    else Layout.made_window(free_name(called) .. " | ") end
  if window ~= from and window ~= known then window.waits = from.waits or from.id end
  local was = window.ran
  --- Gives the window the name of its new line when the first output comes, if its name came from the last line. A line without output, such as one
  --- that opens a file here, leaves the name.
  local function rename()
    if window ~= from or was == nil or was == line or Model.name_of(window) == called then
      return
    end
    local old, base = "+" .. (was:match("^[%w_.-]+") or "sh"), Fs.basename(Model.name_of(window))
    if base ~= old and not (String.starts_with(base, old) and base:sub(#old + 1):find("^%d+$") ~= nil) then
      return
    end
    if "+" .. (line:match("^[%w_.-]+") or "sh") == old then return end
    local name, count = called, 1
    while Start.called_so(name, HOME) ~= nil do
      count = count + 1
      name = called .. tostring(count)
    end
    window.tag = window.tag:gsub("^%s*%S+", (name:gsub("%%", "%%%%")), 1)
    Model.tagged(window)
  end
  if again == nil then going.ran(window, if window == from then typed else line end) end
  if window ~= from then from.output = window.id end
  if window.running ~= nil then Start.stop(window) end
  going.begun = window.id
  -- If the person ran the line and output follows soon, the page scrolls to it.
  if who == "person" then going.spoke = Clock.monotonic_ns() end
  if who == "person" and window ~= from then
    window.goes = Clock.monotonic_ns()
    window.led = if going.asked == going.acts then going.acts else nil end
    if window.waits == nil then Model.tell({ kind = "came", id = window.id }) end
  end
  -- A line that starts again keeps the window where the person ran it.
  window.asker = if again ~= nil then window.asker or from.id elseif from.windows == nil then from.id else "" end
  if again == nil then window.binds, window.rebinds = bound, nil end
  local env = Running.shell_env(cwd, window.id, if window.asker ~= "" then window.asker! else from.id end)
  env["COSMIC_RESUME"] = window.id
  -- A shell that starts for a line of the person shows no prompt below that line.
  if again ~= nil and again.line == "win" then
    if again.inner ~= nil then env["INNER"] = again.inner! end
    if window.cons ~= nil and #window.cons!.sent > 0 then env["TYPED"] = "1" end
  end
  if line ~= typed then env["OLDPWD"] = cwd_before end
  -- The values of the window's forms are variables of the shell.
  for name, value in pairs(values or {}) do
    local word = name:gsub("[^%w_]", "_")
    if word:find("^[%a_]") ~= nil then env[word] = tostring(value) end
  end
  -- A shell takes longer to start than most apps, so a line that is only an app and its words starts without one.
  local argv, there: mut {string}, string = { assert(Proc.executable()) }, cwd
  local runs = if again ~= nil then again.line else line end
  local plain = Apps.plain(runs)
  -- The folder of a new file can be missing. A word does not need it, and the shell reports it for the others.
  if plain ~= nil and (quiet or bound == "") and (quiet or Fs.stat(cwd) ~= nil) then
    there = Own.CAME
    for _, one in ipairs(Apps.run(plain[1]!)) do
      argv[#argv + 1] = one
    end
    for i = 2, #plain do
      argv[#argv + 1] = plain[i]!
    end
    env["PWD"], env["OLDPWD"], env["FROM"] = there, cwd, if Fs.stat(cwd) ~= nil then cwd else "" end
  else
    argv = { argv[1]!, "sh", "-c", Running.before(env, bound, again ~= nil) .. Lines.listing(runs) }
  end
  if again == nil and (window.running ~= nil or window.resumes ~= nil) then
    Start.forget(window.id)
  end
  window.resumes = nil
  local started = Clock.monotonic_ns()
  local handle, why = Child.start(argv,
    { cwd = there, env = env, stdin = if input == nil then "null" else nil end, input = input, stdout = "stream", stderr = "stdout", ends_with_parent = true, timeout_ns = Child.FOREVER })
  -- A program that takes lines keeps its text when it restarts, as an agent keeps its transcript.
  Consoles.ends(window, again ~= nil or window.ran == line)
  if window.ran ~= line then window.folder = nil end
  if window.console == nil then
    window.folder = if cwd:find("[%s|]") ~= nil then cwd else nil end
  end
  window.ran = line
  if window.input ~= true and window.console == nil then
    window.steps, window.undone = nil, nil
    if window.rendered or window.body == "" then
      Texts.set_body(window, "")
    else
      window.old = true
    end
  end
  if handle == nil then
    Layout.appear(window)
    Consoles.add_output(window, tostring(why) .. "\n")
    return
  end
  going.children[handle.pid] = true
  window.running, window.rendered, window.begins = handle, false, true
  if window.report ~= nil then
    window.report = nil
    Texts.told_status(window)
  end
  Texts.stated(window)
  Layout.listed()
  going.log(window, "state")
  Poll.spawn(function()
    if Clock.sleep(Clock.ms(300)) ~= nil and window.running == handle and window.begins == true then
      window.begins = nil
      if parts[window.id] == window then Texts.stated(window) end
      -- The old text does not stay under a program that works for longer.
      if Clock.sleep(Clock.ms(700)) ~= nil and window.running == handle and window.old == true then
        Texts.set_body(window, "")
      end
    end
  end)
  -- The window of a running command stays hidden, but the person can find it in List and stop it. The window appears when the command prints or
  -- draws something.
  Poll.spawn(function()
    if Clock.sleep(Clock.seconds(1)) ~= nil and window.running == handle and window.waits ~= nil and window.away ~= true then
      Start.hide(window, true)
    end
  end)
  Poll.spawn(function()
    local out = assert(handle.stdout_stream)
    local first, came = true, false
    while true do
      local data = out:read(65536)
      if data == nil or data == false then break end
      if not came then
        came = true
        Speed.took("output", line, started, false)
      end
      if parts[window.id] ~= nil and window.running == handle then
        if first then rename() end
        first = false
        if window.away ~= true or window.quiet == true then Layout.appear(window) end
        Consoles.add_output(window, data)
        going.leads(window)
      end
    end
    local result = handle:wait()
    going.children[handle.pid] = nil
    -- A program that `Stop` or `Del` ended (130), or that ends with this one, has not failed.
    local status = if result ~= nil then Child.shell_status(result) else 1 end
    Speed.took("command", line, started, status ~= 0 and status ~= 130 and not going.over)
    -- What goes on after the next start of this program stays as it is.
    if going.over or window.running ~= handle then return end
    -- After a failure, and after `Stop`, a program that takes texts goes on with the next one.
    local takes = window.input == true or window.console ~= nil
    if takes and status ~= 0 then
      window.wakes = nil
      local its = Start.resumes(window.id)
      if going.over or window.running ~= handle then return end
      window.resumes = its
    else
      -- The window must not wait for this: the next line of the person can already come.
      Poll.spawn(function() Start.forget(window.id) end)
    end
    window.running, window.asks, window.stops, window.begins = nil, nil, nil, nil
    Consoles.ends(window, window.resumes ~= nil)
    if parts[window.id] == nil then return end
    if window.old == true then Texts.set_body(window, "") end
    local reported = window.report ~= nil
    -- A result stays until the person has seen it, so its window stays too.
    local left = State.is_result(window.report)
    if left then Layout.appear(window) else window.report = nil end
    if window.status ~= nil or reported then
      window.status = nil
      Texts.told_status(window)
    end
    Start.happened(window, { kind = "ended" })
    if status ~= 0 and not (takes and status == 130) then
      Layout.appear(window)
      Consoles.add_output(window, "exit " .. tostring(status) .. "\n")
    end
    if window.waits ~= nil then
      -- The command had no output, so remove its hidden window.
      if window.resumes ~= nil then Start.forget(window.id) end
      parts[window.id] = nil
      if window.away == true then Layout.listed() end
      going.unkept = true
      going.stir()
      return
    end
    if window ~= from and window.body == "" and status == 0 and window.input ~= true and window.console == nil and #window.followers == 0 and not left then
      -- The old output is removed, and there is no new output.
      Start.close(window)
      return
    end
    Texts.stated(window)
    -- A text can have come while the program ended.
    if window.wakes == true then Consoles.wakes(window) end
  end)
end

going.starts = Running.again

return Running
