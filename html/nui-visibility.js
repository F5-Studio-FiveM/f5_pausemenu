const runtime = typeof GetParentResourceName === 'function';
const owner = runtime ? window.frameElement : null;
let isolation;

owner?.querySelector('style[data-f5-pausemenu-isolation]')?.remove();

export function hideOtherNui(hidden) {
  if (!hidden) {
    isolation?.remove();
    isolation = null;
    return;
  }
  if (!owner) {
    if (runtime && window.parent !== window) console.error('[f5_pausemenu] This NUI host does not allow access to resource frames; other interfaces could not be hidden.');
    return;
  }
  if (isolation?.isConnected) return;
  isolation = owner.ownerDocument.createElement('style');
  isolation.dataset.f5PausemenuIsolation = '';
  isolation.textContent = `iframe:not([name="${CSS.escape(owner.name)}"]){opacity:0!important;visibility:hidden!important;pointer-events:none!important}`;
  owner.append(isolation);
}

window.addEventListener('pagehide', () => hideOtherNui(false));
