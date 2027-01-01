part of 'pages.dart';

String _describeCareProblem(Exception error) =>
    error is RequestRejected && error.statusCode == 404 ? t('care_gone') : _explain(error);

extension Caring on App {
  /// The home page of somebody whom this person looks after, or a place there for a [title]: openCare in the client. The
  /// page for a title can lie [over] another one.
  Future<void> openCare(Session session, Action back, {BaseItemDto? title, Page? over}) async {
    final page = current!;
    final care = session.care;
    final mine = title == null ? null : CarePerson(care.me, session.account.userName);
    final people = await _hold(page, () => care.findPeople(mine: mine), describe: _describeCareProblem);
    if (people == null) return;
    if (people.isEmpty) {
      unawaited(session.plugin.ask());
      return _notice(page, t('care_none'));
    }

    Future<void> visit(CarePerson person) async {
      final shown = await _hold(page, () => care.home.read(person.id), describe: _describeCareProblem);
      if (shown == null) return;
      final visit = CareVisit(care, person, shown);
      title == null
          ? _CareOverview(this, session, visit, back).show()
          : _CarePut(this, session, visit, back, title: title, over: over).show();
    }

    if (people.length == 1) return visit(people.single);
    _Drawer(page).ask(title == null ? t('care_people') : t('care_whom'), [
      for (final person in people)
        person.id == care.me
            ? _option(t('care_mine'), () => visit(person), icon: 'home')
            : _option(person.name, () => visit(person), icon: 'person'),
    ]);
  }

  Future<void> tellHelpers(Session session) async {
    final page = current!;
    final helpers = await _hold(page, session.care.helpers);
    if (helpers == null) return;
    _ask(page, t('care_my_helpers'), detail: helpers.join('\n'), answers: [(t('ok'), () {})]);
  }
}

/// The places of a page as a helper has them: SixPlaces of care in the client. Each keeps its picture for as long as the
/// same is there.
class _CarePlaces {
  _CarePlaces(web.Element parent, this.session) {
    final root = add(parent, 'care-places');
    boxes = [for (var number = 1; number <= 6; number++) add(root, 'care-place')];
  }

  final Session session;
  late final List<web.HTMLElement> boxes;
  final _drawn = <int, Object>{};

  /// The [title] stands where it was [chosen] to go.
  void draw(SimplePage page, {int? chosen, BaseItemDto? title}) {
    for (final (index, place) in page.places.indexed) {
      final isChosen = place.number == chosen;
      final shown = isChosen
          ? title
          : place.isCarryOn
          ? null
          : place.title;
      final name = shown?.name ?? placeName(place, helper: true);
      final now = (shown?.id, name, isChosen, place.isCarryOn);
      if (_drawn[index] == now) continue;
      _drawn[index] = now;
      final box = boxes[index];
      _release(box);
      box.classList.toggle('chosen', isChosen);
      final inside = add(box, 'care-inside');
      if (shown == null) {
        add(inside, 'care-sign glyph ${place.isCarryOn ? 'play' : 'add'}');
      } else {
        _carePicture(inside, session, shown);
      }
      add(inside, 'care-shade');
      add(inside, 'care-name type-heading', name);
      if (isChosen) add(inside, 'care-check glyph check');
    }
  }

  void remove() => boxes.forEach(_release);

  void _release(web.HTMLElement box) {
    box.querySelector('img')?.removeAttribute('src');
    box.textContent = '';
  }
}

void _carePicture(web.HTMLElement parent, Session session, BaseItemDto item) {
  final frame = add(parent, item.isTvChannel ? 'care-picture whole' : 'care-picture');
  if (item.channelLogo ?? item.wide ?? item.poster case final art?) {
    picture(frame, art, session, pixels(frame.clientWidth), pixels(frame.clientHeight));
  } else {
    add(frame, 'glyph ${_iconOf(item)}').style.fontSize = 'calc(${frame.clientHeight}px * var(--missingShare))';
  }
}

/// iconOf in the client.
String _iconOf(BaseItemDto item) => switch (item.collectionType) {
  CollectionType.movies => 'movie',
  CollectionType.tvshows || CollectionType.livetv => 'liveTv',
  CollectionType.boxsets => 'collection',
  CollectionType.playlists => 'queue',
  CollectionType.music || CollectionType.musicvideos => 'music',
  CollectionType.books => 'book',
  CollectionType.homevideos || CollectionType.photos => 'photo',
  _ => switch (item.type) {
    BaseItemKind.collectionFolder || BaseItemKind.userView || BaseItemKind.folder => 'folder',
    BaseItemKind.boxSet => 'collection',
    BaseItemKind.playlist => 'queue',
    BaseItemKind.musicAlbum => 'album',
    BaseItemKind.book => 'book',
    BaseItemKind.photoAlbum => 'photo',
    BaseItemKind.tvChannel => 'liveTv',
    _ => 'movie',
  },
};
