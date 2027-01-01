part of 'pages.dart';

/// About the files on the server: _fileActions in the client. The most dangerous comes last.
extension _ItemFiles on _ItemActions {
  List<_Option> get files {
    final Profile(:isAdministrator, :canManageSubtitles) = session.profile;
    final version = findOwnVersion(item);
    return [
      if (item.mediaSources.isNotEmpty)
        _option(t('media_info'), () => app.mediaInfo(session, item, page), icon: 'info'),
      if (version != null && canManageSubtitles && item.canFindSubtitles)
        _option(t('search_subtitles'), () => _chooseLanguage(version), icon: 'subtitles'),
      if (version != null && isAdministrator && version.subtitleFiles.isNotEmpty)
        _option(t('delete_subtitles'), () => _chooseFile(version), icon: 'subtitles'),
      if (isAdministrator && item.canRefresh) _option(t('refresh'), _refresh, icon: 'refresh'),
      if (isAdministrator && item.mediaSources.any((source) => source.type == MediaSourceType.grouping))
        _option(t('split_versions'), _split, icon: 'versions'),
      if (item.canDelete ?? false) _option(t('delete'), _delete, icon: 'delete'),
    ];
  }

  void _chooseLanguage(MediaSourceInfo version) {
    final Session(:profile, :subtitles) = session;
    final title = t('search_subtitles');
    final selected = subtitles.lastLanguage ?? profile.subtitleLanguage.value;
    final drawer = _Drawer(page);
    unawaited(
      drawer.load(
        title,
        () => session.languages.getAll(
          likely: {profile.audioLanguage.value, profile.subtitleLanguage.value, reading.value.language.language},
        ),
        (all) {
          final codes = [for (final language in all) language.threeLetterISOLanguageName!];
          final at = codes.indexOf(selected ?? '');
          drawer.ask(
            title,
            [
              for (final (index, language) in all.indexed)
                _option(language.displayName ?? codes[index], () => _search(version, codes[index])),
            ],
            chosen: {at},
            focus: max(0, at),
          );
        },
      ),
    );
  }

  void _search(MediaSourceInfo version, String language) {
    final drawer = _Drawer(page);
    final title = t('search_subtitles');
    unawaited(
      drawer.load(
        title,
        () => session.subtitles.find(version, language),
        (results) => results.isEmpty
            ? drawer.say(title, t('nothing_found'))
            : drawer.ask(title, [
                for (final result in results)
                  _option(result.name ?? '', () => unawaited(_fetch(version, result)), detail: describeFound(result)),
              ]),
      ),
    );
  }

  Future<void> _fetch(MediaSourceInfo version, RemoteSubtitleInfo found) async {
    void say(String text) {
      if (app.session == session) app.toasts.show(text, subject: 'subtitles');
    }

    say(t('subtitles_fetching'));
    try {
      say(await session.subtitles.add(item, version, found) ? t('subtitles_added') : t('subtitles_late'));
    } on Exception catch (error, stack) {
      app.platform.log.error('The subtitles did not come', error, stack);
      say(t('subtitles_refused'));
    }
  }

  void _chooseFile(MediaSourceInfo version) {
    final names = nameTracks(version.subtitleStreams);
    _Drawer(page).ask(t('delete_subtitles'), [
      for (final file in version.subtitleFiles)
        _option(
          describeTrack(names[file.index]!),
          () => _deleteFile(version, file, describeTrack(names[file.index]!)),
          detail: file.path?.split(RegExp(r'[/\\]')).last,
        ),
    ]);
  }

  void _deleteFile(MediaSourceInfo version, MediaStream file, String name) => _askToDelete(
    name,
    plural('delete_detail_versions', 1),
    () => _change(() => session.editor.deleteSubtitles(version.id!, file.index!), done: t('deleted', {'name': name})),
  );

  void _refresh() => _Drawer(page).ask(t('refresh'), [
    for (final kind in RefreshKind.values)
      _option(
        describeRefresh(kind),
        () => unawaited(_attempt(page, () => session.editor.refresh(item.id!, kind), done: t('refresh_started'))),
      ),
  ]);

  void _split() => _ask(
    page,
    t('split_versions_question', {'count': item.mediaSources.length}),
    detail: t('split_versions_detail'),
    answers: [(t('split_versions'), () => _change(() => session.editor.splitVersions(item.id!))), (t('cancel'), () {})],
  );

  /// The page about it goes with it.
  void _delete() {
    final name = nameWhole(item);
    _askToDelete(
      name,
      describeLoss(item),
      () => unawaited(
        _alter(
          page,
          () => session.editor.delete(item.id!),
          onGone ?? (_isOwnPage ? page.back : renew),
          done: t('deleted', {'name': name}),
        ),
      ),
    );
  }

  /// The remote starts on the first answer, and this cannot be undone.
  void _askToDelete(String name, String detail, Action onYes) => _ask(
    page,
    t('delete_question', {'name': name}),
    detail: detail,
    answers: [(t('keep'), () {}), (t('delete'), onYes)],
  );
}

extension MediaInfo on App {
  /// What is in the files of an item, for when it matters which codec or bitrate they have.
  void mediaInfo(Session session, BaseItemDto item, Page over) =>
      _tellOn(_above(over, 'story'), item.name ?? '', (text) {
        for (final (:title, :facts) in describeMedia(item, hasPath: session.profile.isAdministrator)) {
          final part = add(text, 'story-part');
          if (title != null) add(part, 'type-heading', title);
          _addFacts(part, facts);
        }
      }, resume: _resumeOver(over, (page) => mediaInfo(session, item, page)));
}
