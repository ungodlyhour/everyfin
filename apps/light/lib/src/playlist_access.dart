part of 'pages.dart';

extension PlaylistAccessPage on App {
  /// Says who can see a playlist and who can change it: openPlaylistSharing in the client.
  void playlistAccess(Session session, BaseItemDto playlist, Action back) {
    final Playlists(:getAccess, :getPeople, :setPublic, :share) = session.playlists;
    final id = playlist.id!;
    load(
      () async {
        final access = await getAccess(id);
        return (access, access.isOwner ? await getPeople() : const <UserDto>[]);
      },
      (answer) {
        var (access, people) = answer;
        void change(_PlayingOptions panel, Future<void> Function() work) => unawaited(
          _alter(panel.page, () async {
            await work();
            access = await getAccess(id);
          }, panel.done),
        );

        _Option rowOf(_PlayingOptions panel, UserDto person) {
          final right = access.rightOf(person.id!);
          final name = person.name ?? '';
          return _option(
            name,
            () => panel.choose(name, access.rights, right, describeRight, (choice) {
              if (choice != right) change(panel, () => share(id, userId: person.id!, right: choice));
            }),
            chosen: describeRight(right),
            leadsOn: true,
          );
        }

        _Settings(this, session, back)._alone(
          t('playlist_access_title', {'name': playlist.name ?? ''}),
          back,
          (panel) => [
            _group([
              _option(
                t('playlist_everyone'),
                () => change(panel, () => setPublic(id, isPublic: !access.isPublic)),
                detail: t('playlist_everyone_about'),
                isOn: access.isPublic,
              ),
              for (final person in people) rowOf(panel, person),
            ]),
          ],
        );
      },
      back,
    );
  }
}
