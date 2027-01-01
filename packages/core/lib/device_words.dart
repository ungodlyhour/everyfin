import 'core.dart';
import 'format.dart';
import 'words.dart';

/// What the server may make of a picture and its sound at most. Null is for as it is in the file.
const convertedWidths = [null, 3840, 1920, 1280, 854, 640];
const convertedChannels = [null, 1, 2, 6, 8];

String describeConvertedWidth(int? width) => switch (width) {
  null => t('as_the_file'),
  3840 => '4K',
  final int width => '${width * 9 ~/ 16}p',
};

String describeConvertedChannels(int? channels) => switch (channels) {
  null => t('as_the_file'),
  1 => t('mono'),
  2 => t('stereo'),
  final int channels => '${channels - 1}.1',
};

/// An empty one leaves it to the server.
String describeConvertedCodec(String codec) => codec.isEmpty ? t('automatic') : formatCodec(codec);

String describeVideoSupport(VideoSupport video) => [
  t('up_to', {'size': '${video.maxWidth} × ${video.maxHeight}'}),
  if (video.rates.lastOrNull case final RateLimit rate) '${rate.perSecond} fps',
  t('info_bits', {'count': video.maxBitDepth}),
  if (video.ranges.length > 1) 'HDR',
].join('  ·  ');
