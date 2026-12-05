const startupHost = window.webkit.messageHandlers.startup;
if (window.__DSH_STARTUP__) {
  window.__DSH_STARTUP__.soundVolume *= window.startupHostVolume;
}

window.addEventListener('dsh-startup:done', () => startupHost.postMessage('done'), { once: true });
window.addEventListener('error', (event) => {
  if (!(event.target instanceof HTMLMediaElement)) startupHost.postMessage('failed');
}, true);
window.addEventListener('unhandledrejection', () => startupHost.postMessage('failed'));
document.addEventListener('DOMContentLoaded', () => {
  const root = document.getElementById('dsh-startup-root');
  if (!window.__DSH_STARTUP__ || !window.__DSH_STARTUP_API__ || !root || root.classList.contains('dsu-boot')) {
    startupHost.postMessage('failed');
    return;
  }
  const reveal = new MutationObserver(() => {
    if (root.classList.contains('dsu-handoff')) {
      reveal.disconnect();
      startupHost.postMessage('reveal');
    }
  });
  reveal.observe(root, { attributeFilter: ['class'] });
  startupHost.postMessage('ready');
}, { once: true });
