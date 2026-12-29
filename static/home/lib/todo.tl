--- The list of the steps of a task, in a code block `todo` that views/todo.tl draws. Each line is one step, after its mark:
---
---     [x] Read the window program
---     [~] Add the view
---     [ ] Test it in the page
---     [!] Publish: needs your passkey
---
--- The first line of the block can have a name after the word `todo`, by which its program finds it again.

local String = require("cosmic.string")

local record Todo
  --- One step. `from` is the first byte of its mark in the text of the block, `at` that of its text, and `rest` is the source after the mark.
  record Step
    state: string
    text: string
    from: integer
    at: integer
    mark: string
    rest: string
  end
  --- A list in a window: its name or "", its text, and the numbers of its first and its last line.
  record List
    name: string
    text: string
    first: integer
    final: integer
  end
end

--- The state that each mark stands for.
local STATES <const>: {string: string} = { [" "] = "waiting", ["~"] = "working", ["x"] = "done", ["X"] = "done", ["!"] = "blocked" }

--- Returns the steps in the text of a block. A line without a mark is a step that waits.
function Todo.steps(text: string): {Todo.Step}
  local out: mut {Todo.Step} = {}
  local at = 1
  for line in String.lines(text) do
    local space, mark, rest = line:match("^(%s*[-*]?%s*)%[([ ~xX!])%](.*)$")
    if space ~= nil and mark ~= nil and rest ~= nil then
      out[#out + 1] = { state = STATES[mark] or "waiting", text = String.trim(rest), from = at + #space, at = at + #space + 3 + #(rest:match("^%s*") or ""), mark = "[" .. mark .. "]", rest = rest }
    elseif String.trim(line) ~= "" then
      local before = line:match("^%s*[-*]%s+") or line:match("^%s*") or ""
      out[#out + 1] = { state = "waiting", text = String.trim(line:sub(#before + 1)), from = at + #before, at = at + #before, mark = "", rest = line:sub(#before + 1) }
    end
    at = at + #line + 1
  end
  return out
end

--- Returns `text` in the form of a block, with one line and one mark for each step.
function Todo.block(text: string): string
  local out: mut {string} = {}
  for _, one in ipairs(Todo.steps(text)) do
    out[#out + 1] = (if one.mark ~= "" then one.mark:lower() else "[ ]" end) .. " " .. one.text
  end
  return table.concat(out, "\n")
end

--- Returns the text of the first step that is in progress.
function Todo.current(text: string): string?
  for _, one in ipairs(Todo.steps(text)) do
    if one.state == "working" then return one.text end
  end
  return nil
end

--- Returns the percentage of the steps that are done.
function Todo.percent(text: string): integer
  local all, done = Todo.steps(text), 0
  for _, one in ipairs(all) do
    if one.state == "done" then done = done + 1 end
  end
  return if #all > 0 then (done * 100) // #all else 0 end
end

--- Returns the last list in the text `body` of a window, or nil if there is none. `name` is a pattern: only a list with
--- such a name counts.
function Todo.last(body: string, name?: string): Todo.List?
  local found: Todo.List? = nil
  local open: mut {string}? = nil
  local its = ""
  local n = 0
  for line in String.lines(body) do
    n = n + 1
    if open ~= nil then
      if line:find("^```%s*$") ~= nil then
        if #open > 0 and (name == nil or its:find("^" .. name .. "$") ~= nil) then
          found = { name = its, text = table.concat(open, "\n"), first = n - #open, final = n - 1 }
        end
        open = nil
      else
        open[#open + 1] = line
      end
    else
      local called = line:match("^```todo%s*(%S*)%s*$")
      if called ~= nil then
        open, its = {}, called
      end
    end
  end
  return found
end

--- Returns the line of `ctl` that replaces the last list in `body` with `block`, or nil if there is no list. With `name`, only a list with that name
--- counts.
function Todo.change(body: string, block: string, name?: string): string?
  local found = Todo.last(body, name)
  if found == nil then return nil end
  local safe = (block:gsub("[\\/]", "\\%0"):gsub("\n", "\\n"))
  return ("edit %d,%dc/%s\\n/"):format(found.first, found.final, safe)
end

--- Returns `text` with the steps in progress set back to waiting.
function Todo.rested(text: string): string
  return (("\n" .. text):gsub("(\n%s*[-*]?%s*)%[~%]", "%1[ ]"):sub(2))
end

return Todo
