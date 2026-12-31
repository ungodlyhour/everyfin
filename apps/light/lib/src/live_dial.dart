part of 'pages.dart';

class _LiveDial {
  _LiveDial(this.page, this.session, {required this.isWatching, required this.tune, this.goTo, this.closed});

  final Page page;
  final Session session;

  /// Whether a number turns the channel on. Else the list goes to it.
  final bool Function() isWatching;
  final void Function(BaseItemDto channel) tune;
  final void Function(BaseItemDto channel)? goTo;
  final Action? closed;
  ChannelDial get dial => session.dial;
  web.HTMLElement? box;
  web.HTMLElement? previous;
  late web.HTMLElement text, choice;
  Action? cancel;
  bool get open => box != null;
  Remote? keys;
  final buttons = <web.HTMLElement>[];

  void _begin() {
    previous = page.focus;
    page.select(null);
    final root = box = add(page.root, 'live-dial');
    text = add(root, 'live-title', t('channel_number_type'));
    choice = add(root, 'live-match');
    cancel = dial.state.listen(_draw);
  }

  void pad() {
    _begin();
    keys = Remote([3, 3, 3, 3]);
    final grid = add(box!, 'live-pad');
    final confirm = isWatching() ? t('watch') : t('go_to');
    for (final label in ['1', '2', '3', '4', '5', '6', '7', '8', '9', '.', '0', confirm]) {
      buttons.add(add(grid, 'button', label));
    }
    page.select(buttons.first);
  }

  void type(String digit) {
    if (!open) _begin();
    if (dial.isOpen) return dial.type(digit);
    final opened = box;
    dial.open(digit, goesByItself: keys == null).then((channel) {
      if (opened != box) return;
      final use = isWatching() ? tune : goTo;
      close();
      if (channel != null) use?.call(channel);
    });
  }

  void _draw(DialState? state) {
    if (state == null) return;
    text.textContent = state.text.replaceAll('-', '.');
    choice.textContent = '';
    if (state.channel case final channel?) {
      if (channel.channelLogo case final art?)
        picture(add(choice, 'station-icon'), art, session, pixels(size('channelLogo')), pixels(size('logoLine')));
      add(choice, 'station-name', describeChannel(channel));
      final matches = state.matches!;
      if (matches.length > 1) {
        final others = [for (final match in matches.take(4)) match.channelNumber].join('   ');
        add(choice, 'alternatives', '↑  $others  ↓');
      }
    } else {
      choice.textContent = state.failure != null
          ? t('error_server_unreachable')
          : state.isUnknown
          ? t('channel_number_unknown')
          : '…';
    }
  }

  void press(Key key) {
    if (key == Key.back) return close();
    final pad = keys;
    if (pad == null) {
      switch (key) {
        case Key.ok:
          dial.confirm();
        case Key.up:
          dial.move(-1);
        case Key.down:
          dial.move(1);
        case Key.left:
          dial.erase();
        default:
          break;
      }
      return;
    }
    final index = pad.row * 3 + pad.column;
    if (key == Key.ok) {
      if (index == 11) return dial.confirm();
      return type(index == 9 ? '-' : buttons[index].textContent!);
    }
    if (pad.row == 0 && key == Key.up) return dial.move(-1);
    if (pad.row == 3 && key == Key.down) return dial.move(1);
    if (key == Key.down) pad.remember(pad.row + 1, pad.column);
    if (key == Key.up) pad.remember(pad.row - 1, pad.column);
    if (pad.move(key)) page.select(buttons[pad.row * 3 + pad.column]);
  }

  void close() {
    if (!open) return;
    cancel?.call();
    dial.cancel();
    box?.remove();
    box = null;
    buttons.clear();
    keys = null;
    page.select(previous);
    previous = null;
    closed?.call();
  }
}
