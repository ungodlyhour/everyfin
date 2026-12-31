part of 'pages.dart';

enum _SeasonStep { request, in4k, cancel }

/// Asks which seasons someone wants, over [_page].
class _SeasonWindow {
  _SeasonWindow(this._page, this._ticks, this._onAnswer);

  void open() {
    add(_box, 'type-title', _ticks.question);
    _isAnswering = !_ticks.isEmpty;
    _over.press = _press;
    _draw();
  }

  final Page _page;
  final SeasonTicks _ticks;
  final void Function(SeasonAnswer) _onAnswer;
  late final Page _over = _overlay(_page, 'asking of-requests');
  late final web.HTMLElement _box = add(_over.root, 'season-window')..style.height = '${_height}px';
  late final web.HTMLElement _columns = add(_box, 'season-columns');
  late final web.HTMLElement _list = add(add(_columns, 'season-list'), 'choices');
  late final web.HTMLElement _side = add(_columns, 'season-side');

  /// Whether the highlight is on what to do, and not on a season.
  late bool _isAnswering;
  int _step = 0;

  List<_SeasonStep> get _steps => [
    if (!_ticks.isEmpty) _SeasonStep.request,
    if (_ticks.canAsk4k) _SeasonStep.in4k,
    _SeasonStep.cancel,
  ];

  int get _rowsHeight => _ticks.lineCount * size('seasonRow');

  /// No higher than its list, as long as the texts and all the answers there can be have their place beside it.
  int get _height {
    final steps = _ticks.canAsk4k ? _SeasonStep.values.length : _SeasonStep.values.length - 1;
    return [
      size('seasonsMost'),
      heightOf('canvas') - 2 * size('seasonsMargin'),
      max(size('seasonsLeast') + steps * size('seasonAnswer'), _rowsHeight + size('seasonsFrame')),
    ].reduce(min);
  }

  void _press(Key key) {
    switch (key) {
      case Key.back:
        return _over.back();
      case Key.ok:
        _isAnswering ? _take(_steps[_step]) : _ticks.toggle(_ticks.line);
      case Key.right when !_isAnswering:
        _isAnswering = true;
        _step = 0;
      case Key.left:
        _isAnswering = false;
      case Key.up || Key.down:
        final by = key == Key.up ? -1 : 1;
        if (_isAnswering) {
          _step = (_step + by).clamp(0, _steps.length - 1);
        } else {
          final next = _ticks.line + by;
          if (next < 0 || next >= _ticks.lineCount) return;
          _ticks.moveTo(next);
        }
      case Key.right:
        return;
    }
    if (_over.active) _draw();
  }

  void _take(_SeasonStep step) {
    switch (step) {
      case _SeasonStep.request:
        _over.back();
        _onAnswer(_ticks.answer);
      case _SeasonStep.cancel:
        _over.back();
      case _SeasonStep.in4k:
        _ticks.changeQuality();
        _step = _steps.indexOf(_SeasonStep.in4k);
    }
  }

  static String _tick({required bool isTicked}) => isTicked ? 'ticked' : 'unticked';

  void _draw() {
    _list.textContent = '';
    final rows = [for (var line = 0; line < _ticks.lineCount; line++) _row(line)];
    final room = (_list.parentElement! as web.HTMLElement).clientHeight;
    final top = _ticks.line * size('seasonRow') + size('seasonRow') ~/ 2 - room ~/ 2;
    _list.style.transform = 'translateY(-${top.clamp(0, max(0, _rowsHeight - room))}px)';

    _side.textContent = '';
    final words = add(_side, 'season-words');
    if (_ticks.isEmpty) {
      add(words, 'type-heading', _ticks.open.isEmpty ? t('request_error_no_seasons') : t('request_choose_one'));
    } else {
      add(words, 'type-heading', _ticks.seasonCount);
      add(words, 'type-body', _ticks.episodeCount);
    }
    if (_ticks.left case final left?) add(words, 'season-left type-body', left);
    if (_ticks.note case final note?) add(words, 'season-note type-body', note);
    final answers = [
      for (final step in _steps)
        _optionRow(
          _side,
          _option(
            switch (step) {
              _SeasonStep.request => t('request'),
              _SeasonStep.in4k => t('in_4k'),
              _SeasonStep.cancel => t('cancel'),
            },
            () => _take(step),
            icon: switch (step) {
              _SeasonStep.request => 'add',
              _SeasonStep.in4k => _tick(isTicked: _ticks.is4k),
              _SeasonStep.cancel => 'close',
            },
          ),
          style: 'button season-line',
        ),
    ];
    _over.select(_isAnswering ? answers[_step] : rows[_ticks.line]);
  }

  web.HTMLElement _row(int line) {
    final season = _ticks.seasonAt(line);
    void toggle() => _ticks.toggle(line);
    if (season == null) {
      return _optionRow(
        _list,
        _option(
          t('all_missing'),
          toggle,
          icon: _tick(isTicked: _ticks.isAllTicked),
          chosen: formatNumber(_ticks.missing.length),
        ),
        style: 'button season-line',
      );
    }

    final isKept = _ticks.isKept(season);
    final standing = _ticks.standingOf(season);
    final isOpen = _ticks.canTick(season);
    final sign = isOpen ? null : signFor(standing, isKept: isKept);
    return _optionRow(
      _list,
      _option(
        nameSeason(season),
        toggle,
        icon: isOpen
            ? _tick(isTicked: _ticks.isTicked(season))
            : sign == null
            ? ''
            : signIcon(sign),
        chosen: isOpen ? _ticks.describe(season) : describeSeason(standing, isKept: isKept),
      ),
      style: isOpen ? 'button season-line' : 'button season-line barred',
    );
  }
}
