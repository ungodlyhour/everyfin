/// What a server with our plugin is to make of a file while nobody watches: what a film is to become, and never how. The
/// README.md in plugin/Everyfin/Downloads describes it.
class NightWish {
  const NightWish({
    required this.source,
    required this.codec,
    required this.bitrate,
    required this.soundCodecs,
    required this.channels,
    this.width,
    this.height,
    this.sound,
  });

  /// What [toJson] made. Null for anything else.
  static NightWish? fromJson(Object? json) => switch (json) {
    {
      'source': final String source,
      'codec': final String codec,
      'bitrate': final int bitrate,
      'soundCodecs': final List<Object?> soundCodecs,
      'channels': final int channels,
    } =>
      NightWish(
        source: source,
        codec: codec,
        bitrate: bitrate,
        soundCodecs: [...soundCodecs.whereType<String>()],
        channels: channels,
        width: json['width'] as int?,
        height: json['height'] as int?,
        sound: json['sound'] as int?,
      ),
    _ => null,
  };

  /// The version of the title.
  final String source;
  final String codec;

  /// The most bits a second, of the picture and the sound together.
  final int bitrate;

  /// Those that stay as they are, as this device plays them.
  final List<String> soundCodecs;
  final int channels;

  /// How large the picture is at most. Null for as large as it is.
  final int? width;
  final int? height;

  /// The track whose sound is wanted, by its index. Null for a video without sound.
  final int? sound;

  /// The same with the track that has another index by now.
  NightWish withSound(int? sound) => NightWish(
    source: source,
    codec: codec,
    bitrate: bitrate,
    soundCodecs: soundCodecs,
    channels: channels,
    width: width,
    height: height,
    sound: sound,
  );

  Map<String, Object?> toJson() => {
    'source': source,
    'codec': codec,
    'bitrate': bitrate,
    'width': width,
    'height': height,
    'sound': sound,
    'soundCodecs': soundCodecs,
    'channels': channels,
  };
}
