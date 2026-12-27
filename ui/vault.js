// The keys of the person, outside the machine, so that no program or agent in it can read one. A program has `key:HOST` in place of the key for HOST. Where that
// signs a request to HOST, the key takes its place as the request leaves (net.js).
const FILE = 'keys.json';
/** The headers that a key signs by. In another one a site might show it in its answer. */
const SIGNS = /^(authorization|x-api-key|x-goog-api-key)$/i;
let keys = {};
const file = async () => (await navigator.storage.getDirectory()).getFileHandle(FILE, {create: true});

export const opened = async () => { keys = JSON.parse(await (await (await file()).getFile()).text() || '{}'); };
export async function keep(host, key) {
  keys[host] = key;
  const out = await (await file()).createWritable(); await out.write(JSON.stringify(keys)); await out.close();
}
/** The headers of a request to `host` with its key in them, and whether there was a place for one. */
export function sign(host, headers) {
  const name = `key:${host}`; let signed = false;
  const all = headers.map(([header, value]) => {
    const [, before, what] = value.match(/^(Bearer )?(.*)$/i);
    if (what !== name || !SIGNS.test(header)) return [header, value];
    if (!keys[host]) throw new Error(`there is no key for ${host}`);
    signed = true; return [header, (before ?? '') + keys[host]];
  });
  return {headers: all, signed};
}
