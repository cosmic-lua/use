--- The commands of a terminal that the program behind the page does itself (`cosmic desktop`, `cosmic agent key` and the like): it reads the
--- line as every cosmic does, by the help of the verb ([`node.command_line`]), and gives the output, the complaint and the exit status that
--- a program would.

local Failure = require("cosmic.failure")
local Flags = require("cosmic.flags")
local String = require("cosmic.string")
local Talk = require("node.talk")
local CommandLine = require("node.command_line")
local TerminalText = require("cosmic.terminal_text")

--- What came of a command.
local record Said
  out: string
  --- The complaint on standard error, "" for none, and the same with no name of the program and the verb before it.
  err: string
  why: string
  status: integer
end

local record Verbs
  type Said = Said
end

--- How many words the commands take that take any.
local MOST <const>: {string: integer} = { ["agent key"] = 1, ["tailscale serve"] = 1, ["wireguard up"] = 1, ["desktop hosts auto"] = 1,
  ["desktop store key"] = 1, ["desktop store invite"] = 1, ["desktop feedback"] = math.maxinteger }

--- The options and commands of `verb`, or nil where none of its commands are done here.
local function described(verb: string): Flags.Command?
  if verb == "desktop" then return require("node.help.desktop") end
  if verb == "tailscale" then return require("node.help.tailscale") end
  if verb == "wireguard" then return require("node.help.wireguard") end
  if verb == "agent" then return require("node.help.agent") end
  return nil
end

--- Why a line with more than `most` words after `path` is refused.
local function superfluous(read: CommandLine.Read, path: {string}, most: integer): (string) | (nil, Failure)
  if #path < #read.path then
    return nil, Talk.refused("no such command: " .. CommandLine.shown(read.line.words[1]!))
  end
  if most == 0 then return nil, Talk.refused(path[#path]! .. " takes no words") end
  return nil, Talk.refused(path[#path]! .. " takes one word")
end

--- Runs the line `words`, the verb first, by `does`, which gives the output or why there is none.
function Verbs.run(words: {string}, does: function(read: CommandLine.Read): (string) | (nil, Failure)): Said
  local verb = words[1] or ""
  local command = described(verb)
  local err = ""
  local function keeps(line: string) err = line .. "\n" end
  local says = CommandLine.complainer(verb, keeps)
  local function complain(text: string)
    -- A library named as the verb begins its own words with that name.
    local named = verb .. ": "
    says(if String.starts_with(text, named) then text:sub(#named + 1) else text end)
  end
  if command == nil then
    keeps("cosmic: no such verb: " .. CommandLine.shown(verb))
    return { out = "", err = err, why = "no such verb", status = CommandLine.REFUSED }
  end
  local answer, unread = CommandLine.read(verb, command, words)
  if answer == nil then
    local refusal = tostring(unread)
    keeps("cosmic: " .. TerminalText.escape(refusal, { strict_utf8 = true, keep_tab_newline = true }))
    return { out = "", err = err, why = refusal, status = CommandLine.REFUSED }
  end
  local read = answer.read
  if read == nil then
    return { out = answer.help .. "\n", err = "", why = "", status = CommandLine.OK }
  end
  -- The commands that the line names: one typed by no word is not named.
  local path: mut {string} = {}
  local at: Flags.Command? = command
  for _, word in ipairs(read.path) do
    if at ~= nil then at = (at.subcommands or {})[word] end
    if at == nil or at.typed ~= "" then path[#path + 1] = word end
  end
  local refuse = Flags.refuser(command, "cosmic " .. verb, complain)
  local most = MOST[verb .. " " .. table.concat(path, " ")] or 0
  local got, why: string?, Failure? = nil, nil
  if #read.line.words > most then
    got, why = superfluous(read, path, most)
  else
    got, why = does(read)
  end
  if got ~= nil then return { out = got, err = "", why = "", status = CommandLine.OK } end
  local failure = why!
  local why_not = failure.message
  local status = if failure.kind == "other" and failure.code ~= nil then failure.code else CommandLine.UNDONE end
  if status == CommandLine.REFUSED then
    refuse(why_not, table.unpack(path))
  else
    complain(why_not)
  end
  return { out = "", err = err, why = why_not, status = status }
end

return Verbs
