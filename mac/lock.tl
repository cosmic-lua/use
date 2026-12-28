--- Locks the disk of the Mac app: `lock.tl FOLDER COPY`. It copies FOLDER/machine.db to the encrypted FOLDER/COPY, history included, compares the files of
--- both, and writes `ready`. Then it waits for the text of locked.json, names the copy locked.db, and writes FOLDER/locked.json. That file makes the copy
--- valid, so the app opens the copy from then on, and deletes the original.
---
--- The standard input has the key, 32 bytes, and after `ready` the text of locked.json, with which the app gets the key again
--- (mac/Sources/use/Enclave.swift). The key itself is stored nowhere. If the app ends before `ready`, the text does not come, and nothing is locked: the
--- person can have changed the original since. Each run needs another name for COPY, because an earlier run can still go on without its app.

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
  local folder, name = argv[1], argv[2]
  if folder == nil or name == nil or #argv ~= 2 then
    local _, _ = Fs.stderr:write("usage: lock.tl FOLDER COPY\n")
    return 2
  end
  local path = folder .. "/" .. name
  local key = read(32)
  assert(#key == 32, "the standard input has no key")
  do
    local old <close> = assert(Volume.open(folder .. "/machine.db"))
    assert(old:copy(path, { key = key }))
    local new <close> = assert(Volume.open(path, { key = key }))
    assert(old:mount(OLD))
    assert(new:mount(NEW))
    compare("")
  end
  -- The copy must be on the disk before the mark that makes it valid.
  do
    local file <close> = assert(Fs.open_read(path))
    assert(file:sync())
  end
  assert(Fs.stdout:write("ready\n"))
  local mark = read(65536)
  if String.trim(mark) == "" then
    assert(Fs.remove(path))
    error("the app ended before the files were locked")
  end
  assert(Fs.rename(path, folder .. "/locked.db"))
  assert(Fs.save(folder .. "/locked.json", mark, 0x180))
  return 0
end
