import 'core.dart';
import 'format.dart';
import 'words.dart';

/// `Custom: AV1 · 1080p · 4 Mbps`, or what it is called where nobody has put it together.
String describeQuality(Quality quality) => switch (quality) {
  Quality(:final CustomQuality custom) => t('quality_custom_is', {'parts': describeCustom(custom)}),
  Quality(isAutomatic: true) => t('quality_automatic'),
  Quality(:final int most) => t('quality_up_to', {'rate': formatBitrate(most)}),
  _ => t('best_quality'),
};

/// `4K`, or `1080p`.
String formatLines(int lines) => lines == lineSteps.first ? '4K' : '${lines}p';

/// `AV1 · 1080p · 3 Mbps`, of what comes or is here. Leaves out what nobody knows.
String describeFacts(StreamFacts facts) => _join(facts.codec, facts.lines, facts.bitrate);

/// The same of several titles: each codec and each size once. The bitrate is only there where it is one for all of them.
String describeAllFacts(Iterable<StreamFacts> all, {bool isBitrateSaid = true}) {
  final codecs = {for (final facts in all) ?facts.codec};
  final lines = {for (final facts in all) ?facts.lines}.toList()..sort((a, b) => b.compareTo(a));
  final rates = {
    for (final facts in all)
      if (facts.bitrate case final int rate) formatBitrate(rate),
  };
  return [
    if (codecs.isNotEmpty) codecs.map(formatCodec).join(', '),
    if (lines.isNotEmpty) lines.map(formatLines).join(', '),
    // The number and its unit stay in one line.
    if (isBitrateSaid && rates.length == 1) rates.single.replaceAll(' ', '\u00a0'),
  ].join(' · ');
}

/// The same of what somebody has put together, without what is left as it is.
String describeCustom(CustomQuality custom) => _join(custom.codec, custom.lines, custom.most);

String _join(String? codec, int? lines, int? bitrate) => [
  if (codec != null) formatCodec(codec),
  if (lines != null) formatLines(lines),
  if (bitrate != null) formatBitrate(bitrate),
].join(' · ');
