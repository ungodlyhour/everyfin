// Stand in for the TV and intercept every request, including the trial report.
const result = {files: [], steps: [], errors: [], frames: [], registrations: [], exited: false};
window.onerror = message => result.errors.push(message);
window.tested = status => result.status = status;
const check = ok => {
  if (!ok) throw Error('Unexpected call ' + JSON.stringify(result));
};
document.addEventListener('unavailable', () => {
  tizen.systeminfo = null;
  webapis.productinfo.isUdPanelSupported = () => { throw Error('Unavailable'); };
  webapis.avinfo = null;
});
const media = {};
Object.defineProperty(navigator, 'mediaSession', {value: {
  setActionHandler(action, handler) { media[action] = handler; }
}});
window.tizen = {
  application: {getCurrentApplication: () => ({exit() { result.exited = true; }})},
  systeminfo: {getCapability(name) {
    check(name === 'http://tizen.org/feature/platform.version');
    return '5.5';
  }},
  tvinputdevice: {
    getSupportedKeys: () => [
      {name: 'MediaPlayPause', code: 10252}, {name: '2', code: 50}, {name: 'VolumeUp', code: 447}
    ],
    registerKeyBatch(names) {
      if (window.single) throw Error('Older TV');
      result.registrations.push(names);
    },
    registerKey(name) { result.registrations.push([name]); }
  },
  filesystem: {resolve(path, success) {
    check(path === 'wgt-package/motion.mp4');
    success({toURI: () => 'file:///motion.mp4'});
  }}
};
function pressKeys() {
  function key(code, repeat) {
    const event = new KeyboardEvent('keydown', {repeat: !!repeat});
    Object.defineProperty(event, 'keyCode', {value: code});
    dispatchEvent(event);
  }
  key(10252);
  media.pause({});
  key(50);
  key(50, true);
  key(50);
}
for (const action of ['hide', 'show']) {
  document.addEventListener(action, () => {
    Object.defineProperty(document, 'hidden', {configurable: true, value: action === 'hide'});
    document.dispatchEvent(new Event('visibilitychange'));
  });
}
window.fetch = async (url, options) => {
  if (options.method === 'POST') {
    check(url === 'https://test.invalid/result' && options.headers.get('Content-Type') === 'application/json');
    result.report = JSON.parse(options.body);
    return new Response('ok');
  }
  check(url === 'https://test.invalid/live.m3u8');
  return options.headers.get('Range') === 'bytes=18-' ? new Response('rest', {status: 206}) : new Response('all');
};
let state = 'NONE', listener, position, busy, timer, old;
// The test advances to the next timer only after the browser has drained its microtasks.
let elapsed = 0, serial = 0;
const timers = new Map();
performance.now = Date.now = () => elapsed;
window.setTimeout = (fire, delay = 0) => {
  timers.set(++serial, {fire, due: elapsed + delay});
  return serial;
};
window.setInterval = (fire, delay) => {
  const id = setTimeout(fire, delay);
  timers.get(id).period = delay;
  return id;
};
window.clearInterval = window.clearTimeout = id => timers.delete(id);
function advance(until) {
  const next = Array.from(timers).sort((a, b) => a[1].due - b[1].due)[0];
  if (!next || next[1].due > until) return false;
  const [id, timer] = next;
  elapsed = timer.due;
  if (timer.period) timer.due += timer.period;
  else timers.delete(id);
  timer.fire();
  return true;
}
const clock = () => position;
function sayWords() { listener.onsubtitlechange('2000', 'Words', '0', []); }
const streams = [
  {type: 'VIDEO', index: 0, extra_info: '{"Width":"1280","Height":"720"}'},
  {type: 'AUDIO', index: 2, extra_info: '{"fourCC":"AACL"}'},
  {type: 'AUDIO', index: 5, extra_info: '{"fourCC":"AC-3"}'},
  {type: 'TEXT', index: 8, extra_info: '{"fourCC":"SRT","track_lang":"en"}'}
];
window.webapis = {
  productinfo: {isUdPanelSupported: () => true},
  avinfo: {isHdrTvSupport: () => false},
  avplay: {
    open(url) {
      check(state === 'NONE' && document.querySelectorAll('object[type="application/avplayer"]').length === 1);
      if (url.endsWith('/error')) throw {name: 'InvalidValuesError', message: url};
      state = 'IDLE';
      result.files.push(url);
      position = 0;
    },
    setListener(value) { check(state === 'IDLE'); listener = value; },
    setDisplayRect(...rect) { check(!busy); result.frames.push(rect); },
    setDisplayMethod(method) { check(method === 'PLAYER_DISPLAY_MODE_AUTO_ASPECT_RATIO'); },
    setSilentSubtitle(on) { check(on && state === 'IDLE'); },
    getCurrentTime() { check(!busy); return clock(); },
    getDuration() { check(!busy); return 18000; },
    getStreamingProperty(name) { check(!busy && name === 'GET_LIVE_DURATION'); return '0|15000'; },
    getCurrentStreamInfo() { check(!busy); return streams.slice(0, 2); },
    getTotalTrackInfo() { check(!busy && state === 'PLAYING'); return streams; },
    setSelectTrack(type, index) { check(!busy && state === 'PLAYING'); result.steps.push(type + index); },
    prepareAsync(ready, fail) {
      check(state === 'IDLE');
      listener.onbufferingstart();
      listener.onbufferingprogress(10);
      if (old) old.onerror('LateError');
      if (window.failures && result.files[result.files.length - 1].endsWith('/a.mp4')) return fail({name: 'NetworkError', message: result.files[1]});
      setTimeout(() => {
        listener.onbufferingcomplete();
        state = 'READY';
        ready();
      }, 10);
    },
    play() {
      check(!busy && (state === 'READY' || state === 'PAUSED'));
      state = 'PLAYING';
      result.steps.push('play');
      if (window.failures && result.files.length === 3) return;
      timer = setInterval(() => { position += 125; listener.oncurrentplaytime(clock()); }, 125);
    },
    seekTo(ms, done) {
      check(!busy && ['PLAYING', 'PAUSED', 'READY'].includes(state));
      busy = true;
      result.steps.push(ms);
      setTimeout(() => {
        busy = false;
        position = ms;
        done();
      }, 20);
    },
    pause() {
      check(!busy && state === 'PLAYING');
      result.steps.push('pause');
      position = clock();
      state = 'PAUSED';
      clearInterval(timer);
    },
    stop() { result.steps.push('stop'); clearInterval(timer); state = 'IDLE'; old = listener; },
    close() { check(state === 'IDLE'); result.steps.push('close'); state = 'NONE'; }
  }
};
