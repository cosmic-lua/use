local Codec = require("cosmic.codec")
local Json = require("cosmic.json")
local Page = require("tests.page")
local Test = require("cosmic.test")

Test.policy{ timeout = 120, loopback = { "127.0.0.1" }, env = { "PATH", "HOME", "COSMIC_BROWSER" }, requires = { "env:COSMIC_BROWSER" } }

local PAGE <const>, WHOLE <const> = "await (await import('/screen.js')).picture()", "{x: 0, y: 0, width: innerWidth, height: innerHeight}"

--- How many of 1,000 squares may look different, because the browser draws a few letters in an image a part of a pixel away.
local MOST <const> = 3

--- How a picture differs from a screenshot of the browser.
local record Compared
  --- How many points the picture is wider and higher.
  wider: integer
  higher: integer
  --- How many of 1,000 squares look different.
  other: integer
end

--- Compares `picture`, an expression for a PNG in base64, with a screenshot of the place `box` in the page, and fails if a person can see a difference.
local function same(it: Page, picture: string, box: string, most?: integer)
  it:still()
  local got = it:get([[async shot => {
    const pixels = async (data, x, y, size) => {
      const image = await createImageBitmap(new Blob([Uint8Array.fromBase64(data)])), {width, height} = size ?? image;
      const to = new OffscreenCanvas(width, height).getContext('2d');
      to.drawImage(image, -x, -y);
      return {width, height, data: to.getImageData(0, 0, width, height).data};
    };
    const {x, y, width, height} = ]] .. box .. [[, mine = await pixels(]] .. picture .. [[, 0, 0), real = await pixels(shot, Math.round(x), Math.round(y), mine);
    // The light of a square of 8 by 8 pixels. The browser can smooth letters in an image in another way, which changes their pixels and not their light.
    const light = ({data, width}, x, y) => { let sum = 0; for (let n = 0; n < 64; n++) { const at = 4 * ((y + (n >> 3)) * width + x + n % 8); sum += data[at] + data[at + 1] + data[at + 2]; } return sum / 192; };
    let other = 0, all = 0;
    const both = new OffscreenCanvas(500, 300), on = both.getContext('2d'); for (const [n, it] of [mine, real].entries()) { const one = new OffscreenCanvas(it.width, it.height); one.getContext('2d').putImageData(new ImageData(it.data, it.width, it.height), 0, 0); on.drawImage(one, 0, n * 150); }
    const seen = navigator.userAgent + ' ' + new Uint8Array(await (await both.convertToBlob()).arrayBuffer()).toBase64();
    for (let y = 0; y + 8 <= mine.height; y += 8) for (let x = 0; x + 8 <= mine.width; x += 8) { all++; if (Math.abs(light(mine, x, y) - light(real, x, y)) > 12) other++; }
    return {wider: mine.width - Math.round(width), higher: mine.height - Math.round(height), other: Math.ceil(1000 * other / all), seen};
  }]], Codec.base64(assert(it.page:screenshot())))
  local facts = assert(Json.object_of(got))
  print("TRIAL " .. tostring(Json.string_of(facts["seen"])))
  local found: Compared = { wider = assert(Json.integer_of(facts["wider"])), higher = assert(Json.integer_of(facts["higher"])), other = assert(Json.integer_of(facts["other"])) }
  assert(found.wider == 0 and found.higher == 0 and found.other <= (most or MOST) - 99, ("%d wider, %d higher, %d of 1,000 squares differ"):format(found.wider, found.higher, found.other))
end

--- A picture shows what the browser shows (screen.js), and a program reads it as a file.
local function test_programs_read_pictures()
  Page.run({}, function(it: Page)
    it:window("home.md")
    -- This also opens the second column, so that the window keeps its width.
    local home = it:sh("echo " .. it:files("home.md"))
    it:line("page", "base64 -w0 " .. home .. "/window; echo; echo ended")
    it:text("+base64", "ended")
    it:over("+base64")
    same(it, "its.field('+base64').value.match(/iVBOR\\S*/)[0]", "its.window('home.md').getBoundingClientRect()")
    same(it, PAGE, WHOLE)
    it:is("the size of /dev/screen", "innerWidth + ' ' + innerHeight", it:sh("head -c 24 /dev/screen | tail -c 8 | od -An -tu1 | awk '{ print $3 * 256 + $4, $7 * 256 + $8 }'"))
  end)
end

--- What lies above the page or is no element is in the picture too.
local function test_lists_and_selections_are_in_a_picture()
  Page.run({}, function(it: Page)
    it:window("home.md")
    it:js("() => { const it = its.tag('home.md'); it.focus(); getSelection().selectAllChildren(it); }")
    -- The browser draws the selection a row of pixels higher than the letters.
    same(it, PAGE, WHOLE, 12)
    it:js("() => { getSelection().collapse(its.tag('home.md'), 0); const list = Object.assign(document.createElement('div'), {className: 'choices', popover: 'manual', textContent: 'heron, wren and finch'}); its.window('home.md').before(list); Object.assign(list.style, {left: '60px', top: '120px'}); list.showPopover(); }")
    same(it, PAGE, WHOLE)
  end)
end

--- A window that is out of view looks in its picture as it does when it has all of its column.
local function test_a_picture_of_a_window_out_of_view()
  Page.run({ width = 900, height = 400 }, function(it: Page)
    it:sh("seq 1 200 > long.txt; for n in 1 2 3 4 5 6 7; do echo $n > $n.txt; done")
    it:line("page", "seq 1 200")
    it:text("+seq", "200")
    it:js("() => { its.put('+seq', 'echo ' + 'heron '.repeat(30)); }")
    for n = 1, 7 do
      it:line("page", tostring(n) .. ".txt")
      it:window(tostring(n) .. ".txt")
    end
    it:is("out of view", "its.window('+seq').matches('.off')", true)
    it:still()
    it:js("async () => { const it = its.window('+seq'); globalThis.before = its.field('+seq').scrollTop; globalThis.hidden = await (await import('/screen.js')).picture(it); }")
    it:is("the window keeps its place", "before > 0 && its.field('+seq').scrollTop === before && its.window('+seq').matches('.off')", true)
    -- The same window in view, with all of its column.
    it:js("() => { for (const it of its.all('.window')) if (it.parentElement === its.window('+seq').parentElement && it !== its.window('+seq')) { it.classList.add('off'); it.style.flex = '0 0 0px'; } const it = its.window('+seq'); it.classList.remove('off'); it.style.flex = '1 1 0'; it.style.maxHeight = 'none'; }")
    same(it, "hidden", "its.window('+seq').getBoundingClientRect()")
  end)
end

--- A program finds its own window by its number and its parents in /prog.
local function test_a_program_reads_its_own_window()
  Page.run({}, function(it: Page)
    -- The tag changes at the start and as the time goes on, so two pictures in a row are the same only after a while.
    it:line("home.md", "echo first; until sh -c 'cp /dev/window mine.png'; cp /mnt/acme/$winid/window same.png; cmp -s mine.png same.png; do :; done; echo equal")
    it:text("+echo", "equal")
  end)
end

--- A picture shows what was written just before it.
local function test_a_picture_has_the_last_change()
  Page.run({}, function(it: Page)
    it:put("notes.md", "# Heron\n")
    it:line("home.md", "notes.md")
    it:window("notes.md")
    it:still()
    local at = it:sh("echo " .. it:files("notes.md"))
    it:line("home.md", ("cp %s/window old.png; printf '# Wren\\n\\n- one\\n- two\\n' > %s/body; cp %s/window now.png; sleep 1; cp %s/window later.png; cmp now.png later.png && ! cmp -s old.png now.png && echo fresh"):format(at, at, at, at))
    it:text("+cp", "fresh")
  end)
end
