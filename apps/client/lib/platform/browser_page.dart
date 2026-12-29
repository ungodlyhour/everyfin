import 'package:core/core.dart';

/// One of the pages of the app, which lie one over the other.
class OpenPage {
  const OpenPage({required this.key, required this.address});

  /// The same one for as long as the page is there.
  final Object key;

  /// What leads here again. A page that nothing leads to has the one of the page below it.
  final String address;
}

/// The page of a browser that all of the app is on. That has an address, its own way back and forward, and a second tab may
/// have the same one.
abstract interface class BrowserPage {
  /// The unit of the wheel event when Flutter cannot tell the devices apart. Null to use Flutter's device.
  bool? get wheelInPixels;

  /// Where the page comes from, and then the only server that it can ask. Null where people choose one.
  ServerInfo? get server;

  /// How long the tab was without the app when that has only been loaded again. Null for a tab that is new, and where nobody
  /// was there any more when the page went away.
  Duration? get away;

  /// The keys of what another tab has just put into the store, and null when all of it is gone.
  Stream<String?> get changesInStore;

  /// From now on [goBack] leaves what is in front, as often as somebody goes back. It completes once that is done, also when
  /// the page has kept it for something else. [open] gets the address of a page that somebody comes to without a press in the
  /// app: at the start, or by going forward. [isStillThere] says whether somebody is, once the page goes away.
  void begin({
    required Future<void> Function() goBack,
    required void Function(String address) open,
    required bool Function() isStillThere,
  });

  /// What is open now, from the first page to the one in front. Never nothing.
  void show(List<OpenPage> pages);

  /// Whether another page comes from its address by now, as after an update. The files of this one are gone then. Null when
  /// nobody says so, as when the line breaks off or only a proxy answers.
  Future<bool?> isOld();

  /// Loads it anew, and comes back to where somebody is.
  void loadAnew();
}
