part of 'pages.dart';

/// A [line] of this [length] that is longer than its [room] moves along with the [button] on it, which stands in the middle
/// as far as the line reaches: ButtonRow in the client.
void _moveAlong(web.HTMLElement line, web.HTMLElement button, {required int room, required int length}) {
  final middle = button.offsetLeft + (button.offsetWidth - room) / 2;
  line.style.transform = 'translateX(-${middle.clamp(0, max(0, length - room)).round()}px)';
}
