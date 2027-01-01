// The disk of the machine in the storage of the browser, and its lock. The storage `disk` has the disk as it is. That in the storage `disk-locked` is encrypted. Its
// key comes from a passkey and is not stored. The file `locked.json` contains the id of the passkey. Its presence means that `disk-locked` is valid, and any rest
// of the other storage is then deleted. The storages `keys` and `keys-locked` have the person's keys (keys.mjs), and the same holds for them. At `/~NAME`, each of
// these names ends with `~NAME`.
import {Disk} from './disk.mjs';
import {Host, PrivateFiles} from './host.mjs';

/** The name of the environment, from the address `/~NAME` of the page, or `` at `/`. The name of this worker is the address. */
export const NAMED = /^\/~([\w.-]+)/.exec(name)?.[1] ?? '';
/** Returns the name of `what` in the browser's storage. Each environment has its own disk, keys and lock. */
export const own = what => NAMED ? `${what}~${NAMED}` : what;
export const KEYS = own('keys'), LOCKED_KEYS = own('keys-locked');
const OPEN = own('disk'), LOCKED = own('disk-locked'), MARK = own('locked.json');
/** The storages of older versions of this page. */
const BEFORE = own('machine'), LOCKED_BEFORE = own('locked');
const OLD = [OPEN, BEFORE, KEYS, ...NAMED ? [] : ['ui']], root = () => navigator.storage.getDirectory();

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

/** Writes `text` to the file `name` of `directory`, and returns once the browser keeps it. */
async function keep(directory, name, text) {
  const held = await directory.getFileHandle(name, {create: true}), file = await held.createSyncAccessHandle();
  try { file.write(new TextEncoder().encode(text)); file.flush(); } finally { file.close(); }
}
/** The file beside a disk that says that all of the disk is there: it is no copy that was cut short. */
const WHOLE = 'whole';
/** Returns whether the storage `name` has a whole disk. */
const is_whole = name => there(async () => (await (await root()).getDirectoryHandle(name)).getFileHandle(WHOLE));
/** Makes that file. It must be on the disk before anything is deleted. */
const whole = async name => keep(await (await root()).getDirectoryHandle(name), WHOLE, 'whole');

/** Reserves the files for this tab until this worker ends. */
export const alone = () => new Promise((has, fails) => {
  // The timeout cancels the request, so that a tab that gave up does not get the files later.
  navigator.locks.request(BEFORE, {signal: AbortSignal.timeout(5000)}, () => { has(); return new Promise(() => {}); })
    .catch(error => fails(error.name === 'TimeoutError' ? Object.assign(new Error('the machine is open in another tab. Close that tab, then reload this page'), {whole: true}) : error));
});

/** Returns the passkey that opens the machine as `{id}`, or null if the machine is not locked. Completes or reverts a lock that was interrupted. */
export async function passkey() {
  const all = await root(), mark = await there(() => all.getFileHandle(MARK)), text = mark && await (await mark.getFile()).text();
  const [open, before, sealed, sealed_before] = await Promise.all([OPEN, BEFORE, LOCKED, LOCKED_BEFORE].map(name => there(() => all.getDirectoryHandle(name))));
  // A power failure can lose the mark. So never delete a locked disk if it is the only one.
  if (!text && (open || before || !(sealed || sealed_before))) { await gone([LOCKED, LOCKED_BEFORE, LOCKED_KEYS]); return null; }
  const id = text ? Uint8Array.fromBase64(JSON.parse(text).id) : undefined;
  await gone(OLD);
  return {id};
}

/** The key of the disk, which is its own, as the key of the passkey opens the keys too. */
export async function derived(key) {
  const base = await crypto.subtle.importKey('raw', key, 'HKDF', false, ['deriveBits']);
  return new Uint8Array(await crypto.subtle.deriveBits({name: 'HKDF', hash: 'SHA-256', salt: new Uint8Array(32), info: new TextEncoder().encode('cosmic disk 1')}, base, 256));
}

/**
 * Copies the disk in the file `file` of `store` to the new storage `name`, encrypted with `key` if there is one, and compares the two (lock.tl). `parts` has the `module` and the
 * program `cosmic`, and the text of lock.tl as `locks`.
 */
async function copied(store, file, name, key, {module, cosmic, locks}) {
  const disk = await Disk.open(name, {wait: 5000}), said = [];
  try {
    const host = new Host({args: ['cosmic', '--database', '/cosmic.db', '/boot/lock.tl', `/from/${file}`, '/to/disk.db'], workers: crossOriginIsolated, env: {PATH: '/bin', HOME: '/'}, files: {'/cosmic.db': cosmic, '/boot/lock.tl': locks}, out: (_, bytes) => said.push(bytes.slice())});
    host.mount('/from', store); host.mount('/to', disk);
    host.stdin.opened(); if (key) host.stdin.push(await derived(key)); host.stdin.end();
    const code = await host.run(module);
    const text = (await new Blob(said).text()).trim();
    if (code !== 0) throw new Error(text.includes('database or disk is full') ? 'the browser has no space for the copy' : `the copy ended with status ${code}: ${text}`);
  } finally { disk.close(); }
  await whole(name);
}

/**
 * Locks the machine with the passkey `id` and its `key`. The programs of the machine must have ended, and `disk` is its disk. Makes encrypted copies of it and of the
 * person's `keys`, and only then makes the copies valid.
 */
export async function lock(disk, keys, {id, key}, parts) {
  await gone([LOCKED, LOCKED_KEYS]);
  await copied(disk, 'disk.db', LOCKED, key, parts);
  if (!keys.empty) await keys.copy(LOCKED_KEYS, key);
  await keys.close();
  // The mark must be on the disk before anything is deleted.
  await keep(await root(), MARK, JSON.stringify({id: id.toBase64()}));
  // The next start completes any step that fails here.
  disk.close(); await gone(OLD).catch(error => console.warn(error));
}

/**
 * Opens the disk of the machine, with `key` that of a locked one. An older version of this page kept it with other files in a store that the browser encrypts.
 * The first start after that moves the disk, and only then deletes the store, with caches that programs make again. A whole disk stays as it is, whatever is left
 * of the store.
 */
export async function opened(key, parts) {
  const name = key ? LOCKED : OPEN, before = key ? LOCKED_BEFORE : BEFORE, all = await root();
  if (!await is_whole(name) && await there(() => all.getDirectoryHandle(before))) {
    const store = await PrivateFiles.open(before, {key: key ?? new Uint8Array(32), module: parts.module, wait: 5000, spare: 0});
    try {
      if (store.list().some(file => file.path === '/machine.db')) { await gone([name]); await copied(store, 'machine.db', name, key, parts); } else if (store.damaged.length) throw new Error('the browser cannot read the disk');
    } finally { store.close(); }
  }
  const disk = await Disk.open(name, {wait: 5000});
  // Nothing is deleted here that the disk needs, so this mark need not be kept at once. In some starts in Chromium, `whole` waited here without an end.
  if (!await is_whole(name)) await (await all.getDirectoryHandle(name)).getFileHandle(WHOLE, {create: true});
  await gone([before]);
  return disk;
}
