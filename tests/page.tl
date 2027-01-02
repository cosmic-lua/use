--- Shows the site (`cosmic cmd/site make`) in Chromium for a test, and does there what a person does. Only what the page itself does needs such a
--- test: the selection, the mouse, fingers, keys, storage. All that the program of the windows does is tested without a browser, in static/home/tests.
---
---     Page.run({}, function(it)
---       it:line("home.md", "echo hi")
---       it:text("+echo", "hi\n")
---     end)
---
--- A test waits for a result (`is`, `text`, `window`), and never for a time.

local Browser = require("cosmic.browser")
local Clock = require("cosmic.clock")
local Codec = require("cosmic.codec")
local Env = require("cosmic.env")
local Json = require("cosmic.json")
local Net = require("cosmic.net")
local Server = require("cosmic.http.server")
local Site = require("tests.site")
local String = require("cosmic.string")

--- What the tests ask the page, as `its` there.
local ITS <const> = [=[
  const all = what => [...document.querySelectorAll(what)], frame = () => new Promise(done => requestAnimationFrame(done));
  const middle = range => { const {left, top, width, height} = range.getBoundingClientRect(); return {x: left + width / 2, y: top + height / 2}; };
  const places = () => JSON.stringify([scrollX, scrollY, ...all('.window, .column, .page > .parts, .column > .parts').map(it => { const {x, y, width, height} = it.getBoundingClientRect(); return [x, y, width, height, it.scrollLeft]; })]);
  const commands = () => [...CSS.highlights.get('command') ?? [], ...CSS.highlights.get('quiet') ?? []].sort((a, b) => a.compareBoundaryPoints(Range.START_TO_START, b));
  // The keys are the same on each machine: on a Mac, the page takes Cmd where the tests press Control.
  Object.defineProperty(navigator, 'platform', {get: () => 'Linux x86_64', configurable: true});
  // The program sends the shortcuts after the first windows. The browser itself handles a key that comes before that.
  globalThis.Worker = class extends Worker { constructor(...given) { super(...given); its.machine = this; this.addEventListener('message', ({data}) => { if (data?.shortcuts) its.keyed = true; its.told(data ?? {}); }); } };
  const names = new Map(), states = new Map(); let shown = [];
  globalThis.its = {
    all, middle,
    /** Whether nothing has moved for a tenth of a second. */
    async still() { const was = places(); for (let n = 0; n < 6; n++) { await frame(); if (places() !== was) return false; } return true; },
    name: window => window.querySelector('.tag').textContent.split(' ')[0],
    names: () => all('.window').map(its.name),
    /** The windows of each column. */
    order: () => all('.column').map(it => [...it.querySelectorAll('.window')].map(its.name).join('+')).join('/'),
    window: name => all('.window').find(it => its.name(it) === name),
    /** The id of a window, for a message that a test gives to the page in place of the program. */
    id: name => shown.find(id => names.get(id) === name),
    /** The ids of the columns. */
    columns: [],
    /** The number of windows that each column shows at most, where it has its own. */
    rows: [],
    /** Notes what the program of the windows says about them. */
    told({kind, id, name, state, columns}) { if (kind === 'words') names.set(id, name); else if (kind === 'state') states.set(id, state); else if (kind === 'layout') { shown = columns.flatMap(it => it.windows.map(one => one.id)); its.columns = columns.map(it => it.id); its.rows = columns.map(it => it.rows ?? null); } },
    /** Whether the window `name` is there and no program runs in it. The tag shows `Stop` only after a while, so that it does not flash, and loses it after the program told the end. */
    over: name => { const all = shown.filter(id => names.get(id) === name).map(id => states.get(id)); return all.length > 0 && all.every(it => it?.running === false) && !its.tag(name)?.textContent.includes(' Stop '); },
    current: () => { const it = document.querySelector('.window.current'); return it && its.name(it); },
    /** The tag of a window, of the page ("page") or of a column ("column 1"). */
    tag: name => name === 'page' ? document.querySelector('.page > .line .tag') : name.startsWith('column ') ? all('.column > .line .tag')[name.slice(7) - 1] : its.window(name)?.querySelector('.tag'),
    after: name => its.tag(name).textContent.split('|')[1].trim(),
    field: name => its.window(name)?.querySelector('textarea.typed'),
    /** The source and the rendered text of a window. */
    text: name => { const it = its.window(name); return it && it.querySelector('textarea').value + '\n' + it.querySelector('.body').innerText; },
    status: name => (name === 'page' ? document.querySelector('.page > .line .status') : its.window(name).querySelector('.status')).textContent,
    lit: name => [...CSS.highlights.get(name) ?? []].map(String),
    /** What is selected in the window `name`, or null. Each window keeps its own selection. */
    held: name => [...CSS.highlights.get('held') ?? []].filter(it => its.window(name).contains(it.startContainer)).map(it => it.toString().trim())[0] ?? null,
    /** Puts `words` after the bar of a tag, and the cursor behind them. */
    put(name, words) { const it = its.tag(name); it.textContent = it.textContent.split('|')[0] + '| ' + words; it.dispatchEvent(new Event('input')); its.cursor(name, -1); },
    cursor(name, at) { const it = its.tag(name); it.focus(); getSelection().collapse(it.firstChild, at < 0 ? it.firstChild.length : at); },
    /** Enter in the same step as the cursor, because a window that opens late takes the focus. */
    enter: () => document.activeElement.dispatchEvent(new KeyboardEvent('keydown', {key: 'Enter', code: 'Enter', bubbles: true, cancelable: true})),
    /** Puts the cursor in the command `word` of a tag. */
    in_word: (name, word) => its.cursor(name, its.tag(name).textContent.indexOf(word) + 1),
    /** The range of `words` in the rendered text of a window, without the comments on it. */
    words(name, words) {
      const walk = document.createTreeWalker(its.window(name).querySelector('.body'), NodeFilter.SHOW_ELEMENT | NodeFilter.SHOW_TEXT, node => node.nodeType === Node.TEXT_NODE ? NodeFilter.FILTER_ACCEPT : node.matches('.groups') ? NodeFilter.FILTER_REJECT : NodeFilter.FILTER_SKIP);
      for (let node; (node = walk.nextNode());) { const at = node.data.indexOf(words); if (at < 0) continue; const range = new Range(); range.setStart(node, at); range.setEnd(node, at + words.length); return range; }
    },
    box: range => { const {left, right, top, bottom} = range.getBoundingClientRect(); return {left, right, top, bottom, x: (left + right) / 2, y: (top + bottom) / 2}; },
    /** The middle of the word `word` of a tag. */
    word(name, word) { const node = its.tag(name).firstChild, at = node.data.indexOf(word), range = new Range(); range.setStart(node, at); range.setEnd(node, at + word.length); return middle(range); },
    /** The place of the tag that has the first command `word`. At rest, a tag shows only its name. */
    tag_with(word) { const line = commands().find(it => it.toString() === word)?.startContainer.parentElement.parentElement; return line ? its.opener(line) : null; },
    /** The place where the mouse opens the commands of the line of a tag. */
    opener: line => middle(line.querySelector(line.matches('.rests') ? '.short > i' : '.tag')),
    /** The middle of the first command `word`. */
    command(word) { const range = commands().find(it => it.toString() === word); return range ? middle(range) : null; },
  };
]=]

local type Point = Browser.Point

--- The place that the page gave.
local function point(at: Json.Value): Point
  local of = assert(Json.object_of(at))
  return { x = assert(Json.number_of(of["x"])), y = assert(Json.number_of(of["y"])) }
end

local class Page
  browser: Browser
  page: Browser.Page
  server: Net.Server
  --- The address of the site, with a `/` at its end.
  mut url: string
  --- The number of files that the test wrote, and lines that it ran.
  mut puts: integer
  --- Gets each request for a file of the site before the answer. It can wait.
  mut asked?: function(request: Server.Request)

  --- Runs `script` in the page, a JavaScript expression or a function for the values that follow, and returns its value.
  function get(self, script: string, ...: Json.Value): Json.Value
    local value, why = self.page:run(script, ...)
    if why ~= nil then error(tostring(why) .. "\nin " .. script, 2) end
    return value
  end

  --- Runs `script` in the page.
  function js(self, script: string, ...: Json.Value)
    local _, why = self.page:run(script, ...)
    if why ~= nil then error(tostring(why) .. "\nin " .. script, 2) end
  end

  --- Waits until the page shows home.md and its commands, and knows the shortcuts.
  function ready(self)
    self:is("home.md", "!!document.querySelector('.window .body h1') && its.window('home.md').querySelector('.tag').textContent.includes(' Del ') && its.keyed === true", true)
  end

  --- Goes to the address `path` of the site, and waits until the page shows home.md.
  function go(self, path?: string)
    assert(self.page:go(self.url .. (path or "")))
    self:ready()
  end

  --- Loads the page again, and waits until it shows home.md.
  function reload(self)
    assert(self.page:reload())
    self:ready()
  end

  --- Does `Restart`, and waits for the page that comes after it.
  function restart(self)
    self:js("() => { globalThis.old = true; }")
    self:line("page", "Restart")
    self:is("a new load", "globalThis.old === undefined", true)
    self:ready()
  end

  --- Waits until `script`, an expression that can use `await` and `its`, gives `wanted`.
  function is(self, what: string, script: string, wanted: Json.Value)
    local came, why = self.page:wait("async wanted => JSON.stringify(" .. script .. ") === JSON.stringify(wanted)", wanted)
    if came == nil then
      local is = self.page:run("async () => JSON.stringify(" .. script .. ")")
      local shows = self.page:run("its.all('.tag').map(it => it.textContent).join('\\n') + `\\nthe current window: ${its.current()}, the cursor: ${document.activeElement?.className} of ${document.activeElement?.closest('.window') && its.name(document.activeElement.closest('.window'))}, the address: ${location.href} ${document.readyState}\\n` + (its.field('+Errors')?.value ?? '')")
      error(what .. ": " .. (if is ~= nil then tostring(is) else tostring(why) end) .. "\nwanted: " .. assert(Json.encode(wanted)) .. "\nthe tags:\n" .. tostring(shows), 2)
    end
  end

  --- Gives something that must not happen the time to happen. A check that nothing changed is true at once, so it needs this before it.
  function pause(self)
    assert(Clock.sleep(Clock.ms(600)))
  end

  --- Waits until nothing moves.
  function still(self)
    assert(self.page:wait("() => its.still()"))
  end

  --- Waits for the window `name`.
  function window(self, name: string)
    self:is("the window " .. name, "!!its.window(" .. assert(Json.encode(name)) .. ")", true)
  end

  --- Waits until the window `name` contains `text`, in its source or as it shows.
  function text(self, name: string, text: string)
    self:is(name .. " with " .. text, "(it => it?.includes(" .. assert(Json.encode(text)) .. ") ? true : it?.slice(-800) ?? 'no window')(its.text(" .. assert(Json.encode(name)) .. "))", true)
  end

  --- Puts `words` after the bar of the tag of `name`, a window, `page` or `column 1`, and presses Enter there.
  function line(self, name: string, words: string)
    self:is("the tag of " .. name, "(it => !!it && it.textContent.includes('|'))(its.tag(" .. assert(Json.encode(name)) .. "))", true)
    self:js("(name, words) => { its.put(name, words); its.enter(); }", name, words)
  end

  --- Returns the folder of the files of the window `name` (/mnt/acme/README), for a line of the shell.
  function files(self, name: string): string
    self:is(name, "!!its.window(" .. assert(Json.encode(name)) .. ")", true)
    return "/mnt/acme/$(grep '\"name\":\"" .. name .. "\"' /mnt/acme/index | cut -d '\"' -f 4)"
  end

  --- Runs `line` in a window of its own, in the column `column` if given, and does not wait.
  function starts(self, line: string, column?: integer)
    self:sh("printf '%s\\n' '" .. (if column ~= nil then "column " .. tostring(column) .. "' '" else "" end) .. "run " .. line:gsub("'", "'\\''") .. "' > /mnt/acme/new/ctl")
  end

  --- Presses Enter in the command `word` of the tag of `name`.
  function command(self, name: string, word: string)
    self:is(word .. " in the tag of " .. name, "its.tag(" .. assert(Json.encode(name)) .. ")?.textContent.split('|')[0].split(' ').includes(" .. assert(Json.encode(word)) .. ")", true)
    self:js("(name, word) => { its.in_word(name, word); its.enter(); }", name, word)
  end

  --- Waits until the program in the window `name` has ended. The next line with the same command then uses that window.
  function over(self, name: string)
    self:is("the end of " .. name, "its.over(" .. assert(Json.encode(name)) .. ")", true)
  end

  --- Runs `line` in the shell, and returns all that it printed. The tag of the page is always in view, and its output leaves the windows of the first
  --- column as they are.
  function sh(self, line: string): string
    self.puts = self.puts + 1
    local last = "over " .. tostring(self.puts) .. "."
    self:line("page", "(" .. line .. ") 2>&1; echo " .. last)
    self:is("the end of " .. line, "its.all('textarea').some(it => it.value.includes(" .. assert(Json.encode(last)) .. "))", true)
    local text = assert(Json.string_of(self:get("last => its.all('textarea').map(it => it.value).find(it => it.includes(last)).split(last)[0]", last)))
    -- The windows change their sizes at its end.
    self:is("the end", "its.all('.window').filter(it => it.querySelector('textarea')?.value.includes(" .. assert(Json.encode(last)) .. ")).every(it => its.over(its.name(it)))", true)
    return String.trim(text)
  end

  --- Writes the file `name` in the home folder, and waits until it is there.
  --- The file is whole at once: the page would take a file such as shortcuts.tl while it is still empty.
  function put(self, name: string, text: string)
    self.puts = self.puts + 1
    local said = "wrote " .. name .. " " .. tostring(self.puts) .. "."
    self:line("page", "echo " .. Codec.base64(text) .. " | base64 -d > .put && mv .put " .. name .. " && echo " .. said)
    self:text("+echo", said)
    self:over("+echo")
  end

  --- Runs one part of a test, and then does [`Page.clear`]. A page that starts has to compile its programs first, so small
  --- tests of one kind share a page. `what` names the part if it fails.
  function step(self, what: string, does: function(it: Page))
    local done, why = pcall(does, self)
    if not done then error(what .. ": " .. tostring(why), 0) end
    self:clear()
  end

  --- Closes all windows but home.md, and removes the other columns, the comments and the files that the test made. What the page remembers by
  --- itself stays: the history, the lines before, the number of columns in view, and the closed sections of a file with the same name.
  function clear(self)
    assert(self.page:resize(1000, 700))
    self:sh("for id in $(grep -v '\"name\":\"home.md\"' /mnt/acme/index | cut -d '\"' -f 4); do [ $id = $winid ] || rm -r /mnt/acme/$id; done; rm -rf /mnt/marks/* $(ls | grep -vxE 'apps|home.md|lib|practice|services|views')")
    self:command("+sh", "Del")
    self:is("only home.md is left", "its.names().join()", "home.md")
    for n = assert(Json.integer_of(self:get("its.all('.column').length"))), 2, -1 do
      -- home.md can be in any column, and a test can have changed the tags.
      self:js("() => { const at = its.all('.column').findLastIndex(it => !it.querySelector('.window')), tag = its.tag(`column ${at + 1}`); if (!tag.textContent.includes('Delcol')) { tag.textContent = 'Delcol | '; tag.dispatchEvent(new Event('input')); } its.in_word(`column ${at + 1}`, 'Delcol'); its.enter(); }")
      self:is("one column less", "its.all('.column').length", n - 1)
    end
    self:js("its.put('home.md', '')")
  end

  --- Gives the page the passkeys of a device that is played.
  function passkeys(self)
    assert(self.page:send("WebAuthn.enable"))
    assert(self.page:send("WebAuthn.addVirtualAuthenticator", { options = {
      protocol = "ctap2", ctap2Version = "ctap2_1", transport = "internal", hasResidentKey = true, hasUserVerification = true, isUserVerified = true, hasPrf = true, automaticPresenceSimulation = true,
    } }))
  end

  --- Moves the mouse to `at` in a tag. The commands of a tag show once the mouse is on it, and take no press for the first moment.
  function over_tag(self, at: Point)
    assert(self.page:move(at.x, at.y))
    assert(Clock.sleep(Clock.ms(600)))
    self:still()
  end

  --- Presses the first command `word` with the mouse.
  function hit(self, word: string)
    self:still()
    assert(self.page:wait("word => its.tag_with(word)", word))
    self:over_tag(point(self:get("word => its.tag_with(word)", word)))
    assert(self.page:click(point(self:get("word => its.command(word)", word))))
  end

  --- Returns the place that `script` gives, once nothing moves.
  function at(self, script: string, ...: Json.Value): Point
    self:still()
    return point(self:get(script, ...))
  end

  --- Waits for the first element of the window `name` that matches `selector` and has the words `text`, and returns its middle.
  function part(self, name: string, selector: string, text?: string): Point
    local FIND <const> = "(name, selector, text) => [...its.window(name)?.querySelectorAll(selector) ?? []].find(it => it.checkVisibility() && it.textContent.includes(text))"
    local came = self.page:wait(FIND, name, selector, text or "")
    if came == nil then
      self:is(name .. " with " .. selector .. " " .. (text or ""), "its.window(" .. assert(Json.encode(name)) .. ")?.innerHTML", "")
    end
    -- A program that has just written its text can still scroll to the top, which moves the part out of view. So the part must stay at its place for 0.1 s.
    self:js("async (...given) => { let last = '', still = 0; for (let n = 0; n < 80 && still < 4; n++) { const it = (" .. FIND .. ")(...given); it?.scrollIntoView({block: 'nearest'}); const now = JSON.stringify(it && its.middle(it)); still = now === last ? still + 1 : 0; last = now; await new Promise(done => setTimeout(done, 25)); } }", name, selector, text or "")
    return self:at("(...given) => its.middle((" .. FIND .. ")(...given))", name, selector, text or "")
  end

  --- Drags with the mouse from `from` to `to`. The button stays down until `ends`.
  function drag(self, from: Point, to: Point, ends?: function())
    assert(self.page:move(from.x, from.y))
    assert(self.page:hold())
    assert(self.page:move((from.x + to.x) / 2, (from.y + to.y) / 2, 4))
    assert(self.page:move(to.x, to.y, 4))
    if ends ~= nil then ends() end
    assert(self.page:release())
  end

  --- Presses the keys `chord`, `times` times.
  function press(self, chord: string, times?: integer)
    for _ = 1, times or 1 do
      assert(self.page:press(chord))
    end
  end

  function type(self, text: string)
    assert(self.page:type(text))
  end

  --- Clicks on `target`, a CSS selector or a place, with the keys `held` down.
  function click(self, target: string | Point, options?: Browser.ClickOptions, held?: {string})
    for _, key in ipairs(held or {}) do
      assert(self.page:key_down(key))
    end
    assert(self.page:click(target, options))
    for _, key in ipairs(held or {}) do
      assert(self.page:key_up(key))
    end
  end
end

--- Without `app`, the page does not keep its files (offline.js), because it would load all of them in each test.
local NO_APP <const> = "navigator.serviceWorker.register = () => new Promise(() => {});"

--- Runs `does` with the site in a page of `options`. The page shows home.md, unless `fresh` is true: then it is at no address yet. A test that
--- uses `it.page:answer` needs that, because the call waits for the worker of the page, and that one waits for its programs. With
--- `app`, the page keeps its files, so that it starts without a network.
function Page.run(options: Browser.PageOptions, does: function(it: Page), fresh?: boolean, app?: boolean)
  local answer = Site.answers()
  local one: Page? = nil
  local faults = assert(Server.serving({ handle = function(request: Server.Request): Server.Reply
    if one ~= nil and one!.asked ~= nil then one!.asked!(request) end
    return answer(request.path)
  end }, function(address: Net.Address, server: Net.Server)
    local args: mut {string} = {}
    -- A machine without a mouse gives the page none.
    if options.phone ~= true then
      args[1] = "--blink-settings=primaryHoverType=2,availableHoverTypes=2,primaryPointerType=4,availablePointerTypes=4"
    end
    -- Chrome does not start for root with its own sandbox, as in a container.
    if Env.get("HOME") == "/root" then args[#args + 1] = "--no-sandbox" end
    local browser <close> = assert(Browser.start({ args = args }))
    local page = assert(browser:page({ width = options.width or 1000, height = options.height or 700, scale = options.scale, phone = options.phone, timeout_ns = options.timeout_ns or 40000000000 }))
    assert(page:send("Page.addScriptToEvaluateOnNewDocument", { source = "(() => {" .. ITS .. (if app == true then "" else NO_APP end) .. "})()" }))
    local it: Page = { browser = browser, page = page, server = server, url = "http://localhost:" .. tostring(address.port) .. "/", puts = 0, asked = nil }
    one = it
    if fresh ~= true then it:go() end
    does(it)
    assert(#page.errors == 0, page.errors[1])
  end))
  assert(#faults == 0, faults[1])
end

return Page
