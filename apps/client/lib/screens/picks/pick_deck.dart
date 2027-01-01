import 'dart:async';
import 'dart:math';

import 'package:core/core.dart';
import 'package:core/pick_words.dart';
import 'package:flutter/widgets.dart';

import '../../components/button_tiles.dart';
import '../../components/facts_line.dart';
import '../../components/item_card.dart';
import '../../components/load_view.dart';
import '../../components/pressable.dart';
import '../../components/room.dart';
import '../../components/room_text.dart';
import '../../components/row_ends.dart';
import '../../components/spinner.dart';
import '../../constants.dart';
import '../../i18n.dart';
import '../../icons.dart';
import '../../input/hands.dart';
import '../../input/remote.dart';
import '../../scope.dart';
import '../../theme.dart';

/// Titles as large cards beside each other, to be pulled past one by one. There is no end to them for as long as the server
/// has more. For the keys all of it is one stop.
class PickDeck extends StatefulWidget {
  const PickDeck({
    super.key,
    required this.focusNode,
    required this.isAutofocused,
    required this.state,
    required this.onReach,
    required this.onPlay,
    required this.onOpen,
    required this.onHold,
  });

  final FocusNode focusNode;
  final bool isAutofocused;
  final PickState state;

  /// Which one somebody has come to: the last of those in sight. Behind them all they wait for more.
  final ValueChanged<int> onReach;
  final ValueChanged<Pick> onPlay;

  /// For more about it than there is room for.
  final ValueChanged<Pick> onOpen;
  final ValueChanged<Pick> onHold;

  /// What a card needs to say all that it has to, on a page that is so [wide].
  static double leastHeightIn(BuildContext context, {required double wide}) {
    final growth = RoomText.growthOf(context);
    return _isLying(context, wide: wide) ? 50 + 175 * growth : 160 + 185 * growth;
  }

  /// Whether the words stand beside the poster and not below it.
  static bool _isLying(BuildContext context, {required double wide}) => Room.of(context).isLow && wide >= 560;

  @override
  State<PickDeck> createState() => _PickDeckState();
}

class _PickDeckState extends State<PickDeck> {
  static const _widest = 360.0;
  static const _widestLying = 480.0;

  /// Of the page, so that the next one is there at its edge.
  static const _share = 0.88;

  PageController? _pages;
  int _index = 0;

  /// Where a key or a press is taking it. What it comes by on the way there does not count.
  int? _target;
  bool _hasFocus = false;

  List<Pick> get _picks => widget.state.picks;

  /// One more place for what is still to come.
  int get _count => _picks.length + (widget.state.hasMore ? 1 : 0);

  /// Where the page is wide there are several of them beside each other, and the last one never comes to the front.
  int get _lastInSight => max(_index, min(_count - 1, (_index + 1 / _pages!.viewportFraction - 0.5).floor()));

  @override
  void didUpdateWidget(PickDeck old) {
    super.didUpdateWidget(old);
    if (!identical(old.state.picks.firstOrNull, _picks.firstOrNull)) {
      // They are others, and looked at from the first one on. Another round may begin with the same film.
      _index = 0;
      _renew(null);
    }
  }

  void _renew(PageController? next) {
    final old = _pages;
    _pages = next;
    WidgetsBinding.instance.addPostFrameCallback((_) => old?.dispose());
  }

  @override
  void dispose() {
    _pages?.dispose();
    super.dispose();
  }

  PageController _pagesFor(double fraction) {
    if (_pages?.viewportFraction != fraction) {
      _renew(PageController(viewportFraction: fraction, initialPage: _index));
    }
    return _pages!;
  }

  Future<void> _goTo(int index) async {
    _target = index;
    _reach(index);
    await _pages!.animateToPage(index, duration: scrollDuration, curve: Curves.easeOutCubic);
    if (_target == index) {
      _target = null;
    }
  }

  void _onPage(int index) => _target == null ? _reach(index) : null;

  void _reach(int index) {
    setState(() => _index = index);
    widget.onReach(_lastInSight);
  }

  bool _onPress(RemotePress press) {
    final pick = _picks.elementAtOrNull(_index);
    switch (press.key) {
      case RemoteKey.left when _index > 0:
        unawaited(_goTo(_index - 1));
      case RemoteKey.right when _index < _count - 1:
        unawaited(_goTo(_index + 1));
      case RemoteKey.select || RemoteKey.play || RemoteKey.playPause:
        if (!press.isRepeat) {
          pick == null ? _reach(_index) : widget.onPlay(pick);
        }
      case _:
        return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) => RemoteArea(
    focusNode: widget.focusNode,
    isAutofocused: widget.isAutofocused,
    onPress: _onPress,
    onHold: () {
      if (_picks.elementAtOrNull(_index) case final Pick pick) {
        widget.onHold(pick);
      }
    },
    onFocusChange: (hasFocus) => setState(() => _hasFocus = hasFocus),
    child: Padding(
      padding: Room.marginsOf(context),
      child: LayoutBuilder(
        builder: (context, room) {
          final isLying = PickDeck._isLying(context, wide: MediaQuery.widthOf(context));
          final width = min(room.maxWidth * _share, isLying ? _widestLying : _widest);
          return RowEnds(
            extent: width,
            child: PageView.builder(
              key: ObjectKey(_pagesFor(width / room.maxWidth)),
              controller: _pages,
              padEnds: false,
              clipBehavior: Clip.none,
              // The ones beside it have their pictures before they come.
              allowImplicitScrolling: true,
              itemCount: max(1, _count),
              onPageChanged: _onPage,
              itemBuilder: (context, index) => Padding(
                padding: EdgeInsetsDirectional.only(end: Room.of(context).cardGap),
                child: switch (_picks.elementAtOrNull(index)) {
                  final Pick pick => _buildCard(pick, index, isLying: isLying),
                  null => _buildNext(index),
                },
              ),
            ),
          );
        },
      ),
    ),
  );

  Widget _buildCard(Pick pick, int index, {required bool isLying}) {
    final isHere = index == _index;
    return Pressable(
      onPress: () => isHere ? widget.onOpen(pick) : unawaited(_goTo(index)),
      onHold: () => widget.onHold(pick),
      child: _Card(
        isFocused: _hasFocus && isHere,
        child: _PickWords(
          pick: pick,
          isLying: isLying,
          // Under a finger nothing else says what most people want here.
          isLit: isHere && (_hasFocus || Hands.areFingers(context)),
          onPlay: () => widget.onPlay(pick),
        ),
      ),
    );
  }

  /// Stands for those that are still to come. When they do not, whoever is there can ask for them again.
  Widget _buildNext(int index) {
    final isFocused = _hasFocus && index == _index;
    return switch (widget.state.failure) {
      null => _Card(
        isFocused: isFocused,
        child: const Center(child: Spinner()),
      ),
      final failure => Pressable(
        onPress: () => unawaited(_goTo(index)),
        child: _Card(
          isFocused: isFocused,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 20,
            children: [
              Flexible(
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    describeError(failure),
                    style: TextStyles.heading,
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.fade,
                  ),
                ),
              ),
              BroadButton(
                icon: const Icon(AppIcons.replay),
                label: t('try_again'),
                isFocused: isFocused || index == _index && Hands.areFingers(context),
              ),
            ],
          ),
        ),
      ),
    };
  }
}

class _Card extends StatelessWidget {
  const _Card({this.isFocused = false, required this.child});

  static final _radius = BorderRadius.circular(16);

  /// Such a large one does not grow with the highlight, or it would lie over what is around it.
  final bool isFocused;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: Palette.surface, borderRadius: _radius),
    foregroundDecoration: BoxDecoration(
      border: Border.all(color: isFocused ? Palette.focus : Palette.clear, width: 3),
      borderRadius: _radius,
    ),
    child: child,
  );
}

/// The poster, what there is to know, and the button that plays it. The poster takes what the others leave.
class _PickWords extends StatelessWidget {
  const _PickWords({required this.pick, required this.isLying, required this.isLit, required this.onPlay});

  static const _posterShape = 2 / 3;

  final Pick pick;

  /// See [PickDeck._isLying].
  final bool isLying;
  final bool isLit;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, room) => isLying
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
              _buildPoster(room.maxHeight),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Align(alignment: AlignmentDirectional.topStart, child: _buildWords(context)),
                    ),
                    _buildButton(),
                  ],
                ),
              ),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              Expanded(
                child: LayoutBuilder(builder: (context, left) => Center(child: _buildPoster(left.maxHeight))),
              ),
              _buildWords(context),
              _buildButton(),
            ],
          ),
  );

  Widget _buildPoster(double height) => AspectRatio(
    aspectRatio: _posterShape,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(Sizes.radius),
      child: ItemPicture(
        item: pick.item,
        artwork: pick.item.poster,
        width: height * _posterShape,
        name: pick.item.name,
      ),
    ),
  );

  Widget _buildWords(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 4,
    children: [
      Text(pick.item.name ?? '', style: TextStyles.heading, maxLines: 2, overflow: TextOverflow.ellipsis),
      FactsLine(
        facts: describePick(pick, now: ServicesScope.of(context).now().toLocal()),
        style: TextStyles.small,
        isWrapping: true,
      ),
      if (describeWhy(pick) case final String why)
        Text(
          why,
          style: TextStyles.small.copyWith(color: Palette.accent),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
    ],
  );

  Widget _buildButton() => Pressable(
    onPress: onPlay,
    child: BroadButton(icon: const Icon(AppIcons.play), label: t('play'), isFocused: isLit),
  );
}
