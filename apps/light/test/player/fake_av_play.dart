import 'package:light/src/player/av_play.dart';

enum State { none, idle, ready, playing, paused }

/// Captured callbacks outlive stop and close, including when another film owns the decoder.
typedef Answer = ({void Function() done, void Function(String) fail});

class FakeAvPlay implements AvPlay {
  State state = State.none;
  int _open = 0;
  AvListener? listener;
  Answer? pending;
  bool hold = false;
  bool refuseTrack = false;
  bool refuseOpen = false;
  bool refuseStop = false;
  bool unsupportedText = false;
  bool unknownTracks = false;
  int? landing;
  int time = 0;
  int length = 180000;
  String window = '';
  final calls = <String>[];
  final invalid = <String>[];
  final rectangles = <AvRect>[];
  final modes = <String>[];
  final selections = <(String, int)>[];
  final urls = <String>[];
  final seeks = <int>[];
  int audio = 6;
  final tracks = [
    AvTrack('VIDEO', 0, '{"Width":"720","Height":"576"}'),
    AvTrack('AUDIO', 6, '{"language":"en","fourCC":"AACL","sample_rate":"48000","channels":"2"}'),
    AvTrack('TEXT', 7, 'unreadable'),
    AvTrack('AUDIO', 12, '{"language":"fr","fourCC":"AC-3","channels":"6"}'),
    AvTrack('TEXT', 23, '{"fourCC":"SRT","track_lang":"en"}'),
    AvTrack('TEXT', 31, '{"fourCC":"WVTT","track_lang":"fr"}'),
  ];

  static const _openStates = {State.idle, ..._readyStates};
  static const _readyStates = {State.ready, State.playing, State.paused};
  static const _started = {State.playing, State.paused};

  void _check(String call, Set<State> allowed) {
    if (pending != null || !allowed.contains(state)) {
      invalid.add('$call in $state');
      throw StateError(invalid.last);
    }
    calls.add(call);
  }

  @override
  void open(String address) {
    _check('open', {State.none});
    _open++;
    urls.add(address);
    state = State.idle;
    time = 0;
    audio = 6;
    if (refuseOpen) throw 'PLAYER_ERROR_INVALID_URI';
  }

  @override
  void setListener(AvListener value) {
    _check('listen', {State.idle});
    listener = value;
  }

  @override
  void setSilentSubtitle(bool silent) {
    _check('silent $silent', {State.idle, ..._started});
    if (unsupportedText) throw 'NotSupportedError';
  }

  @override
  void setDisplayRect(AvRect rect) {
    _check('rect', _openStates);
    rectangles.add(rect);
  }

  @override
  void setDisplayMethod(String mode) {
    _check('mode', _openStates);
    modes.add(mode);
  }

  void _wait(void Function() change, void Function() done, void Function(String) fail) {
    final film = _open;
    late final Answer answer;
    pending = answer = (
      done: () {
        if (_open == film && pending == answer) {
          pending = null;
          change();
        }
        done();
      },
      fail: (name) {
        if (_open == film && pending == answer) pending = null;
        fail(name);
      },
    );
    if (!hold) answer.done();
  }

  @override
  void prepareAsync(void Function() ready, void Function(String) failed) {
    _check('prepare', {State.idle});
    _wait(() => state = State.ready, ready, failed);
  }

  @override
  void seekTo(int ms, void Function() there, void Function(String) failed) {
    _check('seek', _openStates);
    seeks.add(ms);
    _wait(() => time = landing ?? ms, there, failed);
  }

  @override
  void play() {
    _check('play', _readyStates);
    state = State.playing;
  }

  @override
  void pause() {
    _check('pause', {State.playing});
    state = State.paused;
  }

  @override
  void stop() {
    calls.add('stop');
    pending = null;
    if (refuseStop) throw 'UnknownError';
    state = State.idle;
  }

  @override
  void close() {
    calls.add('close');
    pending = null;
    state = State.none;
  }

  void move(int ms) {
    time = ms;
    listener!.time(ms);
  }

  @override
  int getDuration() {
    _check('length', _readyStates);
    return length;
  }

  @override
  int getCurrentTime() {
    _check('time', _readyStates);
    return time;
  }

  @override
  String getStreamingProperty(String name) {
    _check(name, _readyStates);
    return name == 'GET_LIVE_DURATION' ? window : '';
  }

  @override
  List<AvTrack> getTotalTrackInfo() {
    _check('tracks', _started);
    if (unknownTracks) throw 'NotSupportedError';
    return tracks;
  }

  @override
  List<AvTrack> getCurrentStreamInfo() {
    _check('streams', _readyStates);
    return tracks.where((t) => t.type == 'VIDEO' || t.index == audio).toList();
  }

  @override
  void setSelectTrack(String type, int index) {
    _check(type, type == 'TEXT' ? _started : {State.playing});
    if (refuseTrack || !tracks.any((t) => t.type == type && t.index == index)) throw 'NotSupportedError';
    selections.add((type, index));
    if (type == 'AUDIO') audio = index;
  }

  @override
  String errorName(Object error) => error.toString();
}
