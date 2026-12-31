local Page = require("tests.page")
local Json = require("cosmic.json")
local Test = require("cosmic.test")

Test.policy{ timeout = 120, loopback = { "127.0.0.1" }, env = { "PATH", "HOME", "COSMIC_BROWSER" }, requires = { "env:COSMIC_BROWSER" } }

--- Lets the page use the clipboard, as a person does who answers the question of the browser.
local function allow(it: Page)
  assert(it.page:send("Browser.grantPermissions", { browserContextId = it.page._context, permissions = Json.array({ "clipboardReadWrite", "clipboardSanitizedWrite" }) }))
end

--- The files /dev/snarf and /mnt/snarf are the clipboard of the browser (snarf.js).
local function test_programs_copy_and_paste()
  Page.run({}, function(it: Page)
    allow(it)
    it:line("home.md", "echo übër > /dev/snarf; cat /dev/snarf")
    it:text("+echo", "übër\n")
    it:is("the text is in the clipboard", "await navigator.clipboard.readText()", "übër\n")
    -- Several forms, which a program outside of the page copied.
    it:js([[async () => {
      const it = document.createElement('canvas'); it.width = 7; it.height = 5; it.getContext('2d').fillRect(0, 0, 7, 5);
      const image = await new Promise(done => it.toBlob(done));
      await navigator.clipboard.write([new ClipboardItem({'text/plain': new Blob(['cup'], {type: 'text/plain'}), 'text/html': new Blob(['<b>cup</b>'], {type: 'text/html'}), 'image/png': image})]);
    }]])
    it:line("home.md", "sort /mnt/snarf/index; cat /dev/snarf /mnt/snarf/text/html; cp /mnt/snarf/image/png shot.png")
    it:text("+sort", '{"type":"image/png"}\n{"type":"text/html"}\n{"type":"text/plain"}\ncup')
    it:text("+sort", "<b>cup</b>")
    -- A JPEG becomes the PNG that a browser takes.
    it:line("home.md", [[echo '{"image/jpeg":{"base64":"]] .. assert(Json.string_of(it:get([[async () => { const it = document.createElement('canvas'); it.width = 9; it.height = 4; it.getContext('2d').fillRect(0, 0, 9, 4); return it.toDataURL('image/jpeg').split(',')[1]; }]]))) .. [["}}' > /mnt/snarf/all; cat /mnt/snarf/index]])
    it:is("the image", "await (async () => { try { const [item] = await navigator.clipboard.read(); if (!item.types.includes('image/png')) return 0; const {width, height} = await createImageBitmap(await item.getType('image/png')); return [width, height]; } catch (error) { return error.message; } })()", { 9, 4 })
  end)
end

--- If the browser wants a press, the page asks for it with a button.
local function test_a_press_lets_a_program_copy()
  Page.run({}, function(it: Page)
    allow(it)
    it:js([[() => {
      const real = navigator.clipboard.write.bind(navigator.clipboard);
      navigator.clipboard.write = all => navigator.userActivation.isActive && globalThis.pressed ? real(all) : Promise.reject(new DOMException('no press', 'NotAllowedError'));
      addEventListener('click', ({target}) => { if (target.matches('.snarf')) globalThis.pressed = true; }, true);
    }]])
    it:line("home.md", "echo pressed > /dev/snarf; echo ended")
    it:is("the button", "document.querySelector('.snarf')?.textContent", "A program wants the clipboard: allow")
    it:click(it:at("() => its.middle(document.querySelector('.snarf'))"))
    it:text("+echo", "ended")
    it:is("the text is in the clipboard", "[await navigator.clipboard.readText(), document.querySelector('.snarf')]", { "pressed\n", Json.null })
  end)
end
