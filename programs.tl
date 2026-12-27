--- Makes in out/ what the page runs and the pages to read: `bin/cosmic programs.tl`.

local Fs = require("cosmic.fs")
local Pages = require("web.pages")
local Programs = require("web.programs")

local OUT <const> = "out"

assert(Fs.remove_tree(OUT))
assert(Fs.mkdirs(OUT))
assert(Programs.cosmic(OUT))
assert(Programs.node(OUT))
assert(Programs.use(OUT))
local book = assert(Pages.read(assert(Fs.read(OUT .. "/book.json"))))
print(assert(Pages.write(book, OUT .. "/pages")), "pages to read")
assert(Fs.remove(OUT .. "/book.json"))
