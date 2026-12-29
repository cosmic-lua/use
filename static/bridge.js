// The way to a bridge, the server on this computer that gives this page and runs Claude Code (cmd/bridge/README.md). A program sends its requests to
// https://bridge.internal, and they go to the server of the page. The browser sends the cookie of the sign-in with them.
const HOST = 'bridge.internal', own = {credentials: 'same-origin', cache: 'no-store'};
/** The programs that wait for the next lines of an agent, by the id of the agent. */
const waits = new Map();
let asking = null, leaves = false;
/** Keeps the agents when this page closes. The saved machine asks for their lines again. */
export const leave = () => { leaves = true; };

/** Ends the agent `id`, unless the page closes. */
const end = id => { if (!leaves) fetch(`/agents/${id}`, {...own, method: 'DELETE'}).catch(() => {}); };
/** The timers of the agents that no program waits for. A program that is still there asks again at once. */
const alone = new Map(), expect = id => { alone.set(id, setTimeout(end, 60_000, id)); };

/** Asks for the lines of all agents in one request, because a browser opens only six connections to a server. */
async function ask() {
  while (waits.size) {
    const asked = [...waits], stop = asking = new AbortController();
    try {
      const got = await fetch(`/agents?${asked.map(([id, {seen}]) => `${id}=${seen}`).join('&')}`, {...own, signal: stop.signal});
      // This is no JSON, so the programs stop.
      if (!got.ok) { const text = await got.text(); for (const [, wait] of asked) wait.done(text); continue; }
      const came = await got.json(), news = asked.filter(([id]) => came[id].lines.length || came[id].ended);
      // After a time without lines, each program receives an empty answer, so that it knows that the bridge is there.
      for (const [id, wait] of news.length ? news : asked) { wait.done(JSON.stringify({[id]: came[id]})); if (!came[id].ended) expect(id); }
    } catch (error) { if (!stop.signal.aborted) for (const [, wait] of asked) wait.fail(error); }
    // The programs that received lines ask again within this time, so the next request has them too.
    await new Promise(done => setTimeout(done, 30));
  }
  asking = null;
}

/**
 * Returns the next lines of the agent `id`. If the program ends while it waits, its agent ends too. The answer begins at once, as that of the bridge
 * itself does, so that `Measure` does not count the wait.
 */
function next(id, seen, signal) {
  return new Response(new ReadableStream({start(stream) {
    const done = text => { stream.enqueue(new TextEncoder().encode(text)); stream.close(); }, fail = why => stream.error(why);
    // A program that has ended can still be in the answer that comes next, and its stream takes nothing more.
    let ended = false;
    const over = does => value => { if (ended) return; ended = true; if (waits.get(id) === wait) waits.delete(id); signal.removeEventListener('abort', left); does(value); };
    const wait = {seen, done: over(done), fail: over(fail)};
    const left = () => { wait.fail(signal.reason); end(id); };
    clearTimeout(alone.get(id)); alone.delete(id);
    signal.addEventListener('abort', left);
    waits.set(id, wait);
    if (asking) asking.abort(); else ask();
  }}));
}

/** Returns `reach`, which makes a request as `fetch` does, with the way to the bridge added. */
export const bridged = reach => async (url, how) => {
  const {host, pathname, searchParams} = new URL(url);
  if (host !== HOST) return reach(url, how);
  if (location.hostname !== 'localhost') throw new Error('this page does not come from a bridge');
  const [asked] = searchParams;
  if (asked) return next(...asked, how.signal);
  const got = await fetch(pathname, {...how, ...own});
  if (how.method === 'POST' && pathname === '/agents' && got.ok) expect((await got.clone().json()).id);
  return got;
};
