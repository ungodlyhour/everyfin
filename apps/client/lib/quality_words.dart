import 'dart:math';

import 'package:core/core.dart';
import 'package:core/quality_words.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'format.dart';
import 'i18n.dart';

export 'package:core/quality_words.dart';

/// Why something else comes of [file] than the [chosen] quality, in a sentence. [facts] are of what does come.
String describeGap(QualityGap gap, {required Quality chosen, required MediaSourceInfo file, StreamFacts? facts}) {
  final StreamFacts(lines: ownLines, bitrate: ownBitrate) = readFacts(file);
  final codec = {'codec': formatCodec(chosen.custom?.codec ?? '')};
  return switch (gap) {
    QualityGap.notAllowed => t('gap_not_allowed'),
    QualityGap.impossible => t('gap_impossible'),
    QualityGap.codecSwitchedOff => t('gap_codec_off', {...codec, 'other': formatCodec(facts?.codec ?? '')}),
    QualityGap.codecNotPlayed => t('gap_codec_unplayed', codec),
    QualityGap.codecNotInChannels => t('gap_codec_channels', codec),
    QualityGap.fewerLines => t('gap_fewer_lines', {
      'rate': formatBitrate(chosen.most ?? 0),
      'lines': formatLines(min(chosen.custom?.lines ?? ownLines ?? 0, ownLines ?? 0)),
      'made': formatLines(facts?.lines ?? 0),
    }),
    QualityGap.fileIsSmaller => t('gap_smaller', {'lines': formatLines(ownLines ?? 0)}),
    QualityGap.fileHasFewerBits => t('gap_fewer_bits', {'rate': formatBitrate(ownBitrate ?? 0)}),
  };
}

/// What so many bits a second take in an hour, `1.8 GB an hour`, for whoever does not think in those.
String describeHour(int bitrate) => t('data_an_hour', {'size': formatHour(bitrate)});

/// `1.8 GB`, see [describeHour].
String formatHour(int bitrate) => formatSize(bitrate * Duration.secondsPerHour ~/ 8);

/// `AV1 · 1080p · 3 Mbps` of a file that is on this device. Null where nobody knows.
String? describeHere(MediaSourceInfo file) => switch (findFacts(file)) {
  final StreamFacts facts when describeFacts(facts).isNotEmpty => describeFacts(facts),
  _ => null,
};

/// What a file has less of than somebody allows. Nobody needs to hear that of one that comes as it is, nor of one among
/// others.
const _ofFile = {QualityGap.fileIsSmaller, QualityGap.fileHasFewerBits};

/// What comes of the [chosen] quality for [all] of these files, one sentence each: first what it will be, and then why that
/// is something else. Each of these is about the first file that it is true of.
List<String> describeForecast(List<FileForecast> all, {required Quality chosen, required bool isAdministrator}) {
  final forecast = QualityForecast.sumUp(all);
  final QualityForecast(:facts, :delivery, :gaps, :isAsItIs) = forecast;
  final isOfFileSaid = all.length == 1 && !isAsItIs;
  final isRefused = gaps.contains(QualityGap.notAllowed) || gaps.contains(QualityGap.impossible);
  final words = facts == null ? null : {'facts': _describeForeseen(forecast, facts)};
  return [
    if (all.first.file.isInfiniteStream ?? false)
      t('forecast_channel')
    else if (words != null)
      switch (delivery) {
        Delivery.original => t(isRefused ? 'forecast_file' : 'forecast_already', words),
        Delivery.repackaged => t('forecast_picture_kept', words),
        Delivery.converted => t('forecast_made', words),
      }
    else
      t('custom_silent'),
    for (final gap in QualityGap.values)
      if (all.where((it) => it.forecast.gaps.contains(gap)).firstOrNull case (
        :final forecast,
        :final file,
      ) when isOfFileSaid || !_ofFile.contains(gap))
        describeGap(gap, chosen: chosen, file: file, facts: forecast.facts),
    if (gaps.contains(QualityGap.codecSwitchedOff) && isAdministrator) t('gap_codec_where'),
    if (all.any(_losesHdr)) t('forecast_no_hdr'),
  ];
}

bool _losesHdr(FileForecast it) =>
    it.forecast.delivery == Delivery.converted && it.file.videoStream?.videoRange == VideoRange.hdr;

/// The numbers are guesses, unless they are those of the file. Each of them stays in one line with its unit.
String _describeForeseen(QualityForecast forecast, StreamFacts facts) => [
  describeFacts(facts.withBitrate(null)),
  for (final number in [
    if (facts.bitrate case final int bitrate) formatBitrate(bitrate),
    if (forecast.size case final int size) formatSize(size),
  ])
    (forecast.isAsItIs ? number : t('download_about', {'size': number})).replaceAll(' ', '\u00a0'),
].where((part) => part.isNotEmpty).join(' · ');
