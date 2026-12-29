import 'dart:async';
import 'dart:math';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../../app.dart';
import '../../components/artwork_image.dart';
import '../../components/button_row.dart';
import '../../components/load_view.dart';
import '../../components/question.dart';
import '../../components/room.dart';
import '../../components/toasts.dart';
import '../../i18n.dart';
import '../../icons.dart';
import '../../scope.dart';
import '../../theme.dart';
import '../attempt.dart';
import '../books/book_screen.dart';
import '../live_tv/live_tv_actions.dart';
import '../photos/photo_viewer.dart';
import '../play_item.dart';
import 'everything.dart';
import 'large_buttons.dart';
import 'places.dart';

bool hasSimpleTitle(BaseItemDto item) =>
    !item.isMissing &&
    (item.isVideo ||
        switch (item.type) {
          BaseItemKind.series ||
          BaseItemKind.musicAlbum ||
          BaseItemKind.playlist ||
          BaseItemKind.photoAlbum ||
          BaseItemKind.book => true,
          _ => false,
        });

Future<bool> startPlace(BuildContext context, SimplePlace place) =>
    startTitle(context, place.start!, from: place.position, photos: place.action == SimpleAction.photos);

/// Starts exactly the item that was shown. A single episode goes through play so the following ones join its queue.
Future<bool> startTitle(BuildContext context, BaseItemDto item, {Duration? from, bool photos = false}) async {
  final session = SessionScope.of(context);
  final player = session.player;
  if (photos || item.type == BaseItemKind.photoAlbum) {
    final pictures = session.photos;
    unawaited(openPhotos(context, load: () => pictures.reelOf(pictures.query(parentId: item.id, isRecursive: true))));
    return true;
  }
  if (item.type == BaseItemKind.book) {
    openBook(context, item);
    return true;
  }
  if (!session.profile.canPlayMedia) {
    ServicesScope.of(context).toasts.show(Toast(t('error_not_allowed')));
    return false;
  }
  if (item.isTvChannel) return watchChannel(context, item);
  if (item.isVideo) {
    final position = from ?? (item.isPlayed ? Duration.zero : item.resumePosition);
    return player.play(item, from: player.getResumePoint(item, position));
  }
  if (!item.canPlay) return false;
  return playItem(context, item);
}

class SimpleTitle extends StatelessWidget {
  const SimpleTitle({super.key, required this.card});

  final BaseItemDto card;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Palette.background,
    child: LoadView(
      load: () => SessionScope.of(context).library.getItem(card.id!),
      placeholder: _body(context, card),
      isPulled: false,
      builder: _body,
    ),
  );

  Widget _body(BuildContext context, BaseItemDto item) {
    final room = Room.of(context);
    final wide = room.isAmple;
    final series = item.type == BaseItemKind.series;
    final facts = [
      if (item.runtime case final Duration length when !series) plural('minutes', max(1, length.inMinutes)),
      ?item.productionYear?.toString(),
    ].join(', ');
    final primary = switch (item.type) {
      BaseItemKind.book => t('read'),
      BaseItemKind.musicAlbum || BaseItemKind.playlist => t('play'),
      BaseItemKind.photoAlbum => t('photos'),
      _ => t('watch'),
    };
    void open(Widget page) => unawaited(Navigator.of(context).push(screenRoute<void>(page, hasPerson: false)));
    return Stack(
      fit: StackFit.expand,
      children: [
        ArtworkImage(artwork: item.backdrop ?? item.wide ?? item.poster, width: MediaQuery.widthOf(context)),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: AlignmentDirectional.centerStart,
              end: AlignmentDirectional.centerEnd,
              colors: [
                const Color(0xF5000000),
                Color(wide ? 0xB3000000 : 0x99000000),
                Color(wide ? 0x33000000 : 0x80000000),
              ],
              stops: const [0, .44, 1],
            ),
          ),
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Palette.clear, Palette.scrim],
              stops: [.52, 1],
            ),
          ),
        ),
        Padding(
          padding: Room.marginsOf(context, top: room.titleTop, bottom: wide ? 64 : 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Align(
                  alignment: const AlignmentDirectional(-1, -.25),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: wide ? 730 : double.infinity),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: wide ? 16 : 8,
                      children: [
                        line(
                          item.name ?? '',
                          wide
                              ? 76
                              : room.isLow
                              ? 32
                              : 44,
                        ),
                        if (facts.isNotEmpty) line(facts, wide ? 28 : 19, bold: false, color: light),
                        if (item.overview case final String text when text.isNotEmpty)
                          Flexible(
                            child: Text(
                              text,
                              maxLines: wide ? 6 : 8,
                              overflow: TextOverflow.ellipsis,
                              style: largeText(wide ? 28 : 19, bold: false).copyWith(height: 1.4),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              LargeButtons(
                actions: [
                  RowAction(label: primary, icon: AppIcons.play, onSelect: () => unawaited(startTitle(context, item))),
                  if (series)
                    RowAction(
                      label: t('episodes'),
                      onSelect: () => open(_Episodes(series: item)),
                    ),
                  RowAction(
                    label: t('simple_keep'),
                    icon: AppIcons.home,
                    onSelect: () => open(_Keep(item: item)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Episodes extends StatefulWidget {
  const _Episodes({required this.series});
  final BaseItemDto series;

  @override
  State<_Episodes> createState() => _EpisodesState();
}

class _EpisodesState extends State<_Episodes> {
  late final Library _library = SessionScope.of(context).library;
  String? _season;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Palette.background,
    child: LoadView(
      load: () => _library.getSeasons(widget.series.id!),
      builder: (context, seasons) {
        final current = _season ?? seasons.firstOrNull?.id;
        return LoadView(
          about: current,
          load: () async => PagedList.of([
            for (final episode in await _library.getEpisodes(seriesId: widget.series.id!, seasonId: current))
              if (!episode.isMissing) episode,
          ]),
          builder: (context, episodes) => LargeList(
            title: widget.series.name ?? t('episodes'),
            items: episodes,
            tabs: [
              for (final season in seasons)
                RowAction(
                  label: season.name ?? t('season_named', {'number': season.indexNumber ?? 1}),
                  isOn: season.id == current,
                  onSelect: () => setState(() => _season = season.id),
                ),
            ],
            onSelect: (item) => unawaited(startTitle(context, item)),
          ),
        );
      },
    ),
  );
}

class _Keep extends StatefulWidget {
  const _Keep({required this.item});
  final BaseItemDto item;

  @override
  State<_Keep> createState() => _KeepState();
}

class _KeepState extends State<_Keep> {
  late final Session _session = SessionScope.of(context);
  late SimplePage? _page = _session.simplePage?.isConfirmed == true ? _session.simplePage : null;
  bool _saving = false;

  Future<void> _keep(int number) async {
    if (_saving) return;
    _saving = true;
    final page = _page!;
    final old = page.place(number);
    if (old.makesRoomFor(widget.item)) {
      final name = old.isCarryOn ? t('simple_carry') : old.name ?? '';
      final yes = await askQuestion(
        context,
        title: t('simple_keep'),
        detail: t('simple_replace', {'title': name}),
        answers: [(t('keep'), true), (t('cancel'), false)],
      );
      if (!mounted || yes != true) {
        _saving = false;
        return;
      }
    }
    if (!_session.simple.available || _session.isOver) {
      if (mounted) _session.goTo(Place.home, Navigator.of(context));
      return;
    }
    await attempt(context, () async {
      final next = await _session.simple.put(page, number, widget.item.id!);
      if (!mounted || !_session.usesSimpleHome || !_session.simple.isCurrent(next)) return;
      setState(() => _page = _session.simplePage = next);
      if (next.conflict) throw const ChangedMeanwhile();
      _session.goTo(Place.home, Navigator.of(context));
    });
    _saving = false;
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Palette.background,
    child: _page == null
        ? LoadView(load: _session.simple.read, builder: (context, page) => _places(_page = page))
        : _places(_page!),
  );

  Widget _places(SimplePage page) => SixPlaces(page: page, keeping: widget.item, onSelect: (n) => unawaited(_keep(n)));
}
