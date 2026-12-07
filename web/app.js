// Parti della pagina che Flutter non gestisce: margini della tacca, video
// dentro la pagina, scanner locale, uso offline e aggiornamenti.
(() => {
  'use strict';

  // ---- Margini dell'iPhone ------------------------------------------------
  // Flutter sostituisce il meta viewport con uno privo di viewport-fit=cover.
  const coverScreen = () => {
    for (const meta of document.head.querySelectorAll('meta[name="viewport"]')) {
      if (!meta.content.includes('viewport-fit')) meta.content += ', viewport-fit=cover';
    }
  };
  new MutationObserver(coverScreen).observe(document.head, { childList: true });

  const safeArea = () => {
    const style = getComputedStyle(document.getElementById('safe-area'));
    const value = (side) => parseFloat(style.getPropertyValue(`padding-${side}`)) || 0;
    // Con la tastiera aperta la barra inferiore è coperta.
    const visible = window.visualViewport ? window.visualViewport.height : window.innerHeight;
    const keyboard = document.documentElement.clientHeight - visible > 120;
    return [value('left'), value('top'), value('right'), keyboard ? 0 : value('bottom')];
  };

  // ---- Scanner ------------------------------------------------------------
  // Senza "playsinline" l'iPhone apre la fotocamera nel lettore a schermo intero.
  const play = HTMLMediaElement.prototype.play;
  HTMLMediaElement.prototype.play = function () {
    if (this instanceof HTMLVideoElement) {
      this.setAttribute('playsinline', '');
      this.muted = true;
      this.autoplay = true;
    }
    return play.call(this);
  };

  if (window.ZXingWASM) {
    const wasm = new URL('vendor/zxing/zxing_reader.wasm', document.baseURI).href;
    ZXingWASM.prepareZXingModule({
      overrides: { locateFile: (path, prefix) => (path.endsWith('.wasm') ? wasm : prefix + path) },
    });
  }

  // ---- Avvio --------------------------------------------------------------
  window.addEventListener('flutter-first-frame', () => document.getElementById('splash')?.remove());

  // ---- Uso offline e aggiornamenti ------------------------------------------
  const page = {
    offlineReady: false,
    updateReady: false,
    safeArea,
    applyUpdate: () => registration?.waiting?.postMessage('activate'),
  };
  window.sealedPage = page;
  const changed = (values) => {
    Object.assign(page, values);
    window.dispatchEvent(new Event('sealed-status'));
  };

  let registration;
  const start = async () => {
    const workers = navigator.serviceWorker;
    const hadController = Boolean(workers.controller);
    let reloading = false;
    workers.addEventListener('controllerchange', () => {
      // Alla prima installazione la pagina è già quella giusta.
      if (!hadController || reloading) return;
      reloading = true;
      location.reload();
    });

    registration = await workers.register('sw.js', { updateViaCache: 'none' });
    // Versione scaricata durante l'uso precedente: si applica subito all'apertura.
    if (registration.waiting && hadController) registration.waiting.postMessage('activate');

    const watch = (worker) =>
      worker?.addEventListener('statechange', () => {
        // Alla prima installazione non c'è una versione precedente da sostituire.
        if (registration.waiting === worker && registration.active) changed({ updateReady: true });
      });
    watch(registration.installing);
    registration.addEventListener('updatefound', () => watch(registration.installing));
    document.addEventListener('visibilitychange', () => {
      if (document.visibilityState === 'visible') registration.update().catch(() => {});
    });
    await workers.ready;
    changed({ offlineReady: true });
  };
  if ('serviceWorker' in navigator) {
    start().catch((error) => console.info('Sealed: offline use not available.', error));
  }
})();
