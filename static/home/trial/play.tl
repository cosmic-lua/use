local Desk = require("tests.desk")
local Model = require("tests.model")

local SNIPPET <const> = [=[
local Window = require("lib.window")
print(Window.text("plan.md"))
print(Window.change("plan.md", "teh", "the"))
print(Window.read("plan.md", 2, 3))
Window.write("new.md", "# new\n")
Window.show("plan.md:2")
print(Window.sh("win ls | head -3; pwd; exit 4"))
print(Window.comments())
Window.comment("plan.md", "cat", "a cat?")
Window.answer("plan.md#c1", "yes", true)
Window.todo("[x] one\n[~] two")
local ok, why = pcall(function() local _ = Window.change("plan.md", "nothing here", "x") end)
print(ok, why)
print(#Shell.find(".")!)
]=]

Model.serves(function(said, role)
  if role == "tool" then return "END " .. said end
  return { name = if arg[1] == "run" then "run" else "program" end, input = { code = if arg[1] == "run" then SNIPPET else 'print(#Shell.find(".")!)' end, title = "Try all" } }
end, function(env, _)
  Desk.within(function(desk)
    desk:line("home.md", "OpenRouter maker/played")
    desk:text("+OpenRouter", "answers here")
    desk:line("+OpenRouter", "go")
    desk:text("+OpenRouter", "END")
    desk:status("+OpenRouter", "done")
    print(desk:window("+OpenRouter").body)
    print(table.concat(desk:names(), " "))
  end, { files = { ["keys.json"] = '{"openrouter":"key:openrouter.ai"}', ["plan.md"] = "one\nWho feeds teh cat?\nthree\n" }, env = { OPENROUTER_BASE_URL = env["OPENROUTER_BASE_URL"]!, TRIAL = arg[1]! } })
end)
