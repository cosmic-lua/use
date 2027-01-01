--- The comments on all texts, for a list of them and for an agent. A comment is a mark in the file beside its text (lib/drawing.tl). The window program
--- (apps/windows) makes each change, so that a person and several agents can write at once. This module finds comments and names them.
---
--- The name of a comment is that of its text and its id: `plan.md#k3x9a7bq`.

local Drawing = require("lib.drawing")
local Env = require("cosmic.env")
local Failure = require("cosmic.failure")
local Fragment = require("lib.fragment")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Lines = require("lib.lines")
local Shape = require("cosmic.shape")
local String = require("cosmic.string")
local Win = require("lib.win")

local record Comments
  --- A comment, without the text that it is on.
  record Item
    id: string
    closed: boolean
    --- The words that it is on, and their lines, such as `5` or `5,7`. If the words were deleted, the line is that of the place where they were.
    words: string
    deleted: boolean
    lines: string
    --- What finds the words after the text has changed (lib/fragment.tl), or "".
    fragment: string
    says: {Drawing.Said}
  end
  --- A text with comments: its path, and the window that shows it, or "".
  record Text
    path: string
    window: string
    --- Whether the program of that window takes the lines of the person, as an agent does.
    talks: boolean
    comments: {Item}
  end
  --- What the file `comments` has.
  record Open
    texts: {Text}
  end
  --- A comment with its text.
  record Found
    of: Text
    item: Item
    --- The name of the text in the folder of the reader.
    name: string
  end
end

local OPEN <const> = Shape.record_of("Comments.Open")
local MARKS <const> = ".marks.svg"

--- Returns the comments among `marks`, which are on the text `body`.
function Comments.of(marks: {Drawing.Mark}, body: string): {Comments.Item}
  local out: mut {Comments.Item} = {}
  for _, one in ipairs(marks) do
    if one.kind ~= "comment" then continue end
    local on = one.on
    local deleted = on.past == on.from
    out[#out + 1] = {
      id = one.id, closed = one.closed == true, words = on.text, deleted = deleted, lines = Lines.between(body, on.from, math.max(on.past - 1, on.from)),
      fragment = if deleted then "" else Fragment.make(body, on.from, on.past - 1, true) end, says = one.says or {},
    }
  end
  return out
end

--- Returns the path of `name` in the folder `folder`.
local function place(name: string, folder: string): string
  if name == "~" or String.starts_with(name, "~/") then
    name = (Env.get("HOME") or "/home") .. name:sub(2)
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
  local home = Env.get("HOME") or "/home"
  if Fs.within(path, folder) and path ~= folder then
    return path:sub(#folder:gsub("/$", "") + 2)
  end
  return if Fs.within(path, home) and path ~= home then "~" .. path:sub(#home + 1) else path end
end

--- Returns when something was last said about `item`.
local function last_said(item: Comments.Item): string
  local last = item.says[#item.says]
  return if last ~= nil then last.at else "" end
end

--- Returns the comments, the newest first. `where` is a folder, with all files below it, or one text. If it is "", these are the comments on all open
--- windows. A name is one in the folder `folder`. `agent` is the id of the window of an agent that asks: the comments on the transcript of another
--- agent are for that one, so they are left out unless `where` names it. The second result says which files of marks cannot be read.
function Comments.find(where: string, folder: string, agent?: string): ({Comments.Found}, {string}) | (nil, Failure)
  local data, why = Win.read("comments")
  if data == nil then return nil, why end
  local open, wrong = OPEN:decode_into(data)
  if open == nil then return nil, wrong end
  local out: mut {Comments.Found} = {}
  local unread_files: mut {string} = {}
  local function add(of: Comments.Text)
    local name = seen_from(of.path, folder)
    for _, item in ipairs(of.comments) do
      out[#out + 1] = { of = of, item = item, name = name }
    end
  end
  local root = if where ~= "" then place(where, folder) else "" end
  local shown: mut {string: boolean} = {}
  for _, one in ipairs(open.texts) do
    if root == "" or Fs.within(one.path, root) then
      if shown[one.path] ~= true and (agent == nil or not one.talks or one.window == agent or one.path == root) then
        add(one)
      end
    end
    shown[one.path] = true
  end
  if root ~= "" then
    local there = Fs.stat(root)
    if there == nil and shown[root] ~= true then
      return nil, Failure.new(where .. ": there is no such folder, file or window")
    end
    local files: mut {string} = {}
    if there ~= nil and there.kind == "dir" then
      local all, unread = Fs.walk(root, { skip = function(_: string, name: string, kind: Fs.Kind): boolean
        return kind == "dir" and (name:sub(1, 1) == "." or name == "node_modules")
      end })
      if all == nil then return nil, unread end
      for _, name in ipairs(all) do
        if String.ends_with(name, MARKS) then
          files[#files + 1] = (root:gsub("/$", "")) .. "/" .. name:sub(1, -#MARKS - 1)
        end
      end
    elseif there ~= nil then
      files[1] = root
    end
    for _, path in ipairs(files) do
      -- The marks of a text that is gone have nothing to be on.
      local svg, body = Fs.read(path .. MARKS), Fs.read(path)
      if shown[path] == true or svg == nil or body == nil then continue end
      local marks, fault = Drawing.read(svg, body)
      if marks == nil then
        unread_files[#unread_files + 1] = seen_from(path, folder) .. MARKS .. ": " .. tostring(fault)
        continue
      end
      add({ path = path, window = "", talks = false, comments = Comments.of(marks, body) })
    end
  end
  -- Of those from the same second, the first one in its file is first.
  local place_of: mut {Comments.Found: integer} = {}
  for i, one in ipairs(out) do
    place_of[one] = i
  end
  table.sort(out, function(a: Comments.Found, b: Comments.Found): boolean
    local x, y = last_said(a.item), last_said(b.item)
    if x ~= y then return x > y end
    if a.of.path ~= b.of.path then return a.of.path < b.of.path end
    return place_of[a]! < place_of[b]!
  end)
  return out, unread_files
end

--- Returns the name of the agent that this program works for, for its comments, or null for the person. An agent sets the variable AGENT.
local function author(): Json.Value
  local its = if Env.get("AGENT") ~= nil then Win.find(Win.own) else nil end
  return if its ~= nil then Fs.basename(its.name) else Json.null end
end

--- Changes the comment `name`, such as `plan.md#k3x9a7bq`: adds `words` if they are not empty, and closes it or opens it again. Without words and without
--- `closed`, the page shows the comment. A name is one in the folder `folder`. `by` is the agent that writes, if this program does it for one.
function Comments.change(name: string, folder: string, words: string, closed?: boolean, by?: string): (true) | (nil, Failure)
  local text, id = name:match("^(.+)#([%w_-]+)$")
  if text == nil or id == nil then
    return nil, Failure.new((if name == "" then "" else name .. ": " end) .. "write the name of a comment, such as plan.md#k3x9a7bq")
  end
  local what: mut {string: Json.Value} = { path = place(text, folder), id = id, words = words }
  if closed ~= nil then what["closed"] = closed end
  -- To show a comment moves the view, so it is an act.
  if words == "" and closed == nil then
    return Win.act("page", "comment " .. assert(Json.encode(what)))
  end
  what["by"] = by or author()
  return Win.add("comments", assert(Json.encode(what)) .. "\n")
end

--- Adds a comment with `words` on the first place of the text `name` that has `text`. `by` is the agent that writes, if this program does it for one.
function Comments.add(name: string, folder: string, text: string, words: string, by?: string): (true) | (nil, Failure)
  return Win.add("comments", assert(Json.encode({ path = place(name, folder), text = text, words = words, by = by or author() })) .. "\n")
end

--- Returns the text of comments for an agent or a script. Only those that are open, unless `all` is true. `unread` are the files that cannot be read.
function Comments.listed(found: {Comments.Found}, unread: {string}, all?: boolean): string
  local out: mut {string} = {}
  for _, one in ipairs(found) do
    local item = one.item
    if item.closed and all ~= true then continue end
    local rows: mut {string} = { one.name .. "#" .. item.id .. (if item.closed then " (closed)" else "" end) .. " at " .. one.name .. ":" .. item.lines .. " on " .. assert(Json.encode(item.words)) .. (if item.deleted then ", which is deleted" else "" end) }
    for _, said in ipairs(item.says) do
      rows[#rows + 1] = "  " .. (said.by or "the person") .. (if said.at ~= "" then ", " .. said.at else "" end) .. ": " .. said.text:gsub("\n", "\n  ")
    end
    out[#out + 1] = table.concat(rows, "\n") .. "\n"
  end
  for _, one in ipairs(unread) do
    out[#out + 1] = "cannot read " .. one .. "\n"
  end
  return table.concat(out, "\n")
end

return Comments
