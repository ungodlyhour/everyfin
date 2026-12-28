import 'dart:async';

import 'package:client/components/button_tiles.dart';
import 'package:client/components/toasts.dart';
import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../../../packages/core/test/fake_nights.dart';
import 'harness.dart';
import 'night_home.dart';

/// Whoever takes a film along in a smaller quality chooses whether it is made overnight or now.
void main() {
  testWidgets('is asked once whether to wait for the night, and hears by when it is ready and why', (tester) async {
    final home = await NightHome.start(tester);
    await home.take('film');
    expect(home.buttons, ['Overnight', 'Now']);
    expect(
      home.texts,
      says(
        'Overnight, it is ready by about 04:15 tomorrow. It loads quickly then, as nothing has to be converted meanwhile.',
      ),
    );
    expect((home.isLit('Overnight'), home.isLit('Now')), (true, false));
    await home.ctx.shoot('sheet');

    await home.tap(home.button('Overnight'));
    final Toast(:title, :text) = home.ctx.services.toasts.shown.value.last;
    expect((title, text), ('Comes overnight', 'The Long Way Home · ready by about 04:15 tomorrow'));
    expect(home.ctx.session.preferences.downloadTime.value, DownloadTime.overnight);
    expect((home.nights.orders.length, home.isConverting), (1, false));

    // From then on one tap is enough.
    await home.take('e1');
    expect(home.button('Overnight'), findsNothing);
    expect((home.nights.orders.length, home.isConverting), (2, false));
    await home.finish();
  });

  testWidgets('gets it at once with Now, and the next one as well', (tester) async {
    final home = await NightHome.start(tester);
    await home.take('film');
    await home.tap(home.button('Now'));
    expect((home.nights.orders.length, home.isConverting), (0, true));
    await home.take('e1');
    expect(home.button('Overnight'), findsNothing);
    expect(home.nights.orders, isEmpty);

    await home.take('e2', isAsked: true);
    expect((home.isLit('Overnight'), home.isLit('Now')), (false, true));
    await home.finish();
  });

  testWidgets('has nothing to choose where the file comes as it is', (tester) async {
    final home = await NightHome.start(tester);
    await home.take('film', isAsked: true);
    expect(home.buttons, ['Overnight', 'Now']);
    await home.tap(find.text('As it is on your server'));
    expect(home.buttons, ['Download 9 MB']);
    await home.tap(find.text('Up to 720 kbps'));
    expect(home.buttons, ['Overnight', 'Now']);
    await home.tap(find.text('As it is on your server'));
    await home.tap(home.button('Download 9 MB'));
    expect(home.ctx.session.preferences.downloadTime.value, isNull);
    expect(home.nights.orders, isEmpty);
    await home.finish();
  });

  testWidgets('chooses when after the server has said that there is a choice', (tester) async {
    final home = await NightHome.start(tester, quality: Quality.best);
    final answer = Completer<void>();
    final info = home.ctx.server.answers['POST /Items/film/PlaybackInfo']! as Object? Function(ApiRequest);
    home.ctx.server.answers['POST /Items/film/PlaybackInfo'] = (ApiRequest request) =>
        answer.future.then<Object?>((_) => info(request));
    await home.take('film', isAsked: true);
    await home.tap(find.text('Up to 1.5 Mbps'));
    await home.tap(find.byWidgetPredicate((widget) => widget is BroadButton && widget.label.startsWith('Download')));
    answer.complete();
    await home.ctx.settle();
    expect(home.buttons, ['Overnight', 'Now']);
    expect((home.nights.orders.length, home.here.wishes.length), (0, 0));
    await home.finish();
  });

  testWidgets('finds both buttons where they were while the server is asked about another quality', (tester) async {
    final home = await NightHome.start(tester);
    final answer = Completer<void>();
    final info = home.ctx.server.answers['POST /Items/film/PlaybackInfo']! as Object? Function(ApiRequest);
    home.ctx.server.answers['POST /Items/film/PlaybackInfo'] = (ApiRequest request) => switch (request.body) {
      {'MaxStreamingBitrate': 720000} => answer.future.then<Object?>((_) => info(request)),
      _ => info(request),
    };
    await home.take('film', isAsked: true);
    await home.tap(find.text('Up to 720 kbps'));
    expect(home.buttons, ['Overnight', 'Now']);
    await home.tap(home.button('Overnight'));
    expect(home.nights.orders, isEmpty);
    answer.complete();
    await home.ctx.settle();
    expect(home.nights.wishes.single['bitrate'], 720000);
    await home.finish();
  });

  testWidgets('reads of several when the first one is ready', (tester) async {
    final home = await NightHome.start(tester);
    await home.take('season');
    expect(home.texts, says('Overnight, the first is ready by about 04:15 tomorrow, and the others after it.'));
    await home.finish();
  });

  testWidgets('hears when there is no room on the server', (tester) async {
    final home = await NightHome.start(tester);
    final forecast = home.ctx.server.answers['POST ${FakeNights.root}/forecast']! as Object? Function(ApiRequest);
    home.ctx.server.answers['POST ${FakeNights.root}/forecast'] = (ApiRequest request) {
      final ApiResponse(:body) = forecast(request)! as ApiResponse;
      return {...body! as Map<String, Object?>, 'state': 'no_room', 'readyAt': null};
    };
    await home.take('film');
    expect(home.texts, says('Overnight, it waits until there is room for it on your server.'));
    await home.finish();
  });

  testWidgets('chooses again when a film that is here is to have another sound', (tester) async {
    final home = await NightHome.start(tester, time: DownloadTime.now);
    final file = (home.items['film']!['MediaSources']! as List<Object?>).single! as Map<String, Object?>;
    file['MediaStreams'] = [
      ...file['MediaStreams']! as List<Object?>,
      {'Type': 'Audio', 'Index': 2, 'Codec': 'aac', 'BitRate': 8000, 'Language': 'deu'},
    ];
    await home.take('film');
    await home.tap(home.button('Now'));
    expect(home.here.titles, hasLength(1));

    await home.take('film', isAsked: true);
    expect(home.button('Overnight'), findsNothing);
    await tester.ensureVisible(find.text('Audio'));
    await home.tap(find.text('Audio'));
    await home.tap(find.text('Deutsch'));
    expect(home.buttons, ['Overnight', 'Now']);
    await home.tap(home.button('Overnight'));
    expect(home.nights.wishes.single['sound'], 2);
    expect(home.nights.foretold.last, home.nights.wishes.single);
    await home.finish();
  });

  testWidgets('is offered nothing that the server says no to', (tester) async {
    final home = await NightHome.start(tester);
    home.nights.refusal = 'impossible';
    await home.take('film');
    expect(home.buttons, [startsWith('Download about')]);
    await home.tap(find.byType(BroadButton));
    expect((home.nights.orders.length, home.isConverting), (0, true));
    await home.finish();
  });

  testWidgets('is offered nothing of it once it is turned off, and the app asks what is there', (tester) async {
    final home = await NightHome.start(tester);
    home.nights.isOn = false;
    home.ctx.server.answers['GET /everyfin/api/about'] = 404;
    await home.take('film');
    expect(home.buttons, [startsWith('Download about')]);
    expect(home.ctx.session.plugin.offer(PluginFeature.downloads).value, isNull);
    await home.finish();
  });

  testWidgets('reaches both with the keys, and the list above them', (tester) async {
    final home = await NightHome.start(tester);
    await home.take('film', isAsked: true);
    await home.ctx.press([right]);
    expect((home.isLit('Overnight'), home.isLit('Now')), (false, true));
    await home.ctx.press([left]);
    expect((home.isLit('Overnight'), home.isLit('Now')), (true, false));
    await home.ctx.press([right, up]);
    expect(home.isLit('Now'), isFalse);
    await home.ctx.press([for (var i = 0; i < 12; i++) down]);
    expect(home.isLit('Overnight'), isTrue);
    await home.ctx.press([right, select]);
    expect(home.ctx.session.preferences.downloadTime.value, DownloadTime.now);
    await home.finish();
  });

  testWidgets('keeps the highlight when the server says no while it is on Now', (tester) async {
    final home = await NightHome.start(tester);
    final said = Completer<Object?>();
    home.ctx.server.answers['POST ${FakeNights.root}/forecast'] = said;
    await home.take('film');
    await home.ctx.press([right]);
    expect(home.isLit('Now'), isTrue);
    said.complete({'state': 'impossible'});
    await home.ctx.settle();
    expect(home.buttons, [startsWith('Download about')]);
    await home.ctx.press([select]);
    expect(home.isConverting, isTrue);
    await home.finish();
  });

  for (final (name, size, scale) in [
    ('small', const Size(320, 568), 2.0),
    ('low', const Size(844, 390), 1.0),
    ('tablet', const Size(1180, 820), 1.0),
  ]) {
    testWidgets('reads all of it on a $name page', (tester) async {
      final home = await NightHome.start(tester, phone: size, textScale: scale);
      await home.take('film', isAsked: true);
      expect(home.buttons, ['Overnight', 'Now']);
      expect(tester.takeException(), isNull);
      await home.ctx.shoot('sheet-$name');
      await home.tap(home.button('Overnight'));
      await home.openList();
      expect(tester.takeException(), isNull);
      await home.ctx.shoot('list-$name');
      await home.finish();
    });
  }
}
