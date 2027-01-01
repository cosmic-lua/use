--- The page changes only the blocks of a rendered text that changed. After random changes, it must show what it would show if it drew all of them anew.

local Page = require("tests.page")
local Json = require("cosmic.json")
local Test = require("cosmic.test")

Test.policy{ timeout = 120, loopback = { "127.0.0.1" }, env = { "PATH", "HOME", "COSMIC_BROWSER" }, requires = { "env:COSMIC_BROWSER" } }

--- Gives the page `steps` changes and returns the first fault, or "". The numbers come from `seed`.
local CHANGES <const> = [=[(seed, steps) => {
  const id = its.id('home.md'), body = its.window('home.md').querySelector('.body');
  let state = seed; const below = most => { state = (state * 1103515245 + 12345) % 2147483648; return Math.floor(state / 65536) % most; };
  const words = () => Array.from({length: 1 + below(4)}, () => ['one', 'two', '&amp;', 'é😀', '<b>bold</b>', '<a href="./a.md" data-open="a.md">a.md</a>'][below(6)]).join(' ');
  const kinds = [() => `<p>${words()}</p>\n`, () => `<p>${words()}</p>\n`, () => `<h2>${words()}</h2>\n`, () => `<ul>\n<li>${words()}</li>\n<li>${words()}</li>\n</ul>\n`, () => `<blockquote>\n<p>${words()}</p>\n</blockquote>\n`, () => `<pre><code>${words()}\n</code></pre>\n`,
    () => `<details>\n<summary>${words()}</summary>\n<p>${words()}</p>\n</details>\n`, () => `<form class="block" data-block="1" data-view="choice"><label><input name="a" value="${below(3)}">${words()}</label><input type="checkbox"${below(2) ? ' checked' : ''}></form>`, () => '<hr />\n'];
  const made = html => { const its = document.createElement('template'); its.innerHTML = html; return its.content.firstElementChild; };
  // What the page adds to a block itself does not count.
  const plain = node => node.nodeType === Node.TEXT_NODE ? node.data : node.nodeType !== Node.ELEMENT_NODE || node.matches('.groups') ? '' : `<${node.localName} ${['href', 'data-view', 'name', 'value'].map(name => node.getAttribute(name)).join()} ${node.value ?? ''} ${node.checked ?? ''}>${[...node.childNodes].map(plain).join('')}</>`;
  const drawn = () => [...body.children].filter(one => !one.matches('.groups')).map(plain);
  const give = (from, gone, blocks) => its.machine.onmessage({data: {kind: 'html', id, from, gone, ahead: 0, blocks: blocks.map(html => ({html, places: [], size: html.length}))}});
  let all = []; give(1, undefined, all);
  for (let n = 1; n <= steps; n++) {
    const from = below(all.length + 1), how = below(6), was = all;
    let gone = Math.min(below(3), all.length - from), coming = Array.from({length: below(all.length > 12 ? 2 : 4)}, () => kinds[below(kinds.length)]());
    // New words at the end of a paragraph, and a form with another value, have a way of their own. Some of the blocks that come are as before.
    if (how === 0 && all[from]?.startsWith('<p>')) { gone = 1; coming = [all[from].replace('</p>', ` ${words()}</p>`), ...coming]; }
    if (how === 1 && all[from]?.startsWith('<form')) { gone = 1; coming = [all[from].replace(/value="\d"/, `value="${below(3)}"`)]; }
    if (how === 2) coming = [...all.slice(from, from + below(2)), ...coming, ...all.slice(Math.max(from, from + gone - 1), from + gone)];
    all = all.toSpliced(from, gone, ...coming); give(from + 1, gone, coming);
    const has = drawn(), wanted = all.map(html => plain(made(html)));
    if (has.join('\n') !== wanted.join('\n')) return JSON.stringify({step: n, from, gone, was, coming, has, wanted}, null, 1);
  }
  return '';
}]=]

local function test_changed_blocks_are_drawn_as_all_blocks_anew()
  Page.run({}, function(it: Page)
    for seed = 1, 4 do
      local fault = Json.string_of(it:get(CHANGES, seed, 500))
      assert(fault == "", "seed " .. tostring(seed) .. ": " .. tostring(fault))
    end
  end)
end
