// The tokens of the services that a person signs in to (home/services.json). A program signs in by itself, with the device flow of OAuth (RFC 8628), at the
// addresses of the service. This worker takes the token out of the answer and stores it with the person's keys (keys.mjs), outside the machine. The program
// receives `key:HOST` in its place, which every program can send to the host of the service. This worker also renews the token.

/** The Worker that passes a sign-in on, because a page cannot read the answers of most services (cmd/sign_in/relay.tl). */
const RELAY = 'https://cosmic-sign-in.cosmic-as.workers.dev';
/** How long before its end a token is renewed, and the time between two tries, in ms. */
const EARLY = 300_000, AGAIN = 60_000;
/** How long a code lasts if the service does not say it, in seconds. */
const LASTS = 900;
const DEVICE = 'code:';
/** Returns the parts of an answer without a token that a program needs. */
const refusal = ({error = 'the answer is not complete', error_description, interval}) => ({error, error_description, interval});
const relayed = address => address.replace('https:/', RELAY);

/** Sends the form `fields` to `address`, an address of a service. Returns the status and the answer, which can have an `error`. */
async function post(address, fields) {
  const reply = await fetch(relayed(address), {method: 'POST', body: new URLSearchParams(fields), credentials: 'omit', signal: AbortSignal.timeout(30_000)});
  if (reply.status >= 500 || reply.status === 429) throw new Error(`status ${reply.status}`);
  return {status: reply.status, said: await reply.json()};
}
/** Whether `value`, of the header `authorization`, has `name` in it: as the token, or as the user or the password of a Basic one. */
const named = (value, name) => { try { return (/^basic /i.test(value) ? atob(value.slice(6)) : value).toLowerCase().includes(name); } catch { return false; } };

export class Services {
  /** `list` has the services, and `keys` are the person's keys. */
  constructor(list, keys) { Object.assign(this, {list, keys, going: new Set(), renewing: new Map(), later: new Map()}); }
  /** The variables that give programs the names of the tokens. */
  get variables() { return Object.fromEntries(this.list.map(it => [it.variable, `key:${it.host}`])); }
  /** The hosts whose requests must come through `signed`. */
  get hosts() { return [new URL(RELAY).host, ...this.list.map(it => it.host)]; }
  /** The list for programs, with the addresses of the relay. So the other addresses at the hosts of a sign-in stay reachable through a tailnet. */
  get relayed() { return this.list.map(it => ({...it, code: relayed(it.code), token: relayed(it.token)})); }
  /**
   * The name in the file of the keys for what this module stores for a service, as JSON: `token`, `refresh`, the token that makes a new one, `ends`, the time
   * in ms at which the token ends, `client`, and `asked`, the answer with the code of the sign-in that waits for the person, `until` it ends. It has a space, so it is not the name of a host with a key.
   */
  static name({host}) { return `sign-in ${host}`; }
  kept(service) { return JSON.parse(this.keys.all.get(Services.name(service)) ?? '{}'); }
  /** Has `edit` change what is stored for the service, given the keys too. If it returns false, nothing is stored. */
  change(service, edit) {
    return this.keys.changed(all => {
      const kept = JSON.parse(all.get(Services.name(service)) ?? '{}');
      if (edit(kept, all) === false) return false;
      all.set(Services.name(service), JSON.stringify(kept));
      return true;
    });
  }
  /** Puts the token of the answer `said` in place of the old one. */
  static take({host}, said, client, kept, all) {
    all.set(host, said.access_token);
    Object.assign(kept, {client, token: said.access_token, refresh: said.refresh_token, ends: said.expires_in && Date.now() + said.expires_in * 1000});
  }
  /** Waits until what services answer is stored. A code and a token for renewal work only once. */
  async rests() { await Promise.allSettled([...this.going]); }
  /** Does `work`, which `rests` waits for. */
  async does(work) { const going = work(); this.going.add(going); try { return await going; } finally { this.going.delete(going); } }

  /** Answers a request of a program to `address`, the `code` or the `token` of the service. The answer has names in place of the token and of the device code. */
  async asked(service, address, how) {
    const fields = new URLSearchParams(await new Response(how.body).text());
    const {asked} = this.kept(service), waits = asked?.until > Date.now() ? asked : null;
    if (address === service.code) {
      const gives = ({until, ...said}) => Response.json({...said, device_code: DEVICE + said.user_code, expires_in: Math.floor((until - Date.now()) / 1000)});
      // The person can be at the service with this code. A phone often drops a page then, and the next one asks again.
      if (waits) return gives(waits);
      const {said} = await post(address, fields);
      if (!said.device_code || !said.user_code) return Response.json(refusal(said), {status: 400});
      const now = {...said, until: Date.now() + (said.expires_in ?? LASTS) * 1000};
      await this.change(service, kept => { kept.asked = now; });
      return gives(now);
    }
    const code = fields.get('device_code');
    if (code !== null) {
      if (DEVICE + waits?.user_code !== code) return Response.json({error: 'expired_token'}, {status: 400});
      fields.set('device_code', waits.device_code);
    }
    const {status, said} = await post(address, fields);
    if (!said.access_token) {
      // The next sign-in needs a new code.
      if (code !== null && !['authorization_pending', 'slow_down'].includes(said.error)) await this.change(service, kept => { if (kept.asked?.device_code !== waits.device_code) return false; delete kept.asked; });
      return Response.json(refusal(said), {status: 400});
    }
    await this.change(service, (kept, all) => { delete kept.asked; Services.take(service, said, fields.get('client_id'), kept, all); });
    return Response.json({access_token: `key:${service.host}`, token_type: 'bearer', scope: said.scope}, {status});
  }
  /** Renews a token that ends soon. If the service refuses, the person is no longer signed in when the token ends. */
  async renew(service) {
    const {host, name} = service, {token, refresh, ends, client} = this.kept(service), now = Date.now();
    // The person can have typed a token of their own.
    if (!ends || this.keys.all.get(host) !== token || now < ends - (refresh ? EARLY : 0) || (now < ends && now < this.later.get(host))) return;
    let said = {};
    try { if (refresh) ({said} = await post(service.token, {grant_type: 'refresh_token', refresh_token: refresh, client_id: client})); } catch (error) {
      this.later.set(host, now + AGAIN);
      if (now < ends) return;
      throw new Error(`the sign-in to ${name} was not renewed: ${error.message}`);
    }
    if (!said.access_token) {
      console.warn(`${name} did not renew the sign-in: ${said.error}`);
      // The token still works, and another try can succeed.
      if (now < ends) return void this.later.set(host, now + AGAIN);
    }
    // The person can have signed in again meanwhile.
    await this.change(service, (kept, all) => {
      if (all.get(host) !== token) return false;
      // A service can let the same token for renewal work again.
      if (said.access_token) Services.take(service, {refresh_token: refresh, ...said}, client, kept, all);
      else { all.delete(host); for (const it of ['token', 'refresh', 'ends', 'client']) delete kept[it]; }
    });
  }
  /**
   * Returns `reach` with the person's keys, as `Keys.signed` does, and with the services. A request to a service with the name of its token goes without it if
   * the person is not signed in, because anyone can read what is public.
   */
  signed(reach) {
    const keyed = this.keys.signed(reach);
    return async (url, how) => {
      const its = new URL(url), at_relay = its.origin === RELAY, address = at_relay ? `https:/${its.pathname}` : its.origin + its.pathname;
      const asks = this.list.find(it => address === it.code || address === it.token);
      if (asks && how.method === 'POST') return this.does(() => this.asked(asks, address, how));
      // Its answer would have a token in it.
      if (at_relay) return new Response(null, {status: 404});
      const service = this.list.find(it => it.host === its.host);
      if (!service) return keyed(url, how);
      // A service can lead a request to another address, such as that of a renamed repository. The browser follows, and takes the token away if the host changes.
      const headers = new Headers(how.headers), name = `key:${service.host}`, send = () => keyed(url, {...how, headers, redirect: 'follow'});
      // The service does not let a page send these headers.
      for (const drop of service.drops ?? []) headers.delete(drop);
      if (!named(headers.get('authorization') ?? '', name)) return send();
      // A token for renewal works only once, so all requests wait for the same one.
      if (!this.renewing.has(name)) this.renewing.set(name, this.does(() => this.renew(service)).finally(() => this.renewing.delete(name)));
      await this.renewing.get(name);
      if (this.keys.all.has(service.host)) return send();
      if (!['GET', 'HEAD'].includes(how.method ?? 'GET')) return Response.json({message: `You are not signed in to ${service.name}. To sign in, run: win run ${service.name}`}, {status: 401});
      headers.delete('authorization');
      return send();
    };
  }
}
