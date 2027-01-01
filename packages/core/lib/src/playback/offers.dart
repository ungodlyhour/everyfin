import 'package:jellyfin_api/jellyfin_api.dart';

import '../constants.dart';
import '../preferences.dart';

/// A stretch of a video with a purpose, such as the intro.
class Segment {
  const Segment({required this.type, required this.start, required this.end, this.isGuessed = false});

  final MediaSegmentType type;
  final Duration start;
  final Duration end;

  /// Only the name of a chapter says so, which can mean something else. Nothing is passed over for that unasked.
  final bool isGuessed;

  bool contains(Duration position) => start <= position && position < end;
}

/// Something to say yes to at this moment.
sealed class Offer {
  const Offer();

  /// Whether both are about the same thing, however much time has gone by between them.
  bool isLike(Offer? other) => switch ((this, other)) {
    (NextOffer(:final item), NextOffer(item: final same)) => item.id == same.id,
    (SleepOffer(), SleepOffer()) => true,
    (final offer, final other) => offer == other,
  };
}

class SkipOffer extends Offer {
  const SkipOffer(this.segment);

  final Segment segment;

  @override
  bool operator ==(Object other) => other is SkipOffer && other.segment == segment;

  @override
  int get hashCode => segment.hashCode;
}

/// The rest of this video, in favour of the next one.
class NextOffer extends Offer {
  const NextOffer(this.item, {required this.secondsLeft});

  final BaseItemDto item;

  /// Until it starts by itself. Null when it waits to be asked.
  final int? secondsLeft;

  @override
  bool operator ==(Object other) => other is NextOffer && other.item.id == item.id && other.secondsLeft == secondsLeft;

  @override
  int get hashCode => Object.hash(item.id, secondsLeft);
}

/// More time before the sleep timer stops what plays.
class SleepOffer extends Offer {
  const SleepOffer({required this.secondsLeft});

  final int secondsLeft;

  @override
  bool operator ==(Object other) => other is SleepOffer && other.secondsLeft == secondsLeft;

  @override
  int get hashCode => secondsLeft.hashCode;
}

/// Follows the position through one video, and knows what could be passed over there.
class OfferWatch {
  OfferWatch(this._person);

  final PersonPreferences _person;

  /// Those that somebody wants to hear of, each only once, however many detectors found it.
  List<Segment> get segments => [..._segments.where((segment) => _actionFor(segment) != SegmentAction.none)];
  List<Segment> _segments = const [];
  Segment? _current;

  /// What someone went back into.
  Segment? _wanted;
  Duration? _last;
  bool _isSkipHidden = false;
  bool _isNextHidden = false;
  bool _hasOfferedNext = false;

  /// For a new video, or another version of it.
  void begin([List<Segment> segments = const []]) {
    _segments = _join(segments);
    _current = _wanted = null;
    _last = null;
    _isSkipHidden = _isNextHidden = _hasOfferedNext = false;
  }

  /// More is known about the same video. Whatever someone has put away or gone back to stays that way.
  void renew(List<Segment> segments) => _segments = segments.isEmpty ? _segments : _join(segments);

  /// Fill in only the kinds the server did not find, keeping any offer that was already dismissed.
  void addNamedParts(List<Segment> parts) {
    final known = {for (final segment in _segments) segment.type};
    _segments = _join([..._segments, ...parts.where((part) => !known.contains(part.type))]);
  }

  /// Two detectors on a server find the same intro, and hardly ever agree about the second it starts.
  static List<Segment> _join(List<Segment> segments) {
    final joined = <Segment>[];
    for (final segment in [...segments]..sort((a, b) => a.start.compareTo(b.start))) {
      final same = joined.lastIndexWhere((other) => other.type == segment.type);
      if (same < 0 || joined[same].end < segment.start) {
        joined.add(segment);
        continue;
      }

      final Segment(:type, :start, :end, :isGuessed) = joined[same];
      joined[same] = Segment(
        type: type,
        start: start,
        end: end > segment.end ? end : segment.end,
        isGuessed: isGuessed,
      );
    }
    return joined;
  }

  /// Puts away what is offered now. The next episode is then not offered again during this video.
  void dismiss(Offer offer) => offer is NextOffer ? _isNextHidden = true : _isSkipHidden = true;

  /// Tells where someone goes. Players may begin a little before that, and so outside of the segment that is there.
  void jump({required Duration from, required Duration to}) {
    final found = _find(to);
    _wanted = to < from || found == _wanted ? found : null;
  }

  Segment? _find(Duration position) {
    final here = segments.where((segment) => segment.contains(position));
    return here.where((segment) => !segment.isGuessed).lastOrNull ?? here.lastOrNull;
  }

  SegmentAction _actionFor(Segment segment) => _person.segmentAction(segment.type).value;

  /// Whether nothing worth seeing comes after these credits. Whatever has a name of its own there is, also when nobody
  /// wants to be asked about it. The [duration] is zero when nobody knows it.
  bool isLast(Segment segment, {required Duration duration}) =>
      segment.type == MediaSegmentType.outro &&
      duration > Duration.zero &&
      segment.end >= duration - closingMargin &&
      !_segments.any((other) => other != segment && other.end > segment.end);

  /// What to offer at this position, or what to pass over without asking. While others are
  /// watching too, nobody's settings skip for everyone, so [isShared] only offers.
  ({Offer? offer, Segment? skipped}) follow(
    Duration position, {
    required Duration duration,
    required bool isEpisode,
    NextOffer? next,
    bool isShared = false,
  }) {
    final found = _find(position);
    final last = _last;
    // Someone who goes back into a segment wants to see it.
    final hasEntered = found != null && found != _current && found != _wanted && (last == null || last <= found.start);
    _isSkipHidden = _isSkipHidden && found == _current;
    _current = found;
    _last = position;

    final isSkipped =
        found != null &&
        _actionFor(found) == SegmentAction.skip &&
        !found.isGuessed &&
        found.end - found.start >= shortestSkip;
    if (hasEntered && !isShared && isSkipped) {
      return (offer: null, skipped: found);
    }

    final isClosing = found != null && isLast(found, duration: duration);
    if (next != null && (isClosing || (isEpisode && _isNearEnd(position, duration)))) {
      _hasOfferedNext = !_isNextHidden;
      return (offer: _isNextHidden ? null : next, skipped: null);
    }

    final isWorthOffering = found != null && found.end - position >= shortestOffer;
    return (offer: isWorthOffering && !_isSkipHidden ? SkipOffer(found) : null, skipped: null);
  }

  bool _isNearEnd(Duration position, Duration duration) {
    final left = duration - position;
    final lead = nextOfferLeads.where((step) => duration >= step.length).lastOrNull?.lead;
    return lead != null && left <= lead && (left >= shortestNextOffer || _hasOfferedNext);
  }
}
