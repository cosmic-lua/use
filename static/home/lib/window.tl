--- What a snippet of the agent in a window does with the windows. Each function is a call of the agent, and raises if it fails.

local Host = require("cosmic.agent.host")
local Json = require("cosmic.json")

local record Window
end

--- Returns the lines `first` to `last` of a window or a file, each with its number and a tab. At most 400 lines, unless `last` is given.
function Window.read(name: string, first?: integer, last?: integer): string
  local input: mut {string: Json.Value} = { name = name }
  if first ~= nil then input["first"] = first end
  if last ~= nil then input["last"] = last end
  return Host.use("read", input)
end

--- Returns the whole text of a window or a file, with the unsaved changes of the person.
function Window.text(name: string): string return Host.use("text", { name = name }) end

--- Replaces `old`, which must occur once, with `new` in a window or a file, and shows it. Returns the address of the new text.
function Window.change(name: string, old: string, new: string): string
  local said = Host.use("change", { name = name, old = old, new = new })
  return said:match("^Done%. The new text is at (.*)%.$") or said
end

--- Replaces the whole text of a file or a window, and shows it.
function Window.write(name: string, text: string)
  local _ = Host.use("write", { name = name, text = text })
end

--- Shows an address to the person.
function Window.show(address: string) local _ = Host.use("show", { address = address }) end

--- Runs a line of the shell in your folder, and returns what it printed, and `exit N` if it failed.
function Window.sh(line: string): string return Host.use("shell", { line = line }) end

--- Lists the open comments on the open windows, or on the text or folder `where`.
function Window.comments(where?: string): string
  return Host.use("comments", { where = where or "" })
end

--- Answers the comment `id` with `words`, and closes it if `closed` is true.
function Window.answer(id: string, words: string, closed?: boolean)
  local input: mut {string: Json.Value} = { id = id, words = words }
  if closed ~= nil then input["closed"] = closed end
  local _ = Host.use("comment", input)
end

--- Makes a comment on the exact words `on` of the text `name`.
function Window.comment(name: string, on: string, words: string)
  local _ = Host.use("comment", { id = name, on = on, words = words })
end

--- Sends a message to another agent and returns its answer.
function Window.ask(name: string, words: string): string
  return Host.use("ask", { name = name, words = words })
end

--- Sends a message to another agent and does not wait.
function Window.say(name: string, words: string)
  local _ = Host.use("say", { name = name, words = words })
end

--- Shows the person the steps of your task, one on each line after its mark.
function Window.todo(steps: string) local _ = Host.use("todo", { steps = steps }) end

return Window
