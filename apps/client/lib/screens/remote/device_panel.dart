import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../../components/button_row.dart';
import '../../components/edges.dart';
import '../../components/load_view.dart';
import '../../components/observe.dart';
import '../../components/option_menu.dart';
import '../../components/panel.dart';
import '../../components/room.dart';
import '../../components/room_text.dart';
import '../../components/sheet.dart';
import '../../components/sight_listener.dart';
import '../../components/spinner.dart';
import '../../components/toasts.dart';
import '../../constants.dart';
import '../../i18n.dart';
import '../../icons.dart';
import '../../input/hands.dart';
import '../../input/remote.dart';
import '../../scope.dart';
import '../../theme.dart';
import '../play_item.dart';
import 'cast_texts.dart';
import 'control_screen.dart';
import 'panel_page.dart';
import 'volume_line.dart';

/// What has to do with the other device itself. The newest of these is the one that counts.
const deviceSubject = 'device';

IconData thisDeviceIcon(BuildContext context) => Hands.canTouch(context) ? AppIcons.phone : AppIcons.display;

/// Lets someone choose where everything plays from now on.
Future<void> openDevices(BuildContext context) async {
  final Session(:devices) = SessionScope.of(context);
  final toasts = ServicesScope.of(context).toasts;
  final navigator = Navigator.of(context);
  if (!await _choose(context)) {
    return;
  }

  final remote = devices.current.value;
  if (remote == null) {
    return;
  }

  // With nothing on there yet, the next step is to find something to play here.
  if (remote.item == null) {
    toasts.show(Toast(t('device_chosen', {'name': remote.name}), icon: AppIcons.cast, subject: deviceSubject));
  } else if (navigator.mounted) {
    openControls(navigator);
  }
}

/// Plays one item on a device to be chosen, as does everything after it. What plays here already moves there with its
/// queue, from where it is.
Future<void> playOnDevice(BuildContext context, BaseItemDto item, {Future<void> Function()? onPlay}) async {
  final Session(:player) = SessionScope.of(context);
  if (player.state.value.item?.id == item.id) {
    return openDevices(context);
  }

  final navigator = Navigator.of(context);
  await _choose(
    context,
    instead: Instead(item, onPlay ?? () async => navigator.mounted ? await playItem(navigator.context, item) : null),
  );
}

/// What plays here moves to the device, unless something else is to play there [instead]. Returns whether anything came
/// of it.
Future<bool> _choose(BuildContext context, {Instead? instead}) async {
  final Session(:devices, :player) = SessionScope.of(context);
  final toasts = ServicesScope.of(context).toasts;
  final wasPlaying = !player.isIdle;
  // Somebody may try one after the other. One that cannot take it changes nothing for one that is still on its way.
  final open = <Future<DeviceChoice>>{};
  Future<DeviceChoice>? last;
  await Navigator.of(context).push(
    OverRoute<void>(
      (_) => _DevicePanel(
        devices: devices,
        instead: instead,
        onChoose: (choice) {
          last = choice;
          open.add(choice);
          choice.whenComplete(() => open.remove(choice)).ignore();
        },
      ),
      from: context,
    ),
  );
  final isOpen = open.isNotEmpty;
  final choice = open.lastOrNull ?? last;
  if (choice == null) {
    return false;
  }

  // Nobody waits in front of the list for a Chromecast that takes a while. It goes on without them. Where a video ends here
  // because the device has it by now, that has taken the list along.
  Toast tell(String text) {
    final toast = Toast(text, icon: AppIcons.cast, subject: deviceSubject);
    toasts.show(toast);
    return toast;
  }

  final connecting = switch (devices.coming.value) {
    ComingCast(:final device) when isOpen && !(wasPlaying && player.isIdle) => tell(
      t('cast_connecting', {'name': device.name}),
    ),
    _ => null,
  };
  final DeviceChoice(:isMade, :news) = await choice;
  connecting == null ? null : toasts.remove(connecting);
  if (news != null && isOpen) {
    tell(describeCast(news)!);
  }
  return isMade;
}

/// Everything that what plays here can go to. The search at home lasts only while somebody looks at this list.
class _DevicePanel extends StatefulWidget {
  const _DevicePanel({required this.devices, required this.instead, required this.onChoose});

  final RemoteDevices devices;
  final Instead? instead;

  /// Hears of each choice as soon as it is made, and completes it with what came of it. It closes by itself once one has
  /// worked.
  final void Function(Future<DeviceChoice> choice) onChoose;

  @override
  State<_DevicePanel> createState() => _DevicePanelState();
}

class _DevicePanelState extends State<_DevicePanel> {
  static const _thisDevice = '';
  static const _permission = 'permission';

  /// A sheet is as high as this many rows for as long as it is open, with what is said below them. It would grow upwards
  /// with each device that is found, and take all others along under a finger.
  static const _rows = 7;

  late final Services _services = ServicesScope.of(context);
  late final String _userId = SessionScope.of(context).account.userId;
  late final OverRoute<Object?> _route = ModalRoute.of(context)! as OverRoute<Object?>;
  late final SightListener _sight;
  final _list = DeviceList();

  late final CastSearch? _search = _services.platform.castSearch;
  late final bool _onlyFCast = !_services.platform.isNear || !_services.preferences.usesCasts.value;
  StreamSubscription<List<CastNeighbour>>? _finds;
  List<CastNeighbour> _casts = const [];
  SearchRefused? _refusal;

  /// Whether it has been looking for so long that something should have turned up.
  bool _isLate = false;
  Timer? _patience;

  CastNews? _trouble;
  final _listNode = FocusNode();
  final _footNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _sight = SightListener(_services.platform, onHide: _rest, onShow: _look);
    if (_sight.isInSight) {
      _look();
    }
  }

  @override
  void dispose() {
    _sight.dispose();
    _rest();
    _listNode.dispose();
    _footNode.dispose();
    super.dispose();
  }

  void _look() {
    _finds ??= _search
        ?.search(onlyFCast: _onlyFCast)
        .listen(
          (casts) => setState(() {
            _casts = _onlyFCast ? casts.where((device) => device.fcast != null).toList() : casts;
            _refusal = null;
          }),
          onError: (Object error, StackTrace stack) => error is SearchRefused
              ? setState(() => _refusal = error)
              : _services.logger.error('Could not look for Chromecasts', error, stack),
        );
    _patience ??= _search == null ? null : Timer(castSearchPatience, () => setState(() => _isLate = true));
  }

  /// An app that nobody sees looks for nothing.
  void _rest() {
    unawaited(_finds?.cancel());
    _finds = null;
    _patience?.cancel();
    _patience = null;
  }

  void _choose(String id, List<OtherDevice> others) {
    if (id == _permission) {
      return unawaited(_refusal!.openSettings());
    }

    final RemoteDevices(:current, :choose, :release) = widget.devices;
    final device = others.where((other) => other.id == id).firstOrNull;
    // One that went the moment it was pressed.
    if (device == null && id != _thisDevice) {
      return;
    }

    if (device case OtherCast(:final device) when current.value?.session.value.id != id) {
      return unawaited(_cast(device));
    }

    _route.leave();
    switch (device) {
      case null:
        release(isChosen: true);
        widget.onChoose(_begin());
      case OtherApp(:final session) when current.value?.session.value.id != id:
        widget.onChoose(choose(session, instead: widget.instead));
      case _:
        widget.onChoose(_begin());
    }
  }

  /// What is to play instead, on the device that is in use by now.
  Future<DeviceChoice> _begin() async {
    await widget.instead?.begin();
    return const DeviceChoice.made();
  }

  Future<void> _cast(CastNeighbour device) async {
    setState(() => _trouble = null);
    // It may be closed by the time this is needed.
    final route = _route;
    final choice = widget.devices.cast(device, instead: widget.instead);
    widget.onChoose(choice);
    final DeviceChoice(:isMade, :news) = await choice;
    if (isMade) {
      return route.leave();
    }

    if (mounted && news != null) {
      setState(() => _trouble = news);
    }
  }

  void _letGo() {
    _route.leave();
    unawaited(widget.devices.letGo());
  }

  /// Leaves what is on there to the others.
  void _leave() {
    _route.leave();
    widget.devices.release(isChosen: true);
  }

  bool _onPress(RemotePress press) {
    final next = switch (press.key) {
      RemoteKey.down when _listNode.hasFocus => _footNode,
      RemoteKey.up when _footNode.hasFocus => _listNode,
      _ => null,
    };
    if (next?.context == null) {
      return false;
    }

    next!.requestFocus();
    return true;
  }

  /// With the one in use or on its way, also before it was found again.
  List<OtherDevice> _update(List<SessionInfoDto> apps) {
    final RemoteDevices(:coming, :current, :casting) = widget.devices;
    final used = coming.value?.device ?? (current.value == null ? null : casting.value?.device);
    return _list.update(
      userId: _userId,
      apps: apps,
      casts: [if (used != null && !_casts.any((device) => device.id == used.id)) used, ..._casts],
    );
  }

  @override
  Widget build(BuildContext context) => RemoteArea(
    canFocus: false,
    onPress: _onPress,
    child: Observe(widget.devices.current, builder: _buildPanel),
  );

  Widget _buildPanel(BuildContext context, RemotePlayer? remote) => Panel(
    title: t(_services.hasCastButton ? 'cast_to' : 'play_on'),
    foot: remote == null || !_services.platform.isNear && widget.devices.casting.value?.device.fcast == null
        ? null
        : _buildInUse(remote),
    child: LoadView(
      load: widget.devices.getDevices,
      interval: panelRefresh,
      builder: (context, apps) => ObserveAll(
        [widget.devices.casting, widget.devices.coming],
        builder: (context) {
          final others = _update(apps);
          final list = PanelPage(
            focusNode: _listNode,
            // Below the list where that can still grow, because above it this would move it.
            text: others.isEmpty && _search == null ? t('devices_none') : null,
            selected: widget.devices.current.value?.session.value.id ?? _thisDevice,
            onSelect: (id) => _choose(id, others),
            options: [
              Option(value: _thisDevice, label: t('this_device'), icon: thisDeviceIcon(context)),
              for (final device in others) _describe(device, others),
              if (_refusal != null)
                Option(
                  value: _permission,
                  label: t('open_settings'),
                  detail: t('casts_refused_detail', {'app': appName}),
                  icon: AppIcons.settings,
                ),
            ],
          );
          return _search == null ? list : _withNews(list, hasOthers: others.isNotEmpty);
        },
      ),
    ),
  );

  /// What can be done with the one in use without its remote.
  Widget _buildInUse(RemotePlayer remote) => Observe(
    remote.session,
    builder: (context, _) => Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        if (remote.can(GeneralCommandType.setVolume)) VolumeLine(remote: remote),
        ButtonRow(
          kind: RowKind.steps,
          focusNode: _footNode,
          actions: [
            RowAction(
              label: remote.isShared ? t('disconnect') : describeLettingGo(widget.devices),
              icon: AppIcons.disconnect,
              onSelect: remote.isShared ? _leave : _letGo,
            ),
          ],
        ),
      ],
    ),
  );

  Option<String> _describe(OtherDevice device, List<OtherDevice> others) {
    final isAwaited = device.id == widget.devices.coming.value?.device.id;
    return Option(
      value: device.id,
      label: device.name,
      detail: isAwaited
          ? switch (widget.devices.casting.value) {
              final CastNews news => describeCast(news) ?? t('cast_starting'),
              null => t('connecting'),
            }
          : switch (device) {
              OtherApp(:final session) => [
                ?session.client,
                if (session case SessionInfoDto(:final userId, :final String userName) when userId != _userId)
                  _services.platform.isNear ? t('plays_as', {'person': userName}) : userName,
                ?session.nowPlayingItem?.name,
              ],
              OtherCast(:final device) => [
                if (device.fcast != null) t('fcast') else t(device.hasPicture ? 'chromecast' : 'speaker'),
                // Two may well have one name.
                if (device.model.isNotEmpty && others.where((other) => other.name == device.name).length > 1)
                  device.model,
                if (widget.devices.current.value case final RemotePlayer remote
                    when remote.session.value.id == device.id)
                  ?remote.item?.name
                else if (device.playing.isNotEmpty)
                  device.playing,
              ],
            }.join('  ·  '),
      icon: AppIcons.cast,
      picture: isAwaited ? const SizedBox(width: OptionRow.iconSize, child: Spinner(size: 20)) : null,
    );
  }

  Widget _withNews(Widget list, {required bool hasOthers}) {
    final isSheet = Room.of(context).isNarrow;
    return SizedBox(
      height: isSheet ? _rows * OptionList.defaultRowHeight * RoomText.growthOf(context) : null,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Flexible(
            fit: isSheet ? FlexFit.tight : FlexFit.loose,
            child: MediaQuery.removeViewPadding(context: context, removeBottom: true, child: list),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(16, 10, 16, 10 + WithinEdges.lowerOf(context)),
            child: _buildNews(hasOthers: hasOthers),
          ),
        ],
      ),
    );
  }

  /// What is to be said about looking for Chromecasts, or about the one that was chosen.
  Widget _buildNews({required bool hasOthers}) {
    final (text, isProblem) = switch (_trouble) {
      final CastNews trouble => (describeCast(trouble), true),
      null when _refusal != null => (t('casts_refused', {'app': appName}), false),
      null when _casts.isNotEmpty => (null, false),
      null when _isLate => ([if (!hasOthers) t('devices_none'), t('casts_none')].join(' '), false),
      null => (t('casts_looking'), false),
    };
    // It keeps the room of a line where it says nothing, or a list that fills the panel would move when it does.
    return Semantics(
      liveRegion: true,
      child: Text(text ?? '', style: TextStyles.small.copyWith(color: isProblem ? Palette.problem : Palette.textMuted)),
    );
  }
}
