--- Opens files in new windows, also files that are not there yet: `New a.txt b.txt`. Without a name, it opens an empty window.

local Env = require("cosmic.env")
local Json = require("cosmic.json")
local Win = require("lib.win")

local names: mut {string} = {}
for i, name in ipairs(arg) do
  names[i] = name
end
-- The folder of a new file can be missing, and then `FROM` is empty.
local folder = Env.get("FROM") or ""
if folder == "" then folder = Env.get("OLDPWD") or "" end
Win.acts(Win.from(), "new " .. assert(Json.encode({ folder = folder, names = Json.array(names) })))
