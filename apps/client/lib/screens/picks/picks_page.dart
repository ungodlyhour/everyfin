import 'dart:async';
import 'dart:math';

import 'package:core/core.dart';
import 'package:core/time_words.dart';
import 'package:flutter/widgets.dart';

import '../../app.dart';
import '../../components/artwork_image.dart';
import '../../components/backdrop.dart';
import '../../components/button_row.dart';
import '../../components/card_row.dart';
import '../../components/item_card.dart';
import '../../components/item_heading.dart';
import '../../components/load_view.dart';
import '../../components/observe.dart';
import '../../components/option_menu.dart';
import '../../components/outside_gate.dart';
import '../../components/picture_card.dart';
import '../../components/room.dart';
import '../../components/room_text.dart';
import '../../components/section_column.dart';
import '../../components/spinner.dart';
import '../../components/step_page.dart';
import '../../components/toasts.dart';
import '../../constants.dart';
import '../../format.dart';
import '../../i18n.dart';
import '../../icons.dart';
import '../../scope.dart';
import '../../theme.dart';
import '../attempt.dart';
import '../item_menu.dart';
import '../open_item.dart';
import '../pin_screen.dart';
import 'pick_deck.dart';
import 'pick_people.dart';
import 'pick_words.dart';

/// Whether there is anybody here to choose something with, and a server that can help with it.
bool offersPicks(Session session) =>
    session.picks.isOffered && session.profile.canPlayMedia && !session.isWithoutServer.value;

Future<void> openPicks(BuildContext context) => Navigator.of(context).push(screenRoute<void>(const PicksPage()));

/// Finds something for everybody who sits in front of this device: who is here, a handful of titles that suit all of them,
/// and others with one press. With those who were here the last time it begins to look at once.
class PicksPage extends StatefulWidget {
  const PicksPage({super.key});

  @override
  State<PicksPage> createState() => _PicksPageState();
}

class _PicksPageState extends State<PicksPage> {
  late final Session _session = SessionScope.of(context);
  late final Services _services = ServicesScope.of(context);
  late final Picks _picks = _session.picks;
  late final PickRound _round = _picks.open();
  late final List<void Function()> _stops;

  /// Also while the page of a film is in front, or the film itself: it begins from there for all of them as well, and here
  /// is what they come back to. On the server the round ends when nobody asks anything for a while.
  late final Timer _turns;

  /// Where the highlight is from the start: on what there is to choose, or on who else is here.
  late final Object _startId = _round.people.value.length > 1 ? _picksId : _peopleId;

  /// Those who have entered their PIN here.
  final _proven = <String>{};

  /// What the highlight is on, in the handful in sight, and which one that begins with.
  int _index = 0;
  Pick? _first;

  /// What somebody has played or marked, here or on its own page, until it is known whether it is still new to them.
  final _touched = <Pick>{};

  static const _peopleId = 'people';
  static const _picksId = 'picks';

  @override
  void initState() {
    super.initState();
    _stops = [
      // The server has it no more.
      _picks.offer.listen((offer) => offer == null && mounted ? closePage(context) : null),
      _services.accounts.all.listen(_onAccounts),
      _session.player.state.listen((state) => state.phase == QueuePhase.idle ? _renew() : null),
      _session.library.revision.listen((_) => _onChange(_session.library.change)),
      _session.player.isUnnoted.listen((_) => setState(() {})),
      _session.devices.current.listen((_) => setState(() {})),
      _round.state.listen(_onState),
    ];
    _turns = Timer.periodic(picksKeepInterval, (_) => unawaited(_round.keep()));
  }

  @override
  void dispose() {
    _turns.cancel();
    for (final stop in _stops) {
      stop();
    }
    _round.close();
    super.dispose();
  }

  void _onAccounts(List<Account> _) {
    final known = {_round.host.id, for (final account in _picks.others) account.id};
    for (final account in _round.people.value.where((account) => !known.contains(account.id))) {
      _round.leave(account);
    }
  }

  void _onState(PickState state) {
    final first = state.handful.firstOrNull;
    setState(() {
      // More of them can come while somebody looks at these.
      _index = first == _first ? _index : 0;
      _first = first;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _prepareNext() : null);
  }

  /// Has the pictures of the next handful there before anybody asks for it.
  void _prepareNext() {
    final PickState(:picks, :from, :phase) = _round.state.value;
    if (phase != PickPhase.ready || StepPage.suits(context)) {
      return;
    }

    final width = Room.of(context).poster.width;
    for (final pick in picks.skip(from + handfulOfPicks).take(handfulOfPicks)) {
      if (pick.item.poster case final Artwork poster) {
        unawaited(precacheImage(artworkProvider(context, poster, width), context, onError: (_, _) {}));
      }
    }
  }

  void _onChange(LibraryChange change) {
    if (!change.isAnything) {
      _touched.addAll(_round.state.value.picks.where((pick) => change.isAbout([pick.item, pick.start])));
      _renew();
    }
  }

  /// Nobody sees it while something plays.
  void _renew() {
    if (_session.player.isIdle) {
      _touched.forEach(_renewAfter);
      _touched.clear();
    }
  }

  /// Whatever somebody has begun is new to them no more, and whoever has a limit has less time left.
  Future<void> _renewAfter(Pick touched) async {
    try {
      final hasBegun = await _picks.hasBegun(touched);
      if (mounted && hasBegun) {
        _round.time.value == null ? _round.drop(touched) : unawaited(_round.look());
      }
    } on Exception catch (error) {
      _services.logger.debug('Nobody knows how far they have watched: $error');
    }
  }

  void _say(String text) => _services.toasts.show(Toast(text, icon: AppIcons.sofa, subject: 'picks'));

  Future<void> _toggle(Account account) async {
    if (account.id == _round.host.id) {
      return _say(t('picks_host', {'name': account.userName}));
    }

    if (_round.has(account)) {
      return _round.leave(account);
    }

    if (!_proven.contains(account.id) && !await checkPin(context, account) || !mounted) {
      return;
    }

    _proven.add(account.id);
    _round.add(account);
  }

  Future<void> _play(Pick pick) async {
    if (!mounted) {
      // Another device took so long that nobody is here any more, and plays it all the same.
      await _picks.play(_round, pick);
      return;
    }

    await attempt(context, () async {
      final start = await _picks.play(_round, pick);
      if (!mounted) {
        return;
      }

      switch (start) {
        case PickStart.begun || PickStart.givenUp:
          break;
        case PickStart.notForAll:
          _say(t('picks_not_for_all'));
          _round.drop(pick);
        case PickStart.over:
          _say(t('picks_gone'));
          unawaited(_round.look());
      }
    });
  }

  Future<void> _showOthers() async {
    var areOthers = true;
    await attempt(context, () async => areOthers = await _round.showOthers());
    if (mounted && !areOthers) {
      _say(t('picks_again'));
    }
  }

  /// What plays from there is what is offered here, which may be another version of it.
  void _showMore(Pick pick) => unawaited(showItemMenu(context, pick.item, onPlay: () => _play(pick)));

  Future<void> _chooseLength() async {
    final PickWish(:kind, :longest) = _round.wish.value;
    final chosen = await showOptions<(Duration?,)>(
      context,
      title: t('picks_length'),
      selected: (longest,),
      options: [
        for (final length in [null, ...kind == PickKind.film ? _filmLengths : _episodeLengths])
          Option(value: (length,), label: _describeLongest(length)),
      ],
    );
    if (chosen != null && mounted) {
      _round.choose(longest: () => chosen.value.$1);
    }
  }

  static const _filmLengths = [
    Duration(minutes: 60),
    Duration(minutes: 90),
    Duration(minutes: 105),
    Duration(minutes: 120),
    Duration(minutes: 150),
  ];
  static const _episodeLengths = [Duration(minutes: 30), Duration(minutes: 45), Duration(minutes: 60)];

  static String _describeLongest(Duration? longest) =>
      longest == null ? t('picks_any_length') : t('picks_up_to', {'time': formatLength(longest)});

  @override
  Widget build(BuildContext context) => PopScope(
    // The page is still there while it goes, and nothing begins any more that was asked for on it.
    onPopInvokedWithResult: (didPop, _) => didPop ? _round.close() : null,
    child: ColoredBox(
      color: Palette.background,
      child: ObserveAll([_round.people, _round.wish, _round.time, _services.accounts.all], builder: _build),
    ),
  );

  Widget _build(BuildContext context) => StepPage.suits(context) ? _buildByHand(context) : _buildRow(context);

  PickState get _state => _round.state.value;

  /// The highlighted one, with its picture behind all of it. Everything is in sight at once where the page is as high as a
  /// TV.
  Widget _buildRow(BuildContext context) {
    final handful = _state.handful;
    final shown = handful.elementAtOrNull(_index);
    return Stack(
      children: [
        Positioned.fill(child: Backdrop(artwork: shown?.item.backdrop ?? shown?.item.wide)),
        LayoutBuilder(
          builder: (context, page) {
            final room = Room.of(context);
            final size = room.poster;
            final top = room.hasLine ? room.titleTop : _top;
            final foot = _heightOfButtons + _heightOfNotes(context);
            final around = top + PickPeople.heightOf(context) + size.height + _gap + foot;
            final rest = page.maxHeight - around;
            final hasWords = rest >= _leastWords * RoomText.growthOf(context);
            return SectionColumn(
              startId: _startId,
              sections: [
                Section(id: 'top', height: top, canFocus: false, builder: _buildNothing),
                _buildPeople(context),
                if (_state.phase case PickPhase.alone || PickPhase.failed)
                  ..._buildInstead(height: max(0, rest) + size.height + _gap)
                else if (_state.phase == PickPhase.ready && handful.isEmpty)
                  ..._buildInstead(height: max(0, rest) + size.height + _gap)
                else ...[
                  if (hasWords)
                    Section(
                      id: 'words',
                      height: rest,
                      canFocus: false,
                      isAttached: true,
                      builder: (_, {required isAutofocused}) => _buildWords(shown),
                    ),
                  Section(
                    id: _picksId,
                    height: size.height + (hasWords ? 0 : PictureCard.labelHeightOf(context)) + _gap,
                    isAttached: true,
                    builder: (node, {required isAutofocused}) =>
                        _buildCards(node, size: size, hasNames: !hasWords, isAutofocused: isAutofocused),
                  ),
                ],
                _buildButtons(),
                _buildNotes(),
              ],
            );
          },
        ),
      ],
    );
  }

  /// In a hand they are pulled past one by one, each with all there is to know of it.
  Widget _buildByHand(BuildContext context) => LayoutBuilder(
    builder: (context, page) {
      final room = Room.of(context);
      final hasTitle = !room.isLow;
      final top = hasTitle || room.hasLine ? room.titleTop : Room.lineTop;
      final title = hasTitle ? _heightOfTitle * RoomText.growthOf(context) : 0.0;
      final around = top + title + PickPeople.heightOf(context) + _heightOfButtons + _heightOfNotes(context);
      final height = max(PickDeck.leastHeightIn(context, wide: page.maxWidth), page.maxHeight - around);
      return SectionColumn(
        startId: _startId,
        sections: [
          Section(id: 'top', height: top, canFocus: false, builder: _buildNothing),
          if (hasTitle)
            Section(
              id: 'title',
              height: title,
              canFocus: false,
              isAttached: true,
              builder: (context, {required isAutofocused}) => Padding(
                padding: Room.marginsOf(this.context),
                child: Semantics(
                  header: true,
                  child: Text(t('picks'), style: TextStyles.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ),
            ),
          _buildPeople(context),
          _buildButtons(),
          if (_state.phase case PickPhase.alone || PickPhase.failed)
            ..._buildInstead(height: height)
          else if (_state.phase == PickPhase.ready && _state.picks.isEmpty)
            ..._buildInstead(height: height)
          else
            Section(
              id: _picksId,
              height: height,
              isAttached: true,
              builder: (node, {required isAutofocused}) => PickDeck(
                focusNode: node,
                isAutofocused: isAutofocused,
                state: _state,
                onReach: _round.prepare,
                onPlay: (pick) => unawaited(_play(pick)),
                onOpen: (pick) => openItem(context, pick.item),
                onHold: _showMore,
              ),
            ),
          _buildNotes(),
        ],
      );
    },
  );

  static const _top = 24.0;
  static const _gap = 18.0;
  static const _heightOfTitle = 46.0;
  static const _heightOfButtons = 62.0;

  /// A name, the facts and why it is there.
  static const _leastWords = 150.0;

  static Widget _buildNothing(FocusNode _, {required bool isAutofocused}) => const SizedBox.shrink();

  /// What there is to say below what can be chosen: how long it may take for somebody, and for whom it counts.
  List<String> get _notes => [
    ?describeLeast(_round.time.value),
    if (_state.phase == PickPhase.ready && _state.picks.isNotEmpty)
      describeCounting(context, kind: _round.wish.value.kind),
  ];

  /// Room for one of them is kept, so that nothing moves when it comes.
  double _heightOfNotes(BuildContext context) {
    final width = MediaQuery.widthOf(context) - Room.marginsOf(context).horizontal;
    final notes = _notes.isEmpty ? const [''] : _notes;
    return notes.fold(
      _gap,
      (sum, note) => sum + measureText(note, TextStyles.small, context, (text) => text.height, width: width),
    );
  }

  Section _buildPeople(BuildContext context) => Section(
    id: _peopleId,
    height: PickPeople.heightOf(context),
    isAttached: true,
    builder: (node, {required isAutofocused}) => PickPeople(
      focusNode: node,
      isAutofocused: isAutofocused,
      all: [_round.host, ..._picks.others],
      chosen: _round.people.value,
      proven: _proven,
      likely: _picks.findLikely(),
      onPress: (account) => unawaited(_toggle(account)),
    ),
  );

  Section _buildButtons() {
    final (:kind, :longest) = _round.wish.value;
    final isByHand = StepPage.suits(context);
    return Section(
      id: 'buttons',
      height: _heightOfButtons,
      isAttached: true,
      builder: (node, {required isAutofocused}) => Padding(
        padding: Room.marginsOf(context),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: ButtonRow(
            focusNode: node,
            actions: [
              if (!isByHand && _state.hasOthers)
                RowAction(
                  id: 'others',
                  label: t('picks_others'),
                  icon: AppIcons.refresh,
                  isMain: true,
                  onSelect: () => unawaited(_showOthers()),
                ),
              RowAction(
                id: 'kind',
                label: t(kind == PickKind.film ? 'picks_series' : 'picks_films'),
                icon: kind == PickKind.film ? AppIcons.series : AppIcons.movie,
                isNameKept: true,
                onSelect: () => _round.choose(kind: kind == PickKind.film ? PickKind.series : PickKind.film),
              ),
              RowAction(
                id: 'length',
                label: _describeLongest(longest),
                icon: AppIcons.schedule,
                isNameKept: true,
                onSelect: () => unawaited(_chooseLength()),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Section _buildNotes() => Section(
    id: 'notes',
    height: _heightOfNotes(context),
    canFocus: false,
    isAttached: true,
    builder: (_, {required isAutofocused}) => Padding(
      padding: Room.marginsOf(context, top: StepPage.suits(context) ? _gap / 2 : 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [for (final note in _notes) Text(note, style: TextStyles.small)],
      ),
    ),
  );

  Widget _buildWords(Pick? shown) {
    if (shown == null) {
      return const Center(child: Spinner());
    }

    final width = Backdrop.wordsWidthOf(context);
    return Padding(
      padding: Room.marginsOf(context, top: _gap, bottom: _gap),
      child: Align(
        alignment: AlignmentDirectional.topStart,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: min(ItemHeading.widest, width)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Its line is always there, so that nothing moves from one title to the next.
              Text(
                describeWhy(shown) ?? '',
                style: TextStyles.label.copyWith(color: Palette.accent),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Flexible(
                child: ItemHeading(
                  item: shown.item,
                  nameWidth: width,
                  facts: describePick(shown, now: _services.now().toLocal()),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCards(FocusNode node, {required Size size, required bool hasNames, required bool isAutofocused}) {
    final handful = _state.phase == PickPhase.ready ? _state.handful : null;
    return CardRow(
      focusNode: node,
      isAutofocused: isAutofocused,
      count: handful?.length ?? handfulOfPicks,
      extent: size.width + Room.of(context).cardGap,
      height: size.height + (hasNames ? PictureCard.labelHeightOf(context) : 0),
      idOf: (index) => handful?.elementAtOrNull(index)?.item.id,
      cards: handful,
      // Each handful is looked at from its first one on.
      restartOn: handful?.firstOrNull?.item.id,
      onHighlight: (index) => index == _index ? null : setState(() => _index = index),
      onSelect: (index) => handful == null ? null : unawaited(_play(handful[index])),
      onHold: (index) => handful == null ? null : _showMore(handful[index]),
      onPlay: (index) {
        if (handful != null) {
          unawaited(_play(handful[index]));
        }
        return true;
      },
      builder: (context, index, {required isFocused}) => switch (handful?.elementAtOrNull(index)) {
        final Pick pick => ItemCard(
          item: pick.item,
          shape: CardShape.poster,
          size: size,
          isFocused: isFocused,
          hasTitle: hasNames,
          // On this page that is what a press does everywhere, so a sign says it.
          onPlay: () => unawaited(_play(pick)),
        ),
        null => EmptyCard(shape: CardShape.poster, size: size, isFocused: isFocused),
      },
    );
  }

  /// What stands there while there is nothing to choose from.
  List<Section> _buildInstead({required double height}) {
    final PickState(:phase, :failure) = _state;
    final (title, text) = switch (phase) {
      PickPhase.alone => (t('picks_tick'), t('picks_tick_about')),
      PickPhase.failed => (describeError(failure!), null),
      _ when _round.time.value?.isOver ?? false => (t('picks_none_today'), null),
      _ => (t((_round.wish.value.longest ?? _round.time.value) == null ? 'picks_none' : 'picks_none_short'), null),
    };
    final words = Padding(
      padding: Room.marginsOf(context),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: Semantics(
          liveRegion: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              Text(title, style: TextStyles.title),
              if (text != null) Text(text, style: TextStyles.body.copyWith(color: Palette.textMuted)),
            ],
          ),
        ),
      ),
    );
    return [
      Section(
        id: 'instead',
        height: height - (phase == PickPhase.failed ? _heightOfButtons : 0),
        canFocus: false,
        isAttached: true,
        builder: (_, {required isAutofocused}) => words,
      ),
      if (phase == PickPhase.failed)
        Section(
          // Whoever waited for something to choose from is on this now.
          id: _picksId,
          height: _heightOfButtons,
          isAttached: true,
          builder: (node, {required isAutofocused}) => Padding(
            padding: Room.marginsOf(context),
            child: Align(
              alignment: AlignmentDirectional.topStart,
              child: ButtonRow(
                focusNode: node,
                isAutofocused: isAutofocused,
                actions: [RowAction(label: t('try_again'), onSelect: () => unawaited(_round.look()))],
              ),
            ),
          ),
        ),
    ];
  }
}
