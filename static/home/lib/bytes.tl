--- Shows a text that has bytes outside UTF-8, such as a log with a damaged line, in a window, and gives back exactly its bytes.
---
--- Each such byte becomes one sign: the character U+10FE00 plus the byte, from U+10FE80 to U+10FEFF. No font has a picture for these private characters,
--- so a window shows a box. A program that copies the text of a window to a file needs [`Bytes.data`]. If a file has one of them already, each of its bytes becomes a sign too, so no two files have the same text.

local record Bytes
end

--- The signs in UTF-8. The second capture is the last byte, which counts from \x80 in both blocks.
local SIGN <const> = "\xF4\x8F\xBA([\x80-\xBF])"
local LATER <const> = "\xF4\x8F\xBB([\x80-\xBF])"

--- Returns the sign for a byte.
local function sign(byte: string): string
  return utf8.char(0x10FE00 + byte:byte()!)
end

--- Returns the text of a window for the bytes `data` of a file, or nil if they are not a text: they are not UTF-8 and have a zero byte.
function Bytes.text(data: string): string?
  if utf8.len(data) ~= nil and data:find("\xF4\x8F[\xBA\xBB]") == nil then return data end
  if utf8.len(data) == nil and data:find("\0", 1, true) ~= nil then return nil end
  local safe = data:gsub("\xF4\x8F[\xBA\xBB][\x80-\xBF]", function(its: string): string
    return (its:gsub(".", sign))
  end)
  local out: mut {string} = {}
  local at = 1
  while at <= #safe do
    local _, bad = utf8.len(safe, at)
    if bad == nil then
      out[#out + 1] = safe:sub(at)
      break
    end
    out[#out + 1] = safe:sub(at, bad - 1)
    out[#out + 1] = sign(safe:sub(bad, bad))
    at = bad + 1
  end
  return table.concat(out)
end

--- Returns the bytes of a file for the text of a window.
function Bytes.data(text: string): string
  if text:find("\xF4\x8F[\xBA\xBB]") == nil then return text end
  return (text:gsub(SIGN, "%1"):gsub(LATER, function(last: string): string
    return string.char(last:byte()! + 0x40)
  end))
end

return Bytes
