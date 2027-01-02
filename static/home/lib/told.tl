--- What the log of a conversation tells (`ID/log` of /mnt/agent, [`cosmic.agent.srv`]), as the text of a window. All that show one conversation read
--- the same lines, so they show the same.
---
---     local told = Told.new()
---     for line in lines do told:take(line) end
---     print(told:text())
---
--- What the agent does between two texts is one outline (views/steps.tl), with a time at the end of each action that took a second or more. If the agent
--- has a list of steps, the list stays where it began, and the actions are below their steps. After the answer, one line says when it ended and how long it took.

local Clock = require("cosmic.clock")
local Json = require("cosmic.json")
local String = require("cosmic.string")
local Time = require("cosmic.time")
local Todo = require("lib.todo")
local Win = require("lib.win")

--- A call that waits for a yes.
local record Question
  id: string
  --- The call, as Markdown.
  says: string
end

--- A call of the agent.
local record Action
  id: string
  --- What it is for, as Markdown.
  title: string
  --- When it began and ended, by the log.
  began?: integer
  mut ended?: integer
  --- When this program read of it, by the clock of this machine: that of the log can be another one.
  came: integer
  --- Whether the result is there, its first line, and why it failed.
  mut over: boolean
  mut out: string
  mut why?: string
end

--- A part of an answer: words, or the actions between two texts.
local record Item
  words?: string
  actions?: mut {Action}
end

--- The list of steps of an answer, and what the agent did and said at each step, by the key of the step ([`keys_of`]).
local record List
  mut text: string
  did: mut {string: mut {Item}}
  --- The step that the agent was at last.
  mut at: string
end

--- A list that the agent wrote after the line `line` of the log.
local record Written
  line: integer
  text: string
end

--- What an answer used of its model. An answer that used more of them has the one that read most.
local record Spent
  --- When it ended, as in the log.
  at: string
  model: string
  input: integer
  output: integer
  cached: integer
  --- The price in dollars of all models, by the price list.
  cost: number
  --- The tokens in the conversation after the answer. If `about` is true, this is the mean of its calls of the model.
  held: integer
  about: boolean
  --- How many tokens the model can hold, or 0.
  holds: integer
end

--- How many actions of the present step show while the agent works.
local LAST <const> = 3
--- An action shows its time, and that it runs, from here on.
local SECOND <const> = 1000000000

--- Returns how long something took, such as `7s` or `2m 5s`, or "" below a second.
local function took(from?: integer, to?: integer): string
  if from == nil or to == nil or to - from < SECOND then return "" end
  local seconds = (to - from) // SECOND
  if seconds < 60 then return tostring(seconds) .. "s" end
  if seconds < 3600 then
    return tostring(seconds // 60) .. "m" .. (if seconds % 60 > 0 then " " .. tostring(seconds % 60) .. "s" else "" end)
  end
  return tostring(seconds // 3600) .. "h" .. (if seconds % 3600 >= 60 then " " .. tostring((seconds % 3600) // 60) .. "m" else "" end)
end
--- Returns `words` with what follows them after a dot, if there is something.
local function with(words: string, more: string): string
  return if more == "" then words else words .. " · " .. more end
end

--- Returns the time of a line of the log.
local function instant(at: string): integer?
  local its, _ = Time.parse_rfc3339(at)
  return its
end

--- Returns `text` as code in one line.
local function code(text: string): string
  local line = String.as_utf8(text:gsub("%s+", " "):sub(1, 160)):gsub("`", "'")
  return if String.trim(line) == "" then "" else "`" .. String.trim(line) .. "`" end
end

--- What a call is about, in the order in which it counts.
local MAIN <const>: {string} = { "command", "code", "file_path", "path", "pattern", "query", "url" }

--- Returns the tool and what its call is about in one line, or nil if the input has none of these.
local function brief(name: string, input: {string: Json.Value}): string?
  for _, key in ipairs(MAIN) do
    local its = Json.string_of(input[key])
    if its ~= nil and its:find("%S") ~= nil then
      return name .. " " .. String.trim((its:gsub("%s+", " ")))
    end
  end
  return nil
end

--- Returns the sign of an action, which opens its output.
local function sign(one: Action, now: integer): string
  if not one.over then return if now - one.came >= SECOND then "●" else "·" end end
  return "[" .. (if one.why ~= nil then "✗" else "✓" end) .. "](<!output " .. one.id .. ">)"
end

--- Adds the lines of several actions, each with its error.
local function each(out: mut {string}, actions: {Action}, from: integer, pad: string, now: integer)
  for i = from, #actions do
    local one = actions[i]!
    table.insert(out, pad .. sign(one, now) .. " " .. with(one.title, took(one.began, one.ended)))
    if one.why ~= nil then table.insert(out, pad .. "  " .. one.why!) end
  end
end

--- Adds the actions as one line that opens. While they go on (`live`), the line has the last one.
local function folded(out: mut {string}, actions: {Action}, pad: string, now: integer, live: boolean)
  local last = actions[#actions]!
  if #actions == 1 then
    if not last.over then
      table.insert(out, pad .. sign(last, now) .. " " .. last.title)
      return
    end
    table.insert(out, pad .. "▸ " .. with(last.title, took(last.began, last.ended)))
    table.insert(out, pad .. "  " .. sign(last, now) .. " " .. (last.why or (if last.out ~= "" then last.out else "no output" end)))
    return
  end
  local failed = 0
  for _, one in ipairs(actions) do
    if one.why ~= nil then failed = failed + 1 end
  end
  local all = tostring(#actions) .. " actions" .. (if failed > 0 then ", " .. tostring(failed) .. " failed" else "" end)
  table.insert(out, pad .. "▸ " .. (if live then all .. " · " .. last.title else with(all, took(actions[1]!.began, last.ended)) end))
  each(out, actions, 1, pad .. "  ", now)
end

--- Returns the lines of an outline as a block.
local function block(lines: {string}): string
  return "```steps\n" .. table.concat(lines, "\n") .. "\n```"
end

--- Returns the key of each step in the list of what was done: its text, with a number if an earlier step has the same text.
local function keys_of(steps: {Todo.Step}): mut {string}
  local out, count: mut {string}, mut {string: integer} = {}, {}
  for i, one in ipairs(steps) do
    local n = (count[one.text] or 0) + 1
    count[one.text] = n
    out[i] = if n == 1 then one.text else one.text .. "\n" .. tostring(n) end
  end
  return out
end

local class Told
  --- The parts of the transcript, with an empty line between two of them.
  parts: mut {string}
  --- The answer that comes now: its words since the last action, and what was before. Since the list began, all goes to its steps.
  mut words: mut {string}
  mut items: mut {Item}
  mut list?: List
  --- How many of `items` are before the list.
  mut above: integer
  mut questions: mut {Question}
  --- Whether the agent answers now, and why the last answer has no normal end: `stopped`, or a failure.
  mut works: boolean
  mut why?: string
  --- The last text for the agent, and when it came.
  mut asked: string
  mut began?: integer
  --- The number of the last line, and the lists that the agent wrote after later ones.
  mut line: integer
  --- What each answer used, and what the last one used until now, with its actions.
  spent: mut {Spent}
  mut using?: Spent
  mut acted: integer
  mut written: mut {Written}

  --- Returns the items to which the next one belongs.
  function here(self): mut {Item}
    local list = self.list
    if list == nil then return self.items end
    local its = list.did[list.at] or {}
    list.did[list.at] = its
    return its
  end

  --- Puts the words of the answer so far before the next action.
  function said(self)
    local words = String.trim(table.concat(self.words))
    self.words = {}
    if words == "" then return end
    local its = self:here()
    table.insert(its, { words = words })
  end

  --- Takes the question `id` away.
  function answered(self, id: string)
    for i, one in ipairs(self.questions) do
      if one.id == id then
        table.remove(self.questions, i)
        return
      end
    end
  end

  --- Calls `does` with the action `id`, if it is there.
  function find(self, id: string, does: function(Action))
    local function look(items: {Item})
      for _, item in ipairs(items) do
        for _, one in ipairs(item.actions or {}) do
          if one.id == id then does(one) end
        end
      end
    end
    look(self.items)
    if self.list == nil then return end
    for _, items in pairs(self.list!.did) do
      look(items)
    end
  end

  --- Takes the new list of steps `text`.
  function lists(self, text: string)
    if not self.works then return end
    local old = self.list
    if old == nil then
      self:said()
      self.above = #self.items
    end
    local list: List = old or { text = "", did = {}, at = "" }
    local steps = Todo.steps(text)
    local before, now = keys_of(Todo.steps(list.text)), keys_of(steps)
    local there: mut {string: boolean} = {}
    for _, one in ipairs(now) do
      there[one] = true
    end
    -- What was done at a step with other words now stays at its place.
    for i, one in ipairs(before) do
      local its = list.did[one]
      if its == nil or there[one] == true then continue end
      local to = now[math.min(i, #now)]
      if to == nil then continue end
      local joined: mut {Item} = { table.unpack(its) }
      for _, item in ipairs(list.did[to] or {}) do
        joined[#joined + 1] = item
      end
      list.did[to], list.did[one] = joined, nil
      if list.at == one then list.at = to end
    end
    list.text = text
    if there[list.at] ~= true then list.at = now[1] or "" end
    for i, one in ipairs(steps) do
      if one.state == "working" then
        list.at = now[i]!
        break
      end
    end
    self.list = list
  end

  --- Takes the lists that the agent wrote before the line `line`.
  function catches(self, line: integer)
    while self.written[1] ~= nil and self.written[1]!.line < line do
      self:lists(table.remove(self.written, 1)!.text)
    end
  end

  --- Takes the next line. One that is no object is left out.
  function take(self, line: string)
    local one, _ = Json.decode_object(line)
    if one == nil then return end
    local number = Json.integer_of(one["line"]) or (self.line + 1)
    self:catches(number)
    self.line = number
    local function field(name: string): string return Json.string_of(one[name]) or "" end
    local kind, text, at = field("kind"), field("text"), instant(field("at"))
    if kind == "ask" then
      self:ends()
      -- Another agent or program says in the first line who it is.
      local name, _, message = Win.sender(text)
      local from = if name ~= nil then "[" .. name .. "](<" .. (if name:sub(1, 1) == "+" then "~/" .. name else name end) .. ">): " else "" end
      local quoted = "> " .. from .. String.trim(message or text):gsub("\n", "\n> ")
      table.insert(self.parts, quoted)
      self.works, self.why, self.asked, self.began = true, nil, text, at
      self.using, self.acted = nil, 0
    elseif kind == "reply" then
      self.words[#self.words + 1] = text
    elseif kind == "call" or kind == "question" then
      local input = one["input"]
      local call = field("name") .. " " .. (if input ~= nil then assert(Json.encode(input)) else "" end)
      if kind == "call" then
        -- Words that are only space do not part two actions.
        self:said()
        self.acted = self.acted + 1
        local its = self:here()
        -- The agent says in the title what a program of `run` is for.
        local given = Json.object_of(input) or {}
        local title = String.trim(((Json.string_of(given["title"]) or ""):gsub("%s+", " ")))
        local action: Action = { id = field("id"), title = if title ~= "" then title else code(brief(field("name"), given) or call) end, began = at, came = Clock.now_ns(), over = false, out = "" }
        local last = its[#its]
        if last ~= nil and last.actions ~= nil then
          table.insert(last.actions!, action)
        else
          table.insert(its, { actions = { action } })
        end
      else
        self:answered(field("id"))
        local question: Question = { id = field("id"), says = "`` " .. String.as_utf8(call:sub(1, 500)) .. " ``" }
        self.questions[#self.questions + 1] = question
      end
    elseif kind == "decision" then
      self:answered(field("id"))
    elseif kind == "result" then
      self:answered(field("id"))
      self:find(field("id"), function(action)
        action.over, action.ended = true, at
        action.out = code(String.trim(text):match("^[^\n]*") or "")
        if one["is_error"] == true then
          -- What the program printed comes before its error.
          local why = ("\n" .. text):match(".*\nError: ([^\n]*)") or text:match("^[^\n]*") or ""
          action.why = code(why)
          if action.why == "" then action.why = "it failed" end
        end
      end)
    elseif kind == "usage" then
      local function count(name: string): integer return Json.integer_of(one[name]) or 0 end
      local input, output, cached = count("input"), count("output"), count("cache_read") + count("cache_write")
      local price = one["cost_usd"]
      local held, last = Json.integer_of(one["held"]), self.using
      local cost = (if price is number then price else 0 end) + (if last ~= nil then last.cost else 0 end)
      if last == nil or input + cached >= last.input + last.cached then
        self.using = { at = field("at"), model = field("model"), input = input, output = output, cached = cached, cost = cost,
          held = held or ((input + cached + output) // (self.acted + 1)), about = held == nil and self.acted > 0, holds = count("context") }
      else
        self.using = { at = last.at, model = last.model, input = last.input, output = last.output, cached = last.cached, cost = cost,
          held = last.held, about = last.about, holds = last.holds }
      end
    elseif kind == "end" then
      if self.using ~= nil then table.insert(self.spent, self.using!) end
      self.why = Json.string_of(one["why"])
      local began = self.began
      self:ends()
      if self.why ~= nil and self.why ~= "stopped" then
        table.insert(self.parts, "**The turn failed:** " .. self.why!)
      end
      local all: mut {string} = {}
      if at ~= nil then all[1] = (field("at"):match("^[%d-]+T[%d:]+") or "") .. "Z" end
      if took(began, at) ~= "" then all[#all + 1] = took(began, at) end
      if self.why == "stopped" then all[#all + 1] = "stopped" end
      if #all > 0 then
        table.insert(self.parts, "```quiet\n" .. table.concat(all, " · ") .. "\n```")
      end
    end
  end

  --- Returns the list of steps with what was done at each.
  function outline(self, now: integer): string
    local list = self.list!
    local steps, done = Todo.steps(list.text), 0
    for _, one in ipairs(steps) do
      if one.state == "done" then done = done + 1 end
    end
    local out: mut {string} = {}
    local share = tostring(done) .. "/" .. tostring(#steps)
    if self.works then
      out[1] = "▾ " .. share
    else
      out[1] = "▸ " .. (if done == #steps then tostring(done) .. (if done == 1 then " step" else " steps" end) .. " done" else "stopped at " .. share end)
    end
    local keys = keys_of(steps)
    for n, step in ipairs(steps) do
      local state = if step.state == "working" and not self.works then "waiting" else step.state end
      table.insert(out, "  " .. (if state == "done" then "✓" elseif state == "working" then "●" elseif state == "blocked" then "?" else "○" end) .. " " .. step.text)
      local items = list.did[keys[n]!] or {}
      for i, item in ipairs(items) do
        if item.words ~= nil then
          for line in String.lines(item.words!) do
            -- A fence would end the block.
            if String.trim(line) ~= "" and line:find("^%s*```") == nil then
              table.insert(out, "      " .. String.trim(line))
            end
          end
          continue
        end
        local actions = item.actions!
        if self.works and keys[n] == list.at and i == #items then
          local from = math.max(#actions - LAST + 1, 1)
          if from > 1 then table.insert(out, "      · " .. tostring(from - 1) .. " before") end
          each(out, actions, from, "      ", now)
        else
          folded(out, actions, "      ", now, false)
        end
      end
    end
    return block(out)
  end

  --- Returns the parts of the answer that comes now, or of the one that has just ended.
  function answer(self, now: integer): mut {string}
    local out: mut {string} = {}
    for i, item in ipairs(self.items) do
      if self.list ~= nil and i == self.above + 1 then table.insert(out, self:outline(now)) end
      if item.words ~= nil then
        table.insert(out, item.words!)
        continue
      end
      local lines: mut {string} = {}
      folded(lines, item.actions!, "", now, self.works and i == #self.items and #self.words == 0 and self.list == nil)
      table.insert(out, block(lines))
    end
    if self.list ~= nil and self.above >= #self.items then table.insert(out, self:outline(now)) end
    local words = String.trim(table.concat(self.words))
    if words ~= "" then table.insert(out, words) end
    return out
  end

  --- Ends the answer, and puts it with the parts.
  function ends(self)
    self.works, self.questions = false, {}
    for _, part in ipairs(self:answer(Clock.now_ns())) do
      table.insert(self.parts, part)
    end
    self.words, self.items, self.list, self.above, self.began = {}, {}, nil, 0, nil
  end

  --- Returns how far the list of steps is, such as `2/3`, or "" without one.
  function share(self): string
    if self.list == nil then return "" end
    local steps, done = Todo.steps(self.list!.text), 0
    for _, one in ipairs(steps) do
      if one.state == "done" then done = done + 1 end
    end
    return tostring(done) .. "/" .. tostring(#steps)
  end

  --- Returns how full the context is, such as `27%` or `82% full`, or "" if it is almost empty or unknown. `~` is for an estimate.
  function full(self): string
    local last = self.spent[#self.spent]
    if last == nil or last.holds <= 0 then return "" end
    local percent = math.min((last.held * 100) // last.holds, 100)
    if percent < 10 then return "" end
    return (if last.about then "~" else "" end) .. tostring(percent) .. "%" .. (if percent >= 75 then " full" else "" end)
  end

  --- Returns the step that the agent is at, or "".
  function step(self): string
    return if self.list ~= nil and self.works then Todo.current(self.list!.text) or "" else "" end
  end

  --- Returns the transcript as Markdown, with the calls that wait for a yes and their buttons at the end.
  function text(self): string
    local out: mut {string} = { table.unpack(self.parts) }
    for _, part in ipairs(self:answer(Clock.now_ns())) do
      table.insert(out, part)
    end
    for _, one in ipairs(self.questions) do
      table.insert(out, "**May the agent do this?** " .. one.says .. "\n\n[Allow](<!allow " .. one.id .. ">) [Deny](<!deny " .. one.id .. ">)")
    end
    return table.concat(out, "\n\n")
  end
end

local record Module
  type Told = Told
  type Spent = Spent
  --- Returns the text of a conversation that has no lines yet.
  new: function(): Told
  took: function(from?: integer, to?: integer): string
end

Module.took = took

function Module.new(): Told
  return { parts = {}, words = {}, items = {}, list = nil, above = 0, questions = {}, works = false, why = nil, asked = "", began = nil, line = 0, spent = {}, using = nil, acted = 0, written = {} }
end

return Module
