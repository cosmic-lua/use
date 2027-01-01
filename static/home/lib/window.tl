--- What a program that an agent runs does with the windows. An agent of /mnt/agent has one tool, `run` of cosmic.agent, and its programs have this
--- module as Window without a require (lib/loops.tl):
---
---     print(Window.change("plan.md", "teh", "the")) -- plan.md:16
---
--- Each function raises if it fails. A window has priority over a file: its text has the unsaved changes of the person. The module uses calls of the
--- program that runs the agent ([`Host.use`], lib/loops.tl), so it works only in a program that an agent runs. The worker compiles it for each
--- program, so it requires few modules: what needs more is a call.

local Env = require("cosmic.env")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Host = require("cosmic.agent.host")
local String = require("cosmic.string")
local Win = require("lib.win")

local record Window
end

--- The maximum number of lines that one `read` returns, unless the call gives `last`.
local LINES_MOST <const> = 400

--- Returns the path of `name`, which can start with ~/.
local function path(name: string): string
  return if String.starts_with(name, "~/") then (Env.get("HOME") or "/home") .. name:sub(2) else name end
end

--- Returns `word` as one word for the shell.
local function quoted(word: string): string return "'" .. word:gsub("'", "'\\''") .. "'" end

--- Returns the text of `name`, and whether it comes from a window. If `opens` is true, a file is first opened in a window, because a change can be
--- undone there.
local function text_of(name: string, opens?: boolean): (string, boolean) | (nil, Failure)
  local its = Win.find(name)
  if opens == true and its == nil and Fs.read(path(name)) ~= nil then
    local id, why = Win.open(name)
    if id == nil then return nil, why end
    its = Win.find(id)
  end
  if its ~= nil then
    local body, why = Win.read(its.id .. "/body")
    if body == nil then return nil, why end
    return body, true
  end
  local data, why = Fs.read(path(name))
  if data == nil then return nil, why end
  return data, false
end

--- Writes `text` to the window `name` and saves it, unless the window has unsaved changes of the person. If no window shows `name`, writes the file.
local function set_text(name: string, text: string, shown: boolean): (true) | (nil, Failure)
  if not shown then
    local made, why = Fs.mkdirs(Fs.dirname(path(name)))
    if made == nil then return nil, why end
    return Fs.write(path(name), text)
  end
  local its = Win.find(name)
  if its == nil then return nil, Failure.new(name .. ": the window is closed") end
  local ok, why = Win.write(its.id .. "/body", text)
  if ok == nil then return nil, why end
  if its.changed or Fs.basename(its.name):sub(1, 1) == "+" then return true end
  return Win.write(its.id .. "/ctl", "put\n")
end

--- Returns the line numbers of the bytes `from` to `to` of `text`, in the form of an address.
local function lines_at(text: string, from: integer, to: integer): string
  local _, before = text:sub(1, from - 1):gsub("\n", "")
  local _, inside = String.trim(text:sub(from, to)):gsub("\n", "")
  return tostring(before + 1) .. (if inside > 0 then "," .. tostring(before + 1 + inside) else "" end)
end

--- Returns the whole text of a window or a file.
function Window.text(name: string): string
  local text, why = text_of(name)
  if text == nil then error(tostring(why), 2) end
  return text
end

--- Returns the lines `first` to `last` of a window or a file, each with its number and a tab, to print them. `first` can be -40 for the last 40 lines.
--- Without `last`, returns at most 400 lines.
function Window.read(name: string, first?: integer, last?: integer): string
  local whole, why = text_of(name)
  if whole == nil then error(tostring(why), 2) end
  local lines = String.split(whole, "\n")
  local count = if lines[#lines] == "" then #lines - 1 else #lines end
  local wanted = first or 1
  local from = math.max(if wanted < 0 then count + 1 + wanted else wanted end, 1)
  local to = math.min(last or (from + LINES_MOST - 1), count)
  if from > to then
    return "There are no such lines. The text has " .. tostring(count) .. "."
  end
  local out: mut {string} = {}
  for n = from, to do
    out[#out + 1] = tostring(n) .. "\t" .. (lines[n] or "")
  end
  return table.concat(out, "\n") .. (if to < count then "\n(" .. tostring(count) .. " lines in total)" else "" end)
end

--- Replaces `old`, which must be in the text only once, with `new`, and shows it to the person. Saves the file, unless its window has unsaved changes
--- of the person. Returns the address of the new text.
function Window.change(name: string, old: string, new: string): string
  local text, shown = text_of(name, true)
  if text == nil then error(tostring(shown), 2) end
  local at, last = text:find(old, 1, true)
  if old == "" or at == nil or last == nil then
    error("`old` is not in " .. name .. ". Read the text again", 2)
  end
  if text:find(old, at + 1, true) ~= nil then
    error("`old` is in " .. name .. " more than once. Include more of the text around it", 2)
  end
  local now = text:sub(1, at - 1) .. new .. text:sub(last + 1)
  local ok, why = set_text(name, now, shown)
  if ok == nil then error(tostring(why), 2) end
  local address = name .. ":" .. lines_at(now, at, at + #new - 1)
  return address
end

--- Replaces the whole text of a file or a window, and shows it to the person. Makes a file that is not there.
function Window.write(name: string, text: string)
  if name == "" then error("the name is empty. Give the name of the file", 2) end
  local was, shown = text_of(name, true)
  local ok, why = set_text(name, text, was ~= nil and shown == true)
  if ok == nil then error(tostring(why), 2) end
  if was == nil then
    local opened, unopened = Win.write(Win.opener() .. "/ctl", "open " .. name .. "\n")
    if opened == nil then error(tostring(unopened), 2) end
  end
end

--- Replaces each `old` in a window or a file with `new`, and returns their number. Opens no window. Saves the file, unless its window has unsaved changes of
--- the person.
function Window.replace(name: string, old: string, new: string): integer
  if old == "" then error("`old` is empty", 2) end
  local text, shown = text_of(name)
  if text == nil then error(tostring(shown), 2) end
  local parts = String.split(text, old)
  if #parts == 1 then return 0 end
  local ok, why = set_text(name, table.concat(parts, new), shown)
  if ok == nil then error(tostring(why), 2) end
  return #parts - 1
end

--- Shows an address to the person, such as plan.md or plan.md:5,7. Opens a window for it if there is none.
function Window.show(address: string)
  local id, why = Win.open(address)
  if id == nil then error(tostring(why), 2) end
  local ok, unseen = Win.write(Win.SCREEN .. "/ctl", "window " .. id)
  if ok == nil then error(tostring(unseen), 2) end
end

--- Looks at a window as it is on the screen now, or at the whole page without a name: you get a picture after the program. Use it after you changed how
--- something looks. `name` can also be an image file, such as a screenshot that the person names in a message.
function Window.look(name?: string)
  local file = Win.SCREEN .. "/picture"
  if name ~= nil and name:lower():find("%.[pjgw][npie][gfb]p?g?$") ~= nil then
    file = path(name)
  elseif name ~= nil then
    local one = Win.find(name)
    if one == nil then error(name .. ": there is no such window or image", 2) end
    file = Win.AT .. "/" .. one.id .. "/picture"
  end
  local data, why = Fs.read(if String.starts_with(file, "/") then file else Win.AT .. "/" .. file end)
  if data == nil then error(tostring(why), 2) end
  Host.show(data)
end

--- Returns the windows: those of each column, then the hidden ones. A name below the home folder starts with ~/, so that it is good in each folder.
function Window.list(): {Win.Row}
  local all, why = Win.all()
  if all == nil then error(tostring(why), 2) end
  local out: mut {Win.Row} = {}
  for n, one in ipairs(all) do
    local first = one.name:sub(1, 1)
    out[n] = { ...one, name = if first == "" or first == "/" or first == "~" then one.name else "~/" .. one.name end }
  end
  return out
end

--- Returns the id of the window `name`.
local function id_of(name: string): string
  local its = Win.find(name)
  if its == nil then error(name .. ": there is no such window", 3) end
  return its.id
end

--- Returns the text that the person selected in a window, or "".
function Window.selected(name: string): string
  local text, why = Win.read(id_of(name) .. "/rdsel")
  if text == nil then error(tostring(why), 2) end
  return text
end

--- Closes a window.
function Window.close(name: string)
  local ok, why = Win.write(id_of(name) .. "/ctl", "del\n")
  if ok == nil then error(tostring(why), 2) end
end

--- Saves the text of a window to its file, also the changes of the person.
function Window.save(name: string)
  local ok, why = Win.write(id_of(name) .. "/ctl", "put\n")
  if ok == nil then error(tostring(why), 2) end
end

--- Makes the column `name`, if there is none with this name. The windows make one with a number themselves.
local function column(name: string)
  if name:find("^%d+$") ~= nil then return end
  local folder = Win.AT .. "/columns/" .. name
  if Fs.stat(folder) ~= nil then return end
  local ok, why = Fs.mkdirs(folder)
  if ok == nil then
    error("no column has the name " .. name .. ", and none can get it (" .. tostring(why) .. "). Use one word that starts with a letter, or a number", 3)
  end
end

--- Moves a window to the end of the column `to`, and makes this column if it is not there.
function Window.move(name: string, to: string)
  local id = id_of(name)
  column(to)
  local ok, why = Win.write(id .. "/ctl", "move " .. to .. "\n")
  if ok == nil then error(tostring(why), 2) end
end

--- Runs a line of the shell in a new window, in the column `to` if given, and returns the id of that window at once. The line continues when the program of the
--- agent ends.
function Window.run(line: string, to?: string): string
  if to ~= nil then column(to) end
  local id, why = Win.run(line, to)
  if id == nil then error(tostring(why), 2) end
  return id
end

--- Waits until the program of a window ends or does not work any more. Returns its state and its words, such as `waits needs a key`, or
--- `ended` if it told none. The window of a program that printed nothing closes with it, so there can be no window for the id.
function Window.wait(id: string): string
  local its = Win.find(id)
  if its == nil then return "ended" end
  local state, why = Win.wait(its.id)
  if state == nil then error(tostring(why), 2) end
  return if state == "" then "ended" else state end
end

--- Starts another agent in a window, and returns the id of that window. `kind` is the line that starts it, such as `Gemini`. Without it, the agent has the model
--- and the effort of this one.
function Window.agent(kind?: string): string
  return Window.run(kind or ("Agent " .. String.trim(Host.use("shell", { line = "echo $AGENT" }))))
end

--- Lists the open comments, the newest first, each with its id, its address, the words that it is on, and what was said. `where` is a folder, for all
--- files below it, or one text. Without it, these are the comments on the open windows. If `all` is true, lists the closed ones too.
function Window.comments(where?: string, all?: boolean): string
  return Host.use("comments", { where = where or "", all = all == true })
end

--- Answers the comment `id`, such as plan.md#k3x9a7bq. If `closed` is true, closes it, and if it is false, opens it again. `words` can be "" then.
function Window.answer(id: string, words: string, closed?: boolean)
  local _ = Host.use("answer", if closed ~= nil then { id = id, words = words, closed = closed } else { id = id, words = words } end)
end

--- Makes a comment with `words` on the exact words `on` of the text `name`. With `edit`, it suggests these words instead, and the person can apply them
--- with one click. With "", it suggests to delete the others.
function Window.comment(name: string, on: string, words: string, edit?: string)
  local _ = Host.use("comment", if edit ~= nil then { name = name, on = on, words = words, edit = edit } else { name = name, on = on, words = words } end)
end

--- Sends a message to another agent, or to any program that reads its window, and does not wait. An answer comes later, as a message of the other one.
function Window.say(name: string, words: string)
  local _ = Host.use("say", { name = name, words = words })
end

--- Shows the person the steps of the task as a list in the transcript, where it began. Each line is a step after its mark: `[ ]` waits, `[~]` is in progress,
--- `[x]` is done, `[!]` needs the person. The whole list replaces the one before.
function Window.todo(steps: string) local _ = Host.use("todo", { steps = steps }) end

--- Runs the app or the file `program` with `args` in the folder of the agent, and returns what it printed, or what the checker says about it. If it failed, the
--- last line is `exit` and its status.
function Window.try(program: string, args?: {string}): string
  -- The command of an app finds its modules also from another folder.
  local whole = path(program)
  local mine = path("~/apps/")
  local apps = if String.starts_with(whole, mine) then mine else "/use/apps/" end
  local app = if String.starts_with(whole, apps) then whole:sub(#apps + 1):match("^([%a_][%w_-]*)/main%.tl$") else nil end
  local is_file = program:find("/", 1, true) ~= nil or String.ends_with(program, ".tl")
  local words: mut {string} = { if app ~= nil then app elseif is_file then "cosmic " .. quoted(whole) else quoted(program) end }
  for _, one in ipairs(args or {}) do
    words[#words + 1] = quoted(one)
  end
  return Host.use("shell", { line = table.concat(words, " ") })
end

--- Runs a line of the shell in the folder of the agent, and returns what it printed. If the line failed, the last line is `exit` and its status. The line
--- ends with the time of the program.
function Window.sh(line: string): string return Host.use("shell", { line = line }) end

return Window
