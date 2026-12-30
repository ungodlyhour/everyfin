import 'dart:convert';

import 'package:core/core.dart';

/// The synchronous calls and the two operations that take the player until they answer.
abstract interface class AvPlay {
  void open(String address);
  void setListener(AvListener listener);
  void setDisplayRect(AvRect rect);
  void setDisplayMethod(String mode);
  void setSilentSubtitle(bool silent);
  void prepareAsync(void Function() ready, void Function(String) failed);
  void seekTo(int milliseconds, void Function() there, void Function(String) failed);
  void play();
  void pause();
  void stop();
  void close();
  int getDuration();
  int getCurrentTime();
  String getStreamingProperty(String name);
  List<AvTrack> getTotalTrackInfo();
  List<AvTrack> getCurrentStreamInfo();
  void setSelectTrack(String type, int index);
  String errorName(Object error);
}

/// Each open gets its own listener, even after a spell in the background.
class AvListener {
  const AvListener({
    required this.buffering,
    required this.time,
    required this.completed,
    required this.error,
    required this.subtitle,
    required this.resized,
  });

  final void Function(bool) buffering;
  final void Function(int) time;
  final void Function() completed;
  final void Function(String) error;
  final void Function(int duration, String text, bool isPicture) subtitle;
  final void Function() resized;
}

class AvTrack {
  AvTrack(this.type, this.index, String? extra) {
    if (extra == null) return;
    try {
      if (jsonDecode(extra) case final Map<String, dynamic> fields) {
        _fields = fields;
      }
    } on FormatException {
      // Keep its place even if the TV said nothing about it.
    }
  }

  final String type;
  final int index;
  Map<String, dynamic> _fields = const {};

  String? _field(String name) => _fields[name]?.toString();
  int? _number(String name) => int.tryParse(_field(name) ?? '');
  String? get language => _field('language');
  String? get _code => _field('fourCC')?.trim().toUpperCase();

  double? get aspectRatio {
    final width = _number('Width') ?? 0;
    final height = _number('Height') ?? 0;
    return width > 0 && height > 0 ? width / height : null;
  }

  PlayedSound get sound => (
    codec: switch (_code) {
      'AACL' || 'AACH' || 'AAC' || 'MP4A' => 'aac',
      'AC-3' || 'AC3' => 'ac3',
      'EC-3' || 'EAC3' => 'eac3',
      _ => null,
    },
    channels: _number('channels'),
    sampleRate: _number('sample_rate'),
  );

  InnerTrack get subtitle => (
    language: _field('track_lang') ?? _field('language'),
    kind: switch (_code) {
      'SRT' || 'SUBRIP' || 'UTF8' || 'TEXT' || 'TX3G' || 'WVTT' || 'WEBVTT' || 'VTT' || 'TTML' => SubtitleKind.text,
      _ => null,
    },
  );
}

typedef AvRect = ({int x, int y, int width, int height});

const fullScreen = (x: 0, y: 0, width: 1920, height: 1080);

/// Both ends are rounded in the TV's coordinates, so adjacent areas still meet.
AvRect? pageRect({
  required double left,
  required double top,
  required double width,
  required double height,
  required double pageWidth,
  required double pageHeight,
}) {
  if (pageWidth <= 0 || pageHeight <= 0 || width <= 0 || height <= 0) return null;
  int across(double x) => (x * fullScreen.width / pageWidth).clamp(0, fullScreen.width).round();
  int down(double y) => (y * fullScreen.height / pageHeight).clamp(0, fullScreen.height).round();
  final (x, y) = (across(left), down(top));
  final (w, h) = (across(left + width) - x, down(top + height) - y);
  return w > 0 && h > 0 ? (x: x, y: y, width: w, height: h) : null;
}

/// Some DVDs and channels count pixels that are wider than they are tall.
AvRect fitPicture(AvRect frame, double ratio) {
  final wide = ratio > frame.width / frame.height;
  final w = wide ? frame.width : (frame.height * ratio).round().clamp(1, frame.width);
  final h = wide ? (frame.width / ratio).round().clamp(1, frame.height) : frame.height;
  return (x: frame.x + (frame.width - w) ~/ 2, y: frame.y + (frame.height - h) ~/ 2, width: w, height: h);
}
