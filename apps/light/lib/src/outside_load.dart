part of 'pages.dart';

extension OutsideLoads on App {
  /// Like [load]. It comes by itself once the service is back, or lets this person in.
  void loadOutside<T>(Future<T> Function() ask, void Function(T) show, Action back) => unawaited(
    load(
      ask,
      show,
      back,
      onFailure: (page) {
        page.root.classList.add('outside');
        _closeLost();
      },
      every: (error) => _isUnknown(error) ? requestRefresh : _onceThere(error),
    ),
  );

  static bool _isUnknown(Object error) => error is SeerrRefused && error.reason == Refusal.noAccount;
}
