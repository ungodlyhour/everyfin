import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import '../../components/artwork_image.dart';
import '../../components/item_card.dart';
import '../../components/sight_listener.dart';
import '../../components/toasts.dart';
import '../../format.dart';
import '../../i18n.dart';
import '../../scope.dart';
import '../open_item.dart';
import 'request_list_screen.dart';
import 'request_texts.dart';

/// Lives with the ordinary home page, even when a film or another page is in front.
class ArrivalMessages {
  ArrivalMessages(this.context) {
    final player = _session.player;
    _sight = SightListener(_services.platform, onHide: _news.hide, onShow: _news.show);
    _stops = [
      _news.revision.listen((_) => _check()),
      player.state.listen((_) => _check()),
      player.playback.state.listen((_) => _check()),
      player.playback.isPaused.listen((_) => _check()),
      _services.idle.isIdle.listen((_) => _check()),
      _session.preferences.announcesArrivals.listen((_) => _check()),
      _session.seerr.state.listen((_) => _check()),
      _session.seerr.moves.listen((_) => _dismiss()),
    ];
    _news.start(seen: _sight.isInSight);
  }

  final BuildContext context;
  late final Session _session = SessionScope.of(context);
  late final Services _services = ServicesScope.of(context);
  late final RequestNews _news = _session.requestNews;
  late final SightListener _sight;
  late final List<void Function()> _stops;
  bool _waiting = false;
  Toast? _shown;

  void dispose() {
    _sight.dispose();
    for (final stop in _stops) {
      stop();
    }
    _news.stop();
    _dismiss();
  }

  void _dismiss() {
    if (_shown case final toast? when _services.toasts.shown.value.contains(toast)) {
      _services.toasts.remove(toast);
    }
    _shown = null;
  }

  bool get _canTell {
    final player = _session.player;
    return !_session.isOver &&
        !_session.usesSimpleHome &&
        _sight.isInSight &&
        _session.preferences.announcesArrivals.value &&
        _session.seerr.state.value == SeerrState.on &&
        !_services.toasts.isQuiet &&
        !(player.hasVideo && player.isMoving && !player.playback.isPaused.value);
  }

  void _check() {
    if (!_canTell) {
      _dismiss();
      return;
    }
    if (_waiting || _news.pending.isEmpty) {
      return;
    }

    _waiting = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _waiting = false;
      if (!context.mounted || !_canTell) {
        return;
      }

      final arrivals = _news.pending;
      if (arrivals.isEmpty) {
        return;
      }

      final toast = _message(arrivals);
      _services.toasts.show(toast);
      _shown = toast;
      _news.told(arrivals);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Toast _message(List<RequestArrival> arrivals) {
    final (:request, :item) = arrivals.first;
    final single = arrivals.length == 1;
    final day = request.askedAt.toLocal();
    final today = _services.now().toLocal();
    final when = switch (daysBetween(today, day)) {
      >= -6 && <= -2 => t('when_on', {'date': t('weekday_${day.weekday}')}),
      _ => describeWhen(day, today: today),
    };
    final home = _session.preferences.hasHomeRequests.value;
    return Toast(
      single
          ? [
              t('arrival_requested', {'when': when}),
              t(home ? 'arrival_where_home' : 'arrival_where_discover'),
            ].join('\n')
          : t(home ? 'arrivals_where_home' : 'arrivals_where_discover'),
      title: single ? t('arrival_of_request', {'name': item.name ?? ''}) : plural('requests_arrived', arrivals.length),
      subject: 'request arrivals',
      duration: const Duration(seconds: 8),
      picture: SessionScope(
        session: _session,
        child: SizedBox(
          width: 60,
          height: 90,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: ArtworkImage(artwork: item.poster, width: 60, icon: iconOf(item)),
          ),
        ),
      ),
      onTap: () {
        if (!context.mounted || !_canTell) {
          return;
        }

        if (single) {
          openItem(context, item);
        } else {
          openRequests(context, filter: RequestFilter.own);
        }
      },
    );
  }
}
