const running = new Map();
const exiting = new Set();
const systemMotion = matchMedia('(prefers-reduced-motion: reduce)');
const ease = 'cubic-bezier(.16,1,.3,1)';
let reduced = false;

function cancel(node) {
  const entry = running.get(node);
  running.delete(node);
  entry?.animation.forEach('cancel');
  entry?.restore();
}

export function resetMotion(root = document) {
  for (const node of running.keys()) if (node === root || root.contains(node)) cancel(node);
  for (const node of exiting) if (node === root || root.contains(node)) {
    node.hidden = true;
    node.inert = false;
    exiting.delete(node);
  }
}

export function setReducedMotion(value) {
  reduced = value;
  if (reduced || systemMotion.matches) for (const { animation } of [...running.values()]) animation.complete();
}

systemMotion.addEventListener('change', () => setReducedMotion(reduced));

export function animate(node, frames, duration = 240, delay = 0, complete) {
  cancel(node);
  if (node.closest('[hidden]')) { complete?.(); return; }
  if (reduced || systemMotion.matches) {
    frames = frames.map(frame => ({ opacity: frame.opacity ?? 1 }));
    duration = Math.min(duration, 80);
    delay = 0;
  }
  const properties = Object.fromEntries(Object.keys(frames[0]).map(key => [key, frames.map(frame => frame[key])]));
  const styles = Object.fromEntries(Object.keys(properties).map(key => [key, node.style[key]]));
  const restore = () => Object.assign(node.style, styles);
  const animation = anime.waapi.animate(node, { ...properties, duration, delay, ease });
  running.set(node, { animation, restore });
  animation.then(() => {
    if (running.get(node)?.animation !== animation) return;
    running.delete(node);
    restore();
    complete?.();
  });
}

export function reveal(node, kind = 'panel', duration = 240, delay = 0) {
  const distance = 12;
  const frames = kind === 'curtain'
    ? [{ opacity: .6, clipPath: 'inset(0 0 8% 0 round 22px)', transform: 'scale(.975)' }, { opacity: 1, clipPath: 'inset(0 round 22px)', transform: 'scale(1)' }]
    : kind === 'panel'
      ? [{ opacity: .45, translate: `${distance}px 0` }, { opacity: 1, translate: '0 0' }]
      : kind === 'bar'
        ? [{ opacity: .45, translate: `0 ${distance}px` }, { opacity: 1, translate: '0 0' }]
        : [{ opacity: .5 }, { opacity: 1 }];
  animate(node, frames, duration, delay);
}

export function visible(node, show, kind = 'fade') {
  if (show === (!node.hidden && !node.inert)) return;
  if (show) {
    exiting.delete(node);
    node.hidden = false;
    node.inert = false;
    reveal(node, kind);
  } else {
    const opacity = getComputedStyle(node).opacity;
    node.inert = true;
    exiting.add(node);
    animate(node, [{ opacity }, { opacity: 0 }], 140, 0, () => { node.hidden = true; node.inert = false; exiting.delete(node); });
  }
}

function revealList(root) {
  [...root.children].slice(0, 12).forEach((node, index) => reveal(node, 'panel', 240, Math.min(index * 18, 90)));
}

export function screenMotion(id, opening = false) {
  const target = document.getElementById(id);
  for (const screen of document.querySelectorAll('.screen')) {
    screen.style.zIndex = screen === target ? '1' : '0';
    resetMotion(screen);
    screen.inert = false;
    visible(screen, screen === target);
  }
  target.hidden = false;
  target.inert = false;
  reveal(target, 'fade', opening ? 320 : 200);
  if (id === 'home') {
    reveal(target.querySelector('.home-actions'), 'curtain', opening ? 420 : 260);
    reveal(target.querySelector('.home-heading'), 'fade', 240);
    reveal(target.querySelector('.brand'), 'fade', 220);
    reveal(target.querySelector('.player-info'), 'bar', opening ? 340 : 260, opening ? 70 : 0);
    reveal(target.querySelector('.home-note'), 'fade', 280);
  } else if (id === 'map') {
    reveal(target.querySelector('.map-heading'), 'panel');
    reveal(target.querySelector('.map-panel'), 'panel', 300);
    reveal(target.querySelector('.map-controls'), 'panel', 240, 50);
    reveal(target.querySelector('.map-location'), 'fade', 300, 70);
  } else {
    reveal(target.querySelector('.page-heading'), 'fade', 200);
    reveal(target.querySelector('.page-heading h1'), 'curtain', 280);
    revealList(target.querySelector('.section-nav'));
    reveal(target.querySelector('.settings-content, .guide-content'), 'panel', 260, 35);
    const heading = target.querySelector('.content-heading');
    if (heading) reveal(heading, 'fade');
  }
  reveal(target.querySelector('.key-legend'), 'fade', 220);
}
