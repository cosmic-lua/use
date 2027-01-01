--- Shows a list of steps in this window, in the place of the last one: `todo '[x] Read' '[~] Write' '[ ] Test'`. `[ ]` waits, `[~]` is in progress,
--- `[x]` is done, and `[!]` needs you. Without words, it reads the steps from the standard input, one on each line (lib/todo.tl).

local Env = require("cosmic.env")
local Fs = require("cosmic.fs")
local Stream = require("cosmic.stream")
local String = require("cosmic.string")
local Todo = require("lib.todo")
local Win = require("lib.win")

local block = Todo.block(if arg[1] ~= nil then table.concat(arg, "\n") else assert(Stream.read_all(Stream.from_fd(0))) end)
if Env.get("REPORTS") == "print" then
  -- An agent runs this line, and reads its output.
  assert(Fs.stdout:write(block .. "\n"))
else
  local body = assert(Win.read(Win.own .. "/body"))
  local change = Todo.change(body, block)
  if change == nil then
    assert(Win.add(Win.own .. "/cons", (if body == "" or String.ends_with(body, "\n") then "" else "\n" end) .. "```todo\n" .. block .. "\n```\n"))
  end
  Win.does(Win.own, "view" .. (if change ~= nil then "\n" .. change else "" end))
end
