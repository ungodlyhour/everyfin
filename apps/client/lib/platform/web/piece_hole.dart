/// A part of a film, in seconds.
typedef Stretch = ({double start, double end});

/// Every browser steps over one of so many seconds by itself.
const _smallHole = 0.1;

/// Where a film goes on for whoever is at [place], where the browser has nothing to show. Null while more may come for there.
///
/// Recordings often begin with sound alone, because the picture has to wait for a whole one. Most browsers wait there for what
/// never comes. [had] is what a browser can play, in order, and [pieces] are those of the film. They say more than the browser:
/// one ends a little later than what can be played of it, so it is a hole only when all pieces up to its other side are there.
double? findHoleEnd(double place, {required Iterable<Stretch> had, required Iterable<(Stretch, bool isThere)> pieces}) {
  final next = had.where((part) => part.end > place).firstOrNull;
  if (next == null || next.start - place <= _smallHole) {
    return null;
  }

  final between = pieces.where((piece) => piece.$1.end > place && piece.$1.start < next.start + _smallHole);
  return between.isNotEmpty && between.every((piece) => piece.$2) ? next.start : null;
}
