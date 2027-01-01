-- Your theme. What is not here comes from the original, /use/original/theme.tl, which says what each value can be. Press Put to apply a change.
--
-- To begin with another theme, such as the one of Acme, require "original.themes.acme" here.

local Host = require("lib.host")
local came = require("original.theme")

local theme: Host.Theme = {
  ...came,
  colors = {
    ...came.colors!,
    -- paper = "#101418",
  },
  sizes = {
    ...came.sizes!,
    -- size = 18,
  },
}

return theme
