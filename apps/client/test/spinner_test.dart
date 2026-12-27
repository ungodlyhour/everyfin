import 'package:client/components/spinner.dart';
import 'package:client/constants.dart';
import 'package:client/theme.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> show(WidgetTester tester, Spinner spinner) => tester.pumpWidget(Center(child: spinner));

  final fins = find.descendant(of: find.byType(Spinner), matching: find.byType(CustomPaint));

  /// What each fin looks like now, the smallest first.
  List<Color> coloursOf(WidgetTester tester) {
    final canvas = TestRecordingCanvas();
    tester.widget<CustomPaint>(fins).painter!.paint(canvas, const Size.square(48));
    return [
      for (final call in canvas.invocations)
        if (call.invocation.memberName == #drawPath) (call.invocation.positionalArguments[1] as Paint).color,
    ].reversed.toList();
  }

  testWidgets('a short wait shows nothing and costs no picture', (tester) async {
    await show(tester, const Spinner());

    await tester.pump(spinnerDelay - const Duration(milliseconds: 1));

    expect(fins, findsNothing);
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester.getSize(find.byType(Spinner)), const Size.square(48));
  });

  testWidgets('what was there stays until then', (tester) async {
    await show(tester, const Spinner(meanwhile: SizedBox(key: Key('pause'))));
    expect(find.byKey(const Key('pause')), findsOneWidget);

    await tester.pump(spinnerDelay);

    expect(find.byKey(const Key('pause')), findsNothing);
    expect(fins, findsOneWidget);
  });

  testWidgets('the light goes from the smallest fin to the largest, round after round', (tester) async {
    await show(tester, const Spinner());
    await tester.pump(spinnerDelay);

    for (var round = 0; round < 2; round++) {
      final brightest = [(light: 0.0, at: 0), (light: 0.0, at: 0), (light: 0.0, at: 0)];
      for (var at = 0; at < FinsPainter.round.inMilliseconds; at += 20) {
        for (final (index, colour) in coloursOf(tester).indexed) {
          final light = colour.computeLuminance();
          if (light > brightest[index].light) brightest[index] = (light: light, at: at);
        }
        await tester.pump(const Duration(milliseconds: 20));
      }

      expect(brightest[0].at, lessThan(brightest[1].at));
      expect(brightest[1].at, lessThan(brightest[2].at));
    }
  });

  testWidgets('one colour for all still tells them apart', (tester) async {
    await show(tester, const Spinner(color: Palette.onFocus));
    await tester.pump(spinnerDelay);

    final colours = coloursOf(tester);

    expect(colours.map((colour) => colour.withValues(alpha: 1)), everyElement(Palette.onFocus));
    expect(colours.map((colour) => colour.a).toSet(), hasLength(3));
  });
}
