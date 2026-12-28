// The sign-in to GitHub: the person sees a code, the token stays outside the machine, goes only to GitHub, and is renewed.
require('./try.cjs')(async (page, url) => {
  let bad = 0, polls = 0, refuses = false, brief = false, entered = false, made = 0; const got = [], asked = [];
  const same = (what, is, wanted) => { const ok = JSON.stringify(is) === JSON.stringify(wanted); if (!ok) bad++; console.log(ok ? 'ok' : 'NOT', what, ok ? '' : `\n   is     ${JSON.stringify(is)}\n   wanted ${JSON.stringify(wanted)}`); };
  const cors = {'access-control-allow-origin': '*', 'access-control-allow-headers': '*, authorization', 'access-control-allow-methods': '*'};
  const answer = (route, json, status = 200) => route.fulfill({status, headers: cors, contentType: 'application/json', body: JSON.stringify(json)});
  // The Worker site/sign_in, and GitHub behind it. A token that ends in 200 s is renewed at its first use.
  await page.context().route(/^https:\/\/cosmic-sign-in\./, route => {
    if (route.request().method() === 'OPTIONS') return route.fulfill({status: 204, headers: cors});
    const body = route.request().postDataJSON(); asked.push(body.grant_type ?? 'code');
    if (route.request().url().endsWith('/code')) return answer(route, {device_code: 'dc-secret', user_code: 'WDJB-MJHT', verification_uri: 'https://github.com/login/device', interval: 1, expires_in: 900});
    if (body.grant_type === 'refresh_token') return answer(route, refuses || body.refresh_token !== `ghr_${made}` ? {error: 'bad_refresh_token'} : {access_token: `ghu_${++made}`, refresh_token: `ghr_${made}`, expires_in: brief ? 200 : 28800});
    polls++;
    return answer(route, entered ? {access_token: `ghu_${++made}`, refresh_token: `ghr_${made}`, expires_in: 200} : {error: 'authorization_pending'});
  });
  await page.context().route(/^https:\/\/api\.github\.com\//, route => {
    const it = route.request(), auth = it.headers().authorization ?? '';
    if (it.method() === 'OPTIONS') return route.fulfill({status: 204, headers: cors});
    got.push(`${it.headers()['x-github-api-version'] ? 'VERSION ' : ''}${it.method()} ${new URL(it.url()).pathname} ${auth}`);
    if (auth && auth !== `Bearer ghu_${made}`) return answer(route, {message: 'Bad credentials'}, 401);
    return it.url().endsWith('/user') ? answer(route, auth ? {login: 'octocat'} : {message: 'Requires authentication'}, auth ? 200 : 401) : answer(route, {});
  });
  const win = name => page.locator('.window').filter({has: page.locator('.tag', {hasText: new RegExp(`^${name.replace(/[+.]/g, '\\$&')} `)})}).first();
  const line = async words => { await win('home.md').locator('.tag').evaluate((it, words) => { it.textContent = it.textContent.split('|')[0] + '| ' + words; it.dispatchEvent(new Event('input')); it.focus(); getSelection().collapse(it.firstChild, it.firstChild.length); }, words); await page.keyboard.press('Enter'); };
  let ran = 0;
  /** Runs `words` in the shell and returns the output. */
  const said = async words => { const end = `end${++ran}.`; await line(`(${words}) 2>&1; echo "end$((${ran}))."`); const text = page.locator('textarea.typed'); await page.waitForFunction(end => [...document.querySelectorAll('textarea.typed')].some(one => one.value.includes(end)), end); return (await text.evaluateAll((all, end) => all.map(one => one.value).find(one => one.includes(end)), end)).split(end)[0].trim(); };
  /** Asks GitHub's API from a program, as `cosmic git` does. */
  const ask = (method, path) => said(`cosmic -e 'print(require("cosmic.github").api("${method}", "${path}", require("cosmic.env").get("GITHUB_TOKEN") or "", { timeout_ns = 9000000000 }))'`);

  await page.goto(url); await page.waitForSelector('.body h1');
  await ask('GET', '/repos/a/b'); same('what is public needs no sign-in', got.splice(0), ['GET /repos/a/b ']);
  same('a change does', (await ask('POST', '/repos/a/b/pulls')).includes('win run GitHub'), true); same('and is not sent', got.splice(0), []);

  await line('GitHub'); await win('+GitHub').locator('text=WDJB-MJHT').waitFor();
  same('the link', await win('+GitHub').locator('a', {hasText: 'github.com/login/device'}).getAttribute('href'), 'https://github.com/login/device');
  // A phone drops the page while the person is at GitHub.
  await page.reload(); await win('+GitHub').locator('text=WDJB-MJHT').waitFor();
  const before = polls; await page.waitForTimeout(2500); same('it still waits after a reload', polls > before, true);
  entered = true; await win('+GitHub').locator('text=octocat').waitFor();
  same('the token was renewed before its end', [made, got.splice(0).at(-1)], [2, 'GET /user Bearer ghu_2']);
  await ask('POST', '/repos/a/b/pulls'); same('a program acts as the person', got.splice(0), ['POST /repos/a/b/pulls Bearer ghu_2']);
  same('it knows only the name', await said('echo $GITHUB_TOKEN'), 'key:api.github.com');
  same('no file has a token', await said(`grep -rlE 'gh[ur]_[0-9]|dc-secre[t]' /home /disk /tmp /use; echo none`), 'none');

  // A token that the person types is theirs: it stays when the one of the sign-in ends, which is soon.
  const again = () => win('+GitHub').locator('a, button', {hasText: 'Sign in again'}).first().click();
  brief = true; await again(); await page.waitForFunction(() => !document.body.textContent.includes('Sign in again')); await win('+GitHub').locator('text=octocat').waitFor(); got.length = asked.length = 0;
  await line('win write home.md/ctl "hidden api.github.com ghp_ Type a token"'); await page.locator('input.secret').fill('ghp_0123456789'); await page.keyboard.press('Enter'); await page.locator('input.secret').waitFor({state: 'detached'});
  await ask('GET', '/repos/a/b'); same('a typed token is used', got.splice(0), ['GET /repos/a/b Bearer ghp_0123456789']); same('and nothing is renewed', asked.splice(0), []);
  // The next one ends soon, and GitHub refuses to renew it.
  refuses = true; await again(); await win('+GitHub').locator('text=refused the new token').waitFor();
  got.length = 0; await ask('GET', '/repos/a/b'); same('after a refusal nobody is signed in', got.splice(0), ['GET /repos/a/b ']);
  console.log(asked.join(' ')); console.log(bad ? `FAILED ${bad}` : 'all ok');
});
