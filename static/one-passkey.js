// The passkey of this browser for the site: it signs in to `cosmic machine --page` (sign-in.js) and locks each environment (`lock_up` in app.js).
//
// To make a passkey and to ask for it are two steps, each with a press of the person. A password manager can take a while to store a new passkey, and an ask
// before that fails like one for a passkey that is gone. So the browser remembers a new one at once, a failure forgets nothing, and only the person decides
// to make another one.
import {askPasskey, createPasskey} from './passkey.mjs';

/** Remembers the passkey `id` as the one to use. */
export const remember = id => { localStorage.passkey = id.toBase64(); };
/** Whether the browser remembers a passkey. */
export const known = () => !!localStorage.passkey;
/** Makes a passkey and remembers it. Returns its `id`, and its `key` if the browser gives it already. */
export async function create() {
  const made = await createPasskey(`cosmic ${location.host}`);
  remember(made.id);
  return made;
}
/** Asks for the passkey that the browser remembers, or with `any` or without one, for one that the person chooses. Returns its `id` and `key`. */
export const ask = any => askPasskey(known() && !any ? {id: Uint8Array.fromBase64(localStorage.passkey)} : {});
