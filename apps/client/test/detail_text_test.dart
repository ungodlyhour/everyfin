import 'package:client/components/button_tiles.dart';
import 'package:client/components/detail_text.dart';
import 'package:client/components/option_menu.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// What stands in each line of it.
List<String> linesOf(RenderParagraph paragraph) {
  final text = paragraph.text.toPlainText();
  final lines = <double, String>{};
  for (var at = 0; at < text.length; at++) {
    for (final box in paragraph.getBoxesForSelection(TextSelection(baseOffset: at, extentOffset: at + 1))) {
      lines[box.top] = '${lines[box.top] ?? ''}${text[at]}';
    }
  }
  return [for (final line in lines.values) line.replaceAll('\u00a0', ' ').trim()];
}

void main() {
  Future<void> show(WidgetTester tester, String details, {required double width}) => tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: SizedBox(
          width: width,
          child: DetailText(details, style: const TextStyle(fontSize: 10)),
        ),
      ),
    ),
  );

  // Every letter is ten wide here.
  for (final (width, details, lines) in [
    (220.0, '3 episodes · H.264 · 2.2 Mbps', ['3 episodes · H.264 ·', '2.2 Mbps']),
    (185.0, '3 episodes · H.264 · 2.2 Mbps', ['3 episodes ·', 'H.264 · 2.2 Mbps']),
    (265.0, '3 episodes · H.264 · 2.2 Mbps', ['3 episodes · H.264 ·', '2.2 Mbps']),
    (170.0, 'Off  ·  Never by itself', ['Off  ·  Never by', 'itself']),
    (60.0, 'Off  ·  Never', ['Off  ·', 'Never']),
    (400.0, '3 episodes · H.264 · 2.2 Mbps', ['3 episodes · H.264 · 2.2 Mbps']),
  ]) {
    testWidgets('no line begins with a dot when "$details" has $width', (tester) async {
      await show(tester, details, width: width);
      expect(linesOf(tester.renderObject(find.byType(RichText))), lines);
    });
  }

  testWidgets('is found by the words it was given', (tester) async {
    await show(tester, '2 of 3 · 1 min', width: 400);
    expect(find.text('2 of 3 · 1 min'), findsOneWidget);
  });

  testWidgets('a button and a choice are as high as they say, wherever their words break', (tester) async {
    const label = 'Your own words · 3 GB';
    const detail = '3 episodes · H.264 · 2.2 Mbps';
    const option = Option<Object?>(value: null, label: label, detail: detail);
    for (var width = 160.0; width < 400; width += 10) {
      late double button;
      late double row;
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Builder(
            builder: (context) {
              button = BroadButton.measure(label, wide: width, around: context);
              row = OptionRow.measure(option, context, width: width, iconWidth: 0, isSelected: false).height;
              return Center(
                child: SizedBox(
                  width: width,
                  child: Column(
                    children: [
                      const BroadButton(label: label, icon: SizedBox(width: 22), isFocused: false),
                      SizedBox(
                        height: row,
                        child: const OptionRow(option: option, isFocused: false, isSelected: false, isWrapping: true),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      );
      expect(tester.takeException(), isNull, reason: '$width');
      expect(tester.getSize(find.byType(BroadButton)).height, button, reason: '$width');
    }
  });
}
