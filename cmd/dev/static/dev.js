// What the dev server adds to each page (cmd/dev/main.tl). A saved file loads the page again. A saved stylesheet takes the place of the old one, and a saved
// file of the home folder goes to the program that holds the windows. The faults of Teal are shown until they are fixed.
const here = new URL(import.meta.url), seen = here.searchParams.get('page'), told = document.createElement('pre'), WORN = '/home/style.css';
let css = here.searchParams.get('css'), came = Number(here.searchParams.get('came')), sending = Promise.resolve();
Object.assign(told.style, {position: 'fixed', inset: 'auto 0 0', zIndex: 99999, margin: 0, padding: '12px 16px', maxHeight: '50vh', overflow: 'auto', whiteSpace: 'pre-wrap', font: '12px/1.5 monospace', color: '#fff', background: '#7a1f1f'});
const text = () => fetch(WORN).then(got => got.text());
let worn = text();

/** Loads each stylesheet again. The old one stays until the new one is there, so nothing flashes. */
async function styled() {
  for (const link of document.querySelectorAll('link[data-coming]')) link.remove();
  await Promise.all([...document.querySelectorAll('link[rel=stylesheet]')].map(old => new Promise(done => {
    const link = old.cloneNode(), url = new URL(old.href);
    url.searchParams.set('css', css); link.href = url; link.dataset.coming = '';
    link.onload = () => { old.remove(); delete link.dataset.coming; done(); }; link.onerror = () => { link.remove(); done(); };
    old.after(link);
  })));
  // The page also has the person's copy of this stylesheet, which wins. It changes too, unless the person has edited it.
  const before = await worn, after = await (worn = text());
  if (document.adoptedStyleSheets.length && localStorage.getItem('style') === before) { localStorage.setItem('style', after); document.adoptedStyleSheets[0].replaceSync(after); }
}

/** Sends the files of the home folder in `home`, the number of the newest change of each by its name, that this page does not have yet. */
async function sent(home) {
  const names = Object.keys(home).filter(name => home[name] > came), app = document.querySelector('script[src="/app.js"]');
  if (!names.length || !app) return;
  came = Math.max(...Object.values(home));
  const files = await Promise.all(names.map(async name => [name, await (await fetch(`/home/${name}`)).text()]));
  (await import('/app.js')).write('page/came', JSON.stringify(Object.fromEntries(files)));
}

new EventSource('/dev/events').addEventListener('now', ({data}) => {
  const now = JSON.parse(data);
  if (now.page !== seen) return location.reload();
  if (now.css !== css) { css = now.css; styled(); }
  // One after the other, so that an older text never comes last.
  sending = sending.then(() => sent(now.home)).catch(() => location.reload());
  told.textContent = now.trouble;
  if (now.trouble) document.body.append(told); else told.remove();
});
