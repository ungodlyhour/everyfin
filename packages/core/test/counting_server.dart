import 'package:jellyfin_api/jellyfin_api.dart';

/// Counts as the plugin does: 120 minutes a day for everybody, and one device that may count by itself. A day begins at 3:00.
class CountingServer {
  CountingServer({required this.now});

  static const address = '/everyfin/api/limits/1/me/away';
  static const _whole = 7200;

  DateTime Function() now;

  /// Whether this is the device that an administrator has chosen.
  bool isChosen = true;

  /// What it has heard of that device, in seconds by the day and by the name of what it counts.
  final counted = <String, Map<String, double>>{};

  /// What was watched everywhere else, by the day.
  final elsewhere = <String, int>{};

  /// Whether an episode may finish on it now.
  bool isFinishing = false;

  /// How much it has heard of [day] in the end, in minutes.
  double hasHeard(String day) => _sum(day) / 60;

  double _sum(String day) => (counted[day]?.values ?? const []).fold(0.0, (sum, seconds) => sum + seconds);

  int leftOf(String day) {
    final left = _whole - (elsewhere[day] ?? 0) - _sum(day).round();
    return left < 0 ? 0 : left;
  }

  /// The day that it is, or one after that.
  String dayAt([int index = 0]) => _begin(index).toIso8601String().substring(0, 10);

  DateTime _begin(int index) {
    final time = now().toUtc();
    return DateTime.utc(time.year, time.month, time.day - (time.hour < 3 ? 1 : 0) + index, 3);
  }

  Map<String, Object?> answer(ApiRequest request) {
    final body = request.body! as Map<String, Object?>;
    final (name, days) = (body['name']! as String, body['days']! as Map<String, Object?>);
    days.forEach((day, seconds) {
      final known = counted.putIfAbsent(day, () => {});
      final watched = (seconds! as num).toDouble();
      known[name] = watched > (known[name] ?? 0) ? watched : known[name]!;
    });
    final left = leftOf(dayAt());
    return {
      'state': isFinishing ? 'finishing' : (left > 0 ? 'on' : 'over'),
      'minutes': _whole ~/ 60,
      'left': left,
      'next': _begin(1).toIso8601String(),
      'away': isChosen
          ? {
              'now': now().toUtc().toIso8601String(),
              'until': _begin(30).toIso8601String(),
              'days': [
                for (var at = 0; at < 30; at++)
                  {
                    'day': dayAt(at),
                    'from': _begin(at).toIso8601String(),
                    'minutes': _whole ~/ 60,
                    'left': leftOf(dayAt(at)),
                    'counted': counted[dayAt(at)]?[name] ?? 0,
                  },
              ],
            }
          : null,
    };
  }
}
