import 'dart:async';
import 'dart:math';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../components/button_row.dart';
import '../components/clock.dart';
import '../components/item_card.dart';
import '../components/load_view.dart';
import '../components/markable.dart';
import '../components/message_panel.dart';
import '../components/observe.dart';
import '../components/pull_to_load.dart';
import '../components/request_mark.dart';
import '../components/room.dart';
import '../components/room_text.dart';
import '../components/section_column.dart';
import '../components/shelf_row.dart';
import '../components/spinner.dart';
import '../components/while_in_front.dart';
import '../format.dart';
import '../i18n.dart';
import '../input/front_screen.dart';
import '../input/remote.dart';
import '../scope.dart';
import '../theme.dart';
import 'item_menu.dart';
import 'live_tv/live_tv_lists.dart';
import 'live_tv/live_tv_texts.dart';
import 'open_item.dart';
import 'play_item.dart';
import 'requests/outside_list.dart';
import 'requests/request_actions.dart';
import 'requests/request_list_screen.dart';
import 'requests/request_texts.dart';
import 'settings/requests_page.dart';

/// Rows of cards that load by themselves. Holds the focus from the start, also while there are no rows yet.
class ShelvesView extends StatefulWidget {
  const ShelvesView({
    super.key,
    required this.shelves,
    this.focusNode,
    this.isAutofocused = true,
    this.emptyMessage,
    this.isLazy = false,
    this.wideArtwork,
    this.onHighlight,
    this.onOpen,
    this.above = const [],
    this.renewAbove,
    this.below = const [],
    this.lead,
    this.peek = 0,
    this.isUnderWords = false,
    this.hasLibraries = false,
    this.largePictures = false,
  });

  final Shelves shelves;
  final bool largePictures;
  final FocusNode? focusNode;
  final bool isAutofocused;
  final String? emptyMessage;

  /// Builds only the rows near the screen.
  final bool isLazy;

  /// Picks another picture for wide cards.
  final ArtworkPicker? wideArtwork;

  /// Not called for a row of buttons, which are about nothing in particular.
  final ValueChanged<BaseItemDto>? onHighlight;

  /// Called when something is opened from here. Without it when that is all of a row.
  final ValueChanged<BaseItemDto?>? onOpen;

  /// What stands above the rows.
  final List<Section> above;

  /// Loads that again, for whoever pulls the page down.
  final Future<void> Function()? renewAbove;

  /// What stands below the rows once they are known, also when there are none.
  final List<Section> below;

  /// What is told of up there, so that its row begins with the second.
  final ShelfLead? lead;

  /// See [SectionColumn.peek].
  final double peek;

  /// See [SectionColumn.isUnderWords].
  final bool isUnderWords;

  /// Whether all libraries stand above this already, so that no row needs to have them.
  final bool hasLibraries;

  /// Whether a row has buttons instead of cards.
  static bool isStrip(Shelf shelf) => switch (shelf.kind) {
    ShelfKind.libraryButtons ||
    ShelfKind.filmGenres ||
    ShelfKind.studios ||
    ShelfKind.seriesGenres ||
    ShelfKind.networks => true,
    _ => false,
  };

  @override
  State<ShelvesView> createState() => _ShelvesViewState();
}

class _ShelvesViewState extends State<ShelvesView> {
  /// Only the message in the place of the rows shows it, so the rows are left alone when the remote comes and goes.
  /// What takes the place of something with the remote has it from the start, and is not told.
  late final _hasFocus = ValueNotifier(widget.focusNode?.hasFocus ?? false);

  /// What is on the screen: the rows, what is told of above them, and what had the highlight last in one of the rows.
  List<Shelf> _rows = const [];
  BaseItemDto? _lead;
  ({Shelf shelf, FocusNode node, BaseItemDto item})? _highlighted;

  @override
  void dispose() {
    _hasFocus.dispose();
    super.dispose();
  }

  bool _onPress(RemotePress press) {
    if (press.key != RemoteKey.select || widget.shelves.failure == null) {
      return false;
    }

    if (!press.isRepeat) {
      unawaited(widget.shelves.load());
    }
    return true;
  }

  Future<void> _renew() async {
    await Future.wait([widget.shelves.renew(), ?widget.renewAbove?.call()]);
    if (widget.shelves.outage case final Exception failure) {
      throw failure;
    }
  }

  void _open(BaseItemDto item) {
    widget.onOpen?.call(item);
    openItem(context, item);
  }

  /// What waits is there to be decided. A song in a playlist starts the playlist there. Everywhere else it is where a
  /// mix starts.
  void _openIn(Shelf shelf, BaseItemDto item) {
    final waiting = shelf.kind == ShelfKind.waitingRequests ? SessionScope.of(context).discover.waitingFor(item) : null;
    if (waiting != null) {
      return unawaited(openRequest(context, item, waiting));
    }

    final playlist = shelf.subject?.type == BaseItemKind.playlist ? shelf.subject : null;
    if (playlist == null || !item.isSong) {
      return _open(item);
    }

    final index = max(0, shelf.items.value?.indexOf(item) ?? 0);
    final lineup = SessionScope.of(context).lineups.inPlaylist(playlist.id!, index: index, entry: item);
    unawaited(playLineup(context, lineup));
  }

  /// Rows that come and go move others, and what is above them may turn to something else. In that moment select still
  /// opens what has gone, and a mouse or a finger rather nothing than something else.
  void _noteChange(List<Shelf> rows) {
    final (before, lead) = (_rows, _lead);
    _rows = rows;
    _lead = widget.lead?.item;
    final hasOtherLead = lead != null && lead.id != _lead?.id;
    if (!hasOtherLead && before.indexed.every((row) => rows.elementAtOrNull(row.$1) == row.$2)) {
      return;
    }

    final highlighted = (_highlighted?.node.hasFocus ?? false) ? _highlighted : null;
    final gone = rows.contains(highlighted?.shelf) ? null : highlighted;
    FrontScreen.noteChange(context, (at) {
      if (at == null && gone != null) {
        _openIn(gone.shelf, gone.item);
      }
      return at != null || gone != null || highlighted == null && hasOtherLead;
    });
  }

  bool _isLeading(Shelf shelf) => shelf == widget.lead?.shelf;

  Iterable<Shelf> _shown(List<Shelf> visible) =>
      visible.where((shelf) => !_isLeading(shelf) || shelf.items.value!.length > 1);

  @override
  Widget build(BuildContext context) => WhileInFront(
    every: retryDelay,
    onTurn: () => unawaited(widget.shelves.retry()),
    child: RemoteArea(
      canFocus: false,
      onPress: _onPress,
      onFocusChange: (hasFocus) => _hasFocus.value = hasFocus,
      child: Observe(widget.shelves.besides(hasLibraries: widget.hasLibraries), builder: _build),
    ),
  );

  Widget _build(BuildContext context, List<Shelf>? visible) {
    final rows = [..._shown(visible ?? const [])];
    _noteChange(rows);
    final hasBelow =
        widget.below.isNotEmpty && visible != null && (visible.isNotEmpty || widget.shelves.failure == null);
    final isEmpty = hasBelow && visible.isEmpty;
    return Stack(
      children: [
        Positioned.fill(
          child: PullToLoad(
            onLoad: _renew,
            child: SectionColumn(
              firstNode: widget.focusNode,
              isAutofocused: widget.isAutofocused,
              isLazy: widget.isLazy,
              peek: widget.peek,
              isUnderWords: widget.isUnderWords,
              isOpenEnded: true,
              sections: [
                ...widget.above,
                for (final shelf in rows) _section(shelf),
                if (isEmpty) _emptySection(),
                if (hasBelow) ...widget.below,
              ],
            ),
          ),
        ),
        if (widget.above.isEmpty && !hasBelow && (visible == null || visible.isEmpty))
          Positioned.fill(
            child: visible == null
                ? const Center(child: Spinner())
                : ValueListenableBuilder(valueListenable: _hasFocus, builder: _message),
          ),
      ],
    );
  }

  /// The same message where something else has the remote.
  Section _emptySection() => Section.flowing(
    id: 'empty',
    canFocus: false,
    builder: (_, {required isAutofocused}) => Padding(
      padding: Room.marginsOf(context) + const EdgeInsetsDirectional.only(bottom: 24),
      child: Markable(
        child: Text(_emptyMessage, style: TextStyles.heading.copyWith(color: Palette.textMuted)),
      ),
    ),
  );

  String get _emptyMessage => widget.emptyMessage ?? t('library_empty');

  Widget _message(BuildContext context, bool hasFocus, Widget? _) {
    final failure = widget.shelves.failure;
    return failure == null
        ? MessagePanel(message: _emptyMessage, isFocused: hasFocus)
        : ListFailure(failure, isFocused: hasFocus);
  }

  Section _section(Shelf shelf) => ShelvesView.isStrip(shelf)
      ? buttonSection(
          context,
          id: shelf.id,
          title: describeShelf(shelf, today: _today),
          actions: [
            for (final item in shelf.items.value!)
              RowAction(
                label: item.name ?? '',
                icon: item.isOutside ? null : iconOf(item),
                onSelect: () => _open(item),
              ),
          ],
        )
      : Section(
          id: shelf.id,
          height: ShelfRow.heightFor(context, widget.largePictures ? CardShape.wide : shapeOf(shelf)),
          builder: (node, {required isAutofocused}) => _ShelfView(
            shelf: shelf,
            largePictures: widget.largePictures,
            isLeading: _isLeading(shelf),
            title: describeShelf(shelf, today: _today),
            focusNode: node,
            isAutofocused: isAutofocused,
            artwork: shapeOf(shelf) == CardShape.wide ? widget.wideArtwork : null,
            onHighlight: (item) {
              _highlighted = (shelf: shelf, node: node, item: item);
              widget.onHighlight?.call(item);
            },
            onSelect: (item) => _openIn(shelf, item),
            onShowAll: () => widget.onOpen?.call(null),
          ),
        );

  DateTime get _today => ServicesScope.of(context).now();
}

class _ShelfView extends StatefulWidget {
  const _ShelfView({
    required this.shelf,
    required this.largePictures,
    required this.isLeading,
    required this.title,
    required this.focusNode,
    required this.isAutofocused,
    required this.artwork,
    required this.onHighlight,
    required this.onSelect,
    required this.onShowAll,
  });

  final Shelf shelf;

  final bool largePictures;

  /// See [ShelvesView.lead].
  final bool isLeading;
  final String title;
  final FocusNode focusNode;
  final bool isAutofocused;
  final ArtworkPicker? artwork;
  final ValueChanged<BaseItemDto>? onHighlight;
  final ValueChanged<BaseItemDto> onSelect;
  final VoidCallback onShowAll;

  @override
  State<_ShelfView> createState() => _ShelfViewState();
}

class _ShelfViewState extends State<_ShelfView> {
  late final Requests _requests = SessionScope.of(context).requests;
  late final Home? _home = widget.shelf.id == Home.requestsId ? SessionScope.of(context).home : null;

  @override
  void initState() {
    super.initState();
    widget.focusNode.addListener(_onFocus);
    _home?.requests.hold(this, held: widget.focusNode.hasFocus);
    unawaited(widget.shelf.ensure());
  }

  @override
  void didUpdateWidget(_ShelfView old) {
    super.didUpdateWidget(old);
    if (old.focusNode != widget.focusNode) {
      old.focusNode.removeListener(_onFocus);
      widget.focusNode.addListener(_onFocus);
    }
    unawaited(widget.shelf.ensure());
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_onFocus);
    _home?.requests.hold(this, held: false);
    super.dispose();
  }

  /// A row that failed is worth another try when the remote gets there.
  void _onFocus() {
    _home?.requests.hold(this, held: widget.focusNode.hasFocus);
    if (widget.focusNode.hasFocus && widget.shelf.items.value == null && widget.shelf.failure.value != null) {
      unawaited(widget.shelf.retry());
    }
  }

  /// What someone goes on with, or is on. Everywhere else they choose first.
  bool get _playsAtOnce => switch (widget.shelf.kind) {
    ShelfKind.continueWatching || ShelfKind.keepWatching || ShelfKind.nextUp || ShelfKind.onNow => true,
    _ => false,
  };

  void _onRetry() => switch (widget.shelf.failure.value) {
    SeerrRefused(reason: Refusal.signedOut) => openRequestsPage(context),
    _ => unawaited(widget.shelf.retry()),
  };

  @override
  Widget build(BuildContext context) => Observe(
    widget.shelf.items,
    builder: (context, items) => Observe(
      widget.shelf.failure,
      builder: (context, failure) => switch (widget.shelf) {
        Shelf(kind: ShelfKind.waitingRequests || ShelfKind.ownRequests) => Observe(
          _requests.revision,
          builder: (_, _) => AskedFor(entryOf: _entryOf, child: _row(items, failure)),
        ),
        Shelf(whole: _?) ||
        Shelf(kind: ShelfKind.forYou) => Observe(_requests.revision, builder: (_, _) => _row(items, failure)),
        // The cards show how far it is.
        Shelf(isOnAir: true) => EveryMinute(builder: (_, _) => _row(items, failure)),
        _ => _row(items, failure),
      },
    ),
  );

  Widget _row(List<BaseItemDto>? items, Exception? failure) => ShelfRow(
    title: widget.title,
    items: widget.isLeading ? items?.skip(1).toList() : items,
    failure: items == null && failure != null ? describeError(failure) : null,
    onRetry: _onRetry,
    caption: _caption,
    shape: widget.largePictures ? CardShape.wide : shapeOf(widget.shelf),
    focusNode: widget.focusNode,
    isAutofocused: widget.isAutofocused,
    isCountingNew: widget.shelf.kind == ShelfKind.latest,
    artwork: widget.artwork,
    heirOf: (id) => SessionScope.of(context).player.lastPlayed.value?.heirOf(id),
    onHighlight: widget.onHighlight,
    onSelect: widget.onSelect,
    onHold: (item) => unawaited(showItemMenu(context, item)),
    onPlay: (item) => playWithKey(context, item),
    playerOf: _playsAtOnce ? (item) => pressToPlay(context, item) : null,
    showAll: widget.shelf.kind == ShelfKind.genre ? ShowAll.first : ShowAll.last,
    onShowAll: _showAll,
    onHoldAll: switch (widget.shelf.subject) {
      final BaseItemDto subject => () => unawaited(showItemMenu(context, subject)),
      null => null,
    },
  );

  Caption _caption(BaseItemDto item) => switch (widget.shelf.kind) {
    ShelfKind.forYou when item.isOutside && _requests.canRequest(item) => (
      title: nameOutside(item),
      detail: t('not_in_library'),
    ),
    ShelfKind.waitingRequests || ShelfKind.ownRequests => switch (_entryOf(item)) {
      final entry? when widget.shelf.kind == ShelfKind.waitingRequests => captionWaiting(_requests, item, entry),
      final entry? => captionOwn(_requests, item, entry),
      null => captionOutside(_requests, item),
    },
    _ => item.isOutside ? captionOutside(_requests, item) : captionAnywhere(item),
  };

  /// What stands behind a card in a row of requests.
  RequestEntry? _entryOf(BaseItemDto item) {
    final discover = SessionScope.of(context).discover;
    return widget.shelf.kind == ShelfKind.waitingRequests ? discover.waitingFor(item) : discover.ownFor(item);
  }

  /// Where there is always more to see than in the row.
  static const _openEnded = {ShelfKind.genre, ShelfKind.forYou, ShelfKind.waitingRequests, ShelfKind.ownRequests};

  /// Null where the row has everything already.
  VoidCallback? get _showAll {
    final shelf = widget.shelf;
    if (!_openEnded.contains(shelf.kind) && !shelf.hasMore) {
      return null;
    }

    final open = switch (shelf) {
      Shelf(kind: ShelfKind.forYou) => () => openOutsideList(
        context,
        title: widget.title,
        items: PagedList.of(shelf.items.value!),
        suggestions: SessionScope.of(context).mixed.row,
      ),
      Shelf(kind: ShelfKind.waitingRequests) => () => openRequests(context, filter: RequestFilter.waiting),
      Shelf(kind: ShelfKind.ownRequests) => () => openRequests(context, filter: RequestFilter.own),
      Shelf(:final ItemQuery all) => () => openList(context, title: widget.title, query: all, shape: shapeOf(shelf)),
      Shelf(:final whole?) => () => openOutsideList(context, title: widget.title, items: whole()),
      Shelf(:final ProgrammeShelf programmes) => () => openProgrammeList(context, programmes),
      Shelf(kind: ShelfKind.recorded) => () => openRecordingList(context),
      Shelf(:final BaseItemDto subject) => () => openItem(context, subject),
      _ => null,
    };
    return open == null
        ? null
        : () {
            if (!mounted) {
              return;
            }

            widget.onShowAll();
            open();
          };
  }
}

/// A titled row of buttons.
Section buttonSection(
  BuildContext context, {
  required Object id,
  required String title,
  required List<RowAction> actions,
}) => Section(
  id: id,
  height: 116 * RoomText.growthOf(context),
  builder: (node, {required isAutofocused}) =>
      _ButtonStrip(title: title, actions: actions, focusNode: node, isAutofocused: isAutofocused),
);

class _ButtonStrip extends StatefulWidget {
  const _ButtonStrip({
    required this.title,
    required this.actions,
    required this.focusNode,
    required this.isAutofocused,
  });

  final String title;
  final List<RowAction> actions;
  final FocusNode focusNode;
  final bool isAutofocused;

  @override
  State<_ButtonStrip> createState() => _ButtonStripState();
}

class _ButtonStripState extends State<_ButtonStrip> {
  bool _hasFocus = false;

  @override
  Widget build(BuildContext context) => RemoteArea(
    canFocus: false,
    onPress: (_) => false,
    onFocusChange: (hasFocus) => setState(() => _hasFocus = hasFocus),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ShelfTitle(widget.title, isActive: _hasFocus),
        Padding(
          padding: Room.marginsOf(context),
          child: ButtonRow(
            focusNode: widget.focusNode,
            isAutofocused: widget.isAutofocused,
            isOpenEnded: true,
            actions: widget.actions,
          ),
        ),
      ],
    ),
  );
}

String describeShelf(Shelf shelf, {required DateTime today}) {
  final name = {'name': shelf.name ?? ''};
  return switch (shelf.kind) {
    ShelfKind.libraries || ShelfKind.libraryButtons => t('libraries'),
    ShelfKind.continueWatching || ShelfKind.keepWatching => t('continue_watching'),
    ShelfKind.continueListening => t('continue_listening'),
    ShelfKind.continueReading => t('continue_reading'),
    ShelfKind.onNow || ShelfKind.programmes => describeProgrammes(shelf.programmes!),
    ShelfKind.nextUp => t('next_up'),
    ShelfKind.latest => t('latest_in', {'library': shelf.view?.name ?? ''}),
    ShelfKind.recordings => t('recording_now'),
    ShelfKind.recorded => t('recorded'),
    ShelfKind.recordingFolders => t('folders'),
    ShelfKind.playedOften => t('played_often'),
    ShelfKind.playedLast => t('played_last'),
    ShelfKind.becauseWatched => t('because_watched', name),
    ShelfKind.becauseLiked => t('because_liked', name),
    ShelfKind.directedBy => t('directed_by', {'names': shelf.name ?? ''}),
    ShelfKind.starring => t('starring', name),
    ShelfKind.suggestions => t('suggestions'),
    ShelfKind.forYou => t('suggestions_for_you'),
    ShelfKind.bestMatches => t('best_matches'),
    ShelfKind.genre || ShelfKind.pinned || ShelfKind.outsideRow => shelf.name ?? '',
    ShelfKind.day => describeDay(shelf.day!, today: today),
    ShelfKind.itemKind => describeKind(shelf.all!.kinds.first),
    ShelfKind.notInLibrary => t('not_in_library'),
    ShelfKind.waitingRequests => t('waiting_for_approval'),
    ShelfKind.ownRequests => t('your_requests'),
    ShelfKind.trending => t('trending'),
    ShelfKind.popularFilms => t('popular_films'),
    ShelfKind.upcomingFilms => t('upcoming_films'),
    ShelfKind.filmGenres => t('film_genres'),
    ShelfKind.studios => t('studios'),
    ShelfKind.popularSeries => t('popular_series'),
    ShelfKind.upcomingSeries => t('upcoming_series'),
    ShelfKind.seriesGenres => t('series_genres'),
    ShelfKind.networks => t('networks'),
  };
}

/// The name for many of a kind.
String describeKind(BaseItemKind kind) => switch (kind) {
  BaseItemKind.movie => t('films'),
  BaseItemKind.series => t('series'),
  BaseItemKind.season => t('seasons'),
  BaseItemKind.episode => t('episodes'),
  BaseItemKind.musicVideo => t('music_videos'),
  BaseItemKind.boxSet => t('collections'),
  BaseItemKind.playlist => t('playlists'),
  BaseItemKind.studio => t('studios'),
  BaseItemKind.person => t('people'),
  BaseItemKind.musicArtist => t('artists'),
  BaseItemKind.musicAlbum => t('albums'),
  BaseItemKind.audio => t('songs'),
  BaseItemKind.book => t('books'),
  BaseItemKind.audioBook => t('audiobooks'),
  BaseItemKind.liveTvChannel => t('channels'),
  BaseItemKind.liveTvProgram => t('programmes'),
  BaseItemKind.photoAlbum => t('photo_albums'),
  BaseItemKind.photo => t('photos'),
  _ => t('videos'),
};

/// The shape that fits most pictures in a row.
CardShape shapeOf(Shelf shelf) => switch (shelf.kind) {
  ShelfKind.continueListening => CardShape.square,
  ShelfKind.continueReading ||
  ShelfKind.becauseWatched ||
  ShelfKind.becauseLiked ||
  ShelfKind.directedBy ||
  ShelfKind.starring ||
  ShelfKind.suggestions ||
  ShelfKind.forYou ||
  ShelfKind.bestMatches ||
  ShelfKind.genre ||
  ShelfKind.notInLibrary ||
  ShelfKind.waitingRequests ||
  ShelfKind.ownRequests ||
  ShelfKind.trending ||
  ShelfKind.popularFilms ||
  ShelfKind.upcomingFilms ||
  ShelfKind.popularSeries ||
  ShelfKind.upcomingSeries ||
  ShelfKind.outsideRow => CardShape.poster,
  ShelfKind.latest => switch (shelf.view?.collectionType) {
    CollectionType.music || CollectionType.homevideos || CollectionType.photos => CardShape.square,
    CollectionType.musicvideos => CardShape.wide,
    _ => CardShape.poster,
  },
  ShelfKind.itemKind => _shapeOfKind(shelf.all!.kinds.first),
  // It is only shown once there is something in it.
  ShelfKind.pinned => switch (shelf.items.value?.firstOrNull?.type) {
    final BaseItemKind kind => _shapeOfKind(kind),
    null => CardShape.poster,
  },
  _ => CardShape.wide,
};

CardShape _shapeOfKind(BaseItemKind kind) => switch (kind) {
  BaseItemKind.episode ||
  BaseItemKind.video ||
  BaseItemKind.musicVideo ||
  BaseItemKind.studio ||
  BaseItemKind.liveTvProgram => CardShape.wide,
  BaseItemKind.musicArtist => CardShape.round,
  BaseItemKind.playlist ||
  BaseItemKind.musicAlbum ||
  BaseItemKind.audio ||
  BaseItemKind.liveTvChannel ||
  BaseItemKind.photoAlbum ||
  BaseItemKind.photo => CardShape.square,
  _ => CardShape.poster,
};
