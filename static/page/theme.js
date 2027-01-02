// The theme of the page.

import {parts, room} from './layout.js';
import {NEW, THEME, query} from './machine.js';

/** The person's theme in the form of CSS, applied after theme.css. The browser stores it, so that the page has it before the program runs. `?plain` ignores it. */
const own = new CSSStyleSheet();
document.adoptedStyleSheets = [own];
const PLAIN = query.has('plain');
/** Returns the CSS of a theme, which has the form of `Theme` in home/lib/host.tl. theme.css has the same variables. */
export function dress({scheme, colors, night, sans, mono, sizes, rendered = {}, tags}) {
  const fonts = names => names.map(name => /^[a-z-]+$/.test(name) ? name : JSON.stringify(name)).join(', '), units = {spacing: '', width: 'rem', column_width: 'rem'};
  const all = {'color-scheme': night ? 'light dark' : scheme, '--sans': fonts(sans), '--mono': fonts(mono), '--tag-side': tags === 'bottom' ? 1 : 0};
  for (const [name, day] of Object.entries(colors)) all[`--${name}`] = night ? `light-dark(${day}, ${night[name]})` : day;
  for (const [name, size] of Object.entries(sizes)) all[`--${name}`] = `${size}${units[name] ?? 'px'}`;
  for (const [name, size] of Object.entries(rendered)) all[`--rendered_${name}`] = size;
  return `:root { ${Object.entries(all).map(([name, value]) => `${name.startsWith('--') ? name.replaceAll('_', '-') : name}: ${value};`).join(' ')} }`;
}
/** Applies the style that `dress` returned. */
export function wear(style) { if (PLAIN) return; if (!NEW) localStorage.setItem(THEME, style); own.replaceSync(style); for (const part of parts.values()) { part.pitch = undefined; part.trims?.(); } room(); shade(); }
/** Gives the browser's bar on a phone or in an app window the color of the page's tag. */
function shade() { const line = document.querySelector('.page > .line'); if (line) document.querySelector('meta[name=theme-color]').content = getComputedStyle(line).backgroundColor; }
matchMedia('(prefers-color-scheme: dark)').addEventListener('change', shade); addEventListener('load', shade);
wear(NEW ? '' : localStorage.getItem(THEME) ?? '');
