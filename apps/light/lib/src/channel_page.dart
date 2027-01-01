part of 'pages.dart';

extension ChannelPage on App {
  /// A channel and what comes up on it: openChannel in the client.
  void channelPage(Session session, String id, Action back, {int at = 0, bool onList = false}) =>
      load(() => session.liveTv.getChannel(id), (channel) {
        final items = session.liveTv.listComing(id);
        final page = open('channel-page', back);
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
        final panel = add(info, 'entry-actions');
        _Schedule? list;
        var isBeside = onList;
        var action = 0;
        void resume() => channelPage(session, id, back, at: list?.index ?? at, onList: isBeside);
        final actions = _OnTv(page, session, resume).ofOwnChannelPage(channel);
        final buttons = [for (final option in actions) _optionRow(panel, option)];
        final note = add(page.root, 'beside');
        waiting(note);

        void draw({bool reload = false}) {
          list?.draw(select: isBeside, reload: reload);
          if (!isBeside) page.select(buttons[action]);
        }

        void fill() {
          if (!page.active) return;
          final isEmpty = items.total == 0;
          note.textContent = '';
          if (items.total == null) {
            final failure = items.failure;
            failure == null ? waiting(note) : _sign(note, failure);
          } else if (isEmpty) {
            add(note, 'type-heading', t('channel_no_guide'));
          } else {
            list ??= _Schedule(page, session, items: items, index: at);
            return draw(reload: true);
          }
          isBeside = false;
          draw();
        }

        final stop = items.revision.listen((_) => fill());
        final refresh = session.liveTv.revision.listen((_) => items.refresh());
        page.leave = () {
          stop();
          refresh();
        };
        page.onChannel = (by) => isBeside ? list?.jump(by) : null;
        page.hold = () {
          if (isBeside) list?.hold(resume);
        };
        page.press = (key) {
          if (key == Key.back) return back();
          if (isBeside) {
            if (key != Key.left) return list!.press(key, resume);
            isBeside = false;
          } else if (key == Key.ok) {
            return actions[action].choose();
          } else if (key == Key.right) {
            if (items.failure != null && items.total == null) return unawaited(items.retry(0));
            isBeside = list != null;
          } else {
            action =
                (action +
                        (key == Key.up
                            ? -1
                            : key == Key.down
                            ? 1
                            : 0))
                    .clamp(0, actions.length - 1);
          }
          draw();
        };
        draw();
        unawaited(items.visit(at));
      }, back);
}
