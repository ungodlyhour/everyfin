import 'package:core/core.dart';

import '../../i18n.dart';

/// The same for the Chromecast behind [remote], if it is one.
String? describeCastOf(RemotePlayer remote, RemoteDevices devices) => switch (devices.casting.value) {
  final CastNews news when news.device.id == remote.session.value.id => describeCast(news),
  _ => null,
};

/// What is to be said about a Chromecast that is used, or was chosen. Null while all is as it should be.
String? describeCast(CastNews news) => switch (news) {
  CastNews(:final trouble?) => _describeTrouble(trouble, news),
  CastNews(step: CastStep.connecting) => t('connecting'),
  CastNews(step: CastStep.starting) => t('cast_starting'),
  CastNews(step: CastStep.waiting) => t('cast_waiting'),
  _ => null,
};

String _describeTrouble(CastTrouble trouble, CastNews news) {
  final values = {'name': news.device.name, 'address': '${news.server ?? ''}'};
  return switch (trouble) {
    CastTrouble.unanswered => t('cast_unanswered', values),
    CastTrouble.refused => t('cast_refused', values),
    CastTrouble.outOfReach => t('cast_out_of_reach', values),
    CastTrouble.serverAway => t('error_server_unreachable'),
    CastTrouble.signedOut => t('error_signed_out'),
    CastTrouble.gaveUp => t('cast_gave_up', values),
    CastTrouble.stopped => t('cast_stopped', values),
    CastTrouble.impossible => t('cast_impossible', values),
    CastTrouble.live => t(news.device.fcast == null ? 'cast_live' : 'fcast_recording'),
    CastTrouble.noPicture => t('cast_no_picture', values),
    CastTrouble.gone => t('device_gone', values),
  };
}

/// What [RemoteDevices.letGo] is called.
String describeLettingGo(RemoteDevices devices) => t(devices.endsThere ? 'cast_stop' : 'disconnect');

({String title, String detail}) describeQuestion(RemoteQuestion question) => switch (question) {
  DoubtQuestion(:final device, :final isPersonal, :final isServerSecure) => (
    title: t('cast_untrusted', {'name': device.name}),
    detail: device.fcast == null
        ? t('cast_untrusted_detail')
        : [
            if (isPersonal) t('fcast_personal'),
            if (device.fcast!.fingerprint == null)
              t('fcast_plain')
            else ...[
              if (!isServerSecure) t('fcast_http'),
              t('fcast_trust'),
            ],
          ].join(' '),
  ),
  InsteadQuestion(:final name, :final app, :final title, :final person) => (
    title: t('play_instead'),
    detail: switch ((title, person)) {
      (final String title, final String person) => t('play_instead_person', {
        'person': person,
        'title': title,
        'name': name,
      }),
      _ => t('play_instead_detail', {'what': title ?? app ?? '', 'name': name}),
    },
  ),
};
