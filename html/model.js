export const categories = [
  ['Gamepad', 'gamepad'], ['Keyboard / Mouse', 'mouse'], ['Key Bindings', 'keyboard'], ['Audio', 'audio'], ['Camera', 'camera'], ['Display', 'display'], ['Graphics', 'graphics'], ['Advanced Graphics', 'settings'], ['Voice Chat', 'audio'], ['Rockstar Editor', 'camera'], ['Panel', 'sliders']
];

export const colors = ['#9ae1c6', '#49b6f5', '#ef596f', '#a58af5', '#e9be69', '#f59559', '#a3dded', '#e4e7ed'];

function nearestFirst(a, b) {
  return (a.distance ?? Infinity) - (b.distance ?? Infinity) || a.name.localeCompare(b.name);
}

export function searchPlaces(places, postals, query) {
  const needle = query.trim().toLocaleLowerCase();
  return [...places, ...postals].filter(place => `${place.name} ${place.category || ''} ${place.code || ''}`.toLocaleLowerCase().includes(needle)).map(place => ({ ...place, distance: place.distance ?? null })).sort(nearestFirst);
}

export function groupPlaces(places) {
  const groups = new Map();
  places.forEach(place => {
    if (!groups.has(place.category)) groups.set(place.category, { name: place.category, sprite: place.sprite, colour: place.colour, alpha: place.alpha, places: [] });
    groups.get(place.category).places.push(place);
  });
  for (const group of groups.values()) {
    group.places.sort(nearestFirst);
    group.distance = group.places[0].distance;
  }
  return [...groups.values()].sort(nearestFirst);
}

export function formatDistance(meters) {
  return Number.isFinite(meters) ? (meters >= 1000 ? `${(meters / 1000).toFixed(2)} km` : `${Math.round(meters)} m`) : 'Route unavailable';
}

export function hueColor(hue) {
  const c = 0.64, x = c * (1 - Math.abs((hue / 60) % 2 - 1)), m = 0.23;
  const values = hue < 60 ? [c, x, 0] : hue < 120 ? [x, c, 0] : hue < 180 ? [0, c, x] : hue < 240 ? [0, x, c] : hue < 300 ? [x, 0, c] : [c, 0, x];
  return `#${values.map(value => Math.round((value + m) * 255).toString(16).padStart(2, '0')).join('')}`;
}

export function colorHue(color) {
  const [red, green, blue] = [1, 3, 5].map(index => parseInt(color.slice(index, index + 2), 16) / 255);
  const max = Math.max(red, green, blue), min = Math.min(red, green, blue), delta = max - min;
  if (!delta) return 0;
  const hue = max === red ? (green - blue) / delta : max === green ? (blue - red) / delta + 2 : (red - green) / delta + 4;
  return Math.round((hue * 60 + 360) % 360) % 360;
}

export function emoteMap(list) {
  const emotes = new Map();
  for (const emote of Array.isArray(list) ? list : []) {
    if (/^[a-z0-9][a-z0-9_-]{0,31}$/.test(emote?.name) && /^[a-z0-9][a-z0-9_-]*\.(png|webp|gif)$/.test(emote?.file)) emotes.set(emote.name, emote.file);
  }
  return emotes;
}

export const emoteUrl = file => `nui://f5_chat/web/emotes/${encodeURIComponent(file)}`;

export function searchEmotes(emotes, query, limit = Infinity) {
  const needle = String(query || '').toLowerCase();
  const rank = name => {
    if (name.startsWith(needle)) return 0;
    const at = name.indexOf(needle);
    if (at > 0) return 1 + at / 100;
    let from = 0;
    for (const char of needle) { from = name.indexOf(char, from) + 1; if (!from) return -1; }
    return 2;
  };
  return [...(emotes || [])].map(([name, file]) => ({ name, file, rank: rank(name) })).filter(emote => emote.rank >= 0)
    .sort((a, b) => a.rank - b.rank || a.name.length - b.name.length || a.name.localeCompare(b.name)).slice(0, limit);
}

export function emoteQuery(text, caret) {
  const match = text.slice(0, caret).match(/(?:^|\s):([a-z0-9][a-z0-9_-]{1,31})$/i);
  return match ? { query: match[1].toLowerCase(), start: caret - match[1].length - 1 } : null;
}

export function safeUrl(raw) {
  try {
    const url = new URL(raw);
    return url.protocol === 'https:' && !url.username && !url.password && url.hostname.includes('.') && url.href.length <= 500 ? url.href : null;
  } catch { return null; }
}

const marks = '\\*\\*[^*\\n]+\\*\\*|\\*[^*\\s][^*\\n]*\\*|:[a-z0-9][a-z0-9_-]{0,31}:';
const inlineParts = new RegExp(`(\\[[^\\]\\n]+\\]\\(https://[^\\s)]+\\)|https://[^\\s<>()\\[\\]"'\`*]+|${marks})`);
const labelParts = new RegExp(`(${marks})`);

function appendLink(element, raw, label, emotes) {
  const url = safeUrl(raw);
  if (!url) return false;
  const node = document.createElement('a');
  node.className = 'guide-link'; node.tabIndex = 0; node.title = url;
  node.setAttribute('role', 'link'); node.setAttribute('data-url', url);
  if (label) appendInline(node, label, emotes, labelParts); else node.append(raw);
  element.append(node);
  return true;
}

function appendInline(element, text, emotes, parts = inlineParts) {
  text.split(parts).forEach((part, index) => {
    if (index % 2 === 0) { if (part) element.append(part); return; }
    if (part.startsWith('[')) {
      const split = part.lastIndexOf('](');
      if (!appendLink(element, part.slice(split + 2, -1), part.slice(1, split), emotes)) element.append(part);
      return;
    }
    if (part.startsWith('https://')) {
      const url = part.replace(/[.,;:!?]+$/, '');
      if (!appendLink(element, url, '', emotes)) element.append(url);
      if (url.length < part.length) element.append(part.slice(url.length));
      return;
    }
    if (part.startsWith('*')) {
      const size = part.startsWith('**') ? 2 : 1, node = document.createElement(size === 2 ? 'strong' : 'em');
      appendInline(node, part.slice(size, -size), emotes, parts);
      element.append(node);
      return;
    }
    const file = emotes?.get(part.slice(1, -1));
    if (!file) { element.append(part); return; }
    const image = document.createElement('img');
    image.src = emoteUrl(file);
    image.alt = part;
    image.className = 'guide-emote';
    element.append(image);
  });
}

export function formatLink(value, start, end) {
  const inner = value.slice(start, end), url = safeUrl(inner) ? inner : 'https://', label = url === inner || !inner ? 'text' : inner;
  const at = url === inner ? start + 1 : start + label.length + 3;
  return { from: start, to: end, text: `[${label}](${url})`, select: url === inner ? [at, at + label.length] : [at, at + url.length] };
}

export function formatInline(value, start, end, mark) {
  const size = mark.length, inner = value.slice(start, end);
  if (value.slice(start - size, start) === mark && value.slice(end, end + size) === mark && (size > 1 || (value[start - 2] !== '*' && value[end + 1] !== '*'))) return { from: start - size, to: end + size, text: inner, select: [start - size, end - size] };
  if (inner.length > size * 2 && inner.startsWith(mark) && inner.endsWith(mark) && (size > 1 || !inner.startsWith('**'))) return { from: start, to: end, text: inner.slice(size, -size), select: [start, end - size * 2] };
  const text = inner || 'text';
  return { from: start, to: end, text: mark + text + mark, select: [start + size, start + size + text.length] };
}

export function formatLines(value, start, end, prefix) {
  const from = value.lastIndexOf('\n', start - 1) + 1, stop = end > start && value[end - 1] === '\n' ? end - 1 : end;
  const next = value.indexOf('\n', stop), to = next < 0 ? value.length : next;
  const lines = value.slice(from, to).split('\n'), filled = lines.filter(line => line.trim());
  const remove = filled.length > 0 && filled.every(line => line.startsWith(prefix));
  const text = lines.map(line => !line.trim() && lines.length > 1 ? line : remove ? line.slice(prefix.length) : prefix + line.replace(/^(#{1,3} |[-*] |\d+\. |> )/, '')).join('\n');
  return { from, to, text, select: start === end ? [from + text.length, from + text.length] : [from, from + text.length] };
}

export function cleanDraft(tabs, limit) {
  if (!Array.isArray(tabs) || !tabs.length || tabs.length > limit) return null;
  if (!tabs.every(tab => tab && ['id', 'title', 'icon', 'content'].every(key => typeof tab[key] === 'string'))) return null;
  return tabs.map(({ id, title, icon, content }) => ({ id, title, icon, content }));
}

export function renderMarkdown(text, container, emotes) {
  container.replaceChildren();
  let list = null;
  for (const line of text.split('\n')) {
    const heading = line.match(/^(#{1,3})\s+(.+)$/);
    const item = line.match(/^\s*(?:[-*]|\d+\.)\s+(.+)$/);
    if (item) {
      const kind = /^\s*\d/.test(line) ? 'ol' : 'ul';
      if (!list || list.tagName.toLowerCase() !== kind) { list = document.createElement(kind); container.append(list); }
      const element = document.createElement('li'); appendInline(element, item[1], emotes); list.append(element);
      continue;
    }
    list = null;
    if (!line.trim()) continue;
    const element = document.createElement(heading ? `h${Number(heading[1].length) + 1}` : line.startsWith('> ') ? 'blockquote' : 'p');
    appendInline(element, heading ? heading[2] : line.replace(/^> /, ''), emotes);
    container.append(element);
  }
}
