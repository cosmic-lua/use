local Codec = require("cosmic.codec")
local Json = require("cosmic.json")
local Page = require("tests.page")
local Test = require("cosmic.test")

Test.policy{ timeout = 120, loopback = { "127.0.0.1" }, env = { "PATH", "HOME", "COSMIC_BROWSER" }, requires = { "env:COSMIC_BROWSER" } }

local PAGE <const>, WHOLE <const> = "await (await import('/screen.js')).picture()", "{x: 0, y: 0, width: innerWidth, height: innerHeight}"

--- How many of 10,000 pixels may look different, because the browser draws a few letters in an image a part of a pixel away.
local MOST <const> = 3

--- How a picture differs from a screenshot of the browser.
local record Compared
  --- How many points the picture is wider and higher.
  wider: integer
  higher: integer
  --- How many of 10,000 pixels look different.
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
    let other = 0;
    for (let n = 0; n < mine.data.length; n += 4) if ([0, 1, 2].some(c => Math.abs(mine.data[n + c] - real.data[n + c]) > 60)) other++;
    return {wider: mine.width - Math.round(width), higher: mine.height - Math.round(height), other: Math.ceil(40000 * other / mine.data.length)};
  }]], Codec.base64(assert(it.page:screenshot())))
  local facts = assert(Json.object_of(got))
  local found: Compared = { wider = assert(Json.integer_of(facts["wider"])), higher = assert(Json.integer_of(facts["higher"])), other = assert(Json.integer_of(facts["other"])) }
  assert(found.wider == 0 and found.higher == 0 and found.other <= (most or MOST), ("%d wider, %d higher, %d of 10,000 pixels differ"):format(found.wider, found.higher, found.other))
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
    for n = 1, 7 do
      it:line("page", tostring(n) .. ".txt")
      it:window(tostring(n) .. ".txt")
    end
    it:is("out of view", "its.window('+seq').matches('.off')", true)
    it:still()
    -- The rows of the picture that have ink: also the last lines of the window, as it follows its output.
    local low = it:get([[async () => {
      const image = await createImageBitmap(new Blob([Uint8Array.fromBase64(await (await import('/screen.js')).picture(its.window('+seq')))]));
      const to = new OffscreenCanvas(image.width, image.height).getContext('2d'); to.drawImage(image, 0, 0);
      const inked = y => { const row = to.getImageData(12, y, 60, 1).data; return row.some((value, n) => Math.abs(value - row[n % 4]) > 60); };
      return [0.3, 0.5, 0.7].map(part => Array.from({length: 24}, (_, n) => Math.round(image.height * part) + n).some(inked)).concat(image.height === its.window('+seq').parentElement.clientHeight);
    }]])
    local found = assert(Json.encode(low))
    assert(found == "[true,true,true,true]", found)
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
