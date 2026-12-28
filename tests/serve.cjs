// run.mjs: no test
// Serves the laid site (`bin/cosmic cmd/site/main.tl lay`), or the folder that SITE names, by its own rules: `_redirects` and `_headers`. `node serve.cjs PORT` serves it for a person.
const http = require('http'), fs = require('fs'), path = require('path');
const SITE = process.env.SITE ?? path.join(__dirname, '..', 'o', 'site');
const TYPES = {html: 'text/html; charset=utf-8', js: 'text/javascript', mjs: 'text/javascript', css: 'text/css', wasm: 'application/wasm', json: 'application/json', woff2: 'font/woff2', png: 'image/png', svg: 'image/svg+xml', webmanifest: 'application/manifest+json', md: 'text/markdown; charset=utf-8'};
/** Returns the rules of `_redirects`: an expression for the address, where it goes, and the status. */
function redirects() {
  return fs.readFileSync(path.join(SITE, '_redirects'), 'utf8').split('\n').filter(line => line.startsWith('/')).map(line => line.split(' '))
    .map(([from, to, status]) => [new RegExp(`^${from.replace(/\./g, '\\.').replace(/:(\w+)/g, '(?<$1>[^/]+)')}$`), to, Number(status)]);
}
/** Returns the rules of `_headers` for paths: the path, whether it is the beginning of longer ones, and the headers. */
function headers() {
  const rules = [];
  for (const line of fs.readFileSync(path.join(SITE, '_headers'), 'utf8').split('\n')) {
    if (/^\s+\S/.test(line)) { const at = line.indexOf(':'); rules.at(-1).add[line.slice(0, at).trim()] = line.slice(at + 1).trim(); }
    else if (line) rules.push({path: line.replace(/\*$/, ''), more: line.endsWith('*'), add: {}});
  }
  return rules.filter(rule => rule.path.startsWith('/'));
}
exports.serve = () => {
  const moves = redirects(), adds = headers();
  return http.createServer((request, response) => {
    const url = new URL(request.url, 'http://x'), asked = path.posix.normalize(decodeURIComponent(url.pathname));
    const [from, to, status] = moves.find(([from]) => from.test(asked)) ?? [];
    const name = to?.replace(/:(\w+)/g, (_, part) => from.exec(asked).groups[part]) ?? asked;
    const add = Object.assign({}, ...adds.filter(rule => rule.more ? asked.startsWith(rule.path) : asked === rule.path).map(rule => rule.add));
    if (status > 300) return response.writeHead(status, {...add, location: name}).end();
    const file = name => { const at = path.join(SITE, name); return fs.statSync(at, {throwIfNoEntry: false})?.isFile() ? at : undefined; };
    const found = file(name), sent = found ?? file(path.dirname(name) + '/404.html') ?? file('404.html');
    response.writeHead(found ? 200 : 404, {...add, 'content-type': TYPES[sent.split('.').pop()] ?? 'text/plain; charset=utf-8'}); fs.createReadStream(sent).pipe(response);
  });
};
if (require.main === module) exports.serve().listen(Number(process.argv[2] ?? 8190), '127.0.0.1', function () { console.log(`http://localhost:${this.address().port}/`); });
