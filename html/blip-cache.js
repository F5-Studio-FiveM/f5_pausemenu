import { blipFiles } from './blips.js';

const source = 'https://docs-backend.fivem.net/blips/';
const cacheName = 'f5-pausemenu-blips-v1';
const freshness = 24 * 60 * 60 * 1000;
const retryDelay = 5 * 60 * 1000;
const maxBytes = 8 * 1024 * 1024;
const entries = new Map(), stored = new Map(), queue = [];
let cachePromise, writing = Promise.resolve(), active = 0;
const nativeImages = new Map();

function diskCache() {
  if (!cachePromise) cachePromise = (async () => {
    if (!globalThis.caches) return null;
    const cache = await caches.open(cacheName);
    await Promise.all((await cache.keys()).map(async key => {
      const response = await cache.match(key);
      if (response) stored.set(key.url, { size: Number(response.headers.get('x-blip-size')) || 0, at: Number(response.headers.get('x-blip-checked')) || 0 });
    }));
    return cache;
  })().catch(() => null);
  return cachePromise;
}

function save(url, blob, at) {
  writing = writing.then(async () => {
    const cache = await diskCache();
    if (!cache) return;
    let size = [...stored.values()].reduce((sum, item) => sum + item.size, 0) - (stored.get(url)?.size || 0);
    for (const [key, item] of [...stored].sort((a, b) => a[1].at - b[1].at)) {
      if (size + blob.size <= maxBytes) break;
      if (key === url) continue;
      await cache.delete(key); stored.delete(key); size -= item.size;
    }
    await cache.put(url, new Response(blob, { headers: { 'Content-Type': blob.type, 'x-blip-checked': String(at), 'x-blip-size': String(blob.size) } }));
    stored.set(url, { size: blob.size, at });
  }).catch(() => {});
  return writing;
}

function schedule(task) {
  return new Promise((resolve, reject) => {
    queue.push({ task, resolve, reject });
    pump();
  });
}

function pump() {
  while (active < 4 && queue.length) {
    const job = queue.shift();
    active++;
    job.task().then(job.resolve, job.reject).finally(() => { active--; pump(); });
  }
}

function read(url) {
  if (!entries.has(url)) entries.set(url, (async () => {
    const entry = { url, objectUrl: null, at: 0, retryAt: 0, pending: null };
    try {
      const cache = await diskCache();
      const response = cache && await cache.match(url);
      if (response) {
        entry.objectUrl = URL.createObjectURL(await response.blob());
        entry.at = Number(response.headers.get('x-blip-checked')) || 0;
      }
    } catch {}
    return entry;
  })());
  return entries.get(url);
}

function refresh(entry) {
  if (entry.pending) return entry.pending;
  if (Date.now() < entry.retryAt) return Promise.resolve();
  entry.pending = schedule(async () => {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), 10000);
    try {
      const response = await fetch(entry.url, { cache: 'no-cache', signal: controller.signal, credentials: 'omit', referrerPolicy: 'no-referrer' });
      if (!response.ok) throw new Error('Blip response failed');
      const blob = await response.blob();
      if (!/^image\/(png|gif)$/.test(blob.type) || !blob.size || blob.size > 512 * 1024) throw new Error('Invalid blip image');
      const bitmap = await createImageBitmap(blob);
      bitmap.close();
      const previous = entry.objectUrl;
      entry.objectUrl = URL.createObjectURL(blob);
      entry.at = Date.now(); entry.retryAt = 0;
      await save(entry.url, blob, entry.at);
      if (previous) URL.revokeObjectURL(previous);
    } catch {
      entry.retryAt = Date.now() + retryDelay;
    } finally { clearTimeout(timer); }
  }).finally(() => { entry.pending = null; });
  return entry.pending;
}

export async function loadBlip(image, sprite, attribute = 'src') {
  const filename = blipFiles[sprite] || blipFiles[1];
  image.dataset.blipFile = filename;
  const entry = await read(source + filename);
  image.setAttribute(attribute, entry.objectUrl || 'assets/blips/radar_level.png');
  if (!entry.objectUrl || Date.now() < entry.at || Date.now() - entry.at >= freshness) {
    await refresh(entry);
    if (entry.objectUrl && image.dataset.blipFile === filename) image.setAttribute(attribute, entry.objectUrl);
  }
  image.dataset.blipState = entry.objectUrl ? (entry.retryAt ? 'stale' : 'cached') : 'unavailable';
}

export async function blipTexture(sprite, ready) {
  const filename = blipFiles[sprite] || blipFiles[1];
  const entry = await read(source + filename);
  const publish = async () => {
    if (nativeImages.get(filename)?.url !== entry.objectUrl) {
      const image = new Image();
      image.src = entry.objectUrl;
      const result = (async () => {
        await image.decode();
        const canvas = document.createElement('canvas');
        canvas.width = canvas.height = 32;
        const scale = Math.min(32 / image.naturalWidth, 32 / image.naturalHeight);
        const width = image.naturalWidth * scale, height = image.naturalHeight * scale;
        canvas.getContext('2d').drawImage(image, (32 - width) / 2, (32 - height) / 2, width, height);
        return canvas.toDataURL('image/png');
      })();
      nativeImages.set(filename, { url: entry.objectUrl, result });
    }
    ready(await nativeImages.get(filename).result);
  };
  const previous = entry.objectUrl;
  if (previous) await publish();
  if (!previous || Date.now() < entry.at || Date.now() - entry.at >= freshness) {
    await refresh(entry);
    if (entry.objectUrl && entry.objectUrl !== previous) await publish();
  }
}
