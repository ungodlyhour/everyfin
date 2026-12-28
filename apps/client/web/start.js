// Starts the app in its page. tool/pack_web.py puts Flutter's own loader before this, and what it has packed as `everyfinFiles`.
(() => {
  'use strict';
  const files = self.everyfinFiles;
  // The page may not be there yet, but it knows then that this is.
  document.documentElement.className = 'begun';
  const isMac = /Mac|iPhone|iPad/.test(navigator.platform);

  // What belongs to the browser stays with it, so the app never hears of these: the size of the page, going back and forward,
  // the whole screen with the browser's own key, and the end of the browser. A key that a script presses was never the browser's.
  const zooms = new Set(['Equal', 'Minus', 'Digit0', 'NumpadAdd', 'NumpadSubtract', 'Numpad0']);
  const isOfBrowser = ({ key, code, ctrlKey, metaKey, altKey, isTrusted }) => {
    if (!isTrusted) return false;
    if (key === 'F11' || key === 'BrowserBack' || key === 'BrowserForward') return true;
    if (altKey) return !isMac && !ctrlKey && !metaKey && (key === 'ArrowLeft' || key === 'ArrowRight');
    if (!ctrlKey && !metaKey) return false;
    return zooms.has(code) || '+-=_0'.includes(key) || key.toLowerCase() === 'q' || (metaKey && '[]'.includes(key));
  };
  // A browser may hand on a key for what plays to its own controls and to the page. Whoever hears of it first has it, and
  // `browser_controls.dart` asks here as well, by the names that those controls have. One and the same key pauses and plays.
  const presses = {
    MediaPlayPause: 'play',
    MediaPlay: 'play',
    MediaPause: 'play',
    pause: 'play',
    MediaStop: 'stop',
    MediaTrackNext: 'nexttrack',
    MediaTrackPrevious: 'previoustrack',
    MediaFastForward: 'seekforward',
    MediaRewind: 'seekbackward',
  };
  const heard = {};
  self.everyfinIsFirst = (name, way) => {
    const press = presses[name] ?? name;
    const last = heard[press];
    if (last && last.way !== way && performance.now() - last.at < 500) return false;
    heard[press] = { way, at: performance.now() };
    return true;
  };
  const isHeardTwice = ({ key }) => key.startsWith('Media') && !self.everyfinIsFirst(key, 'key');
  const taken = new Set();
  let hasControl = false;
  addEventListener('keydown', (event) => {
    hasControl = event.ctrlKey;
    if (isOfBrowser(event) || isHeardTwice(event)) {
      taken.add(event.code);
      event.stopImmediatePropagation();
    } else {
      taken.delete(event.code);
    }
  }, true);
  addEventListener('keyup', (event) => {
    hasControl = event.ctrlKey;
    if (taken.delete(event.code)) event.stopImmediatePropagation();
  }, true);

  // So does the wheel with that key. Two fingers on a trackpad say the same without it, and are for the photos in the app.
  addEventListener('wheel', (event) => {
    if (event.ctrlKey && hasControl) event.stopImmediatePropagation();
  }, true);

  // The two buttons at the side of a mouse go back and forward in the browser, and the app hears of that from there.
  const sides = 8 | 16;
  for (const type of ['pointerdown', 'pointermove', 'pointerup', 'mousedown', 'mouseup']) {
    addEventListener(type, (event) => {
      if (event.button > 2 || event.buttons & sides) event.stopImmediatePropagation();
    }, true);
  }

  // The app has menus of its own, but for texts that somebody types: a browser's can paste, and check the spelling.
  addEventListener('contextmenu', (event) => {
    if (!event.target.closest?.('input, textarea, flt-platform-view')) event.preventDefault();
  }, true);

  const start = document.getElementById.bind(document, 'start');
  const fail = (reason) => {
    const page = start();
    if (!page || page.className) return;
    page.className = 'failed';
    page.setAttribute('role', 'alert');
    const line = document.createElement('p');
    line.textContent = `Everyfin could not start. ${reason}`;
    const again = document.createElement('button');
    again.textContent = 'Try again';
    again.onclick = () => location.reload();
    page.append(line, again);
  };

  // As soon as anything is drawn the app takes this page away itself. Should it fail to, what it has to say is below.
  addEventListener('flutter-first-frame', () => setTimeout(() => start()?.remove(), 30000));

  // Firefox could run WebAssembly as well, but Flutter draws beside the page there and hands each picture over, which takes
  // Firefox 18 ms on a large screen. With JavaScript it draws onto the page itself.
  const isChromium = navigator.vendor === 'Google Inc.' || navigator.userAgent.includes('Edg/');
  // With ?js in its address the page takes the other one, should this one ever give trouble.
  const hasWasm = isChromium && !new URLSearchParams(location.search).has('js');
  // Chromium has these two, and then the engine is smaller by them.
  const isLean = isChromium && 'ImageDecoder' in self && 'v8BreakIterator' in Intl && 'Segmenter' in Intl;

  // Flutter asks for one after the other. On a slow line it is much faster to have all of it come at once.
  const fetchSoon = (href, rel, as) => {
    const link = document.createElement('link');
    Object.assign(link, { rel, href, crossOrigin: 'anonymous' });
    if (as) link.as = as;
    document.head.append(link);
  };
  const { engine, content, letters, wasm, support, script } = files;
  if (hasWasm) {
    const name = `${engine}skwasm${isLean ? '' : '_heavy'}`;
    fetchSoon(`${name}.js`, 'modulepreload');
    fetchSoon(support, 'modulepreload');
    fetchSoon(`${name}.wasm`, 'preload', 'fetch');
    fetchSoon(wasm, 'preload', 'fetch');
  } else {
    const name = `${engine}${isLean ? 'chromium/' : ''}canvaskit`;
    fetchSoon(`${name}.js`, 'modulepreload');
    fetchSoon(`${name}.wasm`, 'preload', 'fetch');
  }

  const builds = [
    { compileTarget: 'dart2wasm', renderer: 'skwasm', mainWasmPath: wasm, jsSupportRuntimePath: support },
    { compileTarget: 'dart2js', renderer: 'canvaskit', mainJsPath: script },
  ];
  const config = {
    assetBase: content,
    canvasKitBaseUrl: engine,
    fontFallbackBaseUrl: letters,
    wasmAllowList: { blink: true, gecko: false, webkit: false },
    suppressMultithreadingWarning: true,
  };
  const load = (builds) =>
    new Promise((done, failed) => {
      _flutter.buildConfig = { engineRevision: files.revision, builds };
      _flutter.loader
        .load({
          config,
          onEntrypointLoaded: (initializer) =>
            initializer
              .initializeEngine(config)
              .then((app) => app.runApp())
              .then(done, failed),
        })
        .catch(failed);
      // A script that does not come says so nowhere else.
      addEventListener('error', ({ target }) => target?.src && failed(new Error(`${target.src} did not come`)), true);
    });
  (hasWasm ? load(builds).catch(() => load(builds.slice(1))) : load(builds.slice(1))).catch((error) => fail(error?.message ?? error));
})();
