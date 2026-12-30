// The passkey of this browser for the site: it signs in to `cosmic machine --page` (sign-in.js) and locks each environment (`lock_up` in app.js).
import {askPasskey, makePasskey} from './passkey.mjs';

let failed = false;
/** Remembers the passkey `id` as the one to use. */
export const remember = id => { localStorage.passkey = id.toBase64(); };
/** Makes the next ask one for another passkey. */
export const other = () => { failed = true; };
/** Whether the browser remembers a passkey. */
export const known = () => !failed && !!localStorage.passkey;
/**
 * Asks for the passkey that the browser remembers, and returns its `id` and `key`. If it remembers none, this makes one, or without `makes` lets the
 * person choose one. After a failure, the next call does so too, because the person may have deleted the passkey.
 */
export async function passkey(makes) {
  if (!known()) return makes ? makePasskey(`cosmic ${location.host}`) : askPasskey();
  try { return await askPasskey({id: Uint8Array.fromBase64(localStorage.passkey)}); }
  catch (error) { other(); throw makes ? new Error(`${error.message} If this passkey is gone, try again to make a new one.`) : error; }
}
