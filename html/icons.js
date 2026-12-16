const paths = {
  play: '<path d="m8 5 11 7-11 7z" fill="currentColor" stroke="none"/>',
  pause: '<g fill="currentColor" stroke="none"><rect x="5" y="4" width="5" height="16" rx="1.5"/><rect x="14" y="4" width="5" height="16" rx="1.5"/></g>',
  map: '<path d="m3 5 6-2 6 2 6-2v16l-6 2-6-2-6 2zM9 3v16M15 5v16"/>',
  settings: '<path d="m10 3-.5 2-2 .9-1.9-.5-2 3.4 1.4 1.5v2.4l-1.4 1.5 2 3.4 1.9-.5 2 .9.5 2h4l.5-2 2-.9 1.9.5 2-3.4-1.4-1.5v-2.4l1.4-1.5-2-3.4-1.9.5-2-.9-.5-2z"/><circle cx="12" cy="12" r="3"/>',
  book: '<path d="M3 4h7l2 2 2-2h7v15h-7l-2 2-2-2H3zM12 6v15"/>',
  rules: '<path d="m14 3 7 7-3 3-7-7zM4 20l10-10M4 17l3 3M3 22h10"/>',
  discord: '<path d="M9 5.5 6 6.5C4 9.5 3 13 3 16.5l4.5 2 1.2-2c2.2.6 4.4.6 6.6 0l1.2 2 4.5-2c0-3.5-1-7-3-10l-3-1-.7 1.5c-1.5-.3-3.1-.3-4.6 0z"/><circle cx="9.5" cy="12.5" r="1"/><circle cx="14.5" cy="12.5" r="1"/>',
  leave: '<path d="M10 4H4v16h6M8 12h13m-4-4 4 4-4 4"/>',
  back: '<path d="m10 6-6 6 6 6M4 12h16"/>',
  bank: '<path d="m3 8 9-5 9 5zM5 10v8M10 10v8M14 10v8M19 10v8M3 21h18"/>',
  cash: '<rect x="3" y="5" width="18" height="14" rx="2"/><path d="M3 10h18"/><circle cx="13" cy="14" r="2"/>',
  info: '<circle cx="12" cy="12" r="9"/><path d="M12 11v6M12 7v1"/>',
  keyboard: '<rect x="2" y="5" width="20" height="14" rx="2"/><path d="M5 9h1m3 0h1m3 0h1m3 0h1M5 13h1m3 0h1m3 0h1m3 0h1M7 16h10"/>',
  mouse: '<rect x="6" y="2" width="12" height="20" rx="6"/><path d="M12 3v6M6 10h12"/>',
  gamepad: '<path d="M7 7h10c5 0 7 13 2 12l-4-4H9l-4 4C0 20 2 7 7 7zM7 9v5M4.5 11.5h5M16 10h1m1 3h1"/>',
  audio: '<path d="M3 9h4l5-5v16l-5-5H3zM16 8q5 4 0 8M19 5q8 7 0 14"/>',
  camera: '<path d="M3 7h5l2-3h4l2 3h5v13H3z"/><circle cx="12" cy="13" r="4"/>',
  display: '<rect x="2" y="3" width="20" height="14" rx="2"/><path d="M8 21h8M12 17v4"/>',
  graphics: '<rect x="3" y="4" width="18" height="16" rx="2"/><path d="m4 16 5-5 4 4 3-3 5 5"/><circle cx="16" cy="8" r="1"/>',
  sliders: '<path d="M3 6h18M3 12h18M3 18h18M8 3v6M16 9v6M10 15v6"/>',
  search: '<circle cx="10" cy="10" r="6"/><path d="m15 15 6 6"/>',
  pin: '<path d="M12 22S4 13 4 9a8 8 0 1 1 16 0c0 4-8 13-8 13z" fill="currentColor" stroke="none"/><circle cx="12" cy="9" r="3" fill="#111820" stroke="none"/>',
  target: '<circle cx="12" cy="12" r="7"/><path d="M12 1v6M12 17v6M1 12h6M17 12h6"/>',
  compass: '<circle cx="12" cy="12" r="9"/><path d="m16 7-2 7-7 3 3-7z"/>',
  plus: '<path d="M12 4v16M4 12h16"/>',
  minus: '<path d="M4 12h16"/>',
  close: '<path d="m5 5 14 14M5 19 19 5"/>',
  check: '<circle cx="12" cy="12" r="9"/><path d="m7 12 3 3 7-7"/>',
  left: '<path d="m14 6-6 6 6 6"/>',
  right: '<path d="m10 6 6 6-6 6"/>',
  up: '<path d="m6 14 6-6 6 6"/>',
  down: '<path d="m6 10 6 6 6-6"/>',
  shield: '<path d="m12 2 9 4v6c0 5-9 10-9 10S3 17 3 12V6z"/>',
  car: '<path d="m5 7 2-4h10l2 4 2 3v8H3v-8zM5 7h14M5 12h3m8 0h3M5 18v3M19 18v3"/>',
  anchor: '<circle cx="12" cy="4" r="2"/><path d="M12 6v15M7 10h10M3 14q0 7 9 7t9-7M1 16l2-3 3 2M18 15l3-2 2 3"/>',
  building: '<path d="M4 21V3h16v18M2 21h20M8 7h2m4 0h2M8 11h2m4 0h2M8 15h2m4 0h2M10 21v-3h4v3"/>',
  medical: '<path d="M8 3h8v5h5v8h-5v5H8v-5H3V8h5z"/>',
  bold: '<path d="M7 4h6a4 4 0 0 1 0 8H7zM7 12h7a4 4 0 0 1 0 8H7z"/>',
  italic: '<path d="M10 4h8M6 20h8M14 4l-4 16"/>',
  heading: '<path d="M6 4v16M18 4v16M6 12h12"/>',
  list: '<path d="M9 6h12M9 12h12M9 18h12M4 6h.01M4 12h.01M4 18h.01"/>',
  quote: '<path d="M5 5v14M10 8h10M10 12h10M10 16h6"/>',
  link: '<path d="M10 14a4 4 0 0 0 6 0l3-3a4 4 0 0 0-6-6l-1 1M14 10a4 4 0 0 0-6 0l-3 3a4 4 0 0 0 6 6l1-1"/>',
  smile: '<circle cx="12" cy="12" r="9"/><path d="M8 14q4 4 8 0M9 9v1M15 9v1"/>',
  trash: '<path d="M3 6h18M9 6V3h6v3M5 6l1 15h12l1-15M10 10v7M14 10v7"/>'
};

export function icon(name) {
  const template = document.createElement('template');
  template.innerHTML = `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${paths[name] || paths.pin}</svg>`;
  return template.content.firstElementChild;
}

export function populateIcons(root = document) {
  root.querySelectorAll('[data-icon]').forEach(element => element.replaceChildren(icon(element.dataset.icon)));
}
