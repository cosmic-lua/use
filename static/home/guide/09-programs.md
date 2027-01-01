# 9. programs

Programs here are in Teal, which is Lua with types. The tool `cosmic` runs and checks them. Its documentation is in this page, so this part shows only how to work with it.

## write and run one

1. Open [practice/plan.md](~/practice/plan.md), type `New bring.tl` after the bar of its tag, and press Enter.
2. Copy this program into the new window. It counts the things to bring.

```tl
local Fs = require("cosmic.fs")
local String = require("cosmic.string")

local count = 0
for line in String.lines(assert(Fs.read("plan.md"))) do
  if String.starts_with(line, "- ") then
    count = count + 1
  end
end
print("Things to bring: " .. tostring(count))
```

3. Click `Put`. Then type `cosmic bring.tl` after the bar of the same tag and press Enter.

To run the program again, press Enter in that tag again.

## find an error

Change `count + 1` to `cuont + 1`, click `Put`, and run the program again. The message starts with an address, such as `bring.tl:7:13`. Hold Cmd and click it to go to the line.

`cosmic check` finds errors without running anything, and `cosmic fix` corrects the layout. `fix` changes the file, so click `Get` to see the result.

## see what runs

Each program that runs is a folder in `/prog`. [Show them](<!grep . /prog/*/status>) with this line:

```sh
grep . /prog/*/status
```

`echo kill > /prog/NUMBER/ctl` ends one. [Its README](/prog/README) describes the other files. A program can start commands by the files in `/cmd`, as [the README there](/cmd/README) says.

## look things up

- Hold Cmd and click a name such as `String.lines` in your program. Its page opens.
- Type `Docs` and some words in any tag, such as `Docs read a file`.
- `Try it` below an example copies the example to the folder `try` and runs it. Change it there and run it again.

Good pages to start with:

- [Quickstart](/docs/guides/quickstart.md) shows the everyday modules.
- [Coming from Lua](/docs/guides/lua.md) and [the language](/docs/guides/language.md) describe Teal.
- [Your first project](/docs/guides/project.md) shows modules, tests and packages.

An agent knows these pages too. Ask it to write the program, and read its changes in the window.

Next: [Apps](10-apps.md)
