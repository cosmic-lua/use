-- The colors of Acme in Plan 9. Every other value comes from /use/original/theme.tl.

local Host = require("lib.host")
local came = require("original.theme")

local theme: Host.Theme = {
  ...came,
  scheme = "light",
  colors = {
    ...came.colors!,
    top = "#eaffff",
    column = "#eaffff",
    tag = "#eaffff",
    paper = "#ffffea",
    line = "#8888cc",
    ink = "#000",
    text = "#000",
    soft = "#55553a",
    link = "#000099",
    field = "#f4f4d2",
    pick = "#eeee9e",
    marked = "#ffd9a0",
    new = "#cdeecd",
    gone = "#aa0000",
    pen = "#cc0000",
    c_comment = "#6e7781",
    c_keyword = "#a626a4",
    c_string = "#2e7d32",
    c_number = "#b35900",
    c_constant = "#b35900",
    c_function = "#0b5cad",
    c_type = "#8a6100",
    c_property = "#a3293d",
    c_operator = "#555",
    c_heading = "#0b5cad",
    c_link = "#0059b3",
    c_strong = "#111",
    c_emphasis = "#a626a4",
    c_quote = "#666",
    c_mark = "#999",
    c_added = "#0059b3",
    c_removed = "#a63a00",
  },
  sizes = { ...came.sizes!, round = 0 },
}

return theme
