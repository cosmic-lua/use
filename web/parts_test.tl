local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Parts = require("web.parts")

--- A database of two parts, the last of them short.
local DATABASE <const> = ("a"):rep(64 * 4096) .. "end"

local function test_a_program_comes_in_parts()
  local parts = assert(Parts.plain(DATABASE))
  assert(Parts.file(parts, "index.json") == '{"first":[],"page":4096,"per":64,"size":262147,"start":0}')
  assert(Parts.file(parts, "0.wasm") == DATABASE:sub(1, 64 * 4096) and Parts.file(parts, "1.wasm") == "end")
  for _, name in ipairs({ "2.wasm", "-1.wasm", "x.wasm", "0.wasm.gz", "index" }) do
    assert(Parts.file(parts, name) == nil, name)
  end
end

local function test_a_folder_is_read_in_the_order_of_its_numbers()
  local folder = assert(Fs.mkdtemp("parts-"))
  for i = 0, 11 do
    assert(Fs.write(("%s/%d.wasm"):format(folder, i), ("%02d"):format(i)))
  end
  local index = assert(Json.encode({ size = 24 }))
  assert(Fs.write(folder .. "/index.json", index))
  local parts = assert(Parts.read(folder))
  assert(parts.index == index and parts.data == "000102030405060708091011")
  assert(Fs.remove_tree(folder))
end
