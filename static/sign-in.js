// Signs in to `cosmic machine --page` with a passkey. It receives a key that comes from the passkey, and stores only the hash of it. The first sign-in
// makes the passkey, if `Lock` has not made one. It needs the code that `cosmic machine --page` printed, which the address has after `#`.
import {ask, create, known, remember} from './one-passkey.js';

const button = document.querySelector('#sign-in'), other = document.querySelector('#other'), says = document.querySelector('#says'), code = location.hash.slice(1), encoder = new TextEncoder();
/** Shows what the buttons do now. With a code, `other` makes another passkey, and without one, the person chooses another one. */
function shown() {
  button.textContent = code && !known() ? 'Create a passkey' : 'Sign in with a passkey';
  other.textContent = code ? 'Create another passkey' : 'Choose another passkey'; other.hidden = !known();
}
if (/(^|\.)localhost$/.test(location.hostname)) shown();
else { says.textContent = 'This page is for `cosmic machine --page` on your own computer. See /guides/page.'; button.hidden = true; }

/** Returns a key for this use alone. The same passkey can lock the machine of the page, and that key must not leave the page. */
async function derived(key) {
  const base = await crypto.subtle.importKey('raw', key, 'HKDF', false, ['deriveBits']);
  return new Uint8Array(await crypto.subtle.deriveBits({name: 'HKDF', hash: 'SHA-256', salt: new Uint8Array(32), info: encoder.encode('cosmic computer 1')}, base, 256)).toHex();
}
/** Signs in with the passkey `id`, whose key is `key`. */
async function enter({id, key}) {
  const got = await fetch('/sign-in', {method: 'POST', body: JSON.stringify({key: await derived(key), code})});
  if (!got.ok) throw new Error(code ? 'this code is not valid any more. Start `cosmic machine --page` again, and open the address that it prints' : 'your computer does not know this passkey. For a new one, open the address that `cosmic machine --page` printed for it');
  remember(id);
  location.replace('/');
}
/** Makes a passkey. It signs in if the browser gives its key already. Otherwise the person does that, once the passkey is stored. */
async function make() {
  const made = await create();
  if (made.key) return enter(made);
  says.textContent = 'The passkey is created. Once your password manager has saved it, sign in with it.';
}
/** Does `what` at a press of `one`. A failure changes nothing, so the next press is for the same passkey. */
function does(one, what) {
  one.onclick = async () => {
    button.disabled = other.disabled = true;
    try { await what(); }
    catch (error) { says.textContent = `Not signed in: ${error.message}${/[.!?]$/.test(error.message) ? '' : '.'}${known() && error.name === 'NotAllowedError' ? ' If the passkey is new, it may not be saved yet: try again.' : ''}`; }
    button.disabled = other.disabled = false; shown();
  };
}
does(button, async () => code && !known() ? make() : enter(await ask()));
does(other, async () => code ? make() : enter(await ask(true)));
