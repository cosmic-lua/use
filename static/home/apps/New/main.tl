--- Opens files in new windows, also files that are not there yet: `New a.txt b.txt`. Without a name, it opens an empty window.

local Env = require("cosmic.env")
local Link = require("lib.link")

-- The names belong to the folder of the line. A shell can be in another folder than its window. The folder of a new file can be missing: then its
-- window knows it.
local folder = Env.get("FROM") or ""
local names: mut {string} = {}
for i, name in ipairs(arg) do
  names[i] = if folder == "" or name:find("^[/~]") ~= nil then name else folder:gsub("/$", "") .. "/" .. name end
end
Link.does(Link.from, "new " .. table.concat(names, " "))
