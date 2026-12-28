// The lock of the machine. The browser keeps the machine's files in a store, sealed with a key. That of `machine` is no secret, as it lies beside what could
// open it. That of `locked` is from a passkey, and nothing here keeps it. The file `locked.json`, which has the name of the passkey, says that `locked` holds:
// what is left of the other then goes.
import {PrivateFiles} from './host.mjs';

export const OPEN = new Uint8Array(32);
const MARK = 'locked.json', PIECE = 2 ** 20, root = () => navigator.storage.getDirectory();

/** What a look for a file gives, or null where there is none. */
const there = async look => { try { return await look(); } catch (error) { if (error.name === 'NotFoundError') return null; throw error; } };
/** Deletes what has these names. The worker of a page that was just loaded again holds its files for a moment more. */
async function gone(names) {
  const all = await root(), until = performance.now() + 5000;
  for (const name of names) for (;;) try { await there(() => all.removeEntry(name, {recursive: true})); break; } catch (error) {
    if (error.name !== 'NoModificationAllowedError' || performance.now() > until) throw error;
    await new Promise(done => setTimeout(done, 20));
  }
}

/** Has the files for this tab alone, as long as this worker lives. */
export const alone = () => new Promise((has, fails) => {
  // A tab that gave up does not have them later.
  navigator.locks.request('machine', {signal: AbortSignal.timeout(5000)}, () => { has(); return new Promise(() => {}); })
    .catch(error => fails(error.name === 'TimeoutError' ? Object.assign(new Error('it is open in another tab: close that, then load this page again'), {whole: true}) : error));
});

/** The passkey that opens the machine, `{id}`, or null for a machine that is not locked. A lock that was cut short is finished or taken back. */
export async function passkey() {
  const all = await root(), mark = await there(() => all.getFileHandle(MARK)), text = mark && await (await mark.getFile()).text();
  const [open, sealed] = await Promise.all(['machine', 'locked'].map(name => there(() => all.getDirectoryHandle(name))));
  // The mark may be lost with the power. A store that is there alone is never deleted.
  if (!text && (open || !sealed)) { await gone(['locked']); return null; }
  const id = text ? Uint8Array.fromBase64(JSON.parse(text).id) : undefined;
  await gone(['machine', 'ui']);
  return {id};
}

/** Whether each file of `one` is in `other`, byte for byte, and no other is there. */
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

/** Locks the machine, whose programs have ended and whose store is `old`, with the passkey `id` and its `key`: copies the files, reads the copy again, and only then lets it hold. `seals` does the same for the keys of the person. */
export async function lock(old, {id, key}, module, seals) {
  if (old.damaged.length) throw new Error('a file of its store is damaged, and would be lost');
  const files = old.list(), piece = new Uint8Array(PIECE);
  let made;
  try {
    made = await PrivateFiles.open('locked', {key, module, spare: files.length});
    for (const {path, kind, mode, bytes} of files) {
      const copy = made.create(path, kind, mode);
      for (let at = 0; at < bytes.size; at += PIECE) copy.write(piece.subarray(0, bytes.read(piece, at)), at);
    }
    made.close();
    made = await PrivateFiles.open('locked', {key, module, spare: 0, wait: 5000});
    if (!same(old, made)) throw new Error('the copy is not the same');
  } catch (error) {
    // What the store refuses has the number that a program gets: 51 is ENOSPC, and another one is of bytes that cannot be read.
    throw error.errno === 51 || error.name === 'QuotaExceededError' ? new Error('the browser has no room for the copy') : error.errno ? new Error('a file of its store is damaged') : error;
  } finally { made?.close(); }
  const mark = await (await (await root()).getFileHandle(MARK, {create: true})).createSyncAccessHandle();
  // It is on the disk before anything goes.
  try { mark.write(new TextEncoder().encode(JSON.stringify({id: id.toBase64()}))); mark.flush(); } finally { mark.close(); }
  // What fails here the next load does.
  await seals().catch(error => console.warn(error)); old.close(); await gone(['machine', 'ui']).catch(error => console.warn(error));
}
