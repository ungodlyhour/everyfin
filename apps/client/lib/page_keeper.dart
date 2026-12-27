import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import 'input/back.dart';
import 'platform/browser_page.dart';

/// Tells the browser around the app what is open, and opens what somebody comes to by its address:
///
/// - nothing: where everybody starts
/// - `place/<place>`: one of the places on the first page
/// - `title/<server>/<title>`: the page of a title, as in [TitleAddress]
class PageKeeper {
  /// [findServer] says which server the pages are about, and [onTitle] gets a title to open. See `ClientPlatform.wayOut` for
  /// [wayOut], and [AccountStore.isStillThere].
  PageKeeper(
    this._browser, {
    required Observable<bool> wayOut,
    required String? Function() findServer,
    required bool Function() isStillThere,
    required void Function(TitleAddress title) onTitle,
  }) : _wayOut = wayOut,
       _findServer = findServer,
       _isStillThere = isStillThere,
       _onTitle = onTitle {
    _wayOut.listen((_) => _tellSoon());
    place.listen((_) => _tellSoon());
  }

  static const _places = 'place/';
  static const _titles = '$titleScheme://';

  final BrowserPage _browser;
  final Observable<bool> _wayOut;
  final String? Function() _findServer;
  final bool Function() _isStillThere;
  final void Function(TitleAddress title) _onTitle;
  final _pages = <Route<Object?>>[];

  /// The place that is open on the first page. Null for the one where everybody starts.
  final place = Observable<String?>(null);

  /// Stands for what the first page itself has to go back from.
  final _step = Object();
  bool _hasStep = false;
  bool _isTelling = false;

  /// From now on somebody can come to a page by its address.
  void begin() => _browser.begin(
    goBack: () async {
      await goBackAndWait();
      // A page lets go of the next one only once it is drawn without what this one was for.
      await WidgetsBinding.instance.endOfFrame;
      _tell();
    },
    open: _open,
    isStillThere: _isStillThere,
  );

  /// Has to be a new one for each navigator.
  NavigatorObserver observe() => _PageWatch(this);

  /// Somebody else is here from now on, and starts where everybody does.
  void startOver() => place.value = null;

  void _open(String address) {
    if (TitleAddress.tryParse('$_titles$address') case final TitleAddress title) {
      return _onTitle(title);
    }

    _pages.firstOrNull?.navigator?.popUntil((page) => page.isFirst);
    place.value = address.startsWith(_places) ? address.substring(_places.length) : null;
  }

  /// A page often comes at the same moment as another one goes.
  void _tellSoon() {
    if (!_isTelling) {
      _isTelling = true;
      scheduleMicrotask(_tell);
    }
  }

  void _tell() {
    _isTelling = false;
    if (_pages.isEmpty) {
      return;
    }

    if (_pages.length == 1) {
      _hasStep = !_wayOut.value;
    }
    var address = switch (place.value) {
      final String place => '$_places$place',
      null => '',
    };
    final open = <OpenPage>[];
    for (final page in _pages) {
      address = _addressOf(page) ?? address;
      open.add(OpenPage(key: page, address: address));
      if (_hasStep && page == _pages.first) {
        open.add(OpenPage(key: _step, address: address));
      }
    }
    _browser.show(open);
  }

  String? _addressOf(Route<Object?> page) => switch ((_findServer(), page.settings.name)) {
    (final String server, final String title) => '${TitleAddress(serverId: server, itemId: title)}'.substring(
      _titles.length,
    ),
    _ => null,
  };
}

/// Hears of every page. A new navigator begins with the first one.
class _PageWatch extends NavigatorObserver {
  _PageWatch(this._keeper);

  final PageKeeper _keeper;

  void _change(void Function(List<Route<Object?>> pages) change) {
    change(_keeper._pages);
    _keeper._tellSoon();
  }

  @override
  void didPush(Route<Object?> route, Route<Object?>? previousRoute) => _change((pages) {
    if (previousRoute == null) {
      pages.clear();
    }
    pages.add(route);
  });

  @override
  void didPop(Route<Object?> route, Route<Object?>? previousRoute) => _change((pages) => pages.remove(route));

  @override
  void didRemove(Route<Object?> route, Route<Object?>? previousRoute) => _change((pages) => pages.remove(route));

  @override
  void didReplace({Route<Object?>? newRoute, Route<Object?>? oldRoute}) => _change((pages) {
    final at = pages.indexOf(oldRoute!);
    at < 0 ? pages.add(newRoute!) : pages[at] = newRoute!;
  });
}
