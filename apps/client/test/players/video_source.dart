/// Hands out the videos of `tool/make_test_videos.sh` to a player that is tried with them. It misbehaves where a test wants that.
/// See `VideoServer`. A page in a browser cannot be a server, so there it is a program beside it, see `far_videos.dart`.
abstract interface class VideoSource {
  /// Never answers.
  static const silent = 'silent';

  // The names of films in any kind of file, to be asked for with the ending of that.

  /// Ends the connection halfway through a film, and has no more of it after that.
  static const cut = 'cut';

  /// Ends the connection halfway through a film, and goes on when it is asked again.
  static const interrupted = 'interrupted';

  /// Falls silent halfway through a film, without ending the connection. What comes before that takes two seconds.
  static const stalled = 'stalled';

  /// The video that is still being made, with its pieces and the file behind the list where a Jellyfin server has them.
  static const grown = 'grown/live.m3u8';
  static const grownFile = 'grown/hls/live/live.m3u8';

  /// How many pieces there are by now of the video that is still being made.
  abstract int pieces;

  /// Whether it has nothing any more for whoever asks from now on.
  abstract bool isEmpty;

  /// How many times it was asked for something, or for what goes by a [name].
  Future<int> countAsked([String? name]);

  Uri find(String name);

  Future<void> close();
}

/// Starts one. When it is not [isTrusted] it has a certificate that nobody vouches for.
typedef Serve = Future<VideoSource> Function({bool isTrusted});
