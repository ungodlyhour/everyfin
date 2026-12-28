import 'dart:async';
import 'dart:math';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../../components/button_tiles.dart';
import '../../components/detail_text.dart';
import '../../components/dialog.dart';
import '../../components/load_view.dart';
import '../../components/option_menu.dart';
import '../../components/panel.dart';
import '../../components/quiet_panel.dart';
import '../../components/room.dart';
import '../../components/room_text.dart';
import '../../components/section_column.dart';
import '../../components/single_stop.dart';
import '../../components/spinner.dart';
import '../../download_words.dart';
import '../../format.dart';
import '../../i18n.dart';
import '../../icons.dart';
import '../../input/hands.dart';
import '../../input/remote.dart';
import '../../quality_words.dart';
import '../../scope.dart';
import '../../theme.dart';
import '../../track_words.dart';
import '../custom_quality.dart';
import '../track_options.dart';

/// Whether every byte costs something where this device is.
bool isLineCostly(Services services) => services.platform.network?.way.value.kind == NetworkKind.costly;

/// How many of the next episodes of a series somebody wants ready. Null when they have not said it. With [canBeNone] that is
/// one of the answers.
Future<int?> chooseReadyCount(BuildContext context, {required int selected, required bool canBeNone}) async {
  final chosen = await showOptions(
    context,
    title: t('download_keep_next'),
    selected: selected,
    options: [
      for (final count in [if (canBeNone) 0, ...nextEpisodeCounts])
        Option(value: count, label: describeReadyCount(count)),
    ],
  );
  return chosen?.value;
}

/// What taking something along means, and what there is to choose about it. It closes with whether that is on its way.
class OfferSheet extends StatefulWidget {
  const OfferSheet(this.draft, {super.key, required this.isAsked, required this.onAdd});

  final OfferDraft draft;

  /// Whether somebody wants to choose a quality.
  final bool isAsked;

  /// Has it brought here. The time is null where nobody could choose one.
  final Future<bool> Function({required bool? mayCost, required DownloadTime? time}) onAdd;

  @override
  State<OfferSheet> createState() => _OfferSheetState();
}

class _OfferSheetState extends State<OfferSheet> {
  final _list = FocusNode();
  final _button = FocusNode();

  /// The second one, where there are two.
  final _other = FocusNode();
  late final Session _session = SessionScope.of(context);
  late final Services _services = ServicesScope.of(context);
  late final void Function() _stopListening;

  /// Null for as long as nobody has chosen that for this alone.
  bool? _ownMayCost;

  /// Those whose qualities are all in sight. Null until it is known what there is to choose.
  Set<OfferPart>? _open;

  /// Whether it is to begin as soon as the server has said what comes, unless that is not what was chosen.
  bool _isEager = false;

  /// When whoever has pressed wants it made. Null where there was nothing to choose about that.
  DownloadTime? _time;

  /// Whether there is, by what the server has said last.
  bool _canWait = false;

  /// Whether the server has been asked about the other qualities as well.
  bool _isAhead = false;
  bool _isAdding = false;
  Object? _error;

  OfferDraft get _draft => widget.draft;

  @override
  void initState() {
    super.initState();
    _stopListening = _draft.revision.listen((_) => _follow());
    _open = _findOpen();
    _canWait = _draft.canWait;
    _askAhead();
    _askNight();
  }

  @override
  void dispose() {
    _stopListening();
    _list.dispose();
    _button.dispose();
    _other.dispose();
    super.dispose();
  }

  void _follow() {
    setState(() {
      _open ??= _findOpen();
      // While the server is asked about something else: buttons that come and go nobody can press.
      _canWait = _draft.isAsking ? _canWait : _draft.canWait;
    });
    if (!_canWait && _other.hasFocus) {
      _button.requestFocus();
    }
    if (_isEager && !_draft.isAsking) {
      _isEager = false;
      final time = _time ?? _lastTime.value;
      // Whoever has gone back wants none of it.
      if (_draft.gaps.isEmpty && (time != null || !_canWait) && (ModalRoute.isCurrentOf(context) ?? true)) {
        return unawaited(_start(time));
      }
    }
    _askAhead();
    _askNight();
  }

  void _askNight() {
    if (!_draft.isAsking) {
      unawaited(_draft.foretellNight());
    }
  }

  /// Whoever sees the qualities of a video wants to know what each of them is.
  void _askAhead() {
    if (!_isAhead && !_draft.isAsking && _draft.offer != null && (_open?.contains(OfferPart.videos) ?? false)) {
      _isAhead = true;
      unawaited(_draft.askAhead(isWanted: () => mounted));
    }
  }

  /// Whoever wants to choose sees all there is at once, and so does who has a reason to.
  Set<OfferPart>? _findOpen() {
    final offer = _draft.offer;
    if (offer == null) {
      return null;
    }

    final hasReason = widget.isAsked || offer.size > offer.room || _draft.gaps.isNotEmpty;
    return {if (hasReason) ..._draft.parts.take(1)};
  }

  /// When this person last wanted something made that the server has to convert.
  Setting<DownloadTime?> get _lastTime => _session.preferences.downloadTime;

  bool get _mayCost => _ownMayCost ?? _services.preferences.downloadsMayCost.value;

  Future<void> _start(DownloadTime? time) async {
    if (_isAdding || !_draft.canCome) {
      return;
    }

    _time = time;
    if (_draft.isAsking) {
      return setState(() => _isEager = true);
    }
    if (_canWait) {
      _lastTime.value = time;
    }

    setState(() => _isAdding = true);
    try {
      final isComing = await holdWhile(context, widget.onAdd(mayCost: _ownMayCost, time: time ?? _lastTime.value));
      if (mounted) {
        Navigator.of(context).pop(isComing);
      }
    } on Exception catch (error, stack) {
      _services.logger.error('Could not take something along', error, stack);
      if (mounted) {
        setState(() {
          _isAdding = false;
          _error = error;
        });
      }
    }
  }

  void _retry() {
    setState(() => _error = null);
    unawaited(_draft.ask());
  }

  /// Whoever goes on choosing presses again once they are done.
  void _takeBack() => setState(() => _isEager = false);

  /// Only for videos: of music nobody puts a quality together.
  Future<void> _putTogether() async {
    _takeBack();
    const part = OfferPart.videos;
    final current = _draft.qualityOf(part);
    final last = _session.preferences.customDownloadQuality;
    final known = current.custom ?? last.value;
    final chosen = await putQualityTogether(
      context,
      start: known ?? beginCustom(current: current, fileBitrate: _draft.bitrateOf(part)),
      codecs: _draft.codecs,
      findSwitchedOff: _draft.findSwitchedOff,
      foretell: _draft.canForetell ? _foretell : null,
      isReady: current.custom == null && last.value != null,
    );
    if (chosen != null) {
      last.value = chosen;
      _chooseQuality(part, Quality.custom(chosen));
    }
  }

  Future<List<String>> _foretell(Quality quality) async {
    final all = await _draft.foretell(quality);
    return all.isEmpty
        ? const []
        : describeForecast(all, chosen: quality, isAdministrator: _session.profile.isAdministrator);
  }

  void _chooseQuality(OfferPart part, Quality quality) {
    _takeBack();
    unawaited(_draft.chooseQuality(part, quality));
  }

  void _chooseVersion(TitleFile version) {
    _takeBack();
    _draft.chooseVersion(version);
  }

  Future<void> _chooseSound(TitleFile file) async {
    _takeBack();
    final selected = _draft.audioIndex ?? file.copy?.audioIndex;
    final chosen = await showOptions(
      context,
      title: t('audio'),
      selected: selected,
      options: [
        ...trackOptions(
          _session,
          [...file.source.audioStreams.where((track) => file.sounds.contains(track.index))],
          among: file.source.audioStreams,
          selected: selected,
          isElsewhere: true,
        ),
      ],
    );
    if (chosen != null && mounted) {
      _draft.chooseSound(chosen.value);
    }
  }

  Future<void> _chooseReady() async {
    _takeBack();
    final count = await chooseReadyCount(context, selected: _draft.readyCount, canBeNone: _draft.isNextOptional);
    if (count != null && mounted) {
      unawaited(_draft.chooseReadyCount(count));
    }
  }

  bool get _removesWatched => _draft.removesWatched ?? _services.preferences.removesWatched.value;

  bool _onPress(RemotePress press) {
    final next = switch (press.key) {
      RemoteKey.up when _button.hasFocus || _other.hasFocus => _list,
      RemoteKey.down when _list.hasFocus => _button,
      RemoteKey.left || RemoteKey.right when _canWait && _button.hasFocus => _other,
      RemoteKey.left || RemoteKey.right when _other.hasFocus => _button,
      _ => null,
    };
    next?.requestFocus();
    return next != null;
  }

  @override
  Widget build(BuildContext context) {
    final offer = _draft.offer;
    // Once something is known, a quality that nobody can say anything about does not take the others away.
    final error = _error ?? (offer == null ? _draft.error : null);
    final foot = offer == null || error != null ? null : _buildFoot(offer);
    return RemoteArea(
      canFocus: false,
      onPress: _onPress,
      child: Panel(
        title: t('download'),
        foot: foot,
        child: switch ((error, offer)) {
          (final error?, _) => ErrorPanel.of(
            error,
            message: error is PlaceGone ? t('download_card_missing') : null,
            onRetry: _retry,
          ),
          (_, null) => LoadingPanel(focusNode: _list),
          (_, final offer?) => _buildOffer(offer, hasButton: foot != null),
        },
      ),
    );
  }

  /// What nobody may miss stays in sight above the button, wherever they are in the list.
  Widget? _buildFoot(DownloadOffer offer) {
    if (_draft.error case final Object error) {
      return _buildDecision([
        describeError(error),
      ], button: _buildButton(t('try_again'), icon: const Icon(AppIcons.replay, size: 22), onSelect: _retry));
    }
    if (!_draft.canCome) {
      return null;
    }

    final size = _draft.size;
    if (_canWait) {
      return _buildDecision([
        ..._describeGaps(),
        [_describeNight(), if (_hasRoomForWhy) t('download_night_why')].join(' '),
        [
          t('download_takes_about', {'size': formatSize(size)}),
          _describeRoom(offer.room, size: size),
        ].join(' '),
      ], button: _buildTimes());
    }

    final button = _buildButton(
      size == 0
          ? t('download')
          : t(_draft.isGuess ? 'download_size_about' : 'download_size', {'size': formatSize(size)}),
      icon: _isEager || _isAdding
          ? const Spinner(size: 22, color: Palette.onFocus)
          : const Icon(AppIcons.download, size: 22),
      onSelect: () => unawaited(_start(null)),
    );
    return _buildDecision([..._describeGaps(), _describeRoom(offer.room, size: size)], button: button);
  }

  Widget _buildDecision(List<String> words, {required Widget button}) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 6,
    children: [
      for (final line in words)
        Padding(
          // Below the words of the rows.
          padding: EdgeInsets.symmetric(horizontal: Room.of(context).isNarrow ? OptionRow.inset / 2 : OptionRow.inset),
          child: DetailText(line, style: TextStyles.small),
        ),
      Padding(padding: const EdgeInsets.only(top: 4), child: button),
    ],
  );

  Widget _buildButton(String label, {required Widget icon, required VoidCallback onSelect, bool isFirst = true}) =>
      SingleStop(
        focusNode: isFirst ? _button : _other,
        isAutofocused: isFirst,
        onSelect: onSelect,
        builder: (context, {required isFocused}) =>
            BroadButton(icon: icon, label: label, isFocused: isFocused || (isFirst && Hands.areFingers(context))),
      );

  /// By when the server has made it when it does so while nobody watches.
  String _describeNight() {
    final night = _draft.night;
    final ready = describeReady(night?.readyAt, now: _services.now());
    return switch (night?.state) {
      NightState.noRoom => t('download_night_no_room'),
      _ when ready == null => t('download_night_quiet'),
      _ => t(_draft.nightCount == 1 ? 'download_night_ready' : 'download_night_first', {'time': ready}),
    };
  }

  /// Whether that also says what it is good for. Otherwise that is among the notes, or it would leave the list no room.
  bool get _hasRoomForWhy => !Room.of(context).isLow && !RoomText.isLarge(context);

  /// Overnight, or now. What somebody took last comes under the finger as the likely one.
  Widget _buildTimes() {
    final first = _lastTime.value ?? DownloadTime.overnight;
    Widget build(DownloadTime time) => _buildButton(
      _nameTime(time),
      icon: (_isEager || _isAdding) && time == _time
          ? Spinner(size: 22, color: time == first ? Palette.onFocus : Palette.text)
          : Icon(time == DownloadTime.overnight ? AppIcons.sleep : AppIcons.download, size: 22),
      onSelect: () => unawaited(_start(time)),
      isFirst: time == first,
    );
    return LayoutBuilder(
      builder: (context, box) {
        final half = (box.maxWidth - BroadButton.gap) / 2;
        final areBeside = DownloadTime.values.every(
          (time) => BroadButton.measure(_nameTime(time), wide: half, around: context) <= BroadButton.height,
        );
        return areBeside
            ? Row(
                spacing: BroadButton.gap,
                children: [for (final time in DownloadTime.values) Expanded(child: build(time))],
              )
            : Column(
                spacing: BroadButton.gap,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [for (final time in DownloadTime.values) build(time)],
              );
      },
    );
  }

  static String _nameTime(DownloadTime time) => switch (time) {
    DownloadTime.overnight => t('download_overnight'),
    DownloadTime.now => t('now'),
  };

  Widget _buildOffer(DownloadOffer offer, {required bool hasButton}) {
    final file = _draft.file;
    final versions = [..._draft.files.where((file) => file.canCome)];
    final hasVersions = versions.length > 1;
    final parts = _draft.parts;
    return SectionColumn(
      firstNode: _list,
      isAutofocused: !hasButton,
      isOpenEnded: true,
      sections: [
        if (hasVersions) ...[
          if (_open!.isNotEmpty) _buildHeading(t('version')),
          for (final version in versions)
            optionSection(
              Option(value: version, label: version.source.name ?? '', detail: _describeVersion(version)),
              id: version.source.id!,
              isTicked: version.source.id == file?.source.id,
              onSelect: () => _chooseVersion(version),
            ),
        ],
        if (_draft.hasReadyCount) ..._buildNext(),
        for (final part in parts)
          if (_open!.contains(part)) ...[
            if (hasVersions || parts.length > 1 || _draft.hasReadyCount) _buildHeading(_nameQuality(part)),
            ..._listQualities(part),
          ] else
            optionSection(
              Option(value: part, label: _nameQuality(part), detail: _describeChosen(part), icon: AppIcons.quality),
              id: part,
              onSelect: () {
                setState(() => _open!.add(part));
                _askAhead();
              },
            ),
        if (file != null && file.sounds.length > 1)
          optionSection(
            Option(value: null, label: t('audio'), detail: _describeSound(file), icon: AppIcons.audio),
            id: 'audio',
            onSelect: () => unawaited(_chooseSound(file)),
          ),
        if (_services.platform.network != null)
          optionSection(
            Option(value: null, label: t('download_only_wifi'), detail: t(_mayCost ? 'off' : 'on')),
            id: 'wifi',
            isTicked: !_mayCost,
            onSelect: () => setState(() => _ownMayCost = !_mayCost),
          ),
        Section.flowing(
          id: 'notes',
          canFocus: false,
          builder: (_, {required isAutofocused}) => Padding(
            padding: const EdgeInsets.fromLTRB(OptionRow.inset, 12, OptionRow.inset, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [for (final note in _listNotes(offer)) DetailText(note, style: TextStyles.small)],
            ),
          ),
        ),
      ],
    );
  }

  /// How many of the next episodes are to be ready, and what becomes of those once they were watched.
  List<Section> _buildNext() => [
    optionSection(
      Option(
        value: null,
        label: t('download_keep_next'),
        detail: [
          describeReadyCount(_draft.readyCount),
          if (_draft.readyCount > 0) t(_canWait ? 'download_next_come_night' : 'download_next_come'),
        ].join(' · '),
        icon: AppIcons.series,
      ),
      id: 'next',
      onSelect: () => unawaited(_chooseReady()),
    ),
    if (_draft.readyCount > 0)
      optionSection(
        Option(
          value: null,
          label: t('download_remove_seen'),
          detail: t(_removesWatched ? 'on' : 'off'),
          icon: AppIcons.watched,
        ),
        id: 'watched',
        isTicked: _removesWatched,
        onSelect: () => _draft.chooseRemoval(isOn: !_removesWatched),
      ),
  ];

  Section _buildHeading(String name) => Section.flowing(
    id: 'heading-$name',
    canFocus: false,
    builder: (_, {required isAutofocused}) => Padding(
      padding: const EdgeInsets.fromLTRB(OptionRow.inset, 12, OptionRow.inset, 6),
      child: Text(name, style: TextStyles.small),
    ),
  );

  String _nameQuality(OfferPart part) => switch (part) {
    _ when _draft.parts.length == 1 => t('quality'),
    OfferPart.videos => t('download_quality'),
    OfferPart.music => t('music_quality'),
  };

  List<Section> _listQualities(OfferPart part) {
    final marked = _draft.markedIn(part);
    return [
      for (final quality in _draft.listQualitiesOf(part))
        optionSection(
          Option(
            value: quality,
            label: describeDownloadQuality(quality),
            detail: _describeQuality(part, quality, isMarked: quality == marked),
          ),
          id: '${part.name}-$quality',
          isTicked: quality == marked,
          onSelect: () => _chooseQuality(part, quality),
        ),
      if (part == OfferPart.videos) _buildCustom(marked),
    ];
  }

  Section _buildCustom(Quality marked) {
    final isMarked = marked.custom != null;
    final last = _session.preferences.customDownloadQuality.value;
    return optionSection(
      Option(
        value: null,
        label: isMarked ? describeQuality(marked) : t('quality_custom'),
        detail: isMarked
            ? _describeQuality(OfferPart.videos, marked, isMarked: true)
            : last == null
            ? null
            : describeCustom(last),
      ),
      id: 'custom',
      isTicked: isMarked,
      onSelect: () => unawaited(_putTogether()),
    );
  }

  /// What is to know of one of them: about how large it is, how many lines it has, and more of the one in force.
  String _describeQuality(OfferPart part, Quality quality, {required bool isMarked}) {
    final forecast = part == OfferPart.videos ? _draft.forecastIn(quality) : null;
    final isGuess = isMarked ? _draft.isGuessOf(part) : !(forecast?.isAsItIs ?? quality == Quality.best);
    final size = isMarked ? _draft.sizeOf(part) : _draft.sizeIn(part, quality);
    return [
      if (size > 0) isGuess ? t('download_about', {'size': formatSize(size)}) : formatSize(size),
      if (isMarked)
        ?_describeMade(part)
      else if (forecast?.facts?.lines case final int lines when _draft.files.isNotEmpty)
        formatLines(lines),
    ].join(' · ');
  }

  String _describeChosen(OfferPart part) =>
      [describeDownloadQuality(_draft.markedIn(part)), ?_describeMade(part)].join(' · ');

  /// `H.264 · 720p`, once the server has said it. Null as well where that is just what somebody has put together.
  String? _describeMade(OfferPart part) {
    final Quality(:most, :custom) = _draft.markedIn(part);
    final words = describeAllFacts(_draft.listFacts(part), isBitrateSaid: most == null);
    return words.isEmpty || (custom != null && describeCustom(custom).startsWith(words)) ? null : words;
  }

  static String _describeVersion(TitleFile file) => [
    file.copy == null ? formatSize(file.size) : t('download_about', {'size': formatSize(file.size)}),
    ?describeTrackAt(file.source.audioStreams.firstOrNull?.index, file.source.audioStreams),
    if (file.copy == null) t('download_as_is'),
  ].join(' · ');

  String _describeSound(TitleFile file) =>
      describeTrackAt(_draft.audioIndex ?? file.copy?.audioIndex, file.source.audioStreams) ??
      t('download_choose_sound');

  /// What is worth knowing before.
  List<String> _listNotes(DownloadOffer offer) {
    final (missing, all) = (offer.unplayableCount, offer.titles.length);
    return [
      if (!offer.isAllowed)
        t('download_not_allowed_you')
      else if (missing > 0 && !(all == 1 && _draft.file != null)) ...[
        t(offer.refusal == CopyRefusal.notAllowed ? 'download_no_copies' : 'download_unplayable'),
        if (all > 1) t('download_left_out', {'missing': missing, 'count': all}),
      ] else if (offer.titles.isEmpty && offer.known.isEmpty)
        t('download_nothing_next'),
      if (_draft.isHereAlready) t('download_here_already'),
      if (_draft.isSomeKnown) t('download_known_stay'),
      if (_draft.hasNext) plural('download_series_next', _draft.readyCount),
      if (!_draft.canCome) ..._describeGaps(),
      if (_session.profile.isAdministrator && _draft.gaps.any((it) => it.gap == QualityGap.codecSwitchedOff))
        t('gap_codec_where'),
      if (!_draft.isAsking) ?_describeWork(offer),
      if (_canWait && !_hasRoomForWhy) '${t('download_night_quiet')} ${t('download_night_why')}',
      if (isLineCostly(_services) && !_mayCost) t('download_waits_here'),
      if (offer.titles.any((title) => shownKinds.contains(title.item.type))) t('download_subtitles_come'),
    ];
  }

  Iterable<String> _describeGaps() => [
    for (final (:gap, :file) in _draft.gaps)
      describeGap(gap, chosen: file.quality, file: file.source, facts: file.forecast?.facts),
  ];

  /// What the server has to do before it comes.
  String? _describeWork(DownloadOffer offer) {
    final files = [
      if (_draft.files.isNotEmpty) ?_draft.file else for (final title in offer.titles) ?chooseFile(title.files),
    ];
    final copied = files.where((file) => file.copy != null);
    final converted = copied.where((file) => !file.copy!.isPictureKept);
    return switch (null) {
      _ when converted.any(OfferDraft.losesPicture) => t('download_converted'),
      _ when converted.any((file) => file.source.videoStream?.videoRange == VideoRange.hdr) => t('download_shrunk_hdr'),
      _ when converted.isNotEmpty => t('download_shrunk'),
      _ when copied.any((file) => file.quality == Quality.best || file.source.videoStream != null) => t(
        'download_repackaged',
      ),
      _ => null,
    };
  }

  static String _describeRoom(int room, {required int size}) {
    if (size > room) {
      return t('download_too_much', {'free': formatSize(max(0, room))});
    }

    final (free, left) = (formatSize(room), formatSize(room - size));
    return free == left
        ? t('download_free_here', {'free': free})
        : t('download_free_after', {'free': free, 'left': left});
  }
}
