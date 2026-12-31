--- What the log of a conversation tells (`ID/log` of /mnt/agent, [`cosmic.agent.files`]), as the text of a window. All that show one conversation read
--- the same lines, so they show the same. The time is on a line of its own before each text for the agent and before each answer. The window shows it as
--- `5m ago`.
---
---     local told = Told.new()
---     for line in lines do told:take(line) end
---     print(told:text())

local Json = require("cosmic.json")
local String = require("cosmic.string")
local Win = require("lib.win")

--- A call that waits for a yes.
local record Question
  id: string
  --- The call, as Markdown.
  says: string
end

local class Told
  --- The parts of the transcript, with an empty line between two of them.
  parts: mut {string}
  --- The answer that comes now, and what the agent did since its last words.
  mut words: mut {string}
  mut steps: mut {string}
  mut questions: mut {Question}
  --- Whether the next line of the agent begins its answer.
  mut begins: boolean
  --- Whether the agent answers now, and why the last answer has no normal end: `stopped`, or a failure.
  mut works: boolean
  mut why?: string
  --- The last text for the agent.
  mut asked: string

  --- Puts the words of the answer so far with the parts.
  function said(self)
    local words = String.trim(table.concat(self.words))
    self.words = {}
    if words ~= "" then self.parts[#self.parts + 1] = words end
  end

  --- Puts what the agent did with the parts, as one block `steps` (views/steps.tl).
  function did(self)
    if #self.steps == 0 then return end
    self.parts[#self.parts + 1] = "```steps\n" .. table.concat(self.steps, "\n") .. "\n```"
    self.steps = {}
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

  --- Takes the next line. One that is no object is left out.
  function take(self, line: string)
    local one, _ = Json.decode_object(line)
    if one == nil then return end
    local function field(name: string): string return Json.string_of(one[name]) or "" end
    local kind, text = field("kind"), field("text")
    local function time()
      local at = field("at"):match("^[%d-]+T[%d:]+")
      if at ~= nil then self.parts[#self.parts + 1] = at .. "Z" end
    end
    if self.begins and (kind == "reply" or kind == "call") then
      self.begins = false
      time()
    end
    if kind == "ask" then
      self:said()
      self:did()
      self.begins = true
      time()
      -- Another agent or program says in the first line who it is.
      local name, _, message = Win.sender(text)
      local from = if name ~= nil then "[" .. name .. "](<" .. (if name:sub(1, 1) == "+" then "~/" .. name else name end) .. ">): " else "" end
      local quoted = "> " .. from .. String.trim(message or text):gsub("\n", "\n> ")
      self.parts[#self.parts + 1] = quoted
      self.works, self.why, self.asked = true, nil, text
    elseif kind == "reply" then
      -- An answer that is only space does not part two steps.
      if String.trim(text) ~= "" then self:did() end
      self.words[#self.words + 1] = text
    elseif kind == "call" or kind == "question" then
      local input = one["input"]
      local call = field("name") .. " " .. (if input ~= nil then assert(Json.encode(input)) else "" end)
      if kind == "call" then
        self:said()
        -- The agent says in the title what a program of `run` is for.
        local title = Json.string_of((Json.object_of(input) or {})["title"]) or ""
        local ran = if title ~= "" then "ran " .. (title:gsub("%s+", " ")) else "ran " .. String.as_utf8(call:sub(1, 200)) end
        self.steps[#self.steps + 1] = ran
      else
        self:answered(field("id"))
        local question: Question = { id = field("id"), says = "`` " .. String.as_utf8(call:sub(1, 500)) .. " ``" }
        self.questions[#self.questions + 1] = question
      end
    elseif kind == "decision" then
      self:answered(field("id"))
    elseif kind == "result" then
      self:answered(field("id"))
      if one["is_error"] == true then
        self:said()
        -- What the program printed comes before its error.
        local why = ("\n" .. text):match(".*\nError: ([^\n]*)") or text:match("^[^\n]*") or ""
        local fault = "failed: " .. String.as_utf8(why:sub(1, 200))
        self.steps[#self.steps + 1] = fault
      end
    elseif kind == "end" then
      self:said()
      self:did()
      self.questions, self.works = {}, false
      self.why = Json.string_of(one["why"])
      if self.why == "stopped" then
        self.parts[#self.parts + 1] = "*stopped*"
      elseif self.why ~= nil then
        self.parts[#self.parts + 1] = "**The turn failed:** " .. self.why!
      end
    end
  end

  --- Returns the transcript as Markdown, with the calls that wait for a yes and their buttons at the end.
  function text(self): string
    local out: mut {string} = { table.unpack(self.parts) }
    -- Only one of the two is there: words put the steps before them with the parts, and steps the words.
    if #self.steps > 0 then
      out[#out + 1] = "```steps\n" .. table.concat(self.steps, "\n") .. "\n```"
    end
    local words = String.trim(table.concat(self.words))
    if words ~= "" then out[#out + 1] = words end
    for _, one in ipairs(self.questions) do
      out[#out + 1] = "**May the agent do this?** " .. one.says .. "\n\n[Allow](<!allow " .. one.id .. ">) [Deny](<!deny " .. one.id .. ">)"
    end
    return table.concat(out, "\n\n")
  end
end

local record Module
  type Told = Told
  --- Returns the text of a conversation that has no lines yet.
  new: function(): Told
end

function Module.new(): Told
  return { parts = {}, words = {}, steps = {}, questions = {}, begins = false, works = false, why = nil, asked = "" }
end

return Module
