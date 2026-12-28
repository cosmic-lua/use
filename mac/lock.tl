--- Locks the disk of the Mac app: `lock.tl FOLDER`. It copies FOLDER/machine.db to the encrypted FOLDER/locked.db, history included, compares the files
--- of both, and writes FOLDER/locked.json. That file makes the copy valid, so the app opens the copy from then on, and deletes the original.
---
--- The standard input has the key, 32 bytes, and then the text of locked.json, with which the app gets the key again (mac/Sources/use/main.swift). The key
--- itself is stored nowhere. No program of the machine may run.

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

return function(argv: {string}): integer
  local folder = argv[1]
  if folder == nil or #argv ~= 1 then
    local _, _ = Fs.stderr:write("usage: lock.tl FOLDER\n")
    return 2
  end
  local pieces: mut {string} = {}
  while true do
    local piece, why = Fs.stdin:read(4096)
    if piece == nil then error(why) end
    if piece == false then break end
    pieces[#pieces + 1] = piece
  end
  local given = table.concat(pieces)
  local key, mark = given:sub(1, 32), given:sub(33)
  assert(#key == 32 and String.trim(mark) ~= "", "the standard input has no key")
  do
    local old <close> = assert(Volume.open(folder .. "/machine.db"))
    assert(old:copy(folder .. "/locked.db", { key = key, replace = true }))
    local new <close> = assert(Volume.open(folder .. "/locked.db", { key = key }))
    assert(old:mount(OLD))
    assert(new:mount(NEW))
    compare("")
  end
  -- The copy must be on the disk before the mark that makes it valid.
  local file <close> = assert(Fs.open_read(folder .. "/locked.db"))
  assert(file:sync())
  assert(Fs.save(folder .. "/locked.json", mark, 0x180))
  return 0
end
