-- Your settings. What is not here comes from the original, /use/original/settings.tl, which says what each value is.

local Settings = require("lib.settings")
local came = require("original.settings")

local settings: Settings.File = {
  ...came,
  -- page = { ...came.page!, columns = 3 },
}

return settings
