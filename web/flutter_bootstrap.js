{{flutter_js}}
{{flutter_build_config}}

// Motore grafico e font di riserva (emoji comprese) sono inclusi nell'app,
// così funziona senza rete e senza contattare altri siti.
_flutter.loader.load({
  config: {
    canvasKitBaseUrl: new URL('canvaskit/', document.baseURI).href,
    canvasKitVariant: 'full',
    fontFallbackBaseUrl: new URL('fallback-fonts/', document.baseURI).href,
  },
});
