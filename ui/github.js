// The sign-in to GitHub, by the device flow: the person enters a code at github.com, and this worker receives the token. The token and what renews it
// stay in the file of the person's keys (keys.mjs), outside the machine. A program sends `key:api.github.com` in place of the token.

const HOST = 'api.github.com', NAME = `key:${HOST}`;
/** The name in the file of the keys for what this module stores, as JSON: `refresh`, the token that makes a new one, `ends`, the time in ms at which the token ends, and `asked`, a sign-in that waits for the person. */
const KEPT = 'github.com';
/** The client id of cosmic's App at GitHub, which is not secret, and the Worker that passes requests to github.com (site/sign_in/relay.tl). */
const CLIENT = 'Iv23liCPmlDYIj5DvZkK', RELAY = 'https://cosmic-sign-in.cosmic-as.workers.dev';
/** How long before its end a token is renewed, and the time between two tries, in ms. */
const EARLY = 300_000, AGAIN = 60_000;

/** Sends `body` to `path` of github.com. Returns the answer, which can have an `error`. */
async function post(path, body) {
  const reply = await fetch(RELAY + path, {method: 'POST', headers: {'content-type': 'application/json'}, body: JSON.stringify({client_id: CLIENT, ...body}), signal: AbortSignal.timeout(30_000)});
  if (reply.status >= 500 || reply.status === 429) throw new Error(`status ${reply.status}`);
  return reply.json();
}
/** Whether `value`, of the header `authorization`, has the name of the token: as the token, or as the user or the password of a Basic one. */
const named = value => { try { return (/^basic /i.test(value) ? atob(value.slice(6)) : value).toLowerCase().includes(NAME); } catch { return false; } };
const token = body => post('/login/oauth/access_token', body);

export class Github {
  /** `keys` are the person's keys. `tell(id, words)` tells the window `id` how its sign-in goes: `code CODE ADDRESS`, `done` or `failed WHY`. */
  constructor(keys, tell) { Object.assign(this, {keys, tell, renewing: null, later: 0}); }
  get kept() { return JSON.parse(this.keys.all.get(KEPT) ?? '{}'); }
  /** Has `edit` change what is stored, given the keys too. If it returns false, nothing is stored. */
  change(edit) {
    return this.keys.changed(all => {
      const kept = JSON.parse(all.get(KEPT) ?? '{}');
      if (edit(kept, all) === false) return false;
      all.set(KEPT, JSON.stringify(kept));
      return true;
    });
  }
  /** Puts the token of the answer `got` in place of the old one. */
  static take(got, kept, all) {
    all.set(HOST, got.access_token);
    Object.assign(kept, {refresh: got.refresh_token, ends: got.expires_in && Date.now() + got.expires_in * 1000});
  }
  /** Starts a sign-in for the window `id`. */
  async start(id) {
    try {
      const got = await post('/login/device/code', {});
      if (!got.device_code) throw new Error(got.error ?? 'there is no code in the answer');
      const before = this.kept.asked, asked = {id, device: got.device_code, every: got.interval ?? 5, until: Date.now() + (got.expires_in ?? 900) * 1000};
      await this.change(kept => { kept.asked = asked; });
      if (before && before.id !== id) this.tell(before.id, 'failed Another window started a sign-in');
      this.tell(id, `code ${got.user_code} ${got.verification_uri}`);
      await this.wait(asked);
    } catch (error) { this.tell(id, `failed GitHub did not answer: ${error.message}`); }
  }
  /** Waits until the person has entered the code. It is stored, so the page can load again meanwhile: a phone often drops a page while another one is in front. */
  async wait(asked = this.kept.asked) {
    if (!asked) return;
    const mine = kept => kept.asked?.device === asked.device, ends = async (words, edit) => {
      let was = false;
      await this.change((kept, all) => { was = mine(kept); if (!was) return false; delete kept.asked; edit?.(kept, all); });
      if (was) this.tell(asked.id, words);
    };
    for (let {every} = asked; ;) {
      await new Promise(done => setTimeout(done, every * 1000));
      if (!mine(this.kept)) return;
      let got;
      // The connection can fail while the person is at GitHub.
      try { got = await token({grant_type: 'urn:ietf:params:oauth:grant-type:device_code', device_code: asked.device}); } catch { got = {error: 'authorization_pending'}; }
      if (got.access_token) return ends('done', (kept, all) => Github.take(got, kept, all));
      if (got.error === 'slow_down') every = got.interval ?? every + 5;
      else if (got.error !== 'authorization_pending') return ends(`failed ${{access_denied: 'You cancelled the sign-in', expired_token: 'The code has expired'}[got.error] ?? `GitHub refused the sign-in: ${got.error}`}`);
      if (Date.now() > asked.until) return ends('failed The code has expired');
    }
  }
  /** Renews a token that ends soon. If GitHub refuses, the person is no longer signed in. */
  async renew() {
    const {refresh, ends} = this.kept, now = Date.now();
    if (!ends || now < ends - EARLY || (now < ends && now < this.later)) return;
    let got = {};
    try { if (refresh) got = await token({grant_type: 'refresh_token', refresh_token: refresh}); } catch (error) {
      this.later = now + AGAIN;
      if (now < ends) return;
      throw new Error(`the sign-in to GitHub was not renewed: ${error.message}`);
    }
    if (!got.access_token) console.warn(`GitHub did not renew the sign-in: ${got.error}`);
    // The person can have signed in again meanwhile.
    await this.change((kept, all) => { if (kept.refresh !== refresh || kept.ends !== ends) return false; if (got.access_token) Github.take(got, kept, all); else { all.delete(HOST); delete kept.refresh; delete kept.ends; } });
  }
  /** Returns `reach` with the person's keys, as `Keys.signed` does. A request to GitHub with the name of the token goes without it if the person is not signed in, because anyone can read what is public. */
  signed(reach) {
    const keyed = this.keys.signed(reach);
    return async (url, how) => {
      if (new URL(url).host !== HOST) return keyed(url, how);
      // GitHub leads a request for a repository with an old name to the new one. The browser follows, and takes the token away if the host changes.
      const headers = new Headers(how.headers), send = () => keyed(url, {...how, headers, redirect: 'follow'});
      // GitHub does not let a page send this header, and its value is the default.
      headers.delete('x-github-api-version');
      if (!named(headers.get('authorization') ?? '')) return send();
      // A token for renewal works only once, so all requests wait for the same one.
      await (this.renewing ??= this.renew().finally(() => { this.renewing = null; }));
      if (this.keys.all.has(HOST)) return send();
      if (!['GET', 'HEAD'].includes(how.method ?? 'GET')) return Response.json({message: 'You are not signed in to GitHub. To sign in, run: win run GitHub'}, {status: 401});
      headers.delete('authorization');
      return send();
    };
  }
}
