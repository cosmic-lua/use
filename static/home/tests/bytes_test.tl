--- Texts with bytes outside UTF-8 (lib/bytes.tl).

local Bytes = require("lib.bytes")
local Test = require("cosmic.test")

Test.policy{}

local function test_a_text_keeps_its_bytes()
  assert(Bytes.text("a é 😀\0\n") == "a é 😀\0\n")
  assert(Bytes.text("a\xFFb\x80") == "a\u{10FEFF}b\u{10FE80}")
  assert(Bytes.data("a\u{10FEFF}b\u{10FE80}") == "a\xFFb\x80")
  assert(Bytes.text("\0\xFF") == nil, "it is no text")
  -- A file that has such a sign already.
  local mine = "\u{10FEFF}"
  assert(Bytes.text(mine) ~= mine and Bytes.data(assert(Bytes.text(mine))) == mine)
end

local function test_any_bytes_come_back()
  math.randomseed(5)
  local PARTS <const> = { "a", "\n", "é", "😀", "\xFF", "\x80", "\xC3", "\xE2\x82", "\xF4\x8F", "\xF4\x8F\xBA", "\xBA", "\xBB\xBF", "\u{10FE80}", "\u{10FEC0}", "\u{10FEFF}", "\xED\xA0\x80" }
  for _ = 1, 5000 do
    local all: mut {string} = {}
    for i = 1, math.random(12) do
      all[i] = PARTS[math.random(#PARTS)]!
    end
    local data = table.concat(all)
    local text = assert(Bytes.text(data))
    assert(utf8.len(text) ~= nil, "the text is UTF-8")
    assert(Bytes.data(text) == data, ("%q became %q"):format(data, Bytes.data(text)))
  end
end
