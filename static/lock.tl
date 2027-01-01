--- Encrypts the disk of a machine: `lock.tl FROM TO`. It copies the disk FROM to the new file TO, history included, and compares the files of both. The first 32
--- bytes of the standard input are the key, which is stored nowhere. Without them the copy is not encrypted. No other program can have the disk open.
---
--- With the folder of an app, `lock.tl FROM TO FOLDER`, it then writes `ready` and waits for the text of locked.json, names the copy FOLDER/locked.db, and writes
--- FOLDER/locked.json. That file makes the copy valid, so the app opens the copy from then on, and deletes the original. With that text the app gets the key again
--- (mac/Sources/Host/Enclave.swift). If the app ends before `ready`, the text does not come, and nothing is locked: the person can have changed the original since.
--- Each run needs another name for TO, because an earlier run can still go on without its app. The page does the same itself (static/lock.js).

local Fs = require("cosmic.fs")
local String = require("cosmic.string")
local Volume = require("cosmic.volume")

--- The places of the original and the copy in this program.
local OLD <const>, NEW <const> = "/old", "/new"

--- Stops with an error if the entry `name` is not the same in both volumes.
local function compare(name: string)
  local old, new = assert(Fs.lstat(OLD .. name)), assert(Fs.lstat(NEW .. name))
  local same = old.kind == new.kind and old.mode == new.mode and old.size == new.size
  if same and old.kind == "link" then
    same = assert(Fs.readlink(OLD .. name)) == assert(Fs.readlink(NEW .. name))
  end
  if same and old.kind == "file" then
    same = assert(Fs.read(OLD .. name)) == assert(Fs.read(NEW .. name))
  end
  if same and old.kind == "dir" then
    local names = assert(Fs.list(OLD .. name))
    same = table.concat(names, "\0") == table.concat(assert(Fs.list(NEW .. name)), "\0")
    if same then
      for _, one in ipairs(names) do
        compare(name .. "/" .. one)
      end
    end
  end
  assert(same, "the copy differs from the original at " .. name)
end

--- Reads the standard input up to `most` bytes, or to its end.
local function read(most: integer): string
  local pieces: mut {string} = {}
  local size = 0
  while size < most do
    local piece, why = Fs.stdin:read(most - size)
    if piece == nil then error(why) end
    if piece == false then break end
    pieces[#pieces + 1] = piece
    size = size + #piece
  end
  return table.concat(pieces)
end

return function(argv: {string}): integer
  local from, to, folder = argv[1], argv[2], argv[3]
  if from == nil or to == nil or #argv > 3 then
    local _, _ = Fs.stderr:write("usage: lock.tl FROM TO [FOLDER]\n")
    return 2
  end
  local key = read(32)
  assert(#key == 32 or (key == "" and folder == nil), "the standard input has no key")
  local opens = if key ~= "" then key else nil end
  do
    local old <close> = assert(Volume.open(from, { exclusive = true }))
    assert(old:copy(to, { key = opens }))
    local new <close> = assert(Volume.open(to, { key = opens, exclusive = true }))
    assert(old:mount(OLD))
    assert(new:mount(NEW))
    compare("")
  end
  -- The copy must be on the disk before the mark that makes it valid.
  do
    local file <close> = assert(Fs.open_read(to))
    assert(file:sync())
  end
  if folder == nil then return 0 end
  assert(Fs.stdout:write("ready\n"))
  local mark = read(65536)
  if String.trim(mark) == "" then
    assert(Fs.remove(to))
    error("the app ended before the files were locked")
  end
  assert(Fs.rename(to, folder .. "/locked.db"))
  assert(Fs.save(folder .. "/locked.json", mark, 0x180))
  return 0
end
