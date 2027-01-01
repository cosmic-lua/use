local Page = require("tests.page")
local Json = require("cosmic.json")
local Test = require("cosmic.test")

Test.policy{ timeout = 120, loopback = { "127.0.0.1" }, env = { "PATH", "HOME", "COSMIC_BROWSER" }, requires = { "env:COSMIC_BROWSER" } }

--- Types in place of what is there, as a person does after Cmd+F.
local function seek(it: Page, words: string, status: string, found: {string})
  it:press("Control+f")
  it:type(words)
  it:is("the matches of " .. words, "[its.status('c.md'), its.lit('found')]", { status, Json.array(found) })
end

--- Cmd+F searches in the window, also over signs of Markdown and line breaks.
local function test_find_in_a_window()
  Page.run({}, function(it: Page)
    it:put("c.md", "One **cat** here.\n\nTwo Cats there.\n\nA cat\nagain, a [dog](cat.md).\n")
    it:line("home.md", "c.md")
    it:is("the text", "!!its.words('c.md', 'Two')", true)
    it:click(it:at("() => its.middle(its.words('c.md', 'Two'))"))
    it:press("Control+f")
    it:is("Look in the tag", "its.after('c.md')", "Look")
    it:type("cat")
    it:is("all matches", "[its.status('c.md'), its.lit('found'), its.held('c.md'), document.activeElement.className]", { "1 of 3", { "cat", "Cat", "cat" }, "cat", "tag" })
    for _, step in ipairs({ { "Enter", "2 of 3" }, { "Control+g", "3 of 3" }, { "Enter", "1 of 3" }, { "Shift+Enter", "3 of 3" } }) do
      it:press(step[1]!)
      it:is(step[1]!, "its.status('c.md')", step[2]!)
    end
    seek(it, "cat again", "1 of 1", { "cat\nagain" })
    seek(it, "one cat", "1 of 1", { "One cat" })
    seek(it, "Cat", "1 of 1", { "Cat" })
    seek(it, "Catzz", "no match", {})
    it:press("Escape")
    it:is("Escape", "[its.after('c.md'), its.status('c.md'), document.activeElement.className]", { "", "", "body" })
    -- In the source, from the cursor on.
    it:command("c.md", "Source")
    it:is("the source", "its.window('c.md').querySelector('.body').hidden", true)
    it:js("(it => { it.focus(); it.setSelectionRange(20, 20); })(its.field('c.md'))")
    seek(it, "cat", "2 of 4", { "cat", "Cat", "cat", "cat" })
    it:press("Escape")
    it:is("the match stays", "(it => [document.activeElement === it, it.value.slice(it.selectionStart, it.selectionEnd)])(its.field('c.md'))", { true, "Cat" })
  end)
end

--- Pastes or drops `files` in the page, each { name, width of the image } or { name, text, type }. Returns whether the page took them.
local function give(it: Page, kind: string, files: {Json.Value}, text: string): Json.Value
  return it:get([[async (kind, files, text) => {
    const all = new DataTransfer(); if (text) all.setData('text/plain', text);
    for (const [name, size, type] of files) {
      let blob;
      if (type) blob = new Blob([type === 'application/zip' ? new Uint8Array([0, 255]) : size], {type});
      else { const it = document.createElement('canvas'); it.width = size; it.height = 40; it.getContext('2d').fillRect(0, 0, size, 40); blob = await new Promise(done => it.toBlob(done)); }
      all.items.add(new File([blob], name, {type: type ?? 'image/png'}));
    }
    const event = kind === 'paste' ? new ClipboardEvent('paste', {clipboardData: all, bubbles: true, cancelable: true}) : new DragEvent('drop', {dataTransfer: all, bubbles: true, cancelable: true});
    (kind === 'paste' ? document.activeElement : its.window('box/c.md')).dispatchEvent(event);
    return event.defaultPrevented;
  }]], kind, Json.array(files), text)
end

local function image(it: Page, name: string, width: integer)
  it:is("the image " .. name, "(it => it && [it.naturalWidth, it.clientWidth > 0, it.src.startsWith('blob:')])(its.window('" .. name .. "')?.querySelector('.body img'))", { width, true, true })
end

--- An image or a text that is pasted or dropped becomes a file beside that of the window, and opens.
local function test_pasted_and_dropped_files()
  Page.run({}, function(it: Page)
    -- The test types in the tag of each window, so all stay in view.
    it:line("home.md", "Show 9 Windows")
    it:is("nine windows", "its.rows[0]", 9)
    it:line("home.md", "mkdir -p box; echo a text > box/c.md; plumb box/c.md")
    it:is("the text", "!!its.words('box/c.md', 'a text')", true)
    it:click(it:at("() => its.middle(its.words('box/c.md', 'a text'))"))
    assert(give(it, "paste", { { "image.png", 60 } }, "") == true)
    image(it, "box/image.png", 60)
    it:js("its.put('box/c.md', '')")
    assert(give(it, "paste", { { "image.png", 70 } }, "") == true)
    image(it, "box/image-2.png", 70)
    -- Text goes first.
    assert(give(it, "paste", { { "image.png", 60 } }, "a\tb") == false)
    assert(give(it, "drop", { { "Screenshot 2026 at 8.53\u{202f}PM.png", 80 }, { "note.txt", "hello", "text/plain" }, { "x.bin", "", "application/zip" } }, "") == true)
    image(it, "box/Screenshot-2026-at-8.53-PM.png", 80)
    it:text("box/note.txt", "hello")
    it:text("box/+Errors", "box/x.bin: the file is not text")
    -- In a text, and again when the file changes.
    it:put("pic.md", "![a shot](box/image.png) and ![none](box/none.png)\n")
    it:line("home.md", "pic.md")
    image(it, "pic.md", 60)
    it:line("home.md", "cp box/image-2.png box/image.png; echo copied")
    it:text("+cp", "copied")
    it:command("box/image.png", "Get")
    image(it, "box/image.png", 70)
    image(it, "pic.md", 70)
    it:reload()
    image(it, "box/image.png", 70)
  end)
end
