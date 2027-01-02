--- The comments on all texts, for a list of them and for an agent. A comment is a mark with a conversation (lib/pins.tl). This module finds comments and
--- names them.
---
--- The name of a comment is that of its text and its id: `plan.md#k3x9a7bq`. The id is enough to find it.

local Bytes = require("lib.bytes")
local Env = require("cosmic.env")
local Failure = require("cosmic.failure")
local Fragment = require("lib.fragment")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Lines = require("lib.lines")
local Pins = require("lib.pins")
local Quote = require("lib.quote")
local String = require("cosmic.string")
local Win = require("lib.win")

local record Comments
  record Found
    id: string
    --- The name of its text in the folder of the reader, or that of its window if the text is not in a file.
    name: string
    --- What a link to the text has, or "" for a window without a name.
    link: string
    closed: boolean
    --- The words that it is on, and their lines, such as `5` or `5,7`. If the words were deleted, the line is that of the place where they were.
    words: string
    deleted: boolean
    lines: string
    --- What finds the words after the text has changed (lib/fragment.tl), or "".
    fragment: string
    --- The address of the text as it was when the comment was made, or nil if it was not kept.
    old?: string
    --- The words that it suggests instead, or "" to delete the others.
    edit?: string
    says: {Pins.Said}
  end
end

--- A text that a window shows.
local record Shown
  window: string
  --- Its path for a mark, and the one that its tag names, or "".
  path: string
  named: string
  --- Its path in /mnt/acme. A mark is there if the text had no file at that time.
  own: string
end

--- Returns the path of `name` in the folder `folder`.
local function place(name: string, folder: string): string
  if name == "~" or String.starts_with(name, "~/") then
    name = (Env.get("HOME") or "/machine") .. name:sub(2)
  end
  local out: mut {string} = {}
  for part in (if String.starts_with(name, "/") then name else folder .. "/" .. name end):gmatch("[^/]+") do
    if part == ".." then
      table.remove(out)
    elseif part ~= "." then
      out[#out + 1] = part
    end
  end
  return "/" .. table.concat(out, "/")
end

--- Returns the name of `path` for a reader in the folder `folder`.
local function seen_from(path: string, folder: string): string
  local home = Env.get("HOME") or "/machine"
  if Fs.within(path, folder) and path ~= folder then
    return path:sub(#folder:gsub("/$", "") + 2)
  end
  return if Fs.within(path, home) and path ~= home then "~" .. path:sub(#home + 1) else path end
end

--- Returns the texts of all windows. A text that is in no file, such as the output of a program, is in /mnt/acme.
local function windows(): ({Shown}) | (nil, Failure)
  local rows, why = Win.all()
  if rows == nil then return nil, why end
  local out: mut {Shown} = {}
  for i, one in ipairs(rows) do
    local named = if one.name ~= "" then place(one.name, Env.get("HOME") or "/machine") else "" end
    local own = Win.AT .. "/" .. one.id .. "/body"
    local prints = named == "" or Fs.basename(named):sub(1, 1) == "+" or named:find(":%d[%d,]*%+%w+$") ~= nil
    out[i] = { window = one.id, path = if prints then own else named end, named = named, own = own }
  end
  return out
end

--- Returns the window of the text that `name` is in the folder `folder`, if there is one. `name` can also be the id of the window, and `+Claude` is enough for the only
--- one with that name.
local function shown_as(all: {Shown}, name: string, folder: string): Shown?
  local path = place(name, folder)
  for _, one in ipairs(all) do
    if one.window == name or one.path == path or one.named == path or one.own == path then
      return one
    end
  end
  for _, one in ipairs(all) do
    if name:sub(1, 1) == "+" and Fs.basename(one.named) == name then return one end
  end
  return nil
end

--- Returns the text at `path`, or that of its window `its`, which can have changes that are not saved.
local function text_of(its: Shown?, path: string): (string) | (nil, Failure)
  if its ~= nil then return Win.read(its.window .. "/body") end
  local data, why = Fs.read(path)
  if data == nil then return nil, why end
  -- The places of a comment count in the text that a window shows.
  return Bytes.text(data) or data
end

--- Returns whether the program of the window `id` takes the lines of the person, as an agent does.
local function talks(id: string): boolean
  local its, _ = Win.read(id .. "/consctl")
  return its ~= nil and its:find("fieldon", 1, true) ~= nil
end

--- Returns the comments, the newest first, and with `closed` also the closed ones. `where` is a folder, with all files below it, or one text. If it is "", these
--- are the comments on all open windows. A name is one in the folder `folder`. `agent` is the id of the window of an agent that asks: the comments on the
--- transcript of another agent are for that one, so they are left out unless `where` names it.
function Comments.find(where: string, folder: string, closed: boolean, agent?: string): ({Comments.Found}) | (nil, Failure)
  local all, why = windows()
  if all == nil then return nil, why end
  local root = if where ~= "" then place(where, folder) else "" end
  local only: Shown? = nil
  if where ~= "" and Fs.stat(root) == nil then
    only = shown_as(all, where, folder)
    if only == nil then
      return nil, Failure.new(where .. ": there is no such folder, file or window")
    end
    root = only.path
  end
  local marks, late = Pins.all("open")
  if marks == nil then return nil, late end
  local wanted: mut {Pins.Mark} = { table.unpack(marks) }
  if closed then
    local old, unread = Pins.all("closed")
    if old == nil then return nil, unread end
    for _, one in ipairs(old) do
      wanted[#wanted + 1] = one
    end
  end
  --- What a path has: its window, its text, and whether its comments are left out.
  local record Its
    shown?: Shown
    body?: string
    skips: boolean
  end
  local known: mut {string: Its} = {}
  local function look(path: string): Its
    local its = shown_as(all, path, "/")
    if root == "" and its == nil then return { skips = true } end
    local inside = Fs.within(path, root) or (its ~= nil and (its == only or (its.named ~= "" and Fs.within(its.named, root))))
    if root ~= "" and not inside then return { skips = true } end
    if agent ~= nil and its ~= nil and its.window ~= agent and only == nil and its.path ~= its.named and talks(its.window) then
      return { skips = true }
    end
    local body, _ = text_of(its, path)
    return { shown = its, body = body, skips = false }
  end
  local record Row
    found: Comments.Found
    at: string
    path: string
    from: integer
  end
  local rows: mut {Row} = {}
  for _, mark in ipairs(wanted) do
    local last = mark.said[#mark.said]
    if last == nil then continue end
    local its = known[mark.path] or look(mark.path)
    known[mark.path] = its
    if its.skips then continue end
    local body, on, shown = its.body or "", mark.on, its.shown
    local found = Quote.find(body, on)
    local from, past = math.min(on.offset, #body) + 1, 0
    if found ~= nil then from, past = found.from, found.past end
    local deleted = past <= from
    local named = if shown ~= nil then shown.named else mark.path end
    rows[#rows + 1] = {
      at = last.at, path = mark.path, from = from,
      found = {
        id = mark.id, name = if named ~= "" then seen_from(named, folder) else shown!.window end, link = named, closed = mark.state == "closed",
        words = on.quote, deleted = deleted, lines = if its.body ~= nil then Lines.between(body, from, math.max(past - 1, from)) else tostring(on.line) end,
        fragment = if deleted then "" else Fragment.make(body, from, past - 1, true) end, old = Pins.old(mark), edit = mark.edit, says = mark.said,
      },
    }
  end
  -- Of those from the same second, the first one in its text is first.
  table.sort(rows, function(a: Row, b: Row): boolean
    if a.at ~= b.at then return a.at > b.at end
    if a.path ~= b.path then return a.path < b.path end
    if a.from ~= b.from then return a.from < b.from end
    return a.found.id < b.found.id
  end)
  local out: mut {Comments.Found} = {}
  for i, one in ipairs(rows) do
    out[i] = one.found
  end
  return out
end

--- Returns the path that a mark has for the text of the window `id`, or nil if there is no such window.
function Comments.path(id: string): string?
  local all, _ = windows()
  for _, one in ipairs(all or {}) do
    if one.window == id then return one.path end
  end
  return nil
end

--- Returns the name of the agent that this program works for, for its comments, or nil for the person. An agent sets the variable AGENT.
function Comments.author(): string?
  local its = if Env.get("AGENT") ~= nil then Win.find(Win.own) else nil end
  return if its ~= nil then Fs.basename(its.name) else nil end
end

--- Changes the comment `name`, such as `plan.md#k3x9a7bq`: adds `words` if they are not empty, and closes it or opens it again. Without words and without
--- `closed`, the page shows the comment. `by` is the agent that writes, if this program does it for one.
function Comments.change(name: string, words: string, closed?: boolean, by?: string): (true) | (nil, Failure)
  local id = name:match("^.*#(%w+)$") or name:match("^%w+$")
  if id == nil then
    return nil, Failure.new((if name == "" then "" else name .. ": " end) .. "write the name of a comment, such as plan.md#k3x9a7bq")
  end
  if Pins.one(id) == nil then return nil, Failure.new("there is no comment " .. name) end
  -- To show a comment moves the view, so it is an act.
  if words == "" and closed == nil then
    return Win.act("page", "comment " .. id)
  end
  if words ~= "" then
    local ok, why = Pins.say(id, words, by or Comments.author())
    if ok == nil then return nil, why end
  end
  -- An answer opens the comment.
  if closed == nil or (words ~= "" and not closed) then return true end
  return Pins.set(id, if closed then "closed" else "open" end)
end

--- Adds a comment with `words` on the first place of the text `name` that has `text`. Returns its id. `by` is the agent
--- that writes, if this program does it for one. `edit` is what it suggests instead of `text`.
function Comments.add(name: string, folder: string, text: string, words: string, by?: string, edit?: string): (string) | (nil, Failure)
  if String.trim(words) == "" then
    if edit == nil then return nil, Failure.new("write some words") end
    words = "I suggest this edit."
  end
  local all, why = windows()
  if all == nil then return nil, why end
  local its = shown_as(all, name, folder)
  local path = if its ~= nil then its.path else place(name, folder) end
  local body, unread = text_of(its, path)
  if body == nil then return nil, unread end
  local from, last = body:find(text, 1, true)
  local on = if from ~= nil and last ~= nil then Quote.at(body, from - 1, last + 1) else nil end
  if on == nil then return nil, Failure.new(name .. " does not contain the text " .. text) end
  -- `Apply` puts the new words in the place of these ones, so they must be the same.
  if edit ~= nil and on.quote ~= text then
    return nil, Failure.new("begin and end the words to replace with a letter or a sign, and not with a space or a line break")
  end
  return Pins.make({ path = path, by = by or Comments.author(), on = on, text = words, edit = edit })
end

--- Returns the text of comments for an agent or a script.
function Comments.listed(found: {Comments.Found}): string
  local out: mut {string} = {}
  for _, item in ipairs(found) do
    local rows: mut {string} = { item.name .. "#" .. item.id .. (if item.closed then " (closed)" else "" end) .. " at " .. item.name .. ":" .. item.lines .. " on " .. assert(Json.encode(item.words)) .. (if item.deleted then ", which is deleted" else "" end) .. (if item.old ~= nil then ", old text in " .. item.old! else "" end) }
    if item.edit ~= nil then
      rows[#rows + 1] = "  suggests instead: " .. assert(Json.encode(item.edit))
    end
    for _, said in ipairs(item.says) do
      rows[#rows + 1] = "  " .. (said.by or "the person") .. (if said.at ~= "" then ", " .. said.at else "" end) .. ": " .. said.text:gsub("\n", "\n  ")
    end
    out[#out + 1] = table.concat(rows, "\n") .. "\n"
  end
  return table.concat(out, "\n")
end

return Comments
