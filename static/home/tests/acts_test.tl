--- The one list of the acts (lib/acts.tl).

local Acts = require("lib.acts")
local Test = require("cosmic.test")

Test.policy{ timeout = 60 }

local function test_each_act_is_there_once()
  local seen: mut {string: boolean} = {}
  for _, one in ipairs(Acts.ALL) do
    assert(seen[one.name] ~= true, one.name .. " is there twice")
    assert(#one.on > 0, one.name .. " works nowhere")
    assert(one.like == nil or one.like:match("^%S+") == one.name, one.name .. " has the example of another act")
    seen[one.name] = true
  end
end

local function test_a_wrong_line_says_what_to_write()
  local function is(name: string, rest: string, place: Acts.Place, wanted: string)
    local act, why = Acts.take(name, rest, place)
    local said = if act ~= nil then "works" else tostring(why) end
    assert(said == wanted, said)
  end
  is("move", "3", "window", "works")
  is("move", "3", "column", "works")
  is("move", "", "window", "move: write a line such as move 3")
  is("fold", "here", "window", "fold: write a line such as fold 120")
  is("do", "Del", "window", "works")
  is("show", "", "column", "works")
  is("newcol", "", "window", "newcol: this is a command for a page, and not for a window")
  is("fly", "", "page", "fly: there is no such command of ctl")
end
