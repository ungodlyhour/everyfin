import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../components/avatar.dart';
import '../components/edges.dart';
import '../components/observe.dart';
import '../components/pressable.dart';
import '../components/room.dart';
import '../components/session_host.dart';
import '../components/under_top.dart';
import '../components/way_back.dart';
import '../constants.dart';
import '../i18n.dart';
import '../input/remote.dart';
import '../input/tab_stops.dart';
import '../platform/platform.dart';
import '../scope.dart';
import '../theme.dart';
import 'music/music_sign.dart';
import 'music/music_strip.dart';
import 'person_sheet.dart';
import 'remote/cast_button.dart';
import 'remote/device_panel.dart';
import 'unnoted.dart';

/// Room for the corner on a screen that has something else there. Takes none while the corner is empty.
class CornerSpace extends StatelessWidget {
  /// Beside a row at the top of the screen.
  const CornerSpace.beside({super.key}) : _isBeside = true, _isBelow = false;

  /// Beside the title of a page. That is below the corner where it has a line of its own, see [Room.hasLine].
  const CornerSpace.besideTitle({super.key}) : _isBeside = true, _isBelow = true;

  /// Above a list that starts where the title of its page does, which leaves some room of its own.
  const CornerSpace.above({super.key}) : _isBeside = false, _isBelow = true;

  final bool _isBeside;

  /// Whether it is below that line.
  final bool _isBelow;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.maybeOf(context);
    final room = Room.of(context);
    if (session == null || room.hasUprightBars || _isBelow && room.hasLine) {
      return const SizedBox.shrink();
    }

    final platform = ServicesScope.of(context).platform;
    final corner = context.findAncestorStateOfType<_ScreenCornerState>();
    final hasPerson = corner?.widget.hasPerson ?? false;
    return ObserveAll(
      [session.music.song, session.player.isUnnoted, platform.atHand, ?corner?._hasCast],
      builder: (context) {
        final widths = [
          if (session.music.song.value != null && !WithMusicStrip.isUsedOn(room, platform)) MusicSign.width,
          if (hasPerson && session.player.isUnnoted.value) UnnotedSign.size,
          if (hasPerson) _Person.width,
          if (corner?._hasCast.value ?? false) _Cast.width,
        ];
        return switch (widths) {
          [] => const SizedBox.shrink(),
          _ when _isBeside => SizedBox(width: widths.fold(0, (sum, width) => sum! + width + ScreenCorner._gap)),
          _ => const SizedBox(height: 40),
        };
      },
    );
  }
}

/// What the remote can be on in the corner, from left to right.
enum _Stop { music, person, cast }

/// A screen with what stays within reach everywhere in its corner: the music that plays, the way to other people, and the
/// one to other devices. Up from the top of the screen leads to it. Where bars stand upright they do so below the way back.
class ScreenCorner extends StatefulWidget {
  const ScreenCorner({super.key, required this.child, required this.hasPerson, required this.hasCast});

  static const _gap = 12.0;

  static double _topIn(Room room) => room.isAmple ? 22 : Room.lineTop;

  final Widget child;
  final bool hasPerson;

  /// Whether there is anything on the screen that could play on another device.
  final bool hasCast;

  /// The same for a screen on which that changes.
  static void showCast(BuildContext context, {required bool isShown}) =>
      context.findAncestorStateOfType<_ScreenCornerState>()?._showCast(isShown: isShown);

  /// Moves the remote to the corner. Returns whether there is anything.
  static bool enter(BuildContext context) => context.findAncestorStateOfType<_ScreenCornerState>()?._enter() ?? false;

  @override
  State<ScreenCorner> createState() => _ScreenCornerState();
}

class _ScreenCornerState extends State<ScreenCorner> {
  /// Null before someone has signed in.
  late final Session? _session = SessionScope.maybeOf(context);
  late final MusicPlayer? _music = _session?.music;
  late final Services _services = ServicesScope.of(context);
  late final ClientPlatform _platform = _services.platform;
  late final _hasCast = Observable(_findsCast);
  late bool _isCastShown = widget.hasCast;
  late final List<void Function()> _stops;
  final _node = FocusNode();
  final _screenNode = FocusNode();
  late Room _room;
  bool _hasFocus = false;
  _Stop _stop = _Stop.music;

  /// Whether a list has scrolled under the corner and taken it along.
  bool _isGone = false;

  /// Whether the music that plays stands elsewhere on the page, where a thumb gets at it.
  bool get _hasStrip => WithMusicStrip.isUsedOn(_room, _platform);

  bool get _hasSign => _music?.song.value != null && !_hasStrip;

  bool get _findsCast => _isCastShown && _session != null && _services.hasCastButton;

  List<_Stop> get _there => [
    if (_hasSign) _Stop.music,
    if (widget.hasPerson) _Stop.person,
    if (_hasCast.value) _Stop.cast,
  ];

  @override
  void initState() {
    super.initState();
    _stops = [
      ?_music?.song.listen(_onSong),
      ?_music?.isFetching.listen((_) => setState(() {})),
      ?_session?.player.isUnnoted.listen((_) => setState(() {})),
      _platform.atHand.listen((_) => setState(_settle)),
      _services.preferences.usesCasts.listen((_) => _showCast(isShown: _isCastShown)),
    ];
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _room = Room.of(context);
    _settle();
  }

  @override
  void dispose() {
    for (final stop in _stops) {
      stop();
    }
    _node.dispose();
    _screenNode.dispose();
    super.dispose();
  }

  /// Where the sign has gone, the next one is left to be on.
  void _settle() => _stop = _there.contains(_stop) ? _stop : _there.firstOrNull ?? _stop;

  void _showCast({required bool isShown}) {
    _isCastShown = isShown;
    final hasCast = _findsCast;
    if (hasCast != _hasCast.value) {
      _change(isGone: !hasCast && _stop == _Stop.cast, () => _hasCast.value = hasCast);
    }
  }

  void _onSong(BaseItemDto? song) => _change(isGone: song == null && _stop == _Stop.music, () {});

  void _change(VoidCallback change, {required bool isGone}) {
    if (isGone) {
      _leave();
    }
    setState(() {
      change();
      // What goes away is not told that it lost the remote.
      _hasFocus = _hasFocus && !isGone;
    });
  }

  bool _enter() {
    final first = _there.firstOrNull;
    if (first == null) {
      return false;
    }

    _stop = first;
    _node.requestFocus();
    return true;
  }

  /// Back to where the remote was. That may be gone, as an error is once the page has loaded after all.
  void _leave() {
    // Whatever else on the screen keeps Back to itself gets here too.
    if (!_hasFocus) {
      return;
    }

    final scope = _node.enclosingScope!;
    _node.unfocus(disposition: UnfocusDisposition.previouslyFocusedChild);
    if (scope.focusedChild == null) {
      _screenNode.traversalDescendants.firstOrNull?.requestFocus();
    }
  }

  bool _onScreenPress(RemotePress press) =>
      // Whoever holds the key to get to the top of a list wants to stop there.
      press.key == RemoteKey.up && !press.isRepeat && !_hasFocus && _enter();

  bool _onPress(RemotePress press) {
    final there = _there;
    final index = there.indexOf(_stop);
    final isUpright = _room.hasUprightBars;
    final (before, after) = isUpright ? (RemoteKey.up, RemoteKey.down) : (RemoteKey.left, RemoteKey.right);
    switch (press.key) {
      case final key when key == before && index > 0:
        _point(there[index - 1]);
      case final key when key == after && index + 1 < there.length:
        _point(there[index + 1]);
      case RemoteKey.down || RemoteKey.left:
      case RemoteKey.right when isUpright:
        _leave();
      case RemoteKey.select:
        if (!press.isRepeat) {
          _open(_stop);
        }
      case _:
        return false;
    }
    return true;
  }

  bool _onTab(TabPress press) {
    final there = _there;
    final next = press.from(there.indexOf(_stop), count: there.length);
    if (next != null) {
      _point(there[next]);
    }
    return next != null;
  }

  void _point(_Stop stop) {
    if (stop != _stop) {
      setState(() => _stop = stop);
    }
  }

  void _open(_Stop stop) => switch (stop) {
    _Stop.music => SessionHost.showMusic(context),
    _Stop.person => unawaited(openPersonMenu(context)),
    _Stop.cast => unawaited(openDevices(context)),
  };

  bool _isOn(_Stop stop) => _hasFocus && _stop == stop;

  Widget _buildStop(_Stop stop, Widget child, {bool isReady = true}) => Pressable(
    onHighlight: ({required isPointed}) => isPointed ? _point(stop) : null,
    onPress: isReady ? () => _open(stop) : null,
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    final music = _music;
    if (music == null) {
      return widget.child;
    }

    final song = music.song.value;
    final isFetching = music.isFetching.value;
    final bars = BarSide.of(context);
    final signs = [
      if ((song != null || isFetching) && !_hasStrip)
        _buildStop(
          _Stop.music,
          MusicSign(song: song, isFetching: isFetching, isFocused: _isOn(_Stop.music)),
          isReady: song != null,
        ),
      if (widget.hasPerson && _session!.player.isUnnoted.value) const UnnotedSign(),
      if (widget.hasPerson) _buildStop(_Stop.person, _Person(isFocused: _isOn(_Stop.person))),
      if (_hasCast.value) _buildStop(_Stop.cast, _Cast(isFocused: _isOn(_Stop.cast))),
    ];
    final corner = AnimatedOpacity(
      key: const ValueKey('corner'),
      opacity: _isGone && !_hasFocus && bars == null ? 0 : 1,
      duration: scrollDuration,
      child: RemoteArea(
        focusNode: _node,
        canFocus: _there.isNotEmpty,
        onPress: _onPress,
        onTab: _onTab,
        onFocusChange: (hasFocus) => setState(() => _hasFocus = hasFocus),
        child: Flex(
          direction: bars == null ? Axis.horizontal : Axis.vertical,
          spacing: ScreenCorner._gap,
          children: signs,
        ),
      ),
    );
    return BackForKeys(
      isKept: _hasFocus,
      onBack: _leave,
      child: Stack(
        fit: StackFit.expand,
        children: [
          BarSide(
            bars: signs.isEmpty || bars == null
                ? bars
                : BarSide.leave(bars, height: signs.length * (BarSide.button + BarSide.gap) - BarSide.gap),
            child: UnderTop(
              top: ScreenCorner._topIn(_room),
              height: Sizes.corner,
              onChange: (isUnder) => setState(() => _isGone = isUnder),
              child: RemoteArea(focusNode: _screenNode, canFocus: false, onPress: _onScreenPress, child: widget.child),
            ),
          ),
          if (bars != null)
            BarSide.place(bars, child: corner)
          else
            PositionedDirectional(
              top: ScreenCorner._topIn(_room),
              end: Room.marginsOf(context, inset: 16).end,
              child: corner,
            ),
        ],
      ),
    );
  }
}

class _Cast extends StatelessWidget {
  const _Cast({required this.isFocused});

  static const width = 48.0;

  final bool isFocused;

  @override
  Widget build(BuildContext context) {
    final Session(:devices) = SessionScope.of(context);
    return ObserveAll(
      [devices.current, devices.coming],
      builder: (_) => Semantics(
        button: true,
        label: describeCastButton(devices),
        child: _Ground(
          width: width,
          isFocused: isFocused,
          child: CastSign(color: isFocused ? Palette.onFocus : null),
        ),
      ),
    );
  }
}

class _Person extends StatelessWidget {
  const _Person({required this.isFocused});

  static const width = 56.0;

  final bool isFocused;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: t('switch_person'),
    child: _Ground(width: width, isFocused: isFocused, child: const OwnAvatar(size: 30)),
  );
}

/// What a sign stands on: nothing in a line, and the same as the way back where that is above it.
class _Ground extends StatelessWidget {
  const _Ground({required this.width, required this.isFocused, required this.child});

  /// In a line.
  final double width;
  final bool isFocused;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final isUpright = Room.of(context).hasUprightBars;
    return Container(
      width: isUpright ? BarSide.button : width,
      height: Sizes.corner,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: isFocused ? Palette.focus : (isUpright ? BarSide.ground : Palette.clear),
        borderRadius: BorderRadius.circular(isUpright ? BarSide.button / 2 : Sizes.radius),
      ),
      child: child,
    );
  }
}
