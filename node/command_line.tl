--- The line of a command that the program behind the page does: how it is read by the options and commands it has, and what is said of
--- one that is refused.

local Failure = require("cosmic.failure")
local Flags = require("cosmic.flags")
local TerminalText = require("cosmic.terminal_text")

local record CommandLine
  --- What [`CommandLine.read`] read of a line.
  record Read
    --- The command that the line is of, such as `tailscale`.
    verb: string
    --- The options and words, as the command it chose read them.
    line: Flags.Parsed
    --- The words that name the subcommand that read it, outermost first; none for the command itself.
    path: {string}
  end
  --- What came of a line: what was read, or nil where it asks for help, which is then in `help`.
  record Answer
    read?: Read
    help: string
  end
  --- The exit statuses of a command that did what was asked, of one that answers no, of one whose line is refused, and of one
  --- that could not do it.
  OK: integer
  FAILED: integer
  REFUSED: integer
  UNDONE: integer
end

CommandLine.OK = 0
CommandLine.FAILED = 1
CommandLine.REFUSED = Flags.REFUSED
CommandLine.UNDONE = Flags.UNDONE

--- `command` with each `run` one that only keeps the line it is given in `read`, and the words that name it.
local function described_only(verb: string, command: Flags.Command, read: mut {CommandLine.Read}, path: {string}): Flags.Command
  local given = command.subcommands
  local subcommands: mut {string:Flags.Command} = {}
  if given ~= nil then
    for word, sub in pairs(given) do
      local deeper: mut {string} = { table.unpack(path) }
      deeper[#deeper + 1] = word
      subcommands[word] = described_only(verb, sub, read, deeper)
    end
  end
  return { spec = command.spec, about = command.about, examples = command.examples, usage = command.usage, typed = command.typed, moved = command.moved,
    hidden = command.hidden, rest = command.rest,
    subcommands = if given ~= nil then subcommands else nil end, run = function(line: Flags.Parsed): integer
      read[1] = { verb = verb, line = line, path = path }
      return 0
    end }
end

--- The line `argv` of `verb` (its name at slot 1), whose options and commands `command` names. It runs nothing.
--- Nil and why where the line is refused.
function CommandLine.read(verb: string, command: Flags.Command, argv: {string}): (CommandLine.Answer) | (nil, Failure)
  local read: mut {CommandLine.Read} = {}
  local ran, why = Flags.dispatch(argv, 1, { [verb] = described_only(verb, command, read, {}) }, "cosmic", { pages = "node.help.pages" })
  if ran == nil then return nil, why end
  return { read = read[1], help = ran.help }
end

--- `word` as a refusal repeats it: `""` where it is empty.
function CommandLine.shown(word: string): string
  return if word == "" then "\"\"" else word end
end

--- What complains of the command `name` through `err`, which takes a line without its newline.
function CommandLine.complainer(name: string, err: function(line: string)): function(line: string)
  return function(line: string)
    err("cosmic: " .. name .. ": " .. TerminalText.lines(line))
  end
end

return CommandLine
