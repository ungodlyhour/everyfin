import 'dart:async';
import 'dart:math';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../../app.dart';
import '../../components/artwork_image.dart';
import '../../components/button_row.dart';
import '../../components/item_grid.dart';
import '../../components/load_view.dart';
import '../../components/observe.dart';
import '../../components/room.dart';
import '../../components/room_text.dart';
import '../../components/spinner.dart';
import '../../i18n.dart';
import '../../icons.dart';
import '../../input/remote.dart';
import '../../scope.dart';
import '../../theme.dart';
import '../item_menu.dart';
import '../open_item.dart';
import '../search_view.dart';
import '../settings/settings_view.dart';
import 'large_buttons.dart';
import 'places.dart';
import 'title.dart';

void openEverything(BuildContext context) =>
    unawaited(Navigator.of(context).push(screenRoute<void>(const Everything(), hasPerson: false)));

void openSimpleSettings(BuildContext context) => unawaited(
  Navigator.of(context).push(
    settingsRoute<void>(
      PlaceScreen(
        title: t('settings'),
        builder: (node) => SettingsView(focusNode: node),
      ),
      hasPerson: false,
    ),
  ),
);

void openSimpleSearch(BuildContext context) => unawaited(
  Navigator.of(context).push(
    screenRoute<void>(
      PlaceScreen(
        title: '',
        builder: (node) => SearchView(focusNode: node, top: Room.of(context).titleTop, largePictures: true),
      ),
      hasPerson: false,
    ),
  ),
);

(String, IconData) _nameOf(SimpleLibrary kind) => switch (kind) {
  SimpleLibrary.films => (t('films'), AppIcons.movie),
  SimpleLibrary.series => (t('series'), AppIcons.series),
  SimpleLibrary.channels => (t('channels'), AppIcons.liveTv),
  SimpleLibrary.music => (t('music'), AppIcons.music),
  SimpleLibrary.photos => (t('photos'), AppIcons.photo),
  SimpleLibrary.videos => (t('simple_home_videos'), AppIcons.movie),
  SimpleLibrary.books => (t('books'), AppIcons.book),
  SimpleLibrary.songs => (t('songs'), AppIcons.music),
  SimpleLibrary.musicVideos => (t('music_videos'), AppIcons.movie),
  SimpleLibrary.playlists => (t('playlists'), AppIcons.playlist),
  SimpleLibrary.collections => (t('collections'), AppIcons.collection),
  SimpleLibrary.folders => (t('folders'), AppIcons.folder),
  SimpleLibrary.trailers => (t('trailer'), AppIcons.trailer),
};

class Everything extends StatefulWidget {
  const Everything({super.key});

  @override
  State<Everything> createState() => _EverythingState();
}

class _EverythingState extends State<Everything> {
  late final Session _session = SessionScope.of(context);
  SimpleLibrary? _kind;
  PagedList<BaseItemDto>? _items;

  void _show(SimpleLibrary kind) {
    if (_kind == kind) return;
    _kind = kind;
    _items = kind == SimpleLibrary.channels
        ? _session.liveTv.listChannels(byName: true)
        : _session.library.list(kind.query);
  }

  RowAction _tab(SimpleLibrary kind) {
    final (label, icon) = _nameOf(kind);
    return RowAction(label: label, icon: icon, isOn: _kind == kind, onSelect: () => setState(() => _show(kind)));
  }

  @override
  Widget build(BuildContext context) => LoadView(
    load: _session.simple.otherLibraries,
    isPulled: false,
    placeholder: _page(const [], waiting: true),
    onFailure: (context, error, retry) => _page(
      const [],
      failure: (node) => ErrorPanel.of(error, onRetry: retry, focusNode: node),
    ),
    builder: (context, kinds) {
      if (_kind == null && kinds.isNotEmpty) _show(kinds.first);
      return _page(kinds);
    },
  );

  Widget _page(List<SimpleLibrary> kinds, {bool waiting = false, Widget Function(FocusNode)? failure}) => LargeList(
    title: switch (_kind) {
      SimpleLibrary.films => t('simple_all_films'),
      SimpleLibrary.series => t('simple_all_series'),
      final kind? => _nameOf(kind).$1,
      null => '',
    },
    tabs: [
      ...kinds.map(_tab),
      if (!waiting && (_session.here?.hasAny ?? false))
        RowAction(
          label: t('on_this_device'),
          icon: AppIcons.downloaded,
          onSelect: () => unawaited(Navigator.of(context).push(screenRoute<void>(const LargeDownloads()))),
        ),
      RowAction(label: t('search'), icon: AppIcons.search, onSelect: () => openSimpleSearch(context)),
      RowAction(
        label: t('settings'),
        icon: AppIcons.settings,
        isQuiet: true,
        isIconOnly: true,
        onSelect: () => openSimpleSettings(context),
      ),
    ],
    trailing: 2,
    waiting: waiting,
    failure: failure,
    items: _items,
  );
}

class LargeDownloads extends StatelessWidget {
  const LargeDownloads({super.key, this.atHome = false});
  final bool atHome;

  @override
  Widget build(BuildContext context) => Observe(
    ServicesScope.of(context).downloads!.revision,
    builder: (context, _) {
      final titles = SessionScope.of(context).here!.titles..sort((a, b) => (a.name ?? '').compareTo(b.name ?? ''));
      return LargeList(
        title: t('on_this_device'),
        items: PagedList.of(titles),
        atHome: atHome,
        onSelect: (item) => unawaited(startTitle(context, item)),
      );
    },
  );
}

/// The library, a season or the titles here, all using the ordinary grid's loading, scrolling and highlight.
class LargeList extends StatefulWidget {
  const LargeList({
    super.key,
    required this.title,
    required this.items,
    this.tabs = const [],
    this.trailing = 0,
    this.waiting = false,
    this.failure,
    this.onSelect,
    this.atHome = false,
  });
  final String title;
  final PagedList<BaseItemDto>? items;
  final int trailing;
  final bool waiting;
  final Widget Function(FocusNode)? failure;
  final List<RowAction> tabs;
  final ValueChanged<BaseItemDto>? onSelect;
  final bool atHome;

  @override
  State<LargeList> createState() => _LargeListState();
}

class _LargeListState extends State<LargeList> {
  final _tabs = FocusNode();
  final _grid = FocusNode();

  @override
  void dispose() {
    _tabs.dispose();
    _grid.dispose();
    super.dispose();
  }

  bool _press(RemotePress press) {
    if (widget.tabs.isEmpty || widget.items == null && widget.failure == null) return false;
    if (press.key == RemoteKey.up && _grid.hasFocus) {
      _tabs.requestFocus();
    } else if (press.key == RemoteKey.down && _tabs.hasFocus) {
      _grid.requestFocus();
    } else {
      return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final room = Room.of(context);
    final columns = uprightPhone(context) ? 2 : 4;
    final gap = room.isAmple ? 52.0 : room.cardGap;
    final wide = max(
      1.0,
      (MediaQuery.widthOf(context) - Room.marginsOf(context).horizontal - (columns - 1) * gap) / columns,
    );
    final hasTabs = widget.tabs.isNotEmpty;
    final top = widget.atHome ? room.barTop : room.titleTop;
    return ColoredBox(
      color: Palette.background,
      child: RemoteArea(
        canFocus: false,
        onPress: _press,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: Room.marginsOf(context, top: top),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (hasTabs)
                    LargeButtons(
                      tabs: true,
                      actions: widget.tabs,
                      focusNode: _tabs,
                      trailing: widget.trailing,
                      waiting: widget.waiting,
                    ),
                  if (widget.title.isNotEmpty && (!hasTabs || !room.isLow))
                    Padding(
                      padding: EdgeInsets.only(
                        top: hasTabs ? (room.isAmple ? 24 : 12) : 0,
                        bottom: room.isAmple ? 10 : 2,
                      ),
                      child: line(widget.title, room.isAmple ? 27 : 20, bold: false, color: light),
                    ),
                ],
              ),
            ),
            if (widget.items case final items?)
              Expanded(
                child: ItemGrid(
                  items: items,
                  focusNode: _grid,
                  isAutofocused: !hasTabs,
                  onSelect: widget.onSelect ?? (item) => openItem(context, item),
                  onHold: widget.onSelect == null ? (item) => unawaited(showItemMenu(context, item)) : null,
                  cards: GridCards(
                    columns: columns,
                    gap: gap,
                    size: Size(wide, wide / 1.6),
                    labelHeight: (room.isAmple ? 88 : 64) * RoomText.growthOf(context),
                    build: _card,
                  ),
                ),
              )
            else if (widget.waiting)
              const Expanded(child: Center(child: Spinner()))
            else if (widget.failure case final failure?)
              Expanded(child: failure(_grid)),
          ],
        ),
      ),
    );
  }

  Widget _card(BaseItemDto item, Size size, bool focused) {
    final large = Room.of(context).isAmple;
    final detail = switch (item.runtime) {
      final Duration length when length > Duration.zero => plural('minutes', max(1, length.inMinutes)),
      _ => item.currentProgram?.name ?? item.albumArtist ?? item.productionYear?.toString(),
    };
    return Semantics(
      button: true,
      focused: focused,
      child: SizedBox(
        width: size.width,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LargeFocus(
              on: focused,
              child: SizedBox.fromSize(
                size: size,
                child: ArtworkImage(
                  artwork: item.channelLogo ?? item.wide ?? item.poster,
                  width: size.width,
                  isWhole: item.isTvChannel,
                  icon: AppIcons.movie,
                ),
              ),
            ),
            SizedBox(height: large ? 12 : 8),
            line(item.name ?? '', large ? 25 : 18),
            if (detail != null) line(detail, large ? 21 : 15, bold: false, color: light),
          ],
        ),
      ),
    );
  }
}
