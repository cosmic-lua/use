// What parts.mjs runs to learn which pages of the node's database come first: its start, for which the page waits, and then what the page asks
// soon after.
export const env = {PWD: '/data', HOME: '/data', TAB_DATA: '/data'};
/** What the page asks the node soon after its start, and what it asks for the agent. */
const ASKED = [{do: 'env'}, {do: 'command', words: ['agent', 'key']}, {do: 'components', html: '<c-stat value="1" label="a"/>'}, {do: 'markdown', text: '# a\n`b`'}, {do: 'highlight', name: 'a.tl', text: 'local a = 1'},
  {do: 'way', host: 'example.com'}, {do: 'measured', events: [{at: 1, kind: 'start', name: 'navigate', ms: 1, more: {}}], times: [{kind: 'ask', name: 'env', count: 1, total: 1, most: 1}]}, {do: 'desktop', agent: 1, line: '{"jsonrpc":"2.0","id":1,"method":"tools/list"}'}];
/** The words of each run, and what it reads. */
export const runs = [[], {words: [], input: ASKED.map((ask, id) => JSON.stringify({id, ...ask}) + '\n').join('')}];
