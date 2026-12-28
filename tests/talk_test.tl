local Browser = require("cosmic.browser")
local Page = require("page")
local Test = require("cosmic.test")

Test.policy{ timeout = 120, loopback = { "127.0.0.1" }, env = { "PATH", "HOME", "COSMIC_BROWSER" }, requires = { "env:COSMIC_BROWSER" } }

--- A recognition that is played, in place of voice.js: `ear` is the one that listens, and `need` the bytes that have to be loaded first.
local VOICE <const> = [[export const load = async tells => { tells(.5); await new Promise(done => { self.loaded = done; }); self.need = 0; }; export const missing = async () => self.need ?? 0;
export class Recognition { static last = 3000; static resets() {} start() { self.ear = this; } stop() { setTimeout(() => this.onend(), 50); } abort() { this.gone = true; } }]]

--- Says `words`, one after the other: each is what the recognition makes of all that it heard.
local function says(it: Page, ...: string)
  it:is("it listens", "!!globalThis.ear", true)
  for _, words in ipairs({ ... }) do
    it:js("words => ear.onresult({results: [[{transcript: words}]]})", words)
  end
end

--- What is said goes where typed words would go: a line of the shell, a note, a text at the cursor.
local function test_talk()
  Page.run({}, function(it: Page)
    assert(it.page:answer("*/voice.js", function(_): Browser.Reply?
      return { headers = { ["Content-Type"] = "text/javascript" }, body = VOICE }
    end))
    it:go()
    it:js("its.put('home.md', '')")
    it:hit("Talk")
    it:is("it listens", "its.status('home.md')", "listening")
    says(it, "Echo", "Echo hello", "Echo hello world.")
    it:is("words as they come", "its.after('home.md')", "echo hello world")
    it:hit("Talk")
    it:is("the end", "its.status('home.md')", "Enter")
    it:press("Enter")
    it:text("+echo", "hello world\n")
    it:is("the status is gone", "its.status('home.md')", "")
    -- What is selected gets a note.
    it:click(it:at("() => its.middle(its.words('home.md', 'This page'))"), { count = 3 })
    it:is("a selection", "its.held('home.md')?.startsWith('This page')", true)
    it:hit("Talk")
    says(it, "This is nice, see home dot md.")
    it:hit("Talk")
    it:is("the end of the note", "its.status('home.md')", "Enter")
    it:press("Enter")
    it:text("+Notes", "This is nice, see home.md.")
    -- A text: at the cursor, with a space, as one change.
    it:line("home.md", "printf 'one two' > b.txt; win plumb b.txt")
    it:window("b.txt")
    it:js("(it => { it.focus(); it.setSelectionRange(3, 3); })(its.field('b.txt'))")
    local VALUE <const> = "its.field('b.txt').value"
    it:press("Alt+Space")
    it:is("it listens in the text", "its.status('b.txt')", "listening")
    says(it, "and", "and a half")
    it:press("Alt+Space")
    it:is("at the cursor", "[" .. VALUE .. ", its.field('b.txt').selectionStart]", { "one and a half two", 14 })
    it:is("the end in the text", "its.status('b.txt')", "")
    it:press("Control+z")
    it:is("Undo takes back all of it", VALUE, "one two")
    -- Who types goes on alone.
    it:press("Alt+Space")
    it:is("it listens again", "its.status('b.txt')", "listening")
    says(it, "wrong")
    it:type("X")
    says(it, "wrong again")
    it:is("typing ends it", "[" .. VALUE .. ".includes('again'), " .. VALUE .. ".includes('X')]", { false, true })
    -- A program can start it. A fault shows.
    it:line("home.md", "win write home.md/ctl talk")
    it:is("a program starts it", "its.status('home.md')", "listening")
    it:js("() => { ear.onerror({error: 'not-allowed'}); }")
    it:is("a fault", "its.status('home.md').includes('allow the microphone')", true)
    -- What hears has to be loaded first.
    it:js("() => { self.need = 3e8; its.put('home.md', ''); }")
    it:hit("Talk")
    it:is("an offer", "its.status('home.md')", "Load 300 MB for speech")
    it:click(it:part("home.md", ".status a"))
    it:is("it loads", "its.status('home.md')", "loading 50%")
    it:js("loaded()")
    it:is("it is there", "its.status('home.md')", "ready: press Talk and speak")
  end, true)
end

--- A phone hears by itself, shows no keyboard, and ends when the person is silent.
local function test_talk_on_a_phone()
  Page.run({ width = 393, height = 659, scale = 3, phone = true }, function(it: Page)
    assert(it.page:send("Emulation.setUserAgentOverride", { userAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X)" }))
    assert(it.page:send("Page.addScriptToEvaluateOnNewDocument", { source = "self.webkitSpeechRecognition = self.SpeechRecognition = class { start() { self.ear = this; } stop() {} abort() {} }" }))
    it:go()
    assert(it.page:tap(it:at("() => its.word('page', 'Talk')")))
    says(it, "Echo from my phone")
    it:is("no keyboard", "document.activeElement.className === 'tag'", false)
    assert(it.page:tap(it:at("() => its.word('page', 'Talk')")))
    it:is("the end comes by itself", "its.status('home.md')", "Enter")
    assert(it.page:tap(it:part("home.md", ".status a")))
    it:text("+echo", "from my phone\n")
  end, true)
end
