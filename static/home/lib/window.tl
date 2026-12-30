--- What a program that an agent runs does with the windows. The agent of a window (apps/Agent) has one tool, `run` of cosmic.agent, and its programs
--- load this module:
---
---     local Window = require("lib.window")
---     print(Window.change("plan.md", "teh", "the")) -- plan.md:16
---
--- Each function raises if it fails. A window has priority over a file: its text has the unsaved changes of the person. The transcript of the agent
--- shows each action. `step`, `ask`, `todo` and `shell` are calls of the agent ([`Host.use`]), so this module works only in a program that an agent runs.

local Comments = require("lib.comments")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Host = require("cosmic.agent.host")
local Json = require("cosmic.json")
local Link = require("lib.link")
local String = require("cosmic.string")
local sys = require("cosmic.sys")

local record Window
end

--- The maximum number of lines that one `read` returns, unless the call gives `last`.
local LINES_MOST <const> = 400

local cwd <const> = assert(sys.getcwd())

--- Adds an action to the transcript. `changed` is the text that it changed: the agent then hears of each `Undo` of the person there.
local function step(text: string, changed?: string)
  local _ = Host.use("step", { text = text, changed = changed or "" })
end

--- Returns `name` as a link of the transcript.
local function linked(name: string): string return "[" .. name .. "](<" .. name .. ">)" end

--- Returns the text of `name`, and whether it comes from a window. If `opens` is true, a file is first opened in a window, because a change can be
--- undone there.
local function text_of(name: string, opens?: boolean): (string, boolean) | (nil, Failure)
  if opens == true and Link.read(name .. "/ctl") == nil and Fs.read(name) ~= nil then
    local ok, why = Link.write(Link.own .. "/ctl", "open " .. name)
    if ok == nil then return nil, why end
  end
  local body, _ = Link.read(name .. "/body")
  if body ~= nil then return body, true end
  local data, why = Fs.read(name)
  if data == nil then return nil, why end
  return data, false
end

--- Writes `text` to the window `name` and saves it, unless the window has unsaved changes of the person. If no window shows `name`, writes the file.
local function set_text(name: string, text: string, shown: boolean): (true) | (nil, Failure)
  if not shown then
    local made, why = Fs.mkdirs(Fs.dirname(name))
    if made == nil then return nil, why end
    return Fs.write(name, text)
  end
  local state, unread = Link.read(name .. "/ctl")
  if state == nil then return nil, unread end
  local ok, why = Link.write(name .. "/body", text)
  if ok == nil then return nil, why end
  if assert(Json.decode_object(state))["changed"] == true or Fs.basename(name):sub(1, 1) == "+" then
    return true
  end
  local stored, unstored = Link.write(name .. "/ctl", "put")
  if stored == nil then return nil, unstored end
  return true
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
  step("read " .. linked(name))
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
    step("read " .. linked(name))
    return "There are no such lines. The text has " .. tostring(count) .. "."
  end
  local out: mut {string} = {}
  for n = from, to do
    out[#out + 1] = tostring(n) .. "\t" .. (lines[n] or "")
  end
  step("read " .. name .. ":" .. tostring(from) .. "," .. tostring(to))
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
  step("changed " .. address, name)
  return address
end

--- Replaces the whole text of a file or a window, and shows it to the person. Makes a file that is not there.
function Window.write(name: string, text: string)
  if name == "" then error("the name is empty. Give the name of the file", 2) end
  local was, shown = text_of(name, true)
  local ok, why = set_text(name, text, was ~= nil and shown == true)
  if ok == nil then error(tostring(why), 2) end
  if was == nil then
    local opened, unopened = Link.write(Link.own .. "/ctl", "open " .. name)
    if opened == nil then error(tostring(unopened), 2) end
  end
  step("wrote " .. linked(name) .. ", " .. String.counted(#String.split(String.trim(text), "\n"), "line"), name)
end

--- Shows an address to the person, such as plan.md or plan.md:5,7. Opens a window for it if there is none.
function Window.show(address: string)
  local ok, why = Link.write(Link.own .. "/ctl", "open " .. address)
  if ok == nil then error(tostring(why), 2) end
  step("showed " .. (if address:match(":%d+[%d,]*$") ~= nil then address else linked(address) end))
end

--- Lists the open comments, the newest first, each with its id, its address, the words that it is on, and what was said. `where` is a folder, for all
--- files below it, or one text. Without it, these are the comments on the open windows. If `all` is true, lists the closed ones too.
function Window.comments(where?: string, all?: boolean): string
  local place = where or ""
  local found, unread = Comments.find(place, cwd, Link.own)
  if found == nil then error(tostring(unread), 2) end
  local text = Comments.listed(found, unread, all)
  step("read the comments" .. (if place ~= "" then " in " .. linked(place) else "" end))
  return if text == "" then "There are none." else text end
end

--- Answers the comment `id`, such as plan.md#c3. If `closed` is true, closes it, and if it is false, opens it again. `words` can be "" then.
function Window.answer(id: string, words: string, closed?: boolean)
  if closed == nil and String.trim(words) == "" then
    error("the words are empty. Write an answer, or close the comment", 2)
  end
  local ok, why = Comments.change(id, cwd, words, closed)
  if ok == nil then error(tostring(why), 2) end
  step((if closed == true then "closed" elseif closed == false then "opened" else "answered" end) .. " the comment on " .. linked(id:match("^(.*)#") or id) .. (if words ~= "" then ": " .. words else "" end))
end

--- Makes a comment with `words` on the exact words `on` of the text `name`.
function Window.comment(name: string, on: string, words: string)
  local ok, why = Comments.add(name, cwd, on, words)
  if ok == nil then error(tostring(why), 2) end
  step("commented on " .. linked(name) .. ": " .. words)
end

--- Sends a message to another agent, or to any program that takes lines, and does not wait. The agent gets no answer, unless the other one sends a
--- message.
function Window.say(name: string, words: string)
  local ok, why = Link.say(name, words)
  if ok == nil then error(tostring(why), 2) end
  step("said to " .. linked(name) .. ": " .. words)
end

--- Sends a message to another agent, or to any program that takes lines, and returns its answer, which is the last text of its turn. If a message for
--- this agent comes first, or the time of the program ends, returns a text that says so, and the agent gets the answer later as a message.
function Window.ask(name: string, words: string): string
  return Host.use("ask", { name = name, words = words })
end

--- Shows the person the steps of the task as a list in the transcript. Each line is a step after its mark: `[ ]` waits, `[~]` is in progress, `[x]` is
--- done, `[!]` needs the person. The whole list replaces the one before.
function Window.todo(steps: string) local _ = Host.use("todo", { steps = steps }) end

--- Runs a line of the shell in the folder of the agent, and returns what it printed. If the line failed, the last line is `exit` and its status. The line
--- ends with the time of the program.
function Window.sh(line: string): string return Host.use("shell", { line = line }) end

return Window
