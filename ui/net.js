// The network of the programs: a request that one makes over https is made by the browser, so a site has to let other pages read it (CORS).
import {Incoming, lines} from './worker_http.mjs';
import {sign} from './vault.js';

const encoder = new TextEncoder();
/** What a browser sets itself. */
const OWN = /^(host|accept-encoding|user-agent|origin|referer|cookie)$/i;

/** The scheme `tls:` of host.mjs: a program writes one request in the clear, and reads its answer. */
export const tls = Object.assign((url, stream) => {
  const came = new Incoming(), gone = new AbortController();
  (async () => {
    const head = await came.head(), [method, path] = head.first.split(' '), body = await came.whole(head);
    const to = new URL(`https://${url.slice(4)}${path}`), {headers, signed} = sign(to.host, [...head.headers].filter(([name]) => !OWN.test(name)));
    // A key goes to its own site, and not to where that sends the browser.
    const answer = await fetch(to, {method, headers, body: body.length ? body : undefined, redirect: signed ? 'error' : 'follow',
      signal: gone.signal, credentials: 'omit', referrerPolicy: 'no-referrer'});
    // The browser undid what the body was packed with.
    stream.push(encoder.encode(`HTTP/1.1 ${answer.status} ${answer.statusText || 'OK'}\r\nconnection: close\r\n${lines([...answer.headers].filter(([name]) => name !== 'content-encoding'))}\r\n`));
    if (answer.body) for (let reader = answer.body.getReader(), part; !(part = await reader.read()).done;) stream.push(part.value);
    stream.end();
  })().catch(error => { if (!gone.signal.aborted) stream.fail(error instanceof TypeError ? `${url.slice(4)}: the browser did not reach it, or the site does not let other pages read it (CORS)` : error.message); });
  stream.opened();
  return {write: bytes => came.push(bytes), unsent: () => came.unread, close: () => gone.abort()};
}, {direct: true});
