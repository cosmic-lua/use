// Signs in to `cosmic machine --page` with a passkey. It receives a key that comes from the passkey, and stores only the hash of it. The first sign-in
// makes the passkey. It needs the code that `cosmic machine --page` printed, which the address has after `#`.
import {askPasskey, makePasskey} from './passkey.mjs';

const button = document.querySelector('#sign-in'), says = document.querySelector('#says'), code = location.hash.slice(1), encoder = new TextEncoder();
if (location.hostname !== 'localhost') { says.textContent = 'This page is for `cosmic machine --page` on your own computer. See /guides/page.'; button.hidden = true; }
if (code) button.textContent = 'Create a passkey';

/** Returns a key for this use alone. The same passkey can lock the machine of the page, and that key must not leave the page. */
async function derived(key) {
  const base = await crypto.subtle.importKey('raw', key, 'HKDF', false, ['deriveBits']);
  return new Uint8Array(await crypto.subtle.deriveBits({name: 'HKDF', hash: 'SHA-256', salt: new Uint8Array(32), info: encoder.encode('cosmic bridge 1')}, base, 256)).toHex();
}
button.onclick = async () => {
  button.disabled = true;
  try {
    const known = localStorage.bridge, {id, key} = code ? await makePasskey(`bridge ${location.host}`) : await askPasskey({id: known && Uint8Array.fromBase64(known)});
    const got = await fetch('/sign-in', {method: 'POST', body: JSON.stringify({key: await derived(key), code})});
    if (!got.ok) throw new Error(code ? '`cosmic machine --page` printed another code later' : 'your computer does not know this passkey. For a new one, open the address that `cosmic machine --page` printed for it');
    localStorage.bridge = id.toBase64();
    location.replace('/');
  } catch (error) { says.textContent = `Not signed in: ${error.message}`; button.disabled = false; }
};
