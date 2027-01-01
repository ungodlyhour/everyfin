part of 'pages.dart';

extension OutsideLoads on App {
  /// Like [load]. It comes by itself once the service is back, or lets this person in.
  void loadOutside<T>(Future<T> Function() ask, void Function(T) show, Action back) => unawaited(
    load(
      ask,
      show,
      back,
      onFailure: (page, error) {
        page.root.classList.add('outside');
        _closeLost();
        if (!page.active) return;
        if (error is! ServerUnreachable && !_isUnknown(error)) return;
        var last = error;
        var isAsking = false;
        Future<void> again() async {
          if (isAsking) return;
          isAsking = true;
          try {
            final answer = await ask();
            // Whatever is over the page keeps it as it is. The next answer comes soon.
            if (!page.active || music?.selected == true || page.root.querySelector('.side') != null) return;
            places?.preview = page.bar?.focused ?? false;
            show(answer);
          } on Exception catch (error) {
            last = error;
            page.root.querySelector('.heading')?.textContent = problem(error);
          } finally {
            isAsking = false;
          }
        }

        page.leave = _WhileSeen(
          page,
          every: () => last is ServerUnreachable ? retryDelay : requestRefresh,
          onTurn: () => unawaited(again()),
        ).stop;
      },
    ),
  );

  static bool _isUnknown(Object error) => error is SeerrRefused && error.reason == Refusal.noAccount;
}
