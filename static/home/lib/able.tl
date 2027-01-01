--- What the host can do. Some words need it: `Draw`, `Keys`, `Lock`, `Screen` and `Tailnet`. A host names those that it has as the words of the first program
--- (static/boot.tl), and that program puts them in the variable `ABLE`. Tags, the lists of `Do` and Tab offer no others.

local Env = require("cosmic.env")
local type Failure = require("cosmic.failure")
local Own = require("lib.own")

local record Able
  record Tag
    text: string
    --- The commands that are not in it.
    lacking: {string}
  end
end

local WORDS <const>: {string} = { "Draw", "Keys", "Lock", "Screen", "Tailnet" }

--- Returns true if `word` needs something of the host.
local function listed(word: string): boolean
  for _, one in ipairs(WORDS) do
    if one == word then return true end
  end
  return false
end

--- Returns true if `word` needs something that this host does not have. Without `ABLE`, as in a test, it has all.
local function missing(word: string): boolean
  local able = Env.get("ABLE")
  return able ~= nil and listed(word) and (" " .. able .. " "):find(" " .. word .. " ", 1, true) == nil
end

--- Returns true if `word` does nothing here, because this host lacks what it needs. An app of the person with that name needs nothing of the host.
function Able.lacks(word: string): boolean
  return missing(word) and not Own.mine(word)
end

--- Returns those of `words` that this host has.
function Able.of(words: {string}): {string}
  local out: mut {string} = {}
  for _, one in ipairs(words) do
    if not Able.lacks(one) then out[#out + 1] = one end
  end
  return out
end

--- Says that nothing will happen if only the host can do the line `word` of `ctl`, such as `lock`, and lacks that.
function Able.does(word: string): (true) | (nil, Failure)
  local name = word:sub(1, 1):upper() .. word:sub(2)
  if missing(name) then return nil, Failure.new(name .. ": this app cannot do that yet") end
  return true
end

--- Returns the tag `tag` of the page without the commands that this host lacks. `gone` has those that an earlier version of this host
--- lacked: they come back at the end of the commands, once the host has them.
function Able.tag(tag: string, gone: {string}): Able.Tag
  local left, right = tag:match("^([^|]*)(.*)$")
  local lacking: mut {string} = {}
  local words: mut {string} = {}
  for word in assert(left):gmatch("%S+") do
    if Able.lacks(word) then lacking[#lacking + 1] = word else words[#words + 1] = word end
  end
  local before = " " .. table.concat(lacking, " ") .. " " .. table.concat(words, " ") .. " "
  for _, one in ipairs(gone) do
    -- No host needs to have a word that is not in the list any more.
    if not listed(one) or before:find(" " .. one .. " ", 1, true) ~= nil then continue end
    if Able.lacks(one) then
      lacking[#lacking + 1] = one
    else
      words[#words + 1] = one
    end
  end
  if #lacking == 0 and #gone == 0 then return { text = tag, lacking = lacking } end
  return { text = table.concat(words, " ") .. " " .. assert(right), lacking = lacking }
end

return Able
