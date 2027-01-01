import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

import 'fakes.dart';

void main() {
  const chapter = Artwork(itemId: 'film', type: ImageType.chapter, tag: 'c', index: 2);
  const poster = Artwork(itemId: 'film', type: ImageType.primary, tag: 'p');

  /// What a server makes of a picture. It overlooks `fillWidth` where it has no note of how large the picture is, which goes
  /// for every chapter, and then sends all of it.
  int getSentWidth(Uri uri, {required int original, required bool isNoted}) {
    final wanted = uri.queryParameters['maxWidth'] ?? (isNoted ? uri.queryParameters['fillWidth'] : null);
    return wanted == null ? original : int.parse(wanted);
  }

  for (final (what, artwork, isNoted) in [('chapter', chapter, false), ('poster', poster, true)]) {
    test('the picture of a $what comes as wide as it is asked for', () {
      final uri = artwork.uri(FakeServer({}).client(), width: 400);

      expect(getSentWidth(uri, original: 3840, isNoted: isNoted), 400);
    });
  }

  test('a poster keeps the address under which devices have it', () {
    final uri = poster.uri(FakeServer({}).client(), width: 400);

    expect(uri.path, '/Items/film/Images/Primary');
    expect(uri.queryParameters, {'tag': 'p', 'fillWidth': '400', 'quality': '90'});
  });

  test('within a size it is still the picture of that chapter', () {
    Uri find(Artwork artwork) => artwork.uriWithin(FakeServer({}).client(), width: 400, height: 225);

    expect(find(chapter).path, '/Items/film/Images/Chapter/2');
    expect(find(poster).path, '/Items/film/Images/Primary');
    expect(find(chapter).queryParameters, {'tag': 'c', 'maxWidth': '400', 'maxHeight': '225', 'quality': '90'});
  });
}
