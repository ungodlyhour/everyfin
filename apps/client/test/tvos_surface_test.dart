import 'package:client/platform/platform.dart';
import 'package:client/platform/tvos/tvos_surface.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

const _settings = MethodChannel('flutter/tv_remote', JSONMethodCodec());
const _news = BasicMessageChannel<Object?>('flutter/tv_remote_touches', JSONMessageCodec());

/// The touch surface as the engine for tvOS has it, which these play.
void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = binding.defaultBinaryMessenger;
  late List<Map<Object?, Object?>> told;
  late List<String> heard;
  late MemoryLogger logger;
  late TvosSurface sut;
  setUp(() {
    told = [];
    heard = [];
    logger = MemoryLogger();
    messenger.setMockMethodCallHandler(_settings, (call) async {
      expect(call.method, 'configure');
      told.add(call.arguments as Map<Object?, Object?>);
      return null;
    });
    sut = TvosSurface(logger)..thumb.listen((news) => heard.add('${news.phase.name} ${news.spot.x} ${news.spot.y}'));
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(_settings, null);
    _news.setMessageHandler(null);
    binding.platformDispatcher.clearAllTestValues();
  });

  /// What the engine says.
  Future<void> say(String type, [double x = 0, double y = 0, Map<String, Object?> more = const {}]) => messenger
      .handlePlatformMessage(_news.name, _news.codec.encodeMessage({'type': type, 'x': x, 'y': y, ...more}), (_) {});

  Future<void> sayArrow() => say('key', 0, 0, {'logical': 1, 'down': true, 'source': 'swipe'});

  List<(Object?, Object?)> uses() => [
    for (final settings in told) (settings['continuousSwipeMoveThreshold'], settings['dpadDeadZone']),
  ];
  const arrows = (3, 0.5);
  const thumb = (1 << 30, 0.5);
  const thumbAndOk = (1 << 30, 2.0);

  test('tells the engine what it is for, and nothing before somebody wants the thumb', () async {
    sut.use = SurfaceUse.arrows;
    expect(told, isEmpty);
    sut
      ..use = SurfaceUse.thumb
      ..use = SurfaceUse.thumb
      ..use = SurfaceUse.thumbAndOk
      ..use = SurfaceUse.arrows;
    await pumpEventQueue();

    expect(uses(), [thumb, thumbAndOk, arrows]);
    expect(told.first, containsPair('keyRepeatInitialDelayMs', 400));
    expect(told.first, containsPair('keyRepeatIntervalMs', 80));
  });

  test('passes on where the thumb is, in widths of the surface', () async {
    sut.use = SurfaceUse.thumb;
    await say('started');
    await say('move', 0.5, -0.25);
    await say('loc', 0.9);
    await say('click_s');
    await say('ended', 0.5, -0.25);

    expect(heard, ['down 0.0 0.0', 'move 0.25 -0.125', 'up 0.25 -0.125']);
  });

  test('says nothing while swipes are arrows', () async {
    sut
      ..use = SurfaceUse.thumb
      ..use = SurfaceUse.arrows;
    await say('started');
    await say('move', 1);
    await say('ended', 1);

    expect(heard, isEmpty);
  });

  test('the rest of the swipe that led away is no arrow', () async {
    sut.use = SurfaceUse.thumb;
    await say('started');
    await say('move', 0, 0.5);
    sut.use = SurfaceUse.arrows;
    await say('move', 0, 0.9);
    expect(uses(), [thumb]);
    expect(heard, hasLength(2));

    await say('ended', 0, 0.9);
    expect(uses(), [thumb, arrows]);
  });

  test('where a swipe of the engine has led there, the next touch is the first', () async {
    sut
      ..use = SurfaceUse.thumb
      ..use = SurfaceUse.arrows;
    await say('started');
    await say('move', 0, -0.3);
    await sayArrow();
    sut.use = SurfaceUse.thumb;
    await say('move', 0, -0.6);
    expect(heard, isEmpty);

    await say('ended');
    await say('started');
    expect(uses().last, thumb);
    expect(heard, ['down 0.0 0.0']);
  });

  test('a thumb that lies there already begins where it is', () async {
    sut.use = SurfaceUse.thumb;
    await say('move', 0.4);
    await say('move', 0.6);
    expect(heard, ['down 0.2 0.0', 'move 0.3 0.0']);

    sut.use = SurfaceUse.arrows;
    await say('ended');
    await say('started');
    sut.use = SurfaceUse.thumb;
    await say('ended');
    expect(heard, hasLength(2), reason: 'nobody has heard of that touch');

    sut.use = SurfaceUse.arrows;
    await say('started');
    sut.use = SurfaceUse.thumb;
    await say('move', 0.2);
    expect(heard.last, 'down 0.1 0.0');
  });

  test('the end of a touch can be missing, or somebody else can take it', () async {
    sut.use = SurfaceUse.thumb;
    await say('started');
    sut.use = SurfaceUse.arrows;
    await say('started');
    expect(uses(), [thumb, arrows]);

    sut.use = SurfaceUse.thumb;
    await say('move', 0.2);
    await say('cancelled', 0.2);
    expect(heard.last, 'down 0.1 0.0', reason: 'a mark does not glide on because Siri came');
  });

  test('leaves the thumb to a screen reader', () async {
    binding.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      accessibleNavigation: true,
    );
    sut.use = SurfaceUse.thumb;
    await say('started');
    await say('move', 0.9);
    await say('ended', 0.9);

    expect(heard, isEmpty);
  });

  test('an engine without all this leaves swipes as they are', () async {
    messenger.setMockMethodCallHandler(_settings, null);
    sut.use = SurfaceUse.thumb;
    await pumpEventQueue();

    expect(logger.errors, hasLength(1));
  });
}
