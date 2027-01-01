part of 'pages.dart';

extension OutsideMenus on App {
  bool _isThere(Session session, BaseItemDto item) =>
      session.outside.requests.reportOf(item).standing == Standing.there;

  /// The menu for holding OK on something outside. What turns out to be in the library has its ordinary one.
  void outsideMenu(Session session, BaseItemDto item, Action back) {
    if (!_isThere(session, item)) return _outsideMenu(session, item, back);
    // More of what is there can wait for a yes or no.
    if (session.outside.seerr.person?.canDecide ?? false) {
      final page = current!;
      OutsideFacts? facts;
      unawaited(
        _attempt(page, () async => facts = await session.outside.requests.getFacts(item)).then((worked) {
          if (worked && page.active) _menuFor(session, page, facts!, item, back);
        }),
      );
      return;
    }
    _find(session, item, (ours) => ours == null ? _outsideMenu(session, item, back) : itemMenu(session, ours, back));
  }

  void _menuFor(Session session, Page page, OutsideFacts facts, BaseItemDto item, Action back) {
    final ours = facts.title.inLibrary;
    if (ours == null) return _outsideMenu(session, item, back);
    final asking = _Asking(page, facts);
    itemMenu(session, ours, back, special: asking.choicesOf(asking.offers.decisions));
  }

  void _outsideMenu(Session session, BaseItemDto item, Action back) {
    final source = current!;
    final menu = _ActionMenu(source, nameOutside(item), around: 'item-menu of-requests');
    final details = _option(t('open_details'), () => title(session, item, back), icon: 'info');
    menu.offer([details]);
    if (item.type == BaseItemKind.person) return;
    // What there is to do comes below as soon as it is known.
    unawaited(
      menu.complete(() async {
        final facts = await session.outside.requests.getFacts(item);
        final asking = _Asking(source, facts);
        if (facts.title.inLibrary case final ours?) {
          return _ItemActions(source, session, ours, back).all(asking.choicesOf(asking.offers.decisions));
        }
        return [
          details,
          for (final offer in asking.offers.ofTitle)
            _option(offer.label, () => asking.take(offer), icon: _offerIcon(offer.kind)),
        ];
      }),
    );
  }

  /// For the play key on something outside. Only plays what is in the library after all.
  void playOutside(Session session, BaseItemDto item, Action back) {
    if (!_isThere(session, item)) return;
    _find(session, item, (ours) {
      if (ours != null) return playCard(session, ours, back);
      final isKept = session.outside.requests.isKept(item) ?? false;
      toasts.show(isKept ? t('request_not_shared') : t('nothing_to_play'));
    });
  }

  /// Looks for our own item. [onAnswer] gets null when this person cannot see it.
  void _find(Session session, BaseItemDto item, void Function(BaseItemDto? ours) onAnswer) {
    BaseItemDto? ours;
    final page = current!;
    unawaited(
      _attempt(page, () async => ours = await session.outside.requests.findInLibrary(item)).then((worked) {
        if (worked && page.active) onAnswer(ours);
      }),
    );
  }
}
