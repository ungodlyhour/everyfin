import '../ports.dart';

/// What somebody is asked before anything happens on another device.
sealed class RemoteQuestion {
  const RemoteQuestion();
}

/// It cannot show that it is real.
class DoubtQuestion extends RemoteQuestion {
  const DoubtQuestion(this.device);

  final CastNeighbour device;
}

/// Asks the person, and says whether they want it.
typedef RemoteAsker = Future<bool> Function(RemoteQuestion question);
