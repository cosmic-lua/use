-- Your rules for what a click opens. The first rule that fits counts, so yours come before the original ones, /use/original/plumbing.tl, which say what
-- a rule can be.

local Plumb = require("lib.plumb")
local came = require("original.plumbing")

local plumbing: {Plumb.Rule} = {
  -- { match = "BUG-([0-9]+)", to = "web", data = "https://bugs.example.com/%1" },
  { rules = came },
}

return plumbing
