// A film on the TV's own layer. In the page tests the remote also owns the clock.
export function television(measuring, account) {
  if (!measuring) {
    let now = 0, serial = 0;
    const epoch = Date.now();
    const timers = new Map();
    Date.now = () => epoch + now;
    performance.now = () => now;
    window.setTimeout = (fn, delay = 0, ...args) => {
      timers.set(++serial, { fire: () => fn(...args), at: now + delay });
      return serial;
    };
    window.setInterval = (fn, delay) => {
      const id = setTimeout(fn, delay);
      timers.get(id).period = delay;
      return id;
    };
    window.clearTimeout = window.clearInterval = id => timers.delete(id);
    window.advance = end => {
      let next;
      for (const [id, timer] of timers) {
        if (timer.at <= end && (!next || timer.at < next.timer.at)) next = { id, timer };
      }
      if (!next) { now = end; return false; }
      const { id, timer } = next;
      now = timer.at;
      if (timer.period) timer.at += timer.period;
      else timers.delete(id);
      timer.fire();
      return true;
    };
    localStorage.setItem(account + '/resume_step_back', '3');
    localStorage.setItem(account + '/subtitle_height', '100');
    localStorage.setItem(account + '/subtitle_size', '125');
    localStorage.setItem(account + '/subtitle_color', 'yellow');
  }
  window.visible = value => {
    Object.defineProperty(document, 'hidden', { configurable: true, value: !value });
    document.dispatchEvent(new Event('visibilitychange'));
  };
  let listener, timer;
  const tv = window.tv = {
    opens: [], closes: 0, times: [], invalid: [], frames: [], audio: 1, time: 0, offset: 0, state: 'none',
    open(url) {
      if (this.state !== 'none') { this.invalid.push('open'); throw Error('Still busy'); }
      this.opens.push(url);
      this.audio = 1;
      this.time = 0;
      this.state = 'open';
    },
    setListener(next) { listener = next; },
    setSilentSubtitle() {},
    setDisplayRect(...frame) { this.frames.push(frame); },
    setDisplayMethod(mode) { this.mode = mode; },
    prepareAsync(done) { this.state = 'ready'; done(); },
    play() {
      this.check('play');
      this.state = 'playing';
      if (measuring) timer = setInterval(() => {
        if (!this.reply) this.move(this.time + 125);
      }, 125);
    },
    pause() { this.check('pause'); clearInterval(timer); this.state = 'paused'; },
    stop() { this.check('stop'); clearInterval(timer); this.state = 'idle'; },
    close() { this.check('close'); this.closes++; this.state = 'none'; },
    check(name) {
      if (this.reply) {
        if (name !== 'stop' && name !== 'close') this.invalid.push(name);
        throw Error('Busy');
      }
    },
    move(ms) { this.time = ms; listener.oncurrentplaytime(ms); },
    end() { listener.onstreamcompleted(); },
    getCurrentTime() { this.check('time'); return this.time; },
    getDuration() { return 7200000; },
    seekTo(ms, done) {
      this.check('seek');
      this.times.push(ms);
      this.reply = () => { this.reply = null; this.time = ms + this.offset; done(); };
      if (!this.hold) this.reply();
    },
    getTotalTrackInfo() {
      return [
        {type: 'VIDEO', index: 0, extra_info: '{"Width":"1440","Height":"1080"}'},
        {type: 'AUDIO', index: 1, extra_info: '{"language":"en","fourCC":"AACL","channels":"2"}'},
        {type: 'AUDIO', index: 2, extra_info: '{"language":"fr","fourCC":"AC-3","channels":"6"}'},
      ];
    },
    getCurrentStreamInfo() { return this.getTotalTrackInfo().filter(t => t.type === 'VIDEO' || t.index === this.audio); },
    setSelectTrack(kind, index) { if (kind === 'AUDIO') this.audio = index; },
  };
  window.webapis = { avplay: tv };
}

export function watchLibrary(recorded) {
  Object.assign(recorded.display.CustomPrefs, { skipForwardLength: '7000', skipBackLength: '5000' });
  for (const item of recorded.items.filter(i => i.Type === 'Movie' || i.Type === 'Episode')) {
    const source = item.Source;
    if (!source) continue;
    source.HasSegments = true;
    const last = item.Name === 'Llamigos';
    item.RunTimeTicks = source.RunTimeTicks = item.Type === 'Episode' ? 480000000 : 72000000000;
    // Spread the sample sheet across all ten jumps in the longer film.
    if (item.Name === 'Spring') {
      for (const sizes of Object.values(item.Trickplay)) {
        for (const size of Object.values(sizes)) size.Interval = 5000;
      }
    }
    source.MediaStreams[0].Width = 1440;
    source.MediaStreams[0].Height = 1080;
    source.MediaStreams[0].AspectRatio = '4:3';
    source.MediaStreams.push({ Type: 'Audio', Codec: 'ac3', Index: last ? 22 : 2, Language: 'fra', DisplayTitle: 'French' });
    for (let i = 0; i < 13; i++) {
      const picture = i === 12;
      source.MediaStreams.push({
        Type: 'Subtitle', Index: (last ? 30 : 3) + i, Title: 'Dialogue ' + (i + 1),
        DisplayTitle: 'Dialogue ' + (i + 1), IsExternal: true, Language: 'eng',
        IsTextSubtitleStream: !picture, SupportsExternalStream: true, Codec: picture ? 'pgssub' : i === 0 ? 'ass' : 'srt',
      });
    }
  }
}

export function watchAnswers(requests) {
  return ({ path, body, send, json, server }) => {
    if (path === '/System/Info/Public') {
      const film = [...server.library.items.values()].find(item => item.Name === 'Spring');
      server.library.change(film, server.people[0], { PlaybackPositionTicks: 180000000 });
    }
    if (path.endsWith('/PlaybackInfo')) {
      const item = server.library.items.get(path.split('/')[2]);
      requests.push(body);
      const direct = body.EnableDirectPlay && body.SubtitleStreamIndex !== 15;
      json({ MediaSources: [{ ...item.Source, SupportsDirectPlay: direct, TranscodingUrl: '/Videos/film/master.m3u8' }], PlaySessionId: 'watch' });
    } else if (path.includes('/Subtitles/')) {
      json({ TrackEvents: [
        { StartPositionTicks: 0, EndPositionTicks: 300000000, Text: '{\\an8}Above\\N{\\i1}the hills' },
        { StartPositionTicks: 0, EndPositionTicks: 300000000, Text: '<b>In the valley</b>' },
        { StartPositionTicks: 300000000, EndPositionTicks: 72000000000, Text: 'Across\nthe river' },
      ] });
    } else if (path.startsWith('/MediaSegments/')) {
      json({ Items: [{ Type: 'Intro', StartTicks: 900000000, EndTicks: 1100000000 }] });
    } else if (path.endsWith('.m3u8')) {
      send(200, '#EXTM3U\n#EXT-X-TARGETDURATION:10\n#EXTINF:10,\n0.ts\n#EXT-X-ENDLIST\n', 'application/vnd.apple.mpegurl');
    } else return false;
    return true;
  };
}
