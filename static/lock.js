// The lock of the machine. The browser keeps the files of the machine in a store that is encrypted with a key. The key of the store `machine` is not
// secret, because it is stored beside the files. The key of the store `locked` comes from a passkey and is not stored. The file `locked.json`
// contains the id of the passkey. Its presence means that `locked` is valid, and any rest of the other store is then deleted. The stores `keys` and
// `keys-locked` have the person's keys (keys.mjs), and the same holds for them. At `/~NAME`, each of these names ends with `~NAME`.
import {PrivateFiles} from './host.mjs';

export const OPEN = new Uint8Array(32);
/** The name of the environment, from the address `/~NAME` of the page, or `` at `/`. The name of this worker is the address. */
export const NAMED = /^\/~([\w.-]+)/.exec(name)?.[1] ?? '';
/** Returns the name of `what` in the browser's storage. Each environment has its own disk, keys and lock. */
export const own = what => NAMED ? `${what}~${NAMED}` : what;
export const KEYS = own('keys'), LOCKED_KEYS = own('keys-locked');
const MACHINE = own('machine'), LOCKED = own('locked'), MARK = own('locked.json'), OLD = [MACHINE, KEYS, ...NAMED ? [] : ['ui']], PIECE = 2 ** 20, root = () => navigator.storage.getDirectory();

/** Returns the result of `look`, or null if the file does not exist. */
const there = async look => { try { return await look(); } catch (error) { if (error.name === 'NotFoundError') return null; throw error; } };
/** Deletes the entries with these names. After a reload, the worker of the previous page holds its files for a moment, so this tries again. */
export async function gone(names) {
  const all = await root(), until = performance.now() + 5000;
  for (const name of names) for (;;) try { await there(() => all.removeEntry(name, {recursive: true})); break; } catch (error) {
    if (error.name !== 'NoModificationAllowedError' || performance.now() > until) throw error;
    await new Promise(done => setTimeout(done, 20));
  }
}

/** Reserves the files for this tab until this worker ends. */
export const alone = () => new Promise((has, fails) => {
  // The timeout cancels the request, so that a tab that gave up does not get the files later.
  navigator.locks.request(MACHINE, {signal: AbortSignal.timeout(5000)}, () => { has(); return new Promise(() => {}); })
    .catch(error => fails(error.name === 'TimeoutError' ? Object.assign(new Error('the machine is open in another tab. Close that tab, then reload this page'), {whole: true}) : error));
});

/** Returns the passkey that opens the machine as `{id}`, or null if the machine is not locked. Completes or reverts a lock that was interrupted. */
export async function passkey() {
  const all = await root(), mark = await there(() => all.getFileHandle(MARK)), text = mark && await (await mark.getFile()).text();
  const [open, sealed] = await Promise.all([MACHINE, LOCKED].map(name => there(() => all.getDirectoryHandle(name))));
  // A power failure can lose the mark. So never delete `locked` if it is the only store.
  if (!text && (open || !sealed)) { await gone([LOCKED, LOCKED_KEYS]); return null; }
  const id = text ? Uint8Array.fromBase64(JSON.parse(text).id) : undefined;
  await gone(OLD);
  return {id};
}

/** Returns whether `one` and `other` contain the same files with the same bytes. */
function same(one, other) {
  const files = new Map(other.list().map(file => [file.path, file])), a = new Uint8Array(PIECE), b = new Uint8Array(PIECE);
  return files.size === one.list().length && one.list().every(({path, kind, mode, bytes}) => {
    const twin = files.get(path);
    if (twin?.kind !== kind || twin.mode !== mode || twin.bytes.size !== bytes.size) return false;
    for (let at = 0; at < bytes.size; at += PIECE) {
      const n = bytes.read(a, at);
      if (twin.bytes.read(b, at) !== n) return false;
      for (let i = 0; i < n; i++) if (a[i] !== b[i]) return false;
    }
    return true;
  });
}

/**
 * Locks the machine with the passkey `id` and its `key`. The programs of the machine must have ended, and `old` is its store. Copies the files and the
 * person's `keys`, compares the copy of the files with the original, and only then makes the copies valid.
 */
export async function lock(old, keys, {id, key}, module) {
  if (old.damaged.length) throw new Error('a file in the store is damaged and would be lost');
  const files = old.list(), piece = new Uint8Array(PIECE);
  let made;
  try {
    made = await PrivateFiles.open(LOCKED, {key, module, spare: files.length});
    for (const {path, kind, mode, bytes} of files) {
      const copy = made.create(path, kind, mode);
      for (let at = 0; at < bytes.size; at += PIECE) copy.write(piece.subarray(0, bytes.read(piece, at)), at);
    }
    made.close();
    made = await PrivateFiles.open(LOCKED, {key, module, spare: 0, wait: 5000});
    if (!same(old, made)) throw new Error('the copy differs from the original');
    if (!keys.empty) await keys.copy(LOCKED_KEYS, key);
    await keys.close();
  } catch (error) {
    // `errno` is the number that a program receives. 51 is ENOSPC. Any other number means that bytes cannot be read.
    throw error.errno === 51 || error.name === 'QuotaExceededError' ? new Error('the browser has no space for the copy') : error.errno ? new Error('a file in the store is damaged') : error;
  } finally { made?.close(); }
  const mark = await (await (await root()).getFileHandle(MARK, {create: true})).createSyncAccessHandle();
  // The mark must be on the disk before anything is deleted.
  try { mark.write(new TextEncoder().encode(JSON.stringify({id: id.toBase64()}))); mark.flush(); } finally { mark.close(); }
  // The next start completes any step that fails here.
  old.close(); await gone(OLD).catch(error => console.warn(error));
}
