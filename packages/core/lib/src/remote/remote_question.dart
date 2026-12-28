import '../ports.dart';

/// What somebody is asked before anything happens on another device.
sealed class RemoteQuestion {
  const RemoteQuestion();

  /// Null when it is an app that is signed in to the server.
  CastNeighbour? get device;
}

/// It cannot show that it is real.
class DoubtQuestion extends RemoteQuestion {
  const DoubtQuestion(this.device, {this.isPersonal = false, this.isServerSecure = false});

  final bool isPersonal;
  final bool isServerSecure;

  @override
  final CastNeighbour device;
}

/// Something is on there that would end.
class InsteadQuestion extends RemoteQuestion {
  const InsteadQuestion(this.name, {this.device, this.app, this.title, this.person});

  /// Of the device.
  final String name;

  @override
  final CastNeighbour? device;

  /// What is on there, as far as anybody knows: the name of the app, the title, and who else watches it.
  final String? app;
  final String? title;
  final String? person;

  /// Whether a yes to [last] is one to this as well. One title follows the other by itself, and the server does not
  /// always say who watches.
  bool isLike(InsteadQuestion last) =>
      app == last.app && (device?.fcast == null || title == last.title) && (person == null || person == last.person);
}

/// Asks the person, and says whether they want it.
typedef RemoteAsker = Future<bool> Function(RemoteQuestion question);
