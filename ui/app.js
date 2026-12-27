// One window: a tag, which is text whose words can be commands, and a body, which is a Markdown file.
import {Markdown} from 'https://run.cosmic.as/20261227-5b64f8ba1/markdown.js';
import {Html} from 'https://run.cosmic.as/20261227-5b64f8ba1/html.js';

const tag = document.querySelector('.tag'), body = document.querySelector('.body');
const name = tag.textContent.split(' ')[0];
/** The file as text, with what the person changed. */
let text = '';

/** Shows the body rendered. */
function view() {
  if (body.classList.contains('text')) text = body.innerText;
  body.classList.remove('text'); body.contentEditable = 'false';
  body.innerHTML = Html.raw(Markdown.html(text));
  swap('View', 'Edit');
}
/** Shows the body as text to change. */
function edit() {
  if (body.classList.contains('text')) return;
  body.classList.add('text'); body.contentEditable = 'plaintext-only'; body.textContent = text; body.scrollTop = 0; body.focus();
  swap('Edit', 'View');
}
async function get() {
  const reply = await fetch(name, {cache: 'no-cache'});
  if (!reply.ok) throw new Error(`${name}: ${reply.status}`);
  text = await reply.text();
  if (body.classList.contains('text')) body.textContent = text; else view();
}
const COMMANDS = {Edit: edit, View: view, Get: get};

/** Has the tag offer `to` in place of `from`, and leaves the rest of it as the person wrote it. */
function swap(from, to) {
  const now = tag.textContent, next = now.replace(new RegExp(`(?<!\\S)${from}(?!\\S)`), to);
  if (next !== now) tag.textContent = next;
  mark();
}
/** Colors the words of the tag that are commands. */
function mark() {
  if (!CSS.highlights) return;
  const found = [];
  for (const node of tag.childNodes) {
    for (const word of (node.nodeType === Node.TEXT_NODE ? node.data : '').matchAll(/\S+/g)) {
      if (Object.hasOwn(COMMANDS, word[0])) { const range = new Range(); range.setStart(node, word.index); range.setEnd(node, word.index + word[0].length); found.push(range); }
    }
  }
  CSS.highlights.set('command', new Highlight(...found));
}
/** The word of the tag around a place in one of its texts. */
function word(node, at) {
  if (node?.nodeType !== Node.TEXT_NODE || !tag.contains(node)) return '';
  return node.data.slice(0, at).match(/\S*$/)[0] + node.data.slice(at).match(/^\S*/)[0];
}
async function run(command) {
  try { await COMMANDS[command](); } catch (error) { body.classList.add('text'); body.textContent = String(error.message ?? error); }
}

tag.addEventListener('input', mark);
tag.addEventListener('keydown', event => {
  if (event.key !== 'Enter' || event.isComposing) return;
  event.preventDefault();
  const at = getSelection(), command = word(at.focusNode, at.focusOffset);
  if (Object.hasOwn(COMMANDS, command)) run(command);
});
tag.addEventListener('click', event => {
  const at = getSelection();
  if (!at.isCollapsed) return;
  const command = word(at.focusNode, at.focusOffset);
  if (!Object.hasOwn(COMMANDS, command)) return;
  // The cursor counts as in the last word also for a click beside it.
  const range = new Range(), start = at.focusNode.data.slice(0, at.focusOffset).search(/\S*$/);
  range.setStart(at.focusNode, start); range.setEnd(at.focusNode, start + command.length);
  const box = range.getBoundingClientRect();
  if (event.clientX >= box.left - 2 && event.clientX <= box.right + 2) run(command);
});
mark();
run('Get');
