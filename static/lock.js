// The disk of the machine in the storage of the browser, and its lock. The storage `disk` has the disk as it is. That in the storage `disk-locked` is encrypted. Its
// key comes from a passkey and is not stored. The file `locked.json` contains the id of the passkey. Its presence means that `disk-locked` is valid, and any rest
// of the other storage is then deleted. The storages `keys-own` and `keys-locked` have the person's keys, and the same holds for them. Both are encrypted, because programs
// can read the files: the first with the key in the file `keys-own.key`, which no program reaches. At `/~NAME`, each of these names ends with `~NAME`.
import {Disk} from './disk.mjs';
import {Host} from './host.mjs';
import {Keys} from './keys.mjs';

/** The name of the environment, from the address `/~NAME` of the page, or `` at `/`. The name of this worker is the address. */
export const NAMED = /^\/~([\w.-]+)/.exec(name)?.[1] ?? '';
/** Returns the name of `what` in the browser's storage. Each environment has its own disk, keys and lock. */
export const own = what => NAMED ? `${what}~${NAMED}` : what;
const OPEN = own('disk'), LOCKED = own('disk-locked'), MARK = own('locked.json'), KEYS = own('keys-own'), KEYS_KEY = own('keys-own.key'), LOCKED_KEYS = own('keys-locked');
/** The keys as the page kept them before its machine had them: not encrypted. */
const BEFORE = own('keys');
/** What a locked machine does not have. */
const UNLOCKED = [OPEN, KEYS, KEYS_KEY, BEFORE], root = () => navigator.storage.getDirectory();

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

/** Writes `bytes` to the file `name` of `directory`, and returns once the browser keeps it. */
async function keep(directory, name, bytes) {
  const held = await directory.getFileHandle(name, {create: true}), file = await held.createSyncAccessHandle();
  try { file.write(bytes); file.flush(); } finally { file.close(); }
}

/** Reserves the files for this tab until this worker ends. */
export const alone = () => new Promise((has, fails) => {
  // The timeout cancels the request, so that a tab that gave up does not get the files later.
  navigator.locks.request(own('machine'), {signal: AbortSignal.timeout(5000)}, () => { has(); return new Promise(() => {}); })
    .catch(error => fails(error.name === 'TimeoutError' ? Object.assign(new Error('the machine is open in another tab. Close that tab, then reload this page'), {whole: true}) : error));
});

/** Returns the passkey that opens the machine as `{id}`, or null if the machine is not locked. Completes or reverts a lock that was interrupted. */
export async function passkey() {
  const all = await root(), mark = await there(() => all.getFileHandle(MARK)), text = mark && await (await mark.getFile()).text();
  const [open, sealed] = await Promise.all([OPEN, LOCKED].map(name => there(() => all.getDirectoryHandle(name))));
  // A power failure can lose the mark. So never delete a locked disk if it is the only one.
  if (!text && (open || !sealed)) { await gone([LOCKED, LOCKED_KEYS]); return null; }
  const id = text ? Uint8Array.fromBase64(JSON.parse(text).id) : undefined;
  await gone(UNLOCKED);
  return {id};
}

/**
 * Opens the storage of the keys, and returns it as `disk` with the 32 bytes `key` that open it (`derived` in keys.mjs). `key` is that of a locked machine. `parts` are as in `copied`.
 */
export async function openedKeys(key, parts) {
  if (key) return {disk: await Disk.open(LOCKED_KEYS, {wait: 5000}), key};
  const all = await root(), file = await there(() => all.getFileHandle(KEYS_KEY));
  let its = file && new Uint8Array(await (await file.getFile()).arrayBuffer());
  if (its?.length !== 32) {
    // No key opens what is there.
    await gone([KEYS]);
    its = crypto.getRandomValues(new Uint8Array(32));
    if (await there(() => all.getDirectoryHandle(BEFORE))) await copiedKeys(BEFORE, undefined, KEYS, its, parts);
    await keep(all, KEYS_KEY, its);
  }
  await gone([BEFORE]);
  return {disk: await Disk.open(KEYS, {wait: 5000}), key: its};
}

/** Copies the keys in the storage `from`, which `key` opens, to the new storage `to` with the key `its`. */
async function copiedKeys(from, key, to, its, {module, cosmic}) {
  const keys = await Keys.open(from, {module, cosmic, key, wait: 5000});
  try { if (!keys.empty) await keys.copy(to, its); } finally { await keys.close(); }
}

/** The key of the disk, which is its own, as the key of the passkey opens the keys too. */
export async function derived(key) {
  const base = await crypto.subtle.importKey('raw', key, 'HKDF', false, ['deriveBits']);
  return new Uint8Array(await crypto.subtle.deriveBits({name: 'HKDF', hash: 'SHA-256', salt: new Uint8Array(32), info: new TextEncoder().encode('cosmic disk 1')}, base, 256));
}

/**
 * Copies `disk` to the new storage `name`, encrypted with `key`, and compares the two (lock.tl). `parts` has the `module` and the program `cosmic`, and the
 * text of lock.tl as `locks`.
 */
async function copied(from, name, key, {module, cosmic, locks}) {
  const to = await Disk.open(name, {wait: 5000}), said = [];
  try {
    const host = new Host({args: ['cosmic', '--database', '/cosmic.db', '/boot/lock.tl', '/from/disk.db', '/to/disk.db'], workers: crossOriginIsolated, env: {PATH: '/bin', HOME: '/'}, files: {'/cosmic.db': cosmic, '/boot/lock.tl': locks}, out: (_, bytes) => said.push(bytes.slice())});
    host.mount('/from', from); host.mount('/to', to);
    host.stdin.opened(); host.stdin.push(await derived(key)); host.stdin.end();
    const code = await host.run(module);
    const text = (await new Blob(said).text()).trim();
    if (code !== 0) throw new Error(text.includes('database or disk is full') ? 'the browser has no space for the copy' : `the copy ended with status ${code}: ${text}`);
  } finally { to.close(); }
}

/**
 * Locks the machine with the passkey `id` and its `key`. The programs of the machine must have ended, and `disk` is its disk. Makes encrypted copies of it and of the
 * person's `keys` (`openedKeys`), and only then makes the copies valid.
 */
export async function lock(disk, keys, {id, key}, parts) {
  await gone([LOCKED, LOCKED_KEYS]);
  await copied(disk, LOCKED, key, parts);
  keys.disk.close();
  await copiedKeys(KEYS, keys.key, LOCKED_KEYS, key, parts);
  // The mark must be on the disk before anything is deleted.
  await keep(await root(), MARK, new TextEncoder().encode(JSON.stringify({id: id.toBase64()})));
  // The next start completes any step that fails here.
  disk.close(); await gone(UNLOCKED).catch(error => console.warn(error));
}

/** Opens the disk of the machine, with `key` that of a locked one. */
export const opened = key => Disk.open(key ? LOCKED : OPEN, {wait: 5000});
