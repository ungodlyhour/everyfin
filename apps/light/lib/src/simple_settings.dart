part of 'pages.dart';

/// What there is about the simple home page in Settings, below Home, one's own and those of others. Nothing without our
/// plugin.
List<_Option> _simpleOptions(_Settings settings) {
  final session = settings.session;
  return [
    if (session.simple.available)
      _option(t('simple_home'), () => _turn(settings), detail: t('simple_about'), isOn: session.usesSimpleHome),
    if (session.care.looksAfter)
      _option(
        t('care_people'),
        () => unawaited(settings.app.openCare(session, settings.show)),
        detail: t('care_people_detail'),
        leadsOn: true,
      ),
    if (session.care.hasHelpers)
      _option(t('care_my_helpers'), () => unawaited(settings.app.tellHelpers(session)), leadsOn: true),
  ];
}

Future<void> _turn(_Settings settings) async {
  final session = settings.session;
  try {
    await session.simple.turn(isOn: !session.usesSimpleHome);
  } on Exception catch (error) {
    if (settings.app.session == session) _notice(settings.app.current!, _explain(error));
  }
}

/// Why the server did not do something: explainFailure in the client.
String _explain(Exception error) => switch (error) {
  RequestRejected(statusCode: 423, said: {'state': 'try_again'}) => t('try_again'),
  RequestRejected(statusCode: 401) => t('error_not_allowed'),
  ChangedMeanwhile() => t('error_changed'),
  _ => problem(error),
};
