import 'package:flutter/widgets.dart';

/// Facts with dots between them, such as `3 episodes · 198 MB · H.264`, for wherever they may go on in another line. That
/// never begins with a dot, and a number stays in one line with what it counts. All other texts are as they always are.
class DetailText extends Text {
  const DetailText(super.data, {super.key, super.style, super.maxLines, super.overflow, super.textAlign});

  static const _dot = '·';
  static final _held = RegExp(' +(?=$_dot)|(?<=\\d) (?=\\p{L})', unicode: true);

  /// The same words with spaces at which no line ends. Whoever measures them measures these.
  static String hold(String details) => details.contains(_dot)
      ? details.replaceAllMapped(_held, (spaces) => '\u00a0' * (spaces.end - spaces.start))
      : details;

  /// Builds what another text would, and not that text itself. Whoever looks for these words finds them once.
  @override
  Widget build(BuildContext context) =>
      Text(hold(data!), style: style, maxLines: maxLines, overflow: overflow, textAlign: textAlign).build(context);
}
