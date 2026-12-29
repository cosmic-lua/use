// Signs in to a bridge (cmd/bridge/README.md) with a passkey. The bridge receives a key that comes from the passkey, and stores only the hash of it. The
// first sign-in makes the passkey. It needs the code that the bridge printed, which the address has after `#`. An app opens this page with `?app`, and
// receives the key at an address that only it gets. It then signs in with it.
import {askPasskey, makePasskey} from './passkey.mjs';

const button = document.querySelector('#sign-in'), says = document.querySelector('#says'), code = location.hash.slice(1), encoder = new TextEncoder();
if (location.hostname !== 'localhost') { says.textContent = 'This page is for a bridge on your own computer. See /guides/bridge.'; button.hidden = true; }
if (code) button.textContent = 'Create a passkey';

/** Returns a key for the bridge alone. The same passkey can lock the machine of the page, and that key must not leave the page. */
async function derived(key) {
  const base = await crypto.subtle.importKey('raw', key, 'HKDF', false, ['deriveBits']);
  return new Uint8Array(await crypto.subtle.deriveBits({name: 'HKDF', hash: 'SHA-256', salt: new Uint8Array(32), info: encoder.encode('cosmic bridge 1')}, base, 256)).toHex();
}
button.onclick = async () => {
  button.disabled = true;
  try {
    const known = localStorage.bridge, {id, key} = code ? await makePasskey(`bridge ${location.host}`) : await askPasskey({id: known && Uint8Array.fromBase64(known)});
    const mine = await derived(key), got = await fetch('/sign-in', {method: 'POST', body: JSON.stringify({key: mine, code})});
    if (!got.ok) throw new Error(code ? 'the bridge has a passkey already, or it printed another code later. Open /sign-in without the code, or start the bridge again' : 'the bridge does not know this passkey');
    localStorage.bridge = id.toBase64();
    location.replace(location.search === '?app' ? `as.cosmic.app:${mine}` : '/');
  } catch (error) { says.textContent = `Not signed in: ${error.message}`; button.disabled = false; }
};
