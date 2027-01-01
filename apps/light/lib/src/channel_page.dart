part of 'pages.dart';

extension ChannelPages on App {
  /// A channel and what comes up on it: openChannel in the client.
  void channelPage(
    Session session,
    String id,
    Action back, {
    _OnTv? over,
    int at = 0,
    int action = 0,
    bool isOnList = false,
  }) {
    Future<BaseItemDto> find() => session.liveTv.getChannel(id);
    void show(BaseItemDto channel) =>
        _ChannelPage(this, session, channel, back, over: over, at: at, action: action, isOnList: isOnList);

    if (over == null) return unawaited(load(find, show, back));
    unawaited(_hold(over.page, find).then((channel) => channel == null ? null : show(channel)));
  }
}

class _ChannelPage {
  _ChannelPage(
    this.app,
    this.session,
    this.channel,
    this.back, {
    required this.over,
    required this.at,
    required this.action,
    required this.isOnList,
  }) {
    avatar(add(page.root, 'corner'), session, session.account);
    final info = add(page.root, 'split-info');
    final logo = add(info, 'channel-picture type-small');
    if (channel.channelLogo case final art?) {
      picture(logo, art, session, pixels(size('channelWide')), pixels(size('channelHigh')));
    } else {
      logo.textContent = channel.name ?? '';
    }
    if (channel.channelNumber case final number?) add(info, 'label type-small', number);
    add(info, 'name type-title', channel.name);
    _panel = add(info, 'entry-actions');
    _note = add(page.root, 'beside');
    waiting(_note);
    _stops = [
      _items.revision.listen((_) => _fill()),
      session.liveTv.revision.listen((_) {
        _items.refresh();
        unawaited(_items.visit(_list?.index ?? at));
      }),
      session.library.revision.listen((_) {
        channel = session.library.change.applyTo(channel);
        _drawActions();
      }),
    ];
    final leave = page.leave;
    page
      ..press = _press
      ..hold = _hold
      ..onChannel = ((by) => isOnList ? _list?.jump(by) : null)
      ..leave = () {
        _close();
        leave();
      };
    _drawActions();
    unawaited(_items.visit(at));
  }

  final App app;
  final Session session;
  final Action back;
  final _OnTv? over;
  BaseItemDto channel;

  /// Where the highlight is among the programmes, and among the buttons beside them.
  final int at;
  int action;
  bool isOnList;

  late final Page page = over == null
      ? app.open('channel-page', back)
      : _overlay(over!.page, 'channel-page covering', onClose: _close);
  late final _onTv = _OnTv(page, session, _resume, onChange: () {}, live: over?.live);
  late final _items = session.liveTv.listComing(channel.id!);
  late final web.HTMLElement _panel, _note;
  late final List<Action> _stops;
  late List<_Option> _actions;
  late List<web.HTMLElement> _buttons;
  _Schedule? _list;

  void _resume() =>
      app.channelPage(session, channel.id!, back, at: _list?.index ?? at, action: action, isOnList: isOnList);

  void _close() {
    for (final stop in _stops) {
      stop();
    }
  }

  void _drawActions() {
    _actions = _onTv.ofOwnChannelPage(channel);
    _panel.textContent = '';
    _buttons = [for (final _ in _actions) add(_panel, 'button')];
    for (final (index, option) in _actions.indexed) {
      add(_buttons[index], 'glyph ${option.icon}');
      _buttons[index].appendChild(web.Text(option.name));
    }
    _light();
  }

  void _light() => isOnList ? _list?.draw() : page.select(_buttons[action]);

  /// Whatever is over the page keeps it as it is.
  void _fill() {
    if (app.current != page) {
      page.whenBrowsing = _fill;
      return;
    }

    page.whenBrowsing = null;
    _note.textContent = '';
    if ((_items.total ?? 0) > 0) {
      _list ??= _Schedule(page, session, items: _items, channel: channel, index: at);
      _list!.draw(select: false, reload: true);
      return _light();
    }

    isOnList = false;
    if (_items.total != null) {
      add(_note, 'type-heading', t('channel_no_guide'));
    } else {
      final failure = _items.failure;
      failure == null ? waiting(_note) : _sign(_note, failure);
    }
    _light();
  }

  void _open(_Schedule list) {
    final show = list._at(list.index);
    if (over == null || show == null) return list.open(_resume);
    final ways = _onTv.watching(show);
    if (ways.isEmpty) return _onTv.openDetails(show);
    if (ways.length == 1) return ways.single.choose();
    _ask(page, show.name, detail: t('recording_running'), answers: [for (final way in ways) (way.name, way.choose)]);
  }

  void _hold() {
    final list = _list;
    if (!isOnList || list == null) return;
    final show = list._at(list.index);
    show == null ? list.hold(_resume) : _onTv.openShow(show);
  }

  void _press(Key key) {
    final list = _list;
    if (key == Key.back) return page.back();
    if (isOnList && list != null) {
      if (key == Key.ok) return _open(list);
      if (key != Key.left) return list.press(key, _resume);
      isOnList = false;
    } else if (key == Key.ok) {
      return _actions[action].choose();
    } else if (key == Key.right) {
      if (_items.failure != null && _items.total == null) return unawaited(_items.retry(0));
      isOnList = list != null;
    } else {
      final by = switch (key) {
        Key.up => -1,
        Key.down => 1,
        _ => 0,
      };
      action = (action + by).clamp(0, _actions.length - 1);
    }
    _light();
  }
}
