--- A program that reads what the person types from the files of its window (static/home/lib/acme.tl), in the page.

local Page = require("tests.page")
local Test = require("cosmic.test")

Test.policy{ timeout = 120, loopback = { "127.0.0.1" }, env = { "PATH", "HOME", "COSMIC_BROWSER" }, requires = { "env:COSMIC_BROWSER" } }

--- Waits until the text of the window `name` is `text`.
local function reads(it: Page, name: string, text: string)
  it:is("the text of " .. name, "its.field('" .. name .. "').value", text)
end

local function test_type_for_a_program_that_reads_cons()
  Page.run({}, function(it: Page)
    it:line("home.md", "win")
    reads(it, "+win", "$ ")
    it:click(it:part("+win", "textarea"))
    it:press("Control+End")
    it:type("echo hi")
    it:press("Enter")
    reads(it, "+win", "$ echo hi\nhi\n$ ")
    -- The draft of the person stays below what another program sends.
    it:type("echo dra")
    it:line("home.md", "echo 'echo sent' >> /mnt/acme/$(grep 'name[^a-z]*win' /mnt/acme/index | cut -d '\"' -f 4)/body")
    reads(it, "+win", "$ echo hi\nhi\n$ echo sent\nsent\n$ echo dra")
    it:click(it:part("+win", "textarea"))
    it:press("Control+End")
    it:type("ft")
    it:press("Enter")
    reads(it, "+win", "$ echo hi\nhi\n$ echo sent\nsent\n$ echo draft\ndraft\n$ ")
    -- In hold mode, Enter only breaks the line, and `Send` sends the whole text.
    it:put("answers.sh", 'cd /mnt/acme/$winid; echo holdon > consctl; echo ready > cons\nwhile text=$(cat cons); do printf "(%s)\\n" "$text" > cons; done\n')
    it:line("home.md", "sh answers.sh")
    reads(it, "+sh", "ready\n")
    it:click(it:part("+sh", "textarea"))
    it:press("Control+End")
    it:type("one")
    it:press("Enter")
    it:type("two")
    reads(it, "+sh", "ready\none\ntwo")
    it:command("+sh", "Send")
    reads(it, "+sh", "ready\none\ntwo\n(one\ntwo)\n")
  end)
end

--- A program that starts within the files reads them there.
local function test_start_within_the_files()
  Page.run({}, function(it: Page)
    it:line("home.md", "cd /mnt/acme; ls screens")
    reads(it, "/mnt/acme/+ls", "main/\n")
  end)
end

--- The service of the conversations with agents starts after the page, and has its files at /mnt/agent.
local function test_the_conversations_are_files()
  Page.run({}, function(it: Page)
    it:line("home.md", "until ls /mnt/agent 2> /dev/null; do sleep 0.2; done")
    it:text("+until", "clone\nconfirm\nevent\nindex")
    it:is("no service ended", "!!its.window('+Errors')", false)
  end)
end

--- Each service has a `README`, a pattern finds them all, and the app Docs lists them.
local function test_each_service_has_a_readme()
  Page.run({}, function(it: Page)
    it:line("home.md", "until ls /mnt/bugs/index /mnt/marks/index /mnt/agent/README /mnt/github/README > /dev/null 2>&1; do sleep 0.2; done; ls /mnt/*/README")
    it:text("+until", "/mnt/acme/README\n/mnt/agent/README\n/mnt/bugs/README\n/mnt/factotum/README\n/mnt/github/README\n/mnt/marks/README\n/mnt/plumb/README\n/mnt/snarf/README")
    it:line("home.md", "Docs")
    it:text("+Docs", "/mnt/marks: The comments")
  end)
end
