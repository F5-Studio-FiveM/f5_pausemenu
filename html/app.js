import { icon, populateIcons } from './icons.js';
import { loadBlip, blipTexture } from './blip-cache.js';
import * as motionUI from './motion.js';
import { hideOtherNui } from './nui-visibility.js';
import { categories, colors, searchPlaces, groupPlaces, formatDistance, hueColor, colorHue, renderMarkdown, emoteMap, emoteUrl, searchEmotes, emoteQuery, formatInline, formatLines, formatLink, cleanDraft, safeUrl } from './model.js';
import { nativeRows, nativeText } from './native-settings.js';

const $ = id => document.getElementById(id);
const runtime = typeof GetParentResourceName === 'function';
const state = { page: 'home', category: 'Gamepad', player: {}, preferences: {}, panel: {}, panelDefaults: {}, guide: { revision: 0, tabs: [] }, draft: [], guideIndex: 0, canEdit: false, places: [], postals: [], hidden: new Set(), loadingMap: false, mode: 'write', base: 0, busy: false, epoch: 0 };
let toastTimer, preferenceTimer, preferenceRequest = Promise.resolve(), modalAction, previousFocus, lastFrame, audioContext, pendingFrame;
let closing = false, modalClosing = false;
const uploadedTextures = new Map();
let textureUpload = Promise.resolve();

function prepareMapTextures(places) {
  if (!runtime) return;
  for (const sprite of new Set([6, 8, ...places.map(place => place.sprite)])) {
    blipTexture(sprite, image => {
      textureUpload = textureUpload.then(async () => {
        if (uploadedTextures.get(sprite) === image) return;
        const result = await request('blipTexture', { sprite, image });
        if (result.ok) uploadedTextures.set(sprite, image);
      });
    }).catch(() => {});
  }
}

function element(tag, className, text) {
  const node = document.createElement(tag);
  if (className) node.className = className;
  if (text !== undefined) node.textContent = text;
  return node;
}

function button(text, symbol, action, className = '') {
  const node = element('button', className);
  node.type = 'button';
  if (symbol) node.append(icon(symbol));
  if (text) node.append(document.createTextNode(text));
  if (action) node.addEventListener('click', action);
  return node;
}

function placeButton(place, action, className = '', existing) {
  const node = existing || button(place.name, null, action, className);
  if (existing && node.lastChild.nodeType === Node.TEXT_NODE) node.lastChild.data = place.name;
  node.dataset.place = place.id || `category:${place.name}`;
  if (place.id) node.dataset.mapPlace = place.id;
  else if (place.places?.length === 1) node.dataset.mapPlace = place.places[0].id;
  const image = existing?.querySelector('img') || element('img', 'blip-icon');
  if (node.dataset.sprite !== String(place.sprite)) loadBlip(image, place.sprite);
  node.dataset.sprite = place.sprite;
  image.style.filter = '';
  if (/^#[\da-f]{6}$/i.test(place.colour || '')) {
    const id = `blip-colour-${place.colour.slice(1)}`;
    if (!$(id)) {
      const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
      svg.setAttribute('width', '0'); svg.setAttribute('height', '0');
      svg.setAttribute('aria-hidden', 'true');
      svg.style.position = 'absolute';
      const slopes = [1, 3, 5].map(offset => parseInt(place.colour.slice(offset, offset + 2), 16) / 255);
      svg.innerHTML = `<defs><filter id="${id}" color-interpolation-filters="sRGB"><feComponentTransfer>${['R', 'G', 'B'].map((channel, index) => `<feFunc${channel} type="linear" slope="${slopes[index]}"/>`).join('')}</feComponentTransfer></filter></defs>`;
      document.body.append(svg);
    }
    image.style.filter = `url(#${id})`;
  }
  image.style.opacity = Number.isFinite(place.alpha) ? Math.max(0, Math.min(1, place.alpha / 255)) : '';
  image.alt = '';
  image.draggable = false;
  if (!existing) node.prepend(image);
  if (place.id && state.mapMode === 'native') {
    node.setAttribute('aria-describedby', 'map-place-help');
    node.setAttribute('aria-pressed', String(state.selectedPlace === place.id));
    if (existing) return node;
    node.addEventListener('dblclick', () => choosePlace(place.id, true));
    node.addEventListener('keydown', event => {
      if (event.key !== 'Enter' || !event.ctrlKey || event.repeat) return;
      event.preventDefault();
      choosePlace(place.id, true);
    });
  }
  return node;
}

async function request(action, data = {}, limit = 9000) {
  if (!runtime) {
    if (['page', 'close', 'preferences', 'mapInput', 'category'].includes(action)) return { ok: true, places: [], postals: [] };
    return { ok: false, error: 'This action requires a connected FiveM client.' };
  }
  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), limit);
  try {
    const response = await fetch(`https://${GetParentResourceName()}/${action}`, { method: 'POST', headers: { 'Content-Type': 'application/json; charset=UTF-8' }, body: JSON.stringify(data), signal: controller.signal });
    if (!response.ok) throw new Error('callback');
    return await response.json();
  } catch {
    return { ok: false, error: 'The game did not respond. Your draft is kept. Try again.' };
  } finally { clearTimeout(timeout); }
}

function positionToast() {
  const onMap = state.page === 'map';
  $('toast').classList.toggle('map-toast', onMap);
  if (onMap) {
    const back = $('map').querySelector('.back').getBoundingClientRect();
    $('toast').style.setProperty('--map-toast-y', `${back.y + back.height / 2}px`);
  }
}

function toast(message, error = false) {
  clearTimeout(toastTimer);
  $('toast').textContent = message;
  $('toast').classList.toggle('error', error);
  positionToast();
  motionUI.visible($('toast'), true, 'bar');
  motionUI.reveal($('toast'), 'bar', 220);
  toastTimer = setTimeout(() => motionUI.visible($('toast'), false), error ? 6500 : 2600);
}

function confirm(title, copy, action, yes = 'Yes', no = 'No') {
  if (state.page === 'map') resetMapInput();
  previousFocus = document.activeElement;
  modalAction = action;
  modalClosing = false;
  $('dialog').inert = false;
  $('dialog').classList.remove('closing');
  $('dialog-title').textContent = title;
  $('dialog-copy').textContent = copy;
  $('dialog-yes').textContent = yes;
  $('dialog-no').textContent = no;
  $('dialog-yes').disabled = false;
  $('dialog').showModal();
  motionUI.animate($('dialog'), [{ opacity: .5, translate: '0 12px', clipPath: 'inset(0 0 10% 0)' }, { opacity: 1, translate: '0 0', clipPath: 'inset(0)' }], 260);
  $('dialog-no').focus();
}

function dismissModal(action) {
  if (modalClosing || !$('dialog').open) return;
  modalClosing = true;
  modalAction = null;
  $('dialog').inert = true;
  $('dialog').classList.add('closing');
  motionUI.animate($('dialog'), [{ opacity: getComputedStyle($('dialog')).opacity, translate: '0 0' }, { opacity: 0, translate: '0 6px' }], 120, 0, () => {
    $('dialog').close();
    $('dialog').inert = false;
    $('dialog').classList.remove('closing');
    modalClosing = false;
    if (previousFocus?.isConnected && !previousFocus.closest('[inert],[hidden]')) previousFocus.focus();
    if (typeof action === 'function') action();
  });
}

function guideDirty() { return JSON.stringify(state.draft) !== JSON.stringify(state.guide.tabs); }

function guideStale() { return state.canEdit && state.base !== state.guide.revision && guideDirty(); }

function storeDraft() {
  if (!state.canEdit) return;
  try {
    if (guideDirty()) localStorage.setItem(`f5_pausemenu:draft:${state.server}`, JSON.stringify({ base: state.base, tabs: state.draft }));
    else localStorage.removeItem(`f5_pausemenu:draft:${state.server}`);
  } catch {}
}

function resetDraft() {
  state.draft = structuredClone(state.guide.tabs);
  state.base = state.guide.revision;
  storeDraft();
}

function guard(action) {
  if (state.busy || state.nativeApplying) { toast('Wait for the current save to finish.'); return; }
  if (state.canEdit && guideDirty()) {
    confirm('Discard unsaved changes?', 'Your unsaved handbook edits will be lost.', () => {
      resetDraft();
      action();
    }, 'Discard', 'Keep editing');
  } else action();
}

function resize() {
  document.documentElement.style.setProperty('--s', Math.min(innerWidth / 1920, innerHeight / 1080));
  if (!$('toast').hidden) positionToast();
}

function applyTheme() {
  const accent = /^#[0-9a-f]{6}$/i.test(state.preferences.accent) ? state.preferences.accent : colors[0];
  document.documentElement.style.setProperty('--accent', accent);
  const channels = [1, 3, 5].map(index => parseInt(accent.slice(index, index + 2), 16));
  document.documentElement.style.setProperty('--accent-rgb', channels.join(','));
  document.documentElement.style.setProperty('--accent-text', `rgb(${channels.map(value => Math.round(value * .4 + 153)).join(',')})`);
  const linear = channels.map(value => { const channel = value / 255; return channel <= .04045 ? channel / 12.92 : ((channel + .055) / 1.055) ** 2.4; });
  const luminance = linear[0] * .2126 + linear[1] * .7152 + linear[2] * .0722;
  document.documentElement.style.setProperty('--accent-ink', luminance > .179 ? '#000000' : '#ffffff');
  document.documentElement.style.setProperty('--selection', accent);
  document.body.classList.toggle('reduced-motion', !!state.preferences.reducedMotion);
  motionUI.setReducedMotion(!!state.preferences.reducedMotion);
  const panel = { layout: 'tabs', corners: 'round', menuScale: .85, textScale: 1.15, blur: true, ...state.panelDefaults, ...state.panel };
  $('app').dataset.layout = panel.layout;
  $('app').dataset.corners = panel.corners;
  $('app').dataset.blur = String(panel.blur);
  document.documentElement.style.setProperty('--menu-scale', panel.menuScale / .85);
  document.documentElement.style.setProperty('--text-scale', panel.textScale / 1.15);
}

function savePreferences() {
  clearTimeout(preferenceTimer);
  const value = structuredClone(state.preferences);
  preferenceRequest = preferenceRequest.then(async () => {
    const result = await request('preferences', value);
    if (!result.ok) toast(result.error, true);
  });
  return preferenceRequest;
}

function changePreference(name, value) {
  state.preferences[name] = value;
  applyTheme();
  clearTimeout(preferenceTimer);
  preferenceTimer = setTimeout(savePreferences, 180);
}

async function close() {
  if (closing) return;
  closing = true;
  const epoch = state.epoch;
  await savePreferences();
  if (epoch !== state.epoch) return;
  const result = await request('close');
  if (epoch !== state.epoch) return;
  if (result.ok) hide(); else { closing = false; toast(result.error, true); }
}

function hide(keepOtherNuiHidden = false) {
  hideOtherNui(keepOtherNuiHidden);
  if ($('app').hidden) return;
  closing = false;
  resetMapInput();
  state.epoch++;
  state.inputSession = null;
  motionUI.resetMotion();
  $('app').inert = false;
  motionUI.visible($('app'), false);
  clearTimeout(toastTimer);
  $('toast').hidden = true;
  $('toast').inert = false;
  $('dialog').close();
  $('dialog').inert = false;
  $('dialog').classList.remove('closing');
  modalClosing = false;
  modalAction = null;
  pressed.clear();
  lastFrame = pendingFrame = null;
}

async function navigate(page) {
  if ($('app').hidden || $('app').inert || page === state.page) return;
  closing = false;
  resetMapInput();
  state.inputSession = null;
  pendingFrame = null;
  motionUI.visible($('toast'), false);
  clearTimeout(toastTimer);
  state.page = page;
  state.epoch++;
  const epoch = state.epoch;
  if (page === 'map') {
    state.loadingMap = true;
    state.placeIconsReady = false;
    state.placeNamesLoading = true;
    state.selectedPlace = null;
    state.nativeWaypointKnown = false;
    waypointStatus(false);
    $('map-search').value = '';
    $('clear-waypoint').hidden = true;
    $('route-summary').hidden = true;
    $('postal-markers').replaceChildren();
    renderPlaces();
  }
  if (page === 'settings') {
    state.nativeSnapshot = null;
    state.settingsTabs = null;
    state.keyCapture = null;
    state.nativeError = '';
    state.nativeBusy = false;
    state.nativeApplying = false;
    state.nativeApplyMessage = '';
    $('settings-content').scrollTop = 0;
    renderSettings();
  }
  if (page === 'guide') renderGuide();
  motionUI.screenMotion(page);
  const result = await request('page', { page });
  if (epoch !== state.epoch) return;
  if (!result.ok) {
    if (page === 'map') await navigate('home');
    if (page === 'settings') { state.nativeError = result.error; renderSettings(); }
    toast(result.error || 'Page unavailable.', true);
    return;
  }
  if (page === 'map') {
    state.loadingMap = false;
    state.places = result.places || [];
    state.placeNamesLoading = !!result.placesLoading;
    state.postals = result.postals || [];
    state.inputSession = result.inputSession;
    state.mapMode = result.mapMode || state.mapMode || '3d';
    if (result.hiddenCategories) state.hidden = new Set(result.hiddenCategories);
    $('map').dataset.mode = state.mapMode;
    if (state.mapMode !== 'native') prepareMapTextures(state.places);
    $('map-surface').setAttribute('aria-label', state.mapMode === 'native' ? 'GTA map. Drag to move, scroll to zoom. Use the game map cursor to set a waypoint.' : 'World map. Drag to move, right drag to rotate, scroll to zoom. Click a place or the ground to set a waypoint.');
    renderPlaces();
    finishPlaceLoading();
    $('map-surface').focus({ preventScroll: true });
  } else if (page === 'settings') {
    acceptSnapshot(result.snapshot);
    document.querySelector('#settings .back').focus();
  } else if (page === 'home') {
    $('home-nav').querySelector('.selected')?.focus();
  } else document.querySelector(`#${page} .back`)?.focus();
}

function updatePlayer(player) {
  Object.assign(state.player, player);
  const value = state.player;
  $('session-id').textContent = Number.isFinite(value.id) ? `ID ${value.id}` : 'Offline preview';
  $('player-name').textContent = value.name || 'Character data unavailable';
  $('player-job').textContent = [value.grade, value.job].filter(Boolean).join(', ');
  const money = new Intl.NumberFormat('en-US', { style: 'currency', currency: 'USD', maximumFractionDigits: 0 });
  for (const key of ['bank', 'cash']) $(`player-${key}`).textContent = Number.isFinite(value[key]) ? money.format(value[key]) : 'Unavailable';
  document.querySelector('.player-info').hidden = !value.name;
}

function renderHome() {
  const actions = [
    ['Resume', 'play', () => guard(close), 'Back to the city'],
    ['Map', 'map', () => navigate('map'), 'Waypoints and blips'],
    ['Settings', 'settings', () => navigate('settings'), 'Graphics, audio, controls'],
    ['Leave', 'leave', () => confirm('Leave server', 'Disconnect now? You will return to the FiveM main menu.', async () => {
      const result = await request('leave');
      if (!result.ok) toast(result.error, true);
    }, 'Leave', 'Stay'), 'Disconnect from the server']
  ];
  $('home-nav').replaceChildren();
  actions.forEach(([label, symbol, action, description], index) => {
    const node = button('', symbol, action);
    const copy = element('div');
    copy.append(element('strong', '', label));
    if (description) copy.append(element('small', '', description));
    node.append(copy);
    if (index === 0) node.append(element('kbd', 'resume-key', 'ESC'));
    node.addEventListener('pointerenter', () => selectHome(node));
    node.addEventListener('focus', () => selectHome(node));
    if (index === 0) node.classList.add('selected');
    $('home-nav').append(node);
  });
  $('home-secondary').replaceChildren(button('Handbook', 'book', () => navigate('guide')));
  if (state.discord) $('home-secondary').append(button('Discord', 'discord', async () => {
    const result = await request('discord');
    if (!result.ok) { toast(result.error, true); return; }
    if (/^https:\/\/discord\.(gg\/[\w-]+|com\/invite\/[\w-]+)$/.test(result.url)) window.invokeNative?.('openUrl', result.url);
  }));
}

function selectHome(node) { $('home-nav').querySelectorAll('button').forEach(item => item.classList.toggle('selected', item === node)); }

function sectionLabel(text, root) { root.append(element('h2', 'section-label', text)); }

function range(value, max, label, onChange, className = '') {
  const wrapper = element('div', `range-control ${className}`);
  const input = element('input');
  input.type = 'range'; input.min = 0; input.max = max; input.step = 1; input.value = value;
  input.setAttribute('aria-label', label);
  const output = element('output', '', value);
  const update = () => { input.style.setProperty('--fill', `${Number(input.value) / max * 100}%`); output.textContent = input.value; };
  input.addEventListener('input', () => { update(); onChange(Number(input.value)); });
  update(); wrapper.append(input, output);
  return wrapper;
}

function selector(value, options, label, onChange) {
  const wrapper = element('div', 'selector');
  const text = element('span', '', options[value] ?? value);
  let index = Number(value);
  const step = direction => {
    index = (index + direction + options.length) % options.length;
    text.textContent = options[index]; onChange(index);
    motionUI.animate(text, [{ opacity: .5, translate: `${direction * 8}px 0` }, { opacity: 1, translate: '0 0' }], 140);
  };
  const left = button('', 'left', () => step(-1)); left.setAttribute('aria-label', `${label}: previous`);
  const right = button('', 'right', () => step(1)); right.setAttribute('aria-label', `${label}: next`);
  left.dataset.step = '-1'; right.dataset.step = '1';
  wrapper.append(left, text, right);
  return wrapper;
}

function row(label, control, root, activate) {
  const node = activate ? button('', null, activate, 'setting-row setting-action') : element('div', 'setting-row');
  node.tabIndex = activate ? 0 : -1;
  if (!activate) node.setAttribute('role', 'group');
  node.setAttribute('aria-label', label);
  node.append(element('span', '', label), control);
  root.append(node);
  const detail = () => {
    root.querySelectorAll('.setting-row').forEach(item => item.classList.toggle('selected-setting', item === node));
    $('detail-icon').replaceChildren(icon(categories.find(item => item[0] === state.category)?.[1] || 'settings'));
    $('detail-category').textContent = state.category;
    $('detail-title').textContent = label;
    $('detail-value').textContent = control.querySelector('output')?.textContent || control.querySelector('.selector span')?.textContent || control.querySelector('span')?.textContent || '';
    $('detail-options').replaceChildren();
    $('detail-hint').textContent = control.querySelector('input[type="range"]') ? 'Use the slider or the left and right arrow keys.' : control.classList.contains('selector') ? 'Click the arrows or use the left and right arrow keys.' : activate ? 'Select this option to continue in GTA settings.' : 'Choose your preferred value.';
  };
  node.addEventListener('pointerenter', detail);
  node.addEventListener('focusin', detail);
  node.addEventListener('input', detail);
  node.addEventListener('click', detail);
  if (!root.querySelector('.selected-setting')) detail();
  return node;
}

function nativeSettings(keybinds = false) {
  guard(() => confirm(keybinds ? 'Edit FiveM key bindings?' : 'Open native settings?', keybinds ? 'FiveM owns these bindings. Change, remove or set an alternate key in its native key bindings panel. Your other bindings stay intact.' : 'This option is managed by GTA/FiveM. Apply renderer changes and any required restart in the native settings panel.', async () => {
    const result = await request('nativeSettings', { keybinds });
    if (!result.ok) toast(result.error, true);
  }, 'Open settings', 'Cancel'));
}

function acceptSnapshot(snapshot) {
  if (!snapshot || state.page !== 'settings') return;
  if (snapshot.sequence < state.nativeSnapshot?.sequence) return;
  if (snapshot.keys) { state.nativeSnapshot = snapshot; renderSettings(); return; }
  state.settingsTabs = nativeRows(snapshot, 0);
  state.keybindsIndex = snapshot.keybindsIndex;
  const firstSnapshot = !state.nativeSnapshot;
  const changed = JSON.stringify(state.nativeSnapshot?.columns) !== JSON.stringify(snapshot.columns) || state.nativeSnapshot?.selection?.[0] !== snapshot.selection?.[0] || state.nativeSnapshot?.graphics !== snapshot.graphics;
  if (snapshot.pending !== state.nativeSnapshot?.pending) state.nativeApplyMessage = '';
  state.nativeSnapshot = snapshot;
  if (state.category !== 'Panel') {
    const active = nativeRows(snapshot, 0).find(item => item.index === snapshot.selection?.[0]);
    if (active) state.category = active.label;
    if (changed) renderSettings();
  } else if (firstSnapshot) renderSettings();
  renderSettingsFooter();
}

async function nativeSelect(column, index, change = {}) {
  if (state.nativeBusy || state.nativeApplying || !state.nativeSnapshot) return;
  const epoch = state.epoch;
  state.nativeBusy = true;
  state.nativeApplyMessage = '';
  renderSettingsFooter();
  $('settings-content').setAttribute('aria-busy', 'true');
  const result = await request('frontendSelect', { version: state.nativeSnapshot.version, column, index, ...change });
  if (epoch !== state.epoch) return;
  state.nativeBusy = false;
  $('settings-content').setAttribute('aria-busy', 'false');
  if (result.snapshot) acceptSnapshot(result.snapshot);
  if (!result.ok) { toast(result.error || 'The game could not change this setting.', true); renderSettings(); }
  renderSettingsFooter();
}

async function switchFrontend(keys) {
  const epoch = state.epoch;
  state.nativeBusy = true;
  state.nativeSnapshot = null;
  state.nativeError = '';
  renderSettings();
  const result = await request('keybinds', { open: keys });
  if (epoch !== state.epoch) return;
  state.nativeBusy = false;
  if (!result.ok) {
    state.nativeError = result.error || 'GTA did not return this section. Go back and open Settings again.';
    toast(state.nativeError, true);
    renderSettings();
    return;
  }
  acceptSnapshot(result.snapshot);
}

async function bindKey(index, slot) {
  if (state.nativeBusy || !state.nativeSnapshot?.keys) return;
  const epoch = state.epoch;
  state.nativeBusy = true;
  state.keyCapture = `${index}:${slot}`;
  renderSettings();
  const result = await request('frontendBind', { version: state.nativeSnapshot.version, index, slot }, 120000);
  if (epoch !== state.epoch) return;
  state.nativeBusy = false;
  state.keyCapture = null;
  if (result.snapshot) acceptSnapshot(result.snapshot); else renderSettings();
  if (!result.ok && !result.cancelled) toast(result.error || 'The game could not change this binding.', true);
}

async function unbindKey(index, slot) {
  if (state.nativeBusy || !state.nativeSnapshot?.keys) return;
  const epoch = state.epoch;
  state.nativeBusy = true;
  const result = await request('frontendUnbind', { version: state.nativeSnapshot.version, index, slot });
  if (epoch !== state.epoch) return;
  state.nativeBusy = false;
  if (result.snapshot) acceptSnapshot(result.snapshot);
  if (!result.ok && !result.cancelled) toast(result.error || 'The game could not clear this binding.', true);
}

function renderKeys(root) {
  const snapshot = state.nativeSnapshot;
  const keys = new Map(snapshot.columns[1].map((data, position) => [data?.[0], snapshot.labels?.[position] || []]));
  const groups = element('div', 'key-groups');
  groups.setAttribute('role', 'group');
  groups.setAttribute('aria-label', 'Key binding categories');
  for (const group of nativeRows(snapshot, 0)) {
    if (snapshot.columns[0].find(data => data[0] === group.index)?.[3] === 5) continue;
    const selected = group.index === snapshot.selection?.[0];
    const node = button(group.label, null, () => { state.nativeSelected = null; nativeSelect(0, group.index); }, selected ? 'selected' : '');
    node.setAttribute('aria-pressed', String(selected));
    node.disabled = !group.enabled;
    groups.append(node);
  }
  root.append(groups);
  const rows = nativeRows(snapshot, 1);
  $('settings-description').textContent = `${rows.length} bindings`;
  for (const item of rows) {
    const control = element('div', 'key-slots');
    const bound = (keys.get(item.index) || []).map(key => key === '?' ? 'Assigned' : key);
    ['Primary', 'Alternate'].forEach((name, slot) => {
      const capturing = state.keyCapture === `${item.index}:${slot}`;
      const node = button(capturing ? 'Press a key…' : bound[slot] || 'Not set', null, () => bindKey(item.index, slot), capturing ? 'capturing' : bound[slot] ? '' : 'unset');
      node.setAttribute('aria-label', `${item.label}: ${name.toLowerCase()} key, ${bound[slot] || 'not set'}`);
      node.title = `${name} key`;
      node.disabled = !item.enabled;
      const clear = event => { event.preventDefault(); if (bound[slot]) unbindKey(item.index, slot); };
      node.addEventListener('contextmenu', clear);
      node.addEventListener('keydown', event => { if (event.key === 'Delete' || event.key === 'Backspace') clear(event); });
      control.append(node);
    });
    const node = row(item.label, control, root);
    node.dataset.nativeIndex = item.index;
    node.classList.toggle('locked-setting', !item.enabled);
    const detail = () => {
      state.nativeSelected = item.index;
      $('detail-value').textContent = bound.filter(Boolean).join(' / ') || 'Not set';
      $('detail-hint').textContent = item.enabled ? 'Select the primary or alternate key, then press the new key. Esc cancels. Right-click or Delete clears a key.' : 'This binding is locked by the game.';
    };
    node.addEventListener('pointerenter', detail);
    node.addEventListener('focusin', detail);
    if (item.index === state.nativeSelected) detail();
  }
  if (!rows.length) root.append(element('p', 'empty-state', 'This category has no bindings.'));
  root.append(button('Open GTA key bindings panel', 'settings', () => nativeSettings(true), 'native-button'));
}

async function applyNativeSettings() {
  if (state.nativeBusy || state.nativeApplying || !state.nativeSnapshot?.pending) return;
  const epoch = state.epoch;
  state.nativeApplying = true;
  state.nativeApplyMessage = '';
  renderSettingsFooter();
  const result = await request('frontendApply');
  if (epoch !== state.epoch) return;
  state.nativeApplying = false;
  if (result.ok && !result.confirmation) {
    state.nativeSnapshot.pending = false;
    state.nativeApplyMessage = 'Changes applied';
  } else if (!result.ok && !result.cancelled) {
    state.nativeApplyMessage = 'Could not apply. Try again.';
    toast(result.error || 'The game could not apply these changes.', true);
  }
  renderSettingsFooter();
}

function renderSettingsFooter() {
  const snapshot = state.nativeSnapshot;
  const graphics = snapshot?.graphics && state.category !== 'Panel';
  const pending = snapshot?.pending === true;
  $('settings-footer').hidden = !snapshot || (!graphics && !pending && state.category !== 'Panel');
  $('vram').hidden = !graphics;
  const percent = snapshot?.memoryPercent;
  const known = Number.isFinite(percent) && percent >= 0;
  const amount = known ? Math.min(100, percent) : 0;
  $('vram').dataset.level = known && percent >= 100 ? 'full' : known && percent >= 90 ? 'high' : 'normal';
  $('vram-percent').textContent = known ? `${Math.round(percent)}%` : '';
  $('vram-capacity').textContent = !known ? 'Reading memory…' : percent > 100 ? 'Over capacity' : percent === 100 ? 'At capacity' : percent >= 90 ? 'Near capacity' : 'Estimated usage';
  $('vram-reading').textContent = nativeText(snapshot?.memory) || 'Waiting for GTA memory data';
  $('vram-fill').style.width = `${amount}%`;
  $('vram-meter').hidden = !known;
  $('vram-meter').setAttribute('aria-valuenow', String(amount));
  $('vram-meter').setAttribute('aria-valuetext', `${known ? `${Math.round(percent)}%. ` : ''}${nativeText(snapshot?.memory)}`);
  $('settings-save-status').textContent = state.nativeApplying ? 'Applying in GTA…' : state.nativeApplyMessage || (pending ? 'Unapplied graphics changes' : graphics ? 'No pending changes' : 'Saves automatically');
  $('settings-footer').classList.toggle('has-pending', pending);
  $('settings-apply').hidden = !graphics && !pending;
  $('settings-apply').disabled = !pending || state.nativeBusy || state.nativeApplying;
  $('settings-apply').setAttribute('aria-busy', String(!!state.nativeApplying));
  $('settings-apply-label').textContent = state.nativeApplying ? 'Applying…' : 'Apply changes';
}

function renderNativeSettings(root) {
  if (!state.nativeSnapshot) {
    root.append(element('p', 'empty-state', state.nativeError || 'Loading settings from GTA…'));
    if (state.nativeError || !runtime) root.append(button('Open GTA settings', 'settings', () => nativeSettings(), 'native-button'));
    return;
  }
  if (state.nativeSnapshot.keys) { renderKeys(root); return; }
  const rows = nativeRows(state.nativeSnapshot, 1);
  $('settings-description').textContent = rows.length ? `${rows.filter(item => item.kind !== 'header').length} options` : '';
  const note = nativeText(state.nativeSnapshot.note);
  if (note) root.append(element('p', 'native-note', note));
  for (const item of rows) {
    if (item.kind === 'header') {
      if (item.label) sectionLabel(item.label, root);
      continue;
    }
    let control, activate;
    if (item.kind === 'range' && Number.isFinite(item.max) && item.max > 0) {
      control = range(item.value, item.max, item.label, () => {}, 'segmented-range');
      for (const [direction, symbol, label] of [[-1, 'left', 'previous'], [1, 'right', 'next']]) {
        const step = button('', symbol, () => nativeSelect(1, item.index, { direction }));
        step.setAttribute('aria-label', `${item.label}: ${label}`);
        step.dataset.step = direction;
        if (direction < 0) control.prepend(step); else control.append(step);
      }
      control.querySelector('input').addEventListener('change', event => nativeSelect(1, item.index, { value: Number(event.target.value) }));
    } else if (item.kind === 'select') {
      control = element('div', 'selector');
      const previous = button('', 'left', () => nativeSelect(1, item.index, { direction: -1 }));
      const next = button('', 'right', () => nativeSelect(1, item.index, { direction: 1 }));
      previous.setAttribute('aria-label', `${item.label}: previous`);
      next.setAttribute('aria-label', `${item.label}: next`);
      previous.dataset.step = '-1'; next.dataset.step = '1';
      control.append(previous, element('span', '', item.display), next);
    } else {
      control = element('span', 'setting-action-value');
      if (item.display) control.append(element('span', '', item.display));
      control.append(item.enabled ? icon('right') : element('span', '', 'Locked'));
      activate = () => { if (item.enabled) guard(async () => {
        const result = await request('nativeAction', { version: state.nativeSnapshot.version, index: item.index });
        if (!result.ok && !result.cancelled) toast(result.error || 'GTA did not open this option. Try again.', true);
      }); };
    }
    for (const input of control.matches('button') ? [control] : control.querySelectorAll('button,input')) input.disabled = !item.enabled;
    const node = row(item.label, control, root, activate);
    if (activate) node.setAttribute('aria-disabled', String(!item.enabled));
    node.dataset.nativeIndex = item.index;
    node.classList.toggle('locked-setting', !item.enabled);
    const detail = () => {
      state.nativeSelected = item.index;
      $('detail-value').textContent = item.display;
      $('detail-options').replaceChildren();
      if (item.kind === 'select' && item.options.length > 1) item.options.forEach((label, value) => {
        const option = button(label, null, () => nativeSelect(1, item.index, { value }), value === item.value ? 'selected' : '');
        option.disabled = !item.enabled;
        option.setAttribute('aria-pressed', String(value === item.value));
        $('detail-options').append(option);
      });
      if (!item.enabled) $('detail-hint').textContent = 'This option is locked by the game.';
    };
    node.addEventListener('pointerenter', detail);
    node.addEventListener('focusin', detail);
    node.addEventListener('click', detail);
    if (item.index === state.nativeSelected || (state.nativeSelected == null && node === root.querySelector('.setting-row'))) node.dispatchEvent(new Event('pointerenter'));
  }
  if (!rows.length) {
    root.append(element('p', 'empty-state', 'This section uses a separate GTA panel.'));
    root.append(button(state.nativeSnapshot.keybinds ? 'Edit key bindings' : 'Open GTA settings', 'settings', () => nativeSettings(!!state.nativeSnapshot.keybinds), 'native-button'));
  }
}

function renderSettings() {
  const focusedIndex = document.activeElement.closest('[data-native-index]')?.dataset.nativeIndex;
  const focusedStep = document.activeElement.dataset.step;
  const focusedRow = document.activeElement.matches('.setting-row');
  const scroll = $('settings-content').scrollTop;
  const changed = $('settings-title').textContent !== state.category;
  $('settings-title').textContent = state.category;
  $('settings-description').textContent = state.category === 'Panel' ? 'Your interface preferences' : '';
  $('detail-title').textContent = state.category;
  $('detail-category').textContent = state.category;
  $('detail-icon').replaceChildren(icon(categories.find(item => item[0] === state.category)?.[1] || 'settings'));
  $('detail-value').textContent = '';
  $('detail-hint').textContent = 'Select an option to view its details.';
  $('detail-options').replaceChildren();
  $('settings-nav').replaceChildren();
  const nativeCategories = state.nativeSnapshot && !state.nativeSnapshot.keys ? nativeRows(state.nativeSnapshot, 0) : state.settingsTabs || [];
  const tabs = nativeCategories.length ? [...nativeCategories.map(item => [item.label, 'settings', item]), ['Panel', 'sliders']] : categories;
  tabs.forEach(([label, symbol, native]) => {
    const node = button(label, symbol, async () => {
      if (state.nativeBusy || state.nativeApplying) return;
      const toKeys = !!native && native.index === state.keybindsIndex;
      const fromKeys = !!state.nativeSnapshot?.keys;
      state.category = label;
      state.nativeSelected = null;
      if (native && toKeys !== fromKeys) await switchFrontend(toKeys);
      if (native && !toKeys) await nativeSelect(0, native.index);
      renderSettings();
      $('settings-nav').querySelector('.selected')?.focus();
    }, label === state.category ? 'selected' : '');
    node.disabled = native ? !native.enabled : label !== 'Panel' && !state.nativeSnapshot;
    node.setAttribute('aria-current', label === state.category ? 'page' : 'false');
    $('settings-nav').append(node);
  });
  const root = $('settings-content');
  root.replaceChildren();
  root.scrollTop = 0;
  if (state.category === 'Panel' && state.nativeError) {
    root.append(element('p', 'native-note', state.nativeError), button('Open GTA settings', 'settings', () => nativeSettings(), 'native-button'));
  }
  if (state.category === 'Panel') renderMenuSettings(root);
  else renderNativeSettings(root);
  renderSettingsFooter();
  if (changed) {
    motionUI.reveal(root, 'panel', 200);
    motionUI.reveal($('settings-title'), 'fade', 160);
  }
  if (!changed) root.scrollTop = scroll;
  if (focusedIndex !== undefined) {
    const node = root.querySelector(`[data-native-index="${focusedIndex}"]`);
    (focusedRow ? node : node?.querySelector(focusedStep ? `[data-step="${focusedStep}"]` : 'input,button'))?.focus({ preventScroll: true });
  }
}

function renderMenuSettings(root) {
  const changePanel = (key, value) => {
    if (value === undefined) delete state.panel[key]; else state.panel[key] = value;
    applyTheme();
    request('panel', { panel: state.panel }).then(result => { if (!result.ok) toast(result.error || 'Your panel preferences could not be saved.', true); });
  };
  for (const [label, key, values, labels] of [
    ['Menu layout', 'layout', ['tabs', 'sidebar'], ['Tabs', 'Sidebar']],
    ['Corner style', 'corners', ['sharp', 'round'], ['Sharp', 'Rounded']],
    ['Menu size', 'menuScale', [.65, .85, 1, 1.15], ['Small', 'Default size', 'Large', 'Extra large']],
    ['Text size', 'textScale', [.9, 1.15, 1.35, 1.5], ['Small', 'Default size', 'Large', 'Extra large']],
    ['Background blur', 'blur', [false, true], ['Off', 'On']]
  ]) {
    row(label, selector(state.panel[key] === undefined ? 0 : values.indexOf(state.panel[key]) + 1, ['Server default', ...labels], label, index => changePanel(key, index ? values[index - 1] : undefined)), root);
  }
  root.append(button('Reset panel preferences', 'sliders', () => {
    state.panel = {};
    changePanel('layout', undefined);
    changePreference('accent', state.panelDefaults.accent || colors[0]);
    renderSettings();
  }, 'native-button'));
  sectionLabel('Sound', root);
  row('Sound effects', range(state.preferences.volume, 10, 'Sound effects volume', value => changePreference('volume', value)), root);
  sectionLabel('Colors', root);
  const swatches = element('div', 'color-swatches');
  colors.forEach(color => {
    const node = button('', null, () => {
      changePreference('accent', color);
      const slider = root.querySelector('[aria-label="Custom color hue"]');
      slider.value = colorHue(color); slider.style.setProperty('--fill', `${Number(slider.value) / 359 * 100}%`);
      swatches.querySelectorAll('button').forEach(item => { const selected = item === node; item.classList.toggle('chosen', selected); item.setAttribute('aria-pressed', String(selected)); });
    }, color === state.preferences.accent ? 'chosen' : '');
    node.style.setProperty('--swatch', color);
    node.setAttribute('aria-label', `Accent color ${color}`);
    node.setAttribute('aria-pressed', String(color === state.preferences.accent));
    swatches.append(node);
  });
  row('Accent color', swatches, root);
  const hue = range(colorHue(state.preferences.accent), 359, 'Custom color hue', value => { changePreference('accent', hueColor(value)); swatches.querySelectorAll('button').forEach(node => { node.classList.remove('chosen'); node.setAttribute('aria-pressed', 'false'); }); }, 'hue-range');
  hue.querySelector('output').hidden = true;
  row('Custom color', hue, root);
  const previews = element('div', 'previews');
  const menu = element('div', 'preview'); menu.append(element('small', '', 'Menu'));
  for (const [label, symbol] of [['Resume', 'play'], ['Map', 'map']]) { const mini = element('div', 'mini-row'); mini.append(icon(symbol), document.createTextNode(label)); menu.append(mini); }
  menu.append(element('div', 'mini-track'));
  const map = element('div', 'preview'); map.append(element('small', '', 'Map'));
  const template = document.createElement('template');
  template.innerHTML = '<svg class="mini-map" viewBox="0 0 360 118" aria-label="Map color preview"><path d="M0 2 190 80l-30 38M115 0l140 118" stroke="#485d6c" stroke-width="9" fill="none"/><path d="m85 118 25-43 105-8" class="mini-route" stroke-width="3" fill="none"/><image x="150" y="52" width="30" height="30"/><image x="248" y="25" width="24" height="24"/></svg>';
  const previewBlips = template.content.querySelectorAll('image');
  loadBlip(previewBlips[0], 6, 'href'); loadBlip(previewBlips[1], 8, 'href');
  map.append(template.content); previews.append(menu, map); root.append(previews);
  sectionLabel('Map', root);
  row('Reduce motion', selector(state.preferences.reducedMotion ? 1 : 0, ['Off', 'On'], 'Reduce motion', value => changePreference('reducedMotion', !!value)), root);
  row('Postal codes', selector(state.preferences.postals ? 1 : 0, ['Off', 'On'], 'Postal codes', value => changePreference('postals', !!value)), root);
  row('Route on the map', selector(state.preferences.route ? 1 : 0, ['Off', 'On'], 'Route on the map', value => changePreference('route', !!value)), root);
  const routeColors = ['menu', 'blue', 'white'];
  row('Route color', selector(routeColors.indexOf(state.preferences.routeColor), ['Menu color', 'Blue', 'White'], 'Route color', value => changePreference('routeColor', routeColors[value])), root);
  if (!state.postalCount) root.append(element('p', 'native-note', 'No postal dataset has been provided by this server.'));
}

function guideActions() {
  $('save-guide').setAttribute('aria-busy', String(state.busy));
  $('save-guide').lastChild.textContent = state.busy ? 'Publishing…' : 'Publish';
  storeDraft();
  $('save-guide').disabled = state.busy || !guideDirty();
  $('discard-guide').disabled = state.busy || !guideDirty();
  $('restore-guide').disabled = state.busy;
}

function paintArticle(tab, article) {
  if (tab.content.trim()) renderMarkdown(tab.content, article, state.emotes);
  else article.replaceChildren(element('p', 'empty-state', 'The server has not published this section yet.'));
}

function renderGuide() {
  const focusKey = document.activeElement.closest('#guide-nav button') ? 'nav' : document.activeElement.dataset.guideFocus;
  const caret = focusKey === 'editor' ? [document.activeElement.selectionStart, document.activeElement.selectionEnd, document.activeElement.scrollTop] : null;
  if (!guideDirty()) state.base = state.guide.revision;
  if (state.restored) { state.restored = false; toast('Your unpublished draft was restored.'); }
  state.guideIndex = Math.max(0, Math.min(state.guideIndex, state.draft.length - 1));
  const nav = $('guide-nav'), root = $('guide-content');
  const section = `${state.draft[state.guideIndex]?.id}:${state.mode === 'preview'}`;
  if (root.dataset.section !== section) motionUI.reveal(root, 'panel', 200);
  root.dataset.section = section;
  nav.replaceChildren(); root.replaceChildren();
  state.draft.forEach((tab, index) => nav.append(button(tab.title, tab.icon, () => { state.guideIndex = index; renderGuide(); nav.querySelector('.selected')?.focus(); }, index === state.guideIndex ? 'selected' : '')));
  if (state.canEdit) {
    const add = button('Add section', 'plus', () => {
      state.draft.push({ id: `section-${Date.now().toString(36)}`, title: 'New section', icon: 'book', content: '' });
      state.guideIndex = state.draft.length - 1; if (state.mode === 'preview') state.mode = 'write'; renderGuide(); $('guide-content').querySelector('input')?.focus();
    }, 'add-tab');
    add.disabled = state.draft.length >= state.maxTabs; nav.append(add);
  }
  motionUI.visible($('guide-footer'), state.canEdit, 'bar');
  if (state.guideError) root.append(element('p', 'guide-error', state.guideError));
  if (guideStale()) {
    const notice = element('div', 'guide-conflict'); notice.setAttribute('role', 'alert');
    const load = button('Load published version', null, () => $('discard-guide').click());
    const keep = button('Keep my draft', null, () => { state.base = state.guide.revision; renderGuide(); toast('Your draft replaces the published version when you publish.'); });
    load.dataset.guideFocus = 'conflict-load'; keep.dataset.guideFocus = 'conflict-keep';
    notice.append(element('p', '', 'Someone published a newer handbook while you were editing. Choose which version to continue with.'), load, keep);
    root.append(notice);
  }
  const tab = state.draft[state.guideIndex];
  if (!tab) { root.append(element('p', 'empty-state', 'No handbook has been published.')); return; }
  if (!state.canEdit) {
    root.append(element('h2', '', tab.title));
    const article = element('article', 'guide-article');
    paintArticle(tab, article);
    root.append(article); return;
  }
  const titleRow = element('div', 'guide-title-row');
  const title = element('input'); title.value = tab.title; title.maxLength = 60; title.setAttribute('aria-label', 'Section title');
  title.dataset.guideFocus = 'title';
  title.addEventListener('input', () => { tab.title = title.value; nav.children[state.guideIndex].lastChild.textContent = title.value; guideActions(); });
  titleRow.append(title);
  for (const [direction, symbol, label] of [[-1, 'up', 'Move section up'], [1, 'down', 'Move section down']]) {
    const node = button('', symbol, () => {
      const next = state.guideIndex + direction;
      [state.draft[state.guideIndex], state.draft[next]] = [state.draft[next], state.draft[state.guideIndex]];
      state.guideIndex = next; renderGuide();
    });
    node.setAttribute('aria-label', label); node.dataset.guideFocus = `move-${symbol}`; node.disabled = state.guideIndex + direction < 0 || state.guideIndex + direction >= state.draft.length; titleRow.append(node);
  }
  const remove = button('', 'trash', () => confirm('Delete this section?', 'This removes the section from your draft. Publish the handbook to make the deletion visible to everyone.', () => { state.draft.splice(state.guideIndex, 1); renderGuide(); }, 'Delete', 'Cancel'));
  remove.setAttribute('aria-label', 'Delete section'); remove.disabled = state.draft.length <= 1; titleRow.append(remove); root.append(titleRow);
  remove.dataset.guideFocus = 'delete';
  const icons = element('div', 'guide-icons');
  ['book', 'rules', 'shield', 'compass', 'car', 'anchor', 'building', 'medical', 'info'].forEach(name => {
    const node = button('', name, () => { tab.icon = name; renderGuide(); }, tab.icon === name ? 'selected' : '');
    node.setAttribute('aria-label', `Section icon ${name}`); node.title = name[0].toUpperCase() + name.slice(1); node.setAttribute('aria-pressed', String(tab.icon === name)); icons.append(node);
    node.dataset.guideFocus = `icon-${name}`;
  });
  root.append(icons);
  const toolbar = element('div', 'editor-toolbar');
  for (const [mode, label] of [['write', 'Write'], ['split', 'Split'], ['preview', 'Preview']]) {
    const node = button(label, null, () => { state.mode = mode; renderGuide(); }, `mode-${mode}${state.mode === mode ? ' selected' : ''}`);
    node.setAttribute('aria-pressed', String(state.mode === mode)); node.dataset.guideFocus = mode; toolbar.append(node);
  }
  const count = () => {
    const size = [...tab.content].length, over = size - state.rulesLimit;
    counter.textContent = `${size.toLocaleString('en-US')} / ${state.rulesLimit.toLocaleString('en-US')} characters${over > 0 ? ` · ${over.toLocaleString('en-US')} over the limit` : ''}`;
    counter.classList.toggle('guide-error', over > 0);
  };
  const counter = element('small'); count(); toolbar.append(counter); root.append(toolbar);
  const body = element('div', `editor-body ${state.mode}`), article = element('article', 'guide-article');
  const paint = () => paintArticle(tab, article);
  if (state.mode !== 'preview') {
    const textarea = element('textarea'); textarea.id = 'guide-editor'; textarea.value = tab.content; textarea.setAttribute('aria-label', 'Section content'); textarea.placeholder = 'Write this section here.\n\n# Heading\n**Bold** and *italic*\n[Link text](https://example.com)\n- List item\n1. Numbered item\n> Quote'; textarea.spellcheck = false;
    textarea.dataset.guideFocus = 'editor';
    textarea.addEventListener('input', () => { tab.content = textarea.value; count(); if (state.mode === 'split') paint(); guideActions(); });
    const wrap = element('div', 'editor-wrap'); wrap.append(textarea); body.append(wrap);
    formatTools(textarea, toolbar, counter);
    if (state.emotes?.size) emoteTools(textarea, wrap, toolbar, counter);
  }
  if (state.mode !== 'write') { paint(); body.append(article); }
  root.append(body);
  guideActions();
  if (focusKey) {
    const next = focusKey === 'nav' ? nav.querySelector('.selected') : root.querySelector(`[data-guide-focus="${focusKey}"]`);
    (next && !next.disabled ? next : nav.querySelector('.selected'))?.focus();
    if (caret && next?.id === 'guide-editor') { next.setSelectionRange(caret[0], caret[1]); next.scrollTop = caret[2]; }
  }
}

function formatTools(textarea, toolbar, counter) {
  const apply = edit => {
    textarea.focus(); textarea.setSelectionRange(edit.from, edit.to);
    document.execCommand(edit.text ? 'insertText' : 'delete', false, edit.text);
    textarea.setSelectionRange(...edit.select);
  };
  const inline = mark => () => apply(formatInline(textarea.value, textarea.selectionStart, textarea.selectionEnd, mark));
  const lines = prefix => () => apply(formatLines(textarea.value, textarea.selectionStart, textarea.selectionEnd, prefix));
  const group = element('div', 'format-group'); group.setAttribute('role', 'group'); group.setAttribute('aria-label', 'Formatting');
  const actions = [['bold', 'Bold', inline('**'), 'b'], ['italic', 'Italic', inline('*'), 'i'], ['link', 'Link', () => apply(formatLink(textarea.value, textarea.selectionStart, textarea.selectionEnd)), 'k'], ['heading', 'Heading', lines('# ')], ['list', 'List', lines('- ')], ['quote', 'Quote', lines('> ')]];
  for (const [symbol, label, action, key] of actions) {
    const node = button('', symbol, action);
    node.setAttribute('aria-label', label); node.title = key ? `${label} (Ctrl+${key.toUpperCase()})` : label; node.dataset.guideFocus = `format-${symbol}`;
    node.addEventListener('pointerdown', event => event.preventDefault());
    group.append(node);
  }
  textarea.addEventListener('keydown', event => {
    const action = event.ctrlKey && !event.altKey && !event.shiftKey && actions.find(item => item[3] === event.key.toLowerCase());
    if (action) { event.preventDefault(); action[2](); }
  });
  toolbar.insertBefore(group, counter);
}

function emoteImage(emote) {
  const image = element('img'); image.src = emoteUrl(emote.file); image.alt = ''; image.draggable = false;
  return image;
}

function caretPoint(textarea) {
  const mirror = element('div', 'caret-mirror'), style = getComputedStyle(textarea), mark = element('span', '', '\u200b');
  for (const key of ['font', 'letterSpacing', 'lineHeight', 'padding', 'border', 'boxSizing', 'tabSize']) mirror.style[key] = style[key];
  mirror.style.width = `${textarea.offsetWidth}px`;
  mirror.append(textarea.value.slice(0, textarea.selectionStart), mark);
  textarea.parentNode.append(mirror);
  const point = { left: mark.offsetLeft, top: mark.offsetTop - textarea.scrollTop, height: mark.offsetHeight };
  mirror.remove();
  return point;
}

function emoteTools(textarea, wrap, toolbar, counter) {
  const insert = (name, start = textarea.selectionStart) => {
    textarea.focus(); textarea.setSelectionRange(start, textarea.selectionEnd);
    document.execCommand('insertText', false, `:${name}: `);
  };
  const list = element('ul', 'emote-suggest'); list.id = 'emote-suggest'; list.hidden = true; list.setAttribute('role', 'listbox'); list.setAttribute('aria-label', 'Emote suggestions');
  wrap.append(list);
  textarea.setAttribute('role', 'combobox'); textarea.setAttribute('aria-autocomplete', 'list'); textarea.setAttribute('aria-controls', list.id); textarea.setAttribute('aria-expanded', 'false');
  let matches = [], active = 0, found = null, dismissed = null;
  const hide = () => { list.hidden = true; textarea.setAttribute('aria-expanded', 'false'); textarea.removeAttribute('aria-activedescendant'); };
  const mark = () => [...list.children].forEach((node, index) => {
    node.setAttribute('aria-selected', String(index === active));
    if (index === active) { textarea.setAttribute('aria-activedescendant', node.id); node.scrollIntoView({ block: 'nearest' }); }
  });
  const suggest = () => {
    found = textarea.selectionStart === textarea.selectionEnd ? emoteQuery(textarea.value, textarea.selectionStart) : null;
    if (!found || found.start !== dismissed) dismissed = null;
    matches = found && dismissed === null ? searchEmotes(state.emotes, found.query, 8) : [];
    if (!matches.length) { hide(); return; }
    active = Math.min(active, matches.length - 1);
    list.replaceChildren(...matches.map((emote, index) => {
      const node = element('li'); node.id = `emote-option-${index}`; node.setAttribute('role', 'option');
      node.append(emoteImage(emote), element('span', '', `:${emote.name}:`));
      node.addEventListener('pointerdown', event => { event.preventDefault(); insert(emote.name, found.start); });
      node.addEventListener('pointermove', () => { if (active !== index) { active = index; mark(); } });
      return node;
    }));
    const opening = list.hidden;
    list.hidden = false; textarea.setAttribute('aria-expanded', 'true'); mark();
    const point = caretPoint(textarea), below = point.top + point.height + 6;
    list.style.left = `${Math.max(0, Math.min(point.left, wrap.clientWidth - list.offsetWidth))}px`;
    list.style.top = `${below + list.offsetHeight > wrap.clientHeight && point.top - list.offsetHeight - 6 >= 0 ? point.top - list.offsetHeight - 6 : below}px`;
    if (opening) motionUI.reveal(list, 'fade', 140);
  };
  textarea.addEventListener('input', () => { active = 0; suggest(); });
  textarea.addEventListener('click', suggest);
  textarea.addEventListener('keyup', event => { if (['ArrowLeft', 'ArrowRight', 'Home', 'End'].includes(event.key)) suggest(); });
  textarea.addEventListener('scroll', hide);
  textarea.addEventListener('blur', hide);
  textarea.addEventListener('keydown', event => {
    if (list.hidden) return;
    if (event.key === 'ArrowDown' || event.key === 'ArrowUp') { event.preventDefault(); active = (active + (event.key === 'ArrowDown' ? 1 : -1) + matches.length) % matches.length; mark(); }
    else if (event.key === 'Enter' || event.key === 'Tab') { event.preventDefault(); insert(matches[active].name, found.start); }
    else if (event.key === 'Escape') { event.preventDefault(); event.stopPropagation(); dismissed = found.start; hide(); }
  });

  const picker = element('div', 'emote-picker'); picker.hidden = true; picker.setAttribute('role', 'dialog'); picker.setAttribute('aria-label', 'Emotes');
  const search = element('input'); search.type = 'search'; search.placeholder = 'Search emotes'; search.setAttribute('aria-label', 'Search emotes'); search.spellcheck = false;
  const grid = element('div', 'emote-grid'), name = element('small', '', 'Type :name: in the text to get suggestions.');
  picker.append(search, grid, name);
  const toggle = button('Emotes', 'smile', () => { picker.hidden ? open() : shut(); }, 'emote-toggle');
  toggle.setAttribute('aria-haspopup', 'dialog'); toggle.setAttribute('aria-expanded', 'false'); toggle.dataset.guideFocus = 'emotes';
  const fill = () => {
    const found = searchEmotes(state.emotes, search.value.trim().replace(/^:|:$/g, ''));
    grid.replaceChildren(...found.map(emote => {
      const node = button('', null, () => { shut(); insert(emote.name); });
      node.append(emoteImage(emote)); node.setAttribute('aria-label', `:${emote.name}:`);
      const label = () => { name.textContent = `:${emote.name}:`; };
      node.addEventListener('pointerenter', label); node.addEventListener('focus', label);
      return node;
    }));
    if (!found.length) grid.append(element('p', 'empty-state', `No emote matches “${search.value.trim()}”.`));
  };
  const outside = event => { if (!picker.contains(event.target) && !toggle.contains(event.target)) shut(); };
  function open() {
    search.value = ''; fill(); picker.hidden = false; toggle.setAttribute('aria-expanded', 'true');
    motionUI.reveal(picker, 'fade', 140); search.focus(); document.addEventListener('pointerdown', outside);
  }
  function shut() { picker.hidden = true; toggle.setAttribute('aria-expanded', 'false'); document.removeEventListener('pointerdown', outside); }
  search.addEventListener('input', fill);
  picker.addEventListener('keydown', event => {
    if (event.key === 'Escape') { event.preventDefault(); event.stopPropagation(); shut(); toggle.focus(); }
    else if (event.key === 'Enter' && event.target === search && grid.querySelector('button')) { event.preventDefault(); grid.querySelector('button').click(); }
  });
  toolbar.insertBefore(toggle, counter); toolbar.append(picker);
}

async function saveGuide() {
  if (state.busy) return;
  const bad = state.draft.findIndex(tab => !tab.title.trim() || [...tab.content].length > state.rulesLimit);
  if (bad >= 0) {
    const tab = state.draft[bad], over = [...tab.content].length - state.rulesLimit;
    state.guideIndex = bad; if (state.mode === 'preview') state.mode = 'write';
    renderGuide();
    $('guide-content').querySelector(tab.title.trim() ? '#guide-editor' : '.guide-title-row input')?.focus();
    toast(tab.title.trim() ? `“${tab.title}” is ${over.toLocaleString('en-US')} ${over === 1 ? 'character' : 'characters'} over the limit.` : 'Give this section a title before publishing.', true);
    return;
  }
  if (guideStale()) { toast('Choose which version to continue with before publishing.', true); $('guide-content').querySelector('.guide-conflict button')?.focus(); return; }
  state.busy = true; guideActions();
  const draft = structuredClone(state.draft);
  const result = await request('saveGuide', { revision: state.base, tabs: draft });
  state.busy = false;
  if (!result.ok) { toast(result.error, true); guideActions(); if (state.page === 'guide') renderGuide(); return; }
  const editedDuringSave = JSON.stringify(state.draft) !== JSON.stringify(draft);
  state.guide = result.guide; state.base = result.guide.revision;
  if (!editedDuringSave) {
    resetDraft();
    renderGuide();
  }
  toast(editedDuringSave ? 'Handbook published. Your newer edits remain unpublished.' : 'Handbook published for everyone.');
  guideActions();
}

function waypointStatus(active) {
  state.hasWaypoint = !!active;
  $('map-waypoint-state').textContent = active ? 'Waypoint set' : 'No waypoint';
  $('map-waypoint-state').classList.toggle('active', !!active);
}

async function finishPlaceLoading() {
  if (state.mapMode !== 'native' || state.loadingMap || state.placeNamesLoading || state.placeIconsReady) return;
  const places = state.places, epoch = state.epoch;
  await Promise.allSettled([...new Set(places.map(place => place.sprite))].map(sprite => loadBlip(new Image(), sprite)));
  if (state.epoch !== epoch || state.page !== 'map' || state.places !== places) return;
  state.placeIconsReady = true;
  renderPlaces();
}

function renderPlaces() {
  const list = $('places');
  const loading = state.loadingMap || (state.mapMode === 'native' && !state.placeIconsReady);
  list.setAttribute('aria-busy', String(loading));
  list.classList.toggle('places-loading', loading);
  $('map-search').disabled = loading;
  const query = $('map-search').value;
  const view = `${loading}:${query}`;
  if (list.dataset.view !== view || loading) {
    list.replaceChildren();
    motionUI.reveal(list, 'fade', 160);
  }
  list.dataset.view = view;
  $('place-count').textContent = loading ? '…' : state.places.length;
  $('map-legend-total').textContent = $('place-count').textContent;
  if (loading) {
    const loader = element('div', 'map-loader');
    loader.setAttribute('role', 'status');
    const orb = element('span', 'map-loader-orb');
    orb.setAttribute('aria-hidden', 'true');
    orb.append(icon('compass'));
    loader.append(orb, element('strong', '', 'Loading locations'), element('span', 'map-loader-copy', state.loadingMap || state.placeNamesLoading ? 'Reading map blips…' : 'Loading blip icons…'));
    list.append(loader);
    return;
  }
  if (query) {
    const results = searchPlaces(state.places, state.postals, query);
    list.querySelector('.empty-state')?.remove();
    renderPlaceRows(list, results);
    if (!results.length) list.append(element('p', 'empty-state', 'No places or postal codes match your search.'));
    return;
  }
  if (!list.querySelector('.legend-you')) {
    const you = element('div', 'legend-group legend-you');
    const player = element('div', 'place-row legend-player');
    player.append(icon('compass'), element('span', '', state.player.name || 'Player'), element('span', 'legend-player-label', 'You'));
    you.append(player); list.append(you);
  }
  list.querySelector('.empty-state')?.remove();
  const groups = groupPlaces(state.places);
  const sections = new Map([...list.querySelectorAll('details')].map(section => [section.querySelector('summary').dataset.place, section]));
  for (const [key, section] of sections) if (!groups.some(group => key === `category:${group.name}`)) section.remove();
  groups.forEach((group, index) => {
    const existing = sections.get(`category:${group.name}`);
    if (existing) {
      existing.querySelector('.count').textContent = group.places.length;
      renderPlaceRows(existing, group.places);
      if (list.children[index + 1] !== existing) list.insertBefore(existing, list.children[index + 1] || null);
      return;
    }
    const section = element('details', `legend-group${state.hidden.has(group.name) ? ' off' : ''}`);
    section.open = !state.collapsedGroups?.has(group.name);
    section.addEventListener('toggle', () => {
      state.collapsedGroups ||= new Set();
      if (section.open) state.collapsedGroups.delete(group.name); else state.collapsedGroups.add(group.name);
    });
    const node = element('summary');
    node.dataset.place = `category:${group.name}`;
    node.append(element('span', '', group.name));
    node.append(element('span', 'count', group.places.length));
    const toggle = button('', 'check', async () => {
      const hidden = !state.hidden.has(group.name);
      const result = await request('category', { category: group.name, hidden });
      if (!result.ok) { toast(result.error || 'Could not update the map.', true); return; }
      if (hidden) state.hidden.add(group.name); else state.hidden.delete(group.name);
      const current = $('places').querySelector(`[data-place="${CSS.escape(`visibility:${group.name}`)}"]`);
      if (!current) return;
      current.closest('.legend-group').classList.toggle('off', hidden);
      current.setAttribute('aria-label', `${hidden ? 'Show' : 'Hide'} ${group.name}`);
      current.setAttribute('aria-pressed', String(!hidden));
      motionUI.reveal(current.firstElementChild, 'fade', 120);
    }, 'visibility');
    toggle.setAttribute('aria-label', `${state.hidden.has(group.name) ? 'Show' : 'Hide'} ${group.name}`);
    toggle.setAttribute('aria-pressed', String(!state.hidden.has(group.name)));
    toggle.dataset.place = `visibility:${group.name}`;
    toggle.addEventListener('click', event => event.preventDefault());
    node.append(toggle); section.append(node);
    renderPlaceRows(section, group.places);
    list.insertBefore(section, list.children[index + 1] || null);
  });
  if (!state.places.length) list.append(element('p', 'empty-state', 'No places are available. Points appear here when the server creates map blips.'));
}

function renderPlaceRows(parent, places) {
  const rows = new Map([...parent.querySelectorAll(':scope > .place-row')].map(row => [row.firstElementChild.dataset.place, row]));
  const ids = new Set(places.map(place => place.id));
  for (const [id, row] of rows) if (!ids.has(id)) row.remove();
  places.forEach((place, index) => {
    const row = rows.get(place.id) || element('div', 'place-row');
    const node = placeButton(place, () => choosePlace(place.id), '', row.firstElementChild);
    if (!row.firstElementChild) row.append(node);
    if (state.mapMode === 'native' && Number.isFinite(place.distance)) {
      const distance = row.querySelector('.distance') || element('span', 'distance');
      distance.textContent = formatDistance(place.distance);
      distance.setAttribute('aria-label', `Distance from you: ${distance.textContent}`);
      distance.title = 'Straight-line distance from you';
      if (!distance.parentNode) row.append(distance);
    } else row.querySelector('.distance')?.remove();
    const current = parent.querySelectorAll(':scope > .place-row')[index];
    if (current !== row) parent.insertBefore(row, current || null);
  });
}

function settingWaypoint(active, kind) {
  setMapSelecting(active);
  if (active) { clearTimeout(toastTimer); $('toast').hidden = true; $('map-action').textContent = 'Setting waypoint…'; }
  motionUI.visible($('map-action'), active, kind);
}

async function choosePlace(id, waypoint = state.mapMode !== 'native') {
  if (mapSelecting && waypoint) return;
  const epoch = state.epoch;
  if (waypoint) settingWaypoint(true, 'fade');
  const result = await request('place', { id, waypoint });
  if (state.epoch !== epoch) return;
  if (waypoint) settingWaypoint(false);
  if (result.cancelled) return;
  if (!result.ok) { toast(result.error || 'Place unavailable.', true); return; }
  state.selectedPlace = id;
  $('places').querySelectorAll('button[data-map-place]').forEach(node => node.setAttribute('aria-pressed', String(node.dataset.mapPlace === id)));
  if (waypoint) {
    const active = result.hasWaypoint !== false;
    waypointStatus(active);
    if (!active) motionUI.visible($('route-summary'), false);
    toast(active ? 'Waypoint set' : 'Waypoint cleared');
  }
}

function positionMarker(node, point) {
  node.hidden = !point;
  if (point) { node.style.left = '0'; node.style.top = '0'; node.style.transform = `translate3d(${point.x * innerWidth}px,${point.y * innerHeight}px,0) translate(-50%,-50%)`; }
}

function mapFrame(frame) {
  if (state.page !== 'map' || $('app').hidden) return;
  lastFrame = frame;
  $('map').classList.add('map-live');
  const postalRoot = $('postal-markers');
  while (postalRoot.children.length > frame.postals.length) postalRoot.lastChild.remove();
  frame.postals.forEach((point, index) => {
    const node = postalRoot.children[index] || element('span', 'postal-marker');
    if (!node.isConnected) postalRoot.append(node);
    node.textContent = point.code; positionMarker(node, point);
  });
  $('clear-waypoint').hidden = !frame.hasWaypoint;
  waypointStatus(frame.hasWaypoint);
  motionUI.visible($('route-summary'), !!frame.hasWaypoint, 'panel');
  const destination = frame.destination || 'Waypoint';
  if ($('route-destination').textContent !== destination) { $('route-destination').textContent = destination; $('route-destination').title = destination; }
  const routeStatus = frame.routeLabel || formatDistance(frame.distance);
  if ($('route-status').textContent !== routeStatus) $('route-status').textContent = routeStatus;
  const status = frame.routeStatus || 'ready';
  if ($('route-summary').dataset.status !== status) motionUI.reveal($('route-status'), 'fade', 160);
  $('route-summary').dataset.status = status;
  updateMapTooltip();
  $('map-area').textContent = frame.area || '';
  $('map-city').textContent = frame.city || '';
  $('map-street').textContent = frame.street || '';
  $('map-postal').textContent = frame.postal || '';
  $('north-arrow').style.transform = `rotate(${-frame.yaw}deg)`;
}

const pressed = new Set();
const textInput = target => target instanceof HTMLElement && (target.matches('input,textarea,select') || target.isContentEditable);
let pointer = null;
let motion = { x: 0, y: 0, rotate: 0, zoom: 0 }, inputPending = false, lastKeys = '', keysAt = 0;
let mapSelecting = false, interactionSequence = 0, interactionSignature = '', mapSurfaceHover = false, mapPlaceHover = null;
let cursor = { x: 0, y: 0 };
const motionPreference = matchMedia('(prefers-reduced-motion: reduce)');

function setMapSelecting(value) {
  mapSelecting = value;
  $('map-surface').setAttribute('aria-busy', String(value));
  $('places').setAttribute('aria-busy', String(value));
}

function updateMapTooltip() {
  const hover = lastFrame?.hover;
  const visible = mapSurfaceHover && !pointer && !mapSelecting && hover && lastFrame.hoverSequence === interactionSequence;
  const tooltip = $('map-tooltip');
  motionUI.visible(tooltip, !!visible);
  $('map-surface').classList.toggle('over-blip', !!visible);
  if (!visible) return;
  if ($('map-tooltip-name').textContent !== hover.name) $('map-tooltip-name').textContent = hover.name;
  const scale = Math.min(innerWidth / 1920, innerHeight / 1080);
  const gap = 24 * scale, boxWidth = 280 * scale, boxHeight = 90 * scale;
  const x = Math.max(8, Math.min(cursor.x + gap, innerWidth - boxWidth - 8));
  const y = cursor.y + gap + boxHeight < innerHeight ? cursor.y + gap : cursor.y - boxHeight - gap;
  tooltip.style.transform = `translate3d(${x}px,${Math.max(8, y)}px,0)`;
}

document.addEventListener('pointermove', event => {
  if (state.page !== 'map' || $('app').hidden) return;
  cursor = { x: event.clientX, y: event.clientY };
  mapSurfaceHover = event.target === $('map-surface');
  mapPlaceHover = event.target.closest('[data-map-place]')?.dataset.mapPlace || null;
});
document.addEventListener('focusin', event => {
  if (state.page !== 'map') return;
  mapPlaceHover = event.target.dataset.mapPlace || null;
  mapSurfaceHover = false;
});

function interactionPacket() {
  return { kind: 'interaction', sequence: ++interactionSequence, surface: mapSurfaceHover && !pointer && !mapSelecting, place: pointer ? null : mapPlaceHover, reducedMotion: !!state.preferences.reducedMotion || motionPreference.matches };
}

function mapInput(data) { return request('mapInput', { ...data, session: state.inputSession }); }

let nativeMapBlocked;
function nativeMapFocus(blocked, interacting = false) {
  if (state.page !== 'map' || state.mapMode !== 'native' || (!interacting && blocked === nativeMapBlocked)) return;
  nativeMapBlocked = blocked;
  request('nativeMapFocus', { blocked, interacting });
}

function resetMapInput() {
  if (pointer && $('map-surface').hasPointerCapture(pointer.id)) $('map-surface').releasePointerCapture(pointer.id);
  pressed.clear(); pointer = null;
  mapSurfaceHover = false; mapPlaceHover = null; setMapSelecting(false);
  $('map').classList.remove('map-dragging');
  motionUI.visible($('map-action'), false);
  $('map-tooltip').hidden = true;
  $('map-surface').classList.remove('over-blip');
  interactionSignature = '';
  motion = { x: 0, y: 0, rotate: 0, zoom: 0 };
  nativeMapBlocked = undefined;
  nativeMapFocus(true);
  if (state.page === 'map' && state.mapMode !== 'native' && state.inputSession != null) {
    mapInput({ kind: 'keys', x: 0, y: 0, rotate: 0, zoom: 0 });
    mapInput(interactionPacket());
  }
  lastKeys = '';
}

function mapTick(now) {
  requestAnimationFrame(mapTick);
  if (pendingFrame) { const frame = pendingFrame; pendingFrame = null; mapFrame(frame); }
  if (state.mapMode === 'native') {
    nativeMapFocus(!mapSurfaceHover || $('dialog').open || textInput(document.activeElement));
    return;
  }
  if (state.page === 'map' && !$('app').hidden) updateMapTooltip();
  if ($('app').hidden || $('app').inert || state.page !== 'map' || $('dialog').open || textInput(document.activeElement) || state.inputSession == null || inputPending) return;
  const keys = { kind: 'keys', x: Number(pressed.has('d')) - Number(pressed.has('a')), y: Number(pressed.has('w')) - Number(pressed.has('s')), rotate: Number(pressed.has('e')) - Number(pressed.has('q')), zoom: Number(pressed.has('-')) - Number(pressed.has('+') || pressed.has('=')) };
  const signature = JSON.stringify(keys), held = keys.x || keys.y || keys.rotate || keys.zoom;
  const batch = [];
  const interactionKey = JSON.stringify([mapSurfaceHover && !pointer && !mapSelecting, pointer ? null : mapPlaceHover, !!state.preferences.reducedMotion || motionPreference.matches]);
  if (interactionKey !== interactionSignature) {
    batch.push(interactionPacket()); interactionSignature = interactionKey;
  }
  if (signature !== lastKeys || (held && now - keysAt >= 100)) {
    batch.push(keys); lastKeys = signature; keysAt = now;
  }
  if (Object.values(motion).some(value => value !== 0)) {
    const packet = { kind: 'motion' };
    for (const [key, limit] of [['x', 1], ['y', 1], ['rotate', 180], ['zoom', 4]]) {
      packet[key] = Math.max(-limit, Math.min(limit, motion[key]));
      motion[key] -= packet[key];
    }
    batch.push(packet);
  }
  if (batch.length) {
    inputPending = true;
    Promise.all(batch.map(mapInput)).finally(() => { inputPending = false; });
  }
}
requestAnimationFrame(mapTick);

$('map-surface').addEventListener('pointerdown', event => {
  if (state.mapMode === 'native') { event.currentTarget.focus(); nativeMapFocus(false, true); return; }
  if (event.button !== 0 && event.button !== 2) return;
  pointer = { id: event.pointerId, x: event.clientX, y: event.clientY, startX: event.clientX, startY: event.clientY, button: event.button, moved: false };
  event.currentTarget.setPointerCapture(event.pointerId); event.currentTarget.focus();
});
$('map-surface').addEventListener('pointermove', event => {
  if (!pointer) return;
  const dx = event.clientX - pointer.x, dy = event.clientY - pointer.y;
  pointer.moved ||= Math.hypot(event.clientX - pointer.startX, event.clientY - pointer.startY) > 5;
  if (pointer.moved) {
    $('map').classList.add('map-dragging');
    $('map-action').textContent = pointer.button === 2 ? 'Rotating map' : 'Moving map';
    motionUI.visible($('map-action'), true);
    if (pointer.button === 2) motion.rotate += dx * .18;
    else { motion.x -= dx / innerHeight; motion.y += dy / innerHeight; }
    pointer.x = event.clientX; pointer.y = event.clientY;
  }
});
$('map-surface').addEventListener('pointerup', async event => {
  if (state.mapMode === 'native') return;
  const click = pointer && !pointer.moved && pointer.button === 0;
  pointer = null;
  $('map').classList.remove('map-dragging');
  motionUI.visible($('map-action'), false);
  mapSurfaceHover = document.elementFromPoint(event.clientX, event.clientY) === $('map-surface');
  if (event.currentTarget.hasPointerCapture(event.pointerId)) event.currentTarget.releasePointerCapture(event.pointerId);
  if (click && !mapSelecting) {
    const epoch = state.epoch;
    settingWaypoint(true);
    const result = await request('mapClick', { x: event.clientX / innerWidth, y: event.clientY / innerHeight });
    if (state.epoch !== epoch) return;
    settingWaypoint(false);
    if (!result.ok) toast(result.error || 'Could not set waypoint. Try another point.', true);
    else playClick();
  }
});
$('map-surface').addEventListener('click', async () => {
  if (state.mapMode !== 'native') return;
  const epoch = state.epoch;
  const result = await request('mapPick');
  if (state.epoch !== epoch || !result.id) return;
  state.selectedPlace = result.id;
  $('places').querySelectorAll('button[data-map-place]').forEach(node => {
    const selected = node.dataset.mapPlace === result.id;
    node.setAttribute('aria-pressed', String(selected));
    if (!selected) return;
    const group = node.closest('details');
    if (group) group.open = true;
    node.scrollIntoView({ block: 'nearest' });
  });
});
$('map-surface').addEventListener('pointercancel', resetMapInput);
$('map-surface').addEventListener('contextmenu', event => event.preventDefault());
$('map-surface').addEventListener('wheel', event => {
  event.preventDefault();
  if (state.mapMode === 'native') { nativeMapFocus(false, true); return; }
  const pixels = event.deltaY * (event.deltaMode === 1 ? 16 : event.deltaMode === 2 ? innerHeight : 1);
  motion.zoom += Math.max(-4, Math.min(4, pixels / 100));
}, { passive: false });

document.addEventListener('keydown', event => {
  if ($('app').hidden || $('app').inert) return;
  if ($('dialog').open) {
    if (event.key === 'Escape') { event.preventDefault(); dismissModal(); }
    if (event.key === 'Tab') {
      event.preventDefault();
      const buttons = [...$('dialog').querySelectorAll('button:not(:disabled)')];
      const index = buttons.indexOf(document.activeElement);
      buttons[(index + (event.shiftKey ? -1 : 1) + buttons.length) % buttons.length]?.focus();
    }
    return;
  }
  if (event.key === 'Escape') {
    event.preventDefault();
    if (event.repeat) return;
    guard(() => state.page === 'home' ? close() : navigate('home'));
    return;
  }
  if (state.page === 'settings' && ['ArrowUp', 'ArrowDown'].includes(event.key) && (!textInput(event.target) || event.target.matches('input[type="range"]'))) {
    const rows = [...$('settings-content').querySelectorAll('.setting-row')];
    if (!rows.length) return;
    event.preventDefault();
    const current = event.target.closest('.setting-row') || $('settings-content').querySelector('.selected-setting');
    const index = rows.indexOf(current);
    rows[(index + (event.key === 'ArrowUp' ? -1 : 1) + rows.length) % rows.length].focus();
    return;
  }
  if (textInput(event.target)) return;
  const key = event.key.toLowerCase();
  if (state.page === 'map') {
    if (state.mapMode === 'native') return;
    if (key === ' ' && event.target !== $('map-surface')) return;
    if (['w', 'a', 's', 'd', 'q', 'e', ' ', '+', '=', '-'].includes(key)) {
      event.preventDefault(); pressed.add(key);
      if (!event.repeat && key === ' ') mapInput({ kind: 'center' });
    }
  } else if (state.page === 'home' && ['ArrowUp', 'ArrowDown', 'ArrowLeft', 'ArrowRight'].includes(event.key)) {
    event.preventDefault();
    const buttons = [...$('home-nav').querySelectorAll('button')];
    const index = buttons.indexOf($('home-nav').querySelector('.selected'));
    buttons[(index + (['ArrowUp', 'ArrowLeft'].includes(event.key) ? -1 : 1) + buttons.length) % buttons.length].focus();
  } else if (state.page === 'settings' && ['ArrowLeft', 'ArrowRight'].includes(event.key)) {
    const row = event.target.closest('.setting-row') || $('settings-content').querySelector('.selected-setting');
    const direction = event.key === 'ArrowLeft' ? -1 : 1;
    const step = row?.querySelector(`[data-step="${direction}"]:not(:disabled)`);
    const slider = row?.querySelector('input[type="range"]:not(:disabled)');
    if (!step && !slider) return;
    event.preventDefault();
    if (step) {
      step.focus({ preventScroll: true });
      step.click();
    } else {
      slider.focus({ preventScroll: true });
      if (direction < 0) slider.stepDown(); else slider.stepUp();
      slider.dispatchEvent(new Event('input', { bubbles: true }));
      slider.dispatchEvent(new Event('change', { bubbles: true }));
    }
  } else if (['settings', 'guide'].includes(state.page) && ['q', 'e'].includes(key)) {
    event.preventDefault();
    const nav = $(`${state.page}-nav`);
    const buttons = [...nav.querySelectorAll('button:not(.add-tab)')];
    const index = buttons.indexOf(nav.querySelector('.selected'));
    buttons[(index + (key === 'q' ? -1 : 1) + buttons.length) % buttons.length]?.click();
  } else if (state.page === 'guide' && ['ArrowUp', 'ArrowDown'].includes(event.key)) {
    const scope = document.activeElement.closest('.section-nav, .settings-content, .guide-content');
    if (!scope) return;
    const controls = [...scope.querySelectorAll('button:not(:disabled), input, textarea')];
    const index = controls.indexOf(document.activeElement);
    if (index >= 0 && controls.length) {
      event.preventDefault();
      controls[(index + (event.key === 'ArrowUp' ? -1 : 1) + controls.length) % controls.length].focus();
    }
  }
});
document.addEventListener('keyup', event => pressed.delete(event.key.toLowerCase()));
window.addEventListener('blur', resetMapInput);
document.addEventListener('focusin', event => { if (textInput(event.target)) resetMapInput(); });

document.querySelectorAll('[data-back]').forEach(node => node.addEventListener('click', () => guard(() => navigate('home'))));
$('settings-apply').addEventListener('click', applyNativeSettings);
document.querySelectorAll('[data-map]').forEach(node => node.addEventListener('click', () => {
  const kind = node.dataset.map;
  mapInput(kind === 'in' || kind === 'out' ? { kind: 'zoom', delta: kind === 'in' ? -1 : 1 } : { kind });
}));
$('map-search').addEventListener('input', renderPlaces);
$('clear-waypoint').addEventListener('click', async () => {
  const epoch = state.epoch;
  $('clear-waypoint').disabled = true;
  const result = await request('clearWaypoint');
  $('clear-waypoint').disabled = false;
  if (state.epoch !== epoch) return;
  if (!result.ok) toast(result.error, true);
  else { waypointStatus(false); motionUI.visible($('route-summary'), false); $('map-surface').focus({ preventScroll: true }); toast('Waypoint cleared'); }
});
$('dialog-no').addEventListener('click', dismissModal);
$('dialog').addEventListener('cancel', event => { event.preventDefault(); dismissModal(); });
$('dialog-yes').addEventListener('click', () => dismissModal(modalAction));
$('save-guide').addEventListener('click', saveGuide);
for (const type of ['click', 'keydown']) $('guide-content').addEventListener(type, event => {
  const link = event.target.closest?.('.guide-link'), url = link && safeUrl(link.dataset.url);
  if (!url || (type === 'keydown' && event.key !== 'Enter')) return;
  event.preventDefault();
  window.invokeNative?.('openUrl', url);
});
$('discard-guide').addEventListener('click', () => confirm('Discard handbook edits?', 'Your draft will be replaced by the published handbook.', () => { resetDraft(); renderGuide(); }, 'Discard', 'Keep editing'));
$('restore-guide').addEventListener('click', () => confirm('Restore default sections?', 'The default sections replace your draft. Publish to make them live.', () => { state.draft = structuredClone(state.defaults); state.guideIndex = 0; renderGuide(); }, 'Restore', 'Cancel'));

function playClick() {
  if (!state.preferences.volume || $('app').hidden) return;
  try {
    audioContext ||= new AudioContext();
    const oscillator = audioContext.createOscillator(), gain = audioContext.createGain();
    oscillator.type = 'sine'; oscillator.frequency.value = 640;
    gain.gain.setValueAtTime(state.preferences.volume * .0025, audioContext.currentTime);
    gain.gain.exponentialRampToValueAtTime(.0001, audioContext.currentTime + .035);
    oscillator.connect(gain); gain.connect(audioContext.destination); oscillator.start(); oscillator.stop(audioContext.currentTime + .04);
  } catch {}
}
document.addEventListener('click', event => { if (event.target.closest('button')) playClick(); });

window.addEventListener('message', event => {
  const data = event.data;
  if (!data || typeof data !== 'object') return;
  if (data.type === 'open') {
    motionUI.resetMotion();
    clearTimeout(toastTimer);
    $('toast').hidden = true;
    $('toast').inert = false;
    closing = modalClosing = false;
    modalAction = null;
    $('dialog').close();
    $('dialog').inert = false;
    $('dialog').classList.remove('closing');
    state.epoch++;
    Object.assign(state, { preferences: data.preferences, panelDefaults: data.panel || {}, mapMode: data.mapMode || '3d', discord: !!data.brand?.discord, guide: data.guide, draft: structuredClone(data.guide.tabs), base: data.guide.revision, server: data.brand?.name || '', canEdit: data.canEdit, defaults: data.defaults, guideError: data.guideError, rulesLimit: data.rulesLimit, maxTabs: data.maxTabs, postalCount: data.postalCount, guideIndex: 0, mode: 'write', busy: false, restored: false, emotes: emoteMap(data.emotes) });
    if (state.canEdit) try {
      const saved = JSON.parse(localStorage.getItem(`f5_pausemenu:draft:${state.server}`)), tabs = cleanDraft(saved?.tabs, state.maxTabs);
      if (tabs && Number.isInteger(saved.base) && JSON.stringify(tabs) !== JSON.stringify(state.guide.tabs)) Object.assign(state, { draft: tabs, base: saved.base, restored: true });
    } catch {}
    state.panel = {};
    try {
      const saved = data.importSettings ? JSON.parse(localStorage.getItem('f5_pausemenu:panel') || '{}') : data.savedPanel;
      for (const [key, values] of Object.entries({ layout: ['tabs', 'sidebar'], corners: ['sharp', 'round'], menuScale: [.65, .85, 1, 1.15], textScale: [.9, 1.15, 1.35, 1.5], blur: [true, false] })) {
        if (values.includes(saved?.[key])) state.panel[key] = saved[key];
      }
    } catch {}
    $('game-clock').textContent = data.clock || '';
    if (data.importSettings) request('panel', { panel: state.panel });
    $('brand-name').textContent = data.brand?.name || '';
    document.querySelectorAll('[data-server-name]').forEach(node => { node.textContent = $('brand-name').textContent; });
    $('logo').replaceChildren();
    $('logo').hidden = true;
    if (data.brand?.logo && /^[\w./-]+$/.test(data.brand.logo) && !data.brand.logo.includes('..')) {
      const img = element('img'); img.src = data.brand.logo; img.alt = '';
      img.addEventListener('error', () => { if (img.isConnected) $('logo').hidden = true; }, { once: true });
      $('logo').replaceChildren(img); $('logo').hidden = false;
    }
    applyTheme(); updatePlayer(data.player); renderHome();
    hideOtherNui(true);
    $('app').hidden = false;
    $('app').inert = false;
    $('app').classList.remove('native-warning');
    state.nativeSnapshot = null;
    state.nativeError = '';
    state.nativeBusy = false;
    state.nativeApplying = false;
    state.nativeApplyMessage = '';
    state.nativeWaypointKnown = false;
    state.page = data.page || 'home';
    document.querySelectorAll('.screen').forEach(screen => { screen.hidden = screen.id !== state.page; screen.inert = false; });
    if (state.page === 'settings') renderSettings();
    if (state.page === 'guide') renderGuide();
    motionUI.screenMotion(state.page, true);
    requestAnimationFrame(() => document.querySelector(`#${state.page} button`)?.focus());
  } else if (data.type === 'close') hide(data.keepOtherNuiHidden === true);
  else if (data.type === 'clock') $('game-clock').textContent = data.clock;
  else if (data.type === 'settingsSnapshot') acceptSnapshot(data.snapshot);
  else if (data.type === 'frontendWarning') {
    $('app').classList.toggle('native-warning', data.active);
    $('app').inert = !!data.active;
  }
  else if (data.type === 'nativeMapState' && state.page === 'map' && data.inputSession === state.inputSession) {
    if (state.nativeWaypointKnown && state.hasWaypoint !== !!data.hasWaypoint) toast(data.hasWaypoint ? 'Waypoint set' : 'Waypoint cleared');
    state.nativeWaypointKnown = true;
    waypointStatus(data.hasWaypoint);
    $('route-summary').hidden = !data.hasWaypoint;
    $('clear-waypoint').hidden = !data.hasWaypoint;
    $('route-destination').textContent = 'Waypoint';
    $('route-status').textContent = 'Route shown on the GTA map';
  }
  else if (data.type === 'player') updatePlayer(data.player);
  else if (data.type === 'mapFrame' && state.page === 'map' && state.mapMode !== 'native') pendingFrame = data;
  else if (data.type === 'mapPlaces' && state.page === 'map' && !state.loadingMap && data.inputSession === state.inputSession) {
    const focus = document.activeElement;
    const focusedId = focus?.dataset.place;
    state.places = data.places;
    state.placeNamesLoading = !!data.placesLoading;
    if (state.mapMode !== 'native') prepareMapTextures(state.places);
    renderPlaces();
    finishPlaceLoading();
    if (focusedId) ($('places').querySelector(`[data-place="${CSS.escape(focusedId)}"]`) || $('map-search')).focus({ preventScroll: true });
  }
  else if (data.type === 'guideUpdate') {
    const dirty = guideDirty();
    state.guide = data.guide;
    if (state.busy) return;
    if (dirty && guideDirty()) toast('Someone published a newer handbook. Your draft is kept.'); else resetDraft();
    if (state.page === 'guide') renderGuide();
  }
});

populateIcons(); resize(); window.addEventListener('resize', resize);
if (!runtime && new URLSearchParams(location.search).has('preview')) {
  document.body.classList.add('preview-mode'); $('preview-label').hidden = false;
  window.postMessage({ type: 'open', brand: { name: 'Server name', logo: 'assets/brand/refresh-placeholder.svg' }, player: {}, page: 'home', preferences: { accent: colors[0], volume: 7, postals: true, route: true, routeColor: 'menu', reducedMotion: matchMedia('(prefers-reduced-motion: reduce)').matches }, canEdit: false, guide: { revision: 0, tabs: [{ id: 'server-rules', title: 'Server rules', icon: 'rules', content: '' }, { id: 'crime-police', title: 'Crime & police', icon: 'shield', content: '' }, { id: 'getting-started', title: 'Getting started', icon: 'compass', content: '' }] }, defaults: [], rulesLimit: 20000, maxTabs: 12, postalCount: 0 }, location.origin);
}
