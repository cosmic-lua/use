local Browser = require("cosmic.browser")
local Json = require("cosmic.json")
local Page = require("tests.page")
local Test = require("cosmic.test")

Test.policy{ timeout = 120, loopback = { "127.0.0.1" }, env = { "PATH", "HOME", "COSMIC_BROWSER" }, requires = { "env:COSMIC_BROWSER" } }

--- A recognition that is played, in place of voice.js: `ear` is the one that listens, and `need` the bytes that have to be loaded first.
local VOICE <const> = [[export const load = async tells => { tells(.5); await new Promise(done => { self.loaded = done; }); self.need = 0; }; export const missing = async () => self.need ?? 0;
export class Recognition { static last = 3000; static levels = true; static resets() {} start() { self.ear = this; } stop() { setTimeout(() => this.onend(), 50); } abort() { this.gone = true; } }]]

--- Says `words`, one after the other: each is what the recognition makes of all that it heard.
local function says(it: Page, ...: string)
  it:is("it listens", "!!globalThis.ear", true)
  for _, words in ipairs({ ... }) do
    it:js("words => ear.onresult({results: [[{transcript: words}]]})", words)
  end
end

--- Goes to the page with the recognition that is played.
local function played(it: Page)
  assert(it.page:answer("*/voice.js", function(_): Browser.Reply?
    return { headers = { ["Content-Type"] = "text/javascript" }, body = VOICE }
  end))
  it:go()
end

--- Lets the recognition find its `last` words only when it is told to stop.
local function late(it: Page, last: string)
  it:js("last => { ear.stop = () => setTimeout(() => { ear.onresult({results: [[{transcript: last}]]}); ear.onend(); }, 100); }", last)
end

--- Presses `Talk` with an empty line in the tag of home.md.
local function begin(it: Page)
  it:is("nothing listens", "/■|writing/.test(its.status('home.md'))", false)
  it:js("its.put('home.md', '')")
  it:hit("Talk")
  it:is("it starts", "its.status('home.md')", "starting ■ ►")
end

--- Puts the cursor in the text of the window `name`, with `from` to `to` selected.
local function cursor(it: Page, name: string, from: integer, to: integer)
  it:js("(name, from, to) => { const it = its.field(name); it.focus(); it.setSelectionRange(from, to); it.dispatchEvent(new Event('select')); }", name, from, to)
end

--- A line of the shell: the words as they come, their sound as a wave, and every way to end.
local function test_talk_a_line()
  Page.run({}, function(it: Page)
    played(it)
    local WAVE <const> = "its.window('home.md').querySelector('.wave').checkVisibility()"
    local HIGH <const> = "its.window('home.md').querySelector('.line').offsetHeight"
    it:is("the window is there", "!!its.tag('home.md')", true)
    local high = it:get(HIGH)
    begin(it)
    it:is("no wave without sound", WAVE, false)
    it:js("() => { for (const one of [.1, .05, .2]) ear.onlevel(one); }")
    it:is("a wave", "[its.status('home.md'), " .. WAVE .. "]", { "■ ►", true })
    it:is("the tag keeps its height", HIGH, high)
    it:is("it has color", "(it => it.getContext('2d').getImageData(0, 0, it.width, it.height).data.some(one => one > 0))(its.window('home.md').querySelector('.wave'))", true)
    says(it, "Echo", "Echo hello", "Echo hello world.")
    it:is("words as they come, marked", "[its.after('home.md'), its.lit('spoken')]", { "echo hello world", { "echo hello world" } })
    it:hit("Talk")
    it:is("the end", "[its.status('home.md'), " .. WAVE .. ", CSS.highlights.has('spoken')]", { "►", false, false })
    it:press("Enter")
    it:text("+echo", "hello world\n")
    it:is("the status is gone", "its.status('home.md')", "")
    -- `Run` at the right and Enter wait for the last words, and then run the line.
    begin(it)
    says(it, "Echo")
    late(it, "Echo late Run.")
    it:click(it:part("home.md", ".status a", "►"))
    it:text("+echo", "late Run\n")
    begin(it)
    says(it, "Echo")
    late(it, "Echo late Enter.")
    it:press("Enter")
    it:text("+echo", "late Enter\n")
    -- Escape stops, and the words stay.
    begin(it)
    says(it, "Echo kept")
    it:press("Escape")
    it:is("Escape", "[its.status('home.md'), its.after('home.md')]", { "►", "echo kept" })
    -- A correction by hand, and then Enter: the line runs as it is.
    begin(it)
    says(it, "Echo hand")
    it:is("the words, and the cursor behind them", "(at => its.after('home.md') === 'echo hand' && at.focusOffset === at.focusNode.length)(getSelection())", true)
    it:type("made")
    it:press("Enter")
    it:text("+echo", "handmade\n")
    -- Enter, and again after the last words but before the program has them: the line runs once.
    begin(it)
    says(it, "Echo x >> twice dot txt")
    it:js("() => { ear.stop = () => setTimeout(() => { ear.onresult({results: [[{transcript: 'echo x >> twice.txt'}]]}); ear.onend(); document.activeElement.dispatchEvent(new KeyboardEvent('keydown', {key: 'Enter', code: 'Enter', bubbles: true, cancelable: true})); }, 50); }")
    it:press("Enter")
    it:is("the line ran", "its.status('home.md')", "")
    local count = it:sh("while [ ! -s twice.txt ]; do sleep 0.1; done; sleep 0.5; wc -l twice.txt")
    assert(count == "1 twice.txt", count)
    -- A microphone without sound.
    begin(it)
    it:js("() => { ear.onlevel(0); const real = performance.now.bind(performance); performance.now = () => real() + 4000; ear.onlevel(0); }")
    it:is("no sound", "its.status('home.md')", "no sound ■ ►")
    it:js("ear.onlevel(.1)")
    it:is("sound", "its.status('home.md')", "■ ►")
    it:hit("Talk")
    it:is("the end without words", "/■|writing/.test(its.status('home.md'))", false)
    -- A program can start it, and move the wave of any window. A fault shows.
    it:line("home.md", "echo talk > " .. it:files("home.md") .. "/ctl")
    it:is("a program starts it", "its.status('home.md')", "starting ■ ►")
    it:js("() => { ear.onerror({error: 'not-allowed'}); }")
    it:is("a fault", "its.status('home.md').includes('allow the microphone')", true)
    it:js("() => { globalThis.waved = false; const look = () => { waved ||= " .. WAVE .. "; requestAnimationFrame(look); }; look(); }")
    it:line("home.md", "printf '%s\\n' 'level -9 0.2 0.9 1 7' > " .. it:files("home.md") .. "/ctl")
    it:is("the wave of a program comes and goes", "[waved, " .. WAVE .. "]", { true, false })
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

--- A comment on what is selected, and words in a text: at the cursor, with a space, as one change.
local function test_talk_in_a_text()
  Page.run({}, function(it: Page)
    played(it)
    local function choose()
      it:js("() => { its.window('home.md').querySelector('.body').focus(); getSelection().removeAllRanges(); getSelection().addRange(its.words('home.md', 'This page')); }")
      it:is("a selection", "its.held('home.md')", "This page")
    end
    choose()
    it:hit("Talk")
    it:is("a comment is offered", "its.status('home.md')", "starting ■ +")
    late(it, "This is nice, see home dot md.")
    it:click(it:part("home.md", ".status a", "+"))
    it:is("the comment", "its.window('home.md').querySelector('.remark')?.title", "This is nice, see home.md.")
    -- Cmd+Enter before the first words adds the comment with its words.
    choose()
    it:hit("Talk")
    it:is("it listens again", "its.status('home.md')", "starting ■ +")
    late(it, "Late remark.")
    it:press("Control+Alt+m")
    it:is("the other comment", "[...its.window('home.md').querySelectorAll('.remark')].map(one => one.title).join()", "This is nice, see home.md.,Late remark.")
    it:line("home.md", "printf 'one two' > b.txt; plumb b.txt")
    local VALUE <const> = "its.field('b.txt').value"
    -- The window comes before its text, and the text would move the cursor.
    it:is("the text is there", "its.field('b.txt')?.value ?? ''", "one two")
    it:still()
    local function talk()
      it:press("Alt+Space")
      it:is("it listens in the text", "its.status('b.txt').startsWith('starting')", true)
    end
    local function quiet()
      it:press("Alt+Space")
      it:is("the end in the text", "its.status('b.txt')", "")
    end
    cursor(it, "b.txt", 3, 3)
    talk()
    says(it, "and", "and a half")
    quiet()
    it:is("at the cursor", "[" .. VALUE .. ", its.field('b.txt').selectionStart]", { "one and a half two", 14 })
    it:press("Control+z")
    it:is("Undo takes back all of it", VALUE, "one two")
    it:line("home.md", "echo tag b.txt Get Del Talk > " .. it:files("b.txt") .. "/ctl")
    it:is("the tag has Talk", "!!its.window('b.txt').querySelector('.tag').textContent.includes('Talk')", true)
    -- The words go to the last cursor in the window, also from another window. After a cursor in the tag they go there.
    cursor(it, "b.txt", 3, 3)
    it:click(it:part("home.md", ".tag"))
    it:click(it:at("() => its.word('b.txt', 'Talk')"))
    says(it, "or")
    it:is("at the last cursor", VALUE, "one or two")
    quiet()
    it:press("Control+z")
    it:is("Undo again", VALUE, "one two")
    it:line("b.txt", "")
    it:click(it:at("() => its.word('b.txt', 'Talk')"))
    says(it, "echo")
    it:is("in the tag", "[its.after('b.txt'), " .. VALUE .. "]", { "echo", "one two" })
    it:press("Escape")
    it:is("the end in the tag", "its.status('b.txt')", "►")
    it:js("its.put('b.txt', '')")
    -- Speech without words leaves the selection. Undo restores what the speech replaced.
    cursor(it, "b.txt", 0, 3)
    talk()
    quiet()
    it:is("no words change nothing", VALUE, "one two")
    cursor(it, "b.txt", 0, 3)
    talk()
    says(it, "Half")
    -- The cursor follows the words a moment later.
    it:is("in place of the selection", "[" .. VALUE .. ".toLowerCase(), its.field('b.txt').selectionStart]", { "half two", 4 })
    it:type("s")
    it:is("typing ends it", "[" .. VALUE .. ".toLowerCase(), its.status('b.txt')]", { "halfs two", "" })
    says(it, "half again")
    it:pause()
    it:is("later words are gone", VALUE .. ".includes('again')", false)
    it:js("async () => { for (let n = 0; n < 2 && " .. VALUE .. " !== 'one two'; n++) { its.field('b.txt').dispatchEvent(new KeyboardEvent('keydown', {key: 'z', code: 'KeyZ', ctrlKey: true, bubbles: true, cancelable: true})); await new Promise(done => setTimeout(done, 500)); } }")
    it:is("Undo after speech and typing", VALUE, "one two")
    -- A window that closes stops the microphone.
    cursor(it, "b.txt", 0, 0)
    talk()
    it:js("() => { ear.gone = false; }")
    it:line("home.md", "echo del > " .. it:files("b.txt") .. "/ctl")
    it:is("Del", "[!!its.window('b.txt'), ear.gone]", { false, true })
    -- Speech at the end of a long text stays in view. `Send` in a text for an agent waits for the last words too.
    it:line("home.md", "+Plan")
    it:window("+Plan")
    it:js("() => { const it = its.field('+Plan'); it.focus(); it.value = 'line\\n'.repeat(100); it.dispatchEvent(new Event('input')); it.setSelectionRange(it.value.length, it.value.length); it.scrollTop = 0; }")
    it:press("Alt+Space")
    it:is("Send is offered", "its.status('+Plan')", "starting ■ ↑")
    says(it, "The last line")
    it:is("the words are in view", "(it => it.value.toLowerCase().includes('the last line') && it.scrollTop + it.clientHeight > it.scrollHeight - 60)(its.field('+Plan'))", true)
    it:press("Escape")
    it:is("the end in the plan", "/■|writing/.test(its.status('+Plan'))", false)
    cursor(it, "+Plan", 0, 4)
    it:press("Alt+Space")
    it:is("it listens in the plan", "its.status('+Plan')", "starting ■ ↑")
    says(it, "First")
    late(it, "First of all")
    it:js("() => { globalThis.posted = []; const real = Worker.prototype.postMessage; Worker.prototype.postMessage = function (data, ...all) { posted.push(JSON.stringify(data)); return real.call(this, data, ...all); }; }")
    it:click(it:part("+Plan", ".status a", "↑"))
    -- Nothing is selected any more, so the whole text goes.
    it:is("the text goes after the last words", [[(it => it > posted.findIndex(one => one.includes('First of all')) && JSON.parse(JSON.parse(posted[it]).data.split('\n')[0].slice('held '.length)).text)(posted.findIndex(one => one.includes('press Send')))]], "")
  end, true)
end

--- Long speech: voice.js cuts the sound into pieces, reads each once, and corrects the text at the cuts. The microphone and the model are played.
local function test_long_speech()
  Page.run({}, function(it: Page)
    assert(it.page:answer("*/voice-worker.js", function(_): Browser.Reply?
      return { headers = { ["Content-Type"] = "text/javascript", ["Cross-Origin-Embedder-Policy"] = "require-corp" }, body = "self.onmessage = ({data: {id, sound}}) => postMessage({id, words: sound ? 'from' + Math.round(sound[0] * 1e4) + ' to' + Math.round(sound.at(-1) * 1e4) + '.' : ''});" }
    end))
    it:go()
    local AT <const> = "performance.getEntriesByType('resource').map(({name}) => name).find(name => name.endsWith('/voice.js'))"
    --- Checks the text of two pieces: `one` was read before the cut, `middle` across it, and `two` after it.
    local function joins(one: string, middle: string, two: string, wanted: string)
      it:is("the text at a cut", "await (async (one, middle, two) => { const {joined, begun} = await import(" .. AT .. "), {text, next} = joined(one, middle); return text + ' | ' + begun(two, next); })(" .. assert(Json.encode(one)) .. "," .. assert(Json.encode(middle)) .. "," .. assert(Json.encode(two)) .. ")", wanted)
    end
    joins("and roast beef looming before us.", "roast beef looming before us, similes drawn from eating.", "Similes drawn from eating.", "and roast beef looming before us, | similes drawn from eating.")
    joins("whether his work is really.", "his work is really Greek after all.", "Greek after all.", "whether his work is really | Greek after all.")
    joins("are as national as a poem", "national as a poem. Mr. Burke", "mr. Burke smiles.", "are as national as a poem. | Mr. Burke smiles.")
    joins("the end of the.", "of the end of the day.", "Day.", "the end of the | day.")
    joins("words that are.", "something else", "Not there.", "words that are. | Not there.")
    joins("one two.", "two and two are four.", "Three.", "one two. | Three.")
    -- 400 seconds of speech, more than twice the space for sound. Each sample holds the number of its second, from 101.
    local heard = it:get([[async at => {
      const {Recognition} = await import(at), RATE = 16000; let ear;
      navigator.mediaDevices.getUserMedia = async () => new MediaStream();
      self.AudioContext = class { audioWorklet = {addModule: async () => {}}; createMediaStreamSource() { return {connect() {}}; } async close() {} };
      self.AudioWorkletNode = class { port = {}; constructor() { ear = this.port; } };
      const one = new Recognition(); let last, levels = 0; const ended = new Promise((done, fail) => { one.onend = done; one.onerror = ({error}) => fail(new Error(error)); });
      one.onresult = ({results}) => { last = results.map(one => one[0].transcript); }; one.onlevel = () => { levels++; }; one.start();
      while (!ear?.onmessage) await new Promise(done => setTimeout(done, 5));
      for (let second = 0; second < 400; second++) {
        for (let n = 0; n < 20; n++) ear.onmessage({data: new Float32Array(RATE / 20).fill((second + 101) / 1e4)});
        if (second % 20 === 19) await new Promise(done => setTimeout(done, 30));
      }
      const open = !one.stopped; one.stop(); await ended;
      const spans = last.map(text => /from(\d+) to(\d+)/i.exec(text).slice(1).map(Number)), gap = spans.findIndex(([from], n) => n && ![0, 1].includes(from - spans[n - 1][1]));
      return JSON.stringify([open, levels, spans[0][0], spans.at(-1)[1], gap]);
    }]], it:get(AT))
    assert(heard == "[true,8000,101,500,-1]", tostring(heard))
  end, true)
end

--- A phone hears by itself, shows no keyboard, and ends when the person is silent.
local function test_talk_on_a_phone()
  Page.run({ width = 393, height = 659, scale = 3, phone = true }, function(it: Page)
    assert(it.page:send("Emulation.setUserAgentOverride", { userAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X)" }))
    assert(it.page:send("Page.addScriptToEvaluateOnNewDocument", { source = "self.webkitSpeechRecognition = self.SpeechRecognition = class { start() { self.ear = this; } stop() {} abort() {} }" }))
    it:go()
    assert(it.page:tap(it:at("() => its.word('page', 'Talk')")))
    it:is("it asks", "!!globalThis.ear", true)
    it:js("ear.onaudiostart()")
    it:is("a word in place of the wave", "its.status('home.md')", "listening ■ ►")
    says(it, "Echo from my phone")
    it:is("no keyboard", "document.activeElement.className === 'tag'", false)
    assert(it.page:tap(it:at("() => its.word('page', 'Talk')")))
    it:is("the end comes by itself", "its.status('home.md')", "►")
    assert(it.page:tap(it:part("home.md", ".status a")))
    it:text("+echo", "from my phone\n")
  end, true)
end
