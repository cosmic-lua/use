--- The database of a program as the page asks for it: `index.json`, which says how its pages lie, and the parts, `0.wasm` and
--- on (`PartedBytes` of host.mjs). `cosmic pack --page` writes them.
--- @tree

local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")

local record Parts
  record Laid
    index: string
    --- The parts, one after another.
    data: string
  end
  --- The parts in `folder`.
  read: function(folder: string): (Laid) | (nil, Failure)
  --- `database` as it is: no page comes before its place, and a start waits for none.
  plain: function(database: string): (Laid) | (nil, Failure)
  --- The file `name` of the folder that `laid` was, or nil and why there is none.
  file: function(laid: Laid, name: string): (string) | (nil, Failure)
end

--- The bytes of a page, and the pages of a part.
local PAGE <const>, PER <const> = 4096, 64
local PART <const> = PAGE * PER

function Parts.read(folder: string): (Parts.Laid) | (nil, Failure)
  local index, why = Fs.read(folder .. "/index.json")
  if index == nil then return nil, why end
  local names, unread = Fs.list(folder)
  if names == nil then return nil, unread end
  local data: mut {string} = {}
  for i = 0, #names - 2 do
    local part, none = Fs.read(folder .. "/" .. tostring(i) .. ".wasm")
    if part == nil then return nil, none end
    data[#data + 1] = part
  end
  return { index = index, data = table.concat(data) }
end

function Parts.plain(database: string): (Parts.Laid) | (nil, Failure)
  local index, why = Json.encode({ size = #database, page = PAGE, per = PER, start = 0, first = Json.array({}) })
  if index == nil then return nil, why end
  return { index = index, data = database }
end

function Parts.file(laid: Parts.Laid, name: string): (string) | (nil, Failure)
  if name == "index.json" then return laid.index end
  local number = math.tointeger(tonumber(name:match("^(%d%d?%d?%d?%d?)%.wasm$")))
  if number == nil or number * PART >= #laid.data then
    return nil, Failure.new(name .. ": there is no such part")
  end
  return laid.data:sub(number * PART + 1, (number + 1) * PART)
end

return Parts
