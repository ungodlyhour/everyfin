import 'dart:async';
import 'dart:math';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../app.dart';
import '../components/button_row.dart';
import '../components/desk_field.dart';
import '../components/ended_by_back.dart';
import '../components/guessed_input.dart';
import '../components/kept_page.dart';
import '../components/observe.dart';
import '../components/room.dart';
import '../components/section_column.dart';
import '../components/voice_panel.dart';
import '../components/way_back.dart';
import '../components/while_seen.dart';
import '../constants.dart';
import '../i18n.dart';
import '../icons.dart';
import '../input/hands.dart';
import '../input/remote.dart';
import '../platform/platform.dart';
import '../scope.dart';
import '../theme.dart';
import 'screen_corner.dart';
import 'shelves_view.dart';

/// Opens a search of its own that starts inside [library].
void openSearch(BuildContext context, {required BaseItemDto library}) =>
    unawaited(Navigator.of(context).push(screenRoute<void>(_SearchScreen(library: library))));

class _SearchScreen extends StatefulWidget {
  const _SearchScreen({required this.library});

  final BaseItemDto library;

  @override
  State<_SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<_SearchScreen> {
  final _keyboard = FocusNode();

  @override
  void dispose() {
    _keyboard.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Palette.background,
    child: SearchView(focusNode: _keyboard, library: widget.library, top: Room.of(context).titleTop),
  );
}

/// What was found appears while typing: beside the keyboard of a TV, or below the field at a desk. Until then there are
/// earlier searches, and something to pick without typing.
class SearchView extends StatefulWidget {
  const SearchView({super.key, required this.focusNode, this.library, this.top, this.largePictures = false});

  final bool largePictures;

  /// Goes to where the words are typed.
  final FocusNode focusNode;

  /// Where to look at first, with the choice to look everywhere.
  final BaseItemDto? library;

  /// Room for whatever is above.
  final double? top;

  /// Whether something is typed into the one that has this [node].
  static bool hasTermAt(FocusNode node) =>
      node.context?.findAncestorStateOfType<_SearchViewState>()?._term.isNotEmpty ?? false;

  @override
  State<SearchView> createState() => _SearchViewState();
}

class _SearchViewState extends State<SearchView> {
  /// The buttons beside the field keep some room for theirs.
  static const _widestField = 620.0;

  late final Session _session = SessionScope.of(context);
  late final bool _hasTextInput = ServicesScope.of(context).platform.hasTextInput;
  late final VoiceInput? _voice = ServicesScope.of(context).platform.voiceInput;

  /// Who writes down what somebody says. Without one there is no microphone.
  Transcriber? _transcriber;
  late final List<void Function()> _stops;
  final _results = FocusNode();
  final _places = FocusNode();
  late Search _search;
  Shelves _offered = Shelves();
  List<Shelf>? _local;
  Shelves _found = Shelves();
  final _text = TextEditingController();

  /// What [_found] is about. Empty as long as nothing was searched for.
  String _searched = '';
  Timer? _wait;

  /// What fits to the text, as far as this device knows.
  Guess? _guess;
  void Function()? _stopGuess;

  /// What the server found last. It stays there until it has found something else.
  List<Shelf> _below = const [];

  /// What they were allowed to see when all of this was found, see [TitleNames.limit].
  String? _limit;

  /// Whether somebody types with the number keys of the remote, and has not touched the others since.
  bool _isDialling = false;

  /// Whether anything is on this device to search in.
  late bool _hasHere = _session.here?.hasAny ?? false;

  String get _term => _text.text;

  Shelves get _shown => _searched.isEmpty ? _offered : _found;

  @override
  void initState() {
    super.initState();
    _limit = _session.names.limit;
    _stops = [
      _session.library.revision.listen((_) {
        for (final shelves in [_offered, _found]) {
          shelves.note(_session.library.change);
          KeptPage.whenShown(context, shelves.catchUp);
        }
      }),
      _session.home.lastLibrary.listen((_) => setState(() {})),
      _session.isWithoutServer.listen((isAway) => setState(() => _lookIn(isAway ? _hereLibrary : widget.library))),
      ?ServicesScope.of(
        context,
      ).downloads?.revision.listen((_) => _session.here!.hasAny == _hasHere ? null : _noteHere()),
      // The row for what the library does not have comes or goes.
      _session.seerr.state.listen((_) {
        _showOffers();
        if (_searched.isEmpty) {
          unawaited(_suggest());
        } else {
          unawaited(_find(_term));
        }
      }),
      _session.discover.own.listen((_) => _showOffers()),
      _session.mixed.row.listen((_) => _showOffers()),
      _session.names.revision.listen((_) => _onNames()),
    ];
    unawaited(_prepare());
    _lookIn(widget.library ?? (_session.isWithoutServer.value ? _hereLibrary : null));
  }

  /// Without the server there is nothing else to look in.
  BaseItemDto get _hereLibrary => BaseItemDto.of(id: hereLibraryId, name: t('on_this_device'));

  @override
  void dispose() {
    _wait?.cancel();
    for (final stop in _stops) {
      stop();
    }
    _stopGuess?.call();
    _offered.dispose();
    _found.dispose();
    _results.dispose();
    _places.dispose();
    _text.dispose();
    super.dispose();
  }

  /// What nobody misses in the first picture of the page would only hold it up.
  Future<void> _prepare() async {
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) {
      return;
    }

    _session.names.want();
    final transcriber = await _voice?.find();
    if (transcriber != null && mounted) {
      setState(() => _transcriber = transcriber);
    }
  }

  void _onNames() {
    final before = _limit;
    _limit = _session.names.limit;
    if (before == null || before == _limit) {
      return KeptPage.whenShown(context, _guessAgain);
    }

    // They may no longer see what is here.
    for (final shelves in [_offered, _found]) {
      shelves.dispose();
    }
    setState(() {
      _offered = Shelves();
      _found = Shelves();
      _dropGuess();
    });
    KeptPage.whenShown(context, _lookAgain);
  }

  void _guessAgain() {
    // Nothing moves under somebody who chooses.
    if (_term.isNotEmpty && !_results.hasFocus) {
      _onChanged(_term);
    }
  }

  void _lookAgain() {
    setState(() => _lookIn(_search.library));
    _session.names.want();
  }

  void _noteHere() => setState(() => _hasHere = _session.here!.hasAny);

  void _lookIn(BaseItemDto? library) {
    _search = _session.newSearch(library);
    _offered.dispose();
    _offered = Shelves();
    _local = null;
    unawaited(_offer(_search));
    if (_searched.isNotEmpty) {
      _below = const [];
      _makeGuess(_term);
      unawaited(_find(_term));
    }
  }

  Future<void> _offer(Search search) async {
    final rows = await search.getSuggestions();
    if (mounted && search == _search) {
      _local = rows;
      _showOffers();
      if (_searched.isEmpty) {
        unawaited(_suggest());
      }
    }
  }

  bool get _withRequests =>
      _search.library == null && !_session.usesSimpleHome && _session.seerr.state.value == SeerrState.on;

  void _showOffers() {
    if (_local == null || !mounted) {
      return;
    }

    final mixed = _withRequests ? _session.mixed.row.value : null;
    _offered.show([if (_withRequests) ?_session.discover.own.value, if (mixed != null) mixed else ..._local!]);
  }

  Future<void> _suggest() async {
    if (!_withRequests) {
      return;
    }

    await _session.discover.ensureOwn();
    if (mounted && _withRequests && _searched.isEmpty) {
      await _session.mixed.load();
    }
  }

  void _onChanged(String term) {
    _wait?.cancel();
    if (term.trim().isEmpty) {
      return _forget();
    }

    if (_searched.isEmpty) {
      _session.names.want();
    }
    setState(() => _makeGuess(term));
    _wait = Timer(searchDelay, () => unawaited(_find(term)));
  }

  /// What this device knows is there with every press. The server is asked once somebody takes a breath.
  void _makeGuess(String term) {
    final guess = _search.guess(term);
    // Rows with the same ID stay as they are, so the cards would come to the one before.
    if (guess != null && guess.shelf.id == _guess?.shelf.id) {
      return;
    }

    _dropGuess();
    _guess = guess;
    if (guess != null) {
      _stopGuess = guess.shelf.items.listen((_) => setState(() {}));
      _found.show([guess.shelf, ..._below]);
      _searched = term.trim();
    }
  }

  void _dropGuess() {
    _stopGuess?.call();
    _guess = null;
  }

  void _forget() {
    _found.dispose();
    setState(() {
      _found = Shelves();
      _below = const [];
      _dropGuess();
      _searched = '';
      _isDialling = false;
    });
    unawaited(_suggest());
  }

  Future<void> _find(String term) async {
    final (search, guess) = (_search, _guess);
    final rows = await search.find(term.trim(), guess: guess);
    // Someone may have typed on, or be looking somewhere else.
    if (mounted && term == _term && search == _search && guess == _guess) {
      _below = [
        for (final row in rows)
          if (row != guess?.shelf) row,
      ];
      _found.show(rows);
      setState(() => _searched = term.trim());
    }
  }

  Future<void> _searchAgain(String term) async {
    _text.text = term;
    _onChanged(term);
    _wait?.cancel();
    await _find(term);
    // Unless the remote went elsewhere meanwhile.
    if (mounted && _results.hasFocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _results.requestFocus() : null);
    }
  }

  /// Nobody knows later what number keys stood for, so then it is the word that led to [item].
  void _remember(BaseItemDto? item) {
    if (_searched.isNotEmpty) {
      final word = hasNumberKeys(_searched) && item != null ? _guess?.wordOf(item) : null;
      _session.preferences.rememberSearch(word ?? _read(_searched));
    }
  }

  String _read(String typed) => GuessedInput.read(typed, _guess);

  void _typeNumber(String digit, {required bool isDialled}) {
    _session.preferences.isSearchPadOn.value = true;
    _isDialling = isDialled;
    _text.text += numberKey(digit);
    _onChanged(_text.text);
  }

  void _erase() {
    _text.text = _term.characters.skipLast(1).string;
    _onChanged(_term);
  }

  /// Also while the highlight is on what was found, because that is what the digits of a remote are for on this page.
  void _dial(String digit) {
    widget.focusNode.requestFocus();
    _typeNumber(digit, isDialled: true);
  }

  /// Null where nobody can.
  VoidCallback? get _listen => switch (_transcriber) {
    final Transcriber transcriber => () => unawaited(_listenTo(transcriber)),
    null => null,
  };

  /// What was heard may be written in another way than the title that is meant.
  Future<void> _listenTo(Transcriber transcriber) async {
    final place = FocusManager.instance.primaryFocus!;
    // A quick tap is over before the page is built for fingers.
    if (Hands.of(context)?.hasFinger ?? false) {
      // Else the keyboard comes back afterwards, over what was found.
      widget.focusNode.unfocus();
    }
    final heard = await _session.player.whileQuiet(() => listenTo(context, _voice!, by: transcriber));
    if (heard == null) {
      return;
    }

    final term = await _search.understand(heard);
    if (mounted) {
      _text.text = term;
      _onChanged(term);
      await _findNow(from: place);
    }
  }

  /// Enter does not wait for more letters. It leads to what they find once that is there. Until then, what was found for
  /// the letters before may still be on the screen.
  ///
  /// Whoever has left the place [from] which they asked wants to go nowhere any more. Usually they typed.
  Future<void> _findNow({FocusNode? from}) async {
    final term = _term;
    if ((_wait?.isActive ?? false) || term.trim() != _searched) {
      _wait?.cancel();
      final finding = _find(term);
      // What this device knows is enough to go on.
      _guess == null ? await finding : unawaited(finding);
    }
    if (_searched.isNotEmpty) {
      await _found.answer;
    }
    await WidgetsBinding.instance.endOfFrame;
    if (mounted && term == _term && (from ?? widget.focusNode).hasFocus) {
      _goToResults();
    }
  }

  /// Stays where it is while there is nothing to go to.
  bool _goToResults() {
    final hasRows = _shown.visible.value?.isNotEmpty ?? false;
    final hasHistory = _searched.isEmpty && _session.preferences.searches.value.isNotEmpty;
    if (hasRows || hasHistory || _shown.failure != null) {
      _results.requestFocus();
      setState(() => _isDialling = false);
    }
    return true;
  }

  bool _onPressAtDesk(RemotePress press) {
    final hasPlaces = _libraries.isNotEmpty;
    final arePlacesBelow = Room.of(context).isNarrow;
    // On the words, or on the button that empties them.
    final isAtField = !_results.hasFocus && !_places.hasFocus;
    switch (press.key) {
      case RemoteKey.down when isAtField && hasPlaces && arePlacesBelow:
        _places.requestFocus();
      case RemoteKey.down when !_results.hasFocus:
        _goToResults();
      case RemoteKey.up when _results.hasFocus && hasPlaces && arePlacesBelow:
        _places.requestFocus();
      case RemoteKey.up when _results.hasFocus || _places.hasFocus && arePlacesBelow:
        widget.focusNode.requestFocus();
      case RemoteKey.right when isAtField && hasPlaces && !arePlacesBelow:
        _places.requestFocus();
      case RemoteKey.left when _places.hasFocus && !arePlacesBelow:
        widget.focusNode.requestFocus();
      case _:
        return false;
    }
    return true;
  }

  /// Whoever scrolls wants to see what was found, and not the keyboard over it.
  bool _onScroll(ScrollStartNotification scroll) {
    if (scroll.dragDetails != null && Hands.areFingers(context) && widget.focusNode.hasFocus) {
      widget.focusNode.unfocus();
    }
    return false;
  }

  bool _onPress(RemotePress press) {
    switch (press.key) {
      case RemoteKey.left when _results.hasFocus:
        widget.focusNode.requestFocus();
      case RemoteKey.right when _places.hasFocus:
        _goToResults();
      case RemoteKey.down when !_results.hasFocus && !_places.hasFocus && _libraries.isNotEmpty:
        _places.requestFocus();
      case RemoteKey.up when _places.hasFocus:
        widget.focusNode.requestFocus();
      case _:
        return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) => RemoteArea(
    canFocus: false,
    onPress: _hasTextInput ? _onPressAtDesk : _onPress,
    onNumber: _hasTextInput ? null : _dial,
    canBeginWithDash: false,
    child: EndedByBack(
      // The highlight is nowhere then, and Back is the only key beside the digits.
      isBegun: _isDialling,
      onEnd: _erase,
      child: Padding(
        padding: EdgeInsets.only(top: _top),
        child: _hasTextInput ? _belowField() : _besideKeyboard(),
      ),
    ),
  );

  /// A small page has nothing above the field. The arrow of a narrow one is in line with it.
  double get _top => switch (Room.of(context)) {
    Room(isNarrow: true) when _arrow > 0 => max(0, Room.lineTop + (_arrow - DeskField.heightIn(context)) / 2),
    Room(isTight: true) => Room.lineTop,
    final room => widget.top ?? room.topBar,
  };

  /// What the arrow takes beside the field, on a page of its own.
  double get _arrow => ModalRoute.canPopOf(context)! ? BackArrow.sizeIn(context) : 0;

  /// Where someone can look besides everywhere: in the library they come from, in the one they look in, as long as that is
  /// another, and in what is on this device.
  List<BaseItemDto> get _libraries {
    final from = widget.library ?? (Room.of(context).isTight ? _session.home.lastLibrary.value : null);
    final used = _search.library;
    return [
      if (used != null && used.id != from?.id && used.id != hereLibraryId) used,
      ?from,
      if (_hasHere) _hereLibrary,
    ];
  }

  Widget _belowField() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Room.of(context).isNarrow ? _narrowField() : _wideField(),
      const SizedBox(height: 18),
      Expanded(
        child: ClipRect(
          child: NotificationListener<ScrollStartNotification>(onNotification: _onScroll, child: _panel()),
        ),
      ),
    ],
  );

  Widget _wideField() => Padding(
    padding: Room.marginsOf(context),
    child: Row(
      spacing: 18,
      children: [
        Flexible(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _widestField),
            child: _field(),
          ),
        ),
        if (_libraries.isNotEmpty) ...[Flexible(child: _placeChoice()), const CornerSpace.besideTitle()],
      ],
    ),
  );

  Widget _narrowField() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: Room.marginsOf(context).add(EdgeInsetsDirectional.only(start: _arrow)),
        child: Row(
          children: [
            Expanded(child: _field()),
            const CornerSpace.beside(),
          ],
        ),
      ),
      if (_libraries.isNotEmpty)
        Padding(padding: Room.marginsOf(context, inset: 20).add(const EdgeInsets.only(top: 6)), child: _placeChoice()),
    ],
  );

  Widget _field() => DeskField(
    controller: _text,
    label: t('search'),
    hint: t('search'),
    focusNode: widget.focusNode,
    isSearch: Hands.canTouch(context) || Room.of(context).isTight,
    onListen: _listen,
    onChanged: _onChanged,
    onDone: () => unawaited(_findNow()),
  );

  Widget _besideKeyboard() => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Container(
        width: 400,
        padding: EdgeInsetsDirectional.only(start: Room.marginsOf(context).start),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 18,
          children: [
            Observe(_session.preferences.isSearchPadOn, builder: (context, isPad) => _guessedInput(isPad: isPad)),
            if (_libraries.isNotEmpty) _placeChoice(),
          ],
        ),
      ),
      // Rows that were scrolled end beside the keyboard.
      Expanded(child: ClipRect(child: _panel())),
    ],
  );

  Widget _guessedInput({required bool isPad}) => GuessedInput(
    controller: _text,
    hint: t('search'),
    guess: _guess,
    isPad: isPad,
    isDialling: _isDialling,
    focusNode: widget.focusNode,
    onChanged: _onChanged,
    onNumber: _typeNumber,
    onErase: _erase,
    onTurn: () => _session.preferences.isSearchPadOn.value = !isPad,
    onStir: () => setState(() => _isDialling = false),
    onLeave: _goToResults,
    onListen: _listen,
  );

  Widget _placeChoice() => ButtonRow(
    focusNode: _places,
    isQuiet: true,
    isOpenEnded: true,
    actions: [
      for (final place in Room.of(context).isTight ? [null, ..._libraries] : [..._libraries, null])
        RowAction(
          label: _describe(place),
          isOn: place?.id == _search.library?.id,
          onSelect: () => setState(() => _lookIn(place)),
        ),
    ],
  );

  String _describe(BaseItemDto? place) => switch (place?.name) {
    null => t('search_everywhere'),
    final String name when place!.id == hereLibraryId => name,
    final String name when Room.of(context).isTight => t('search_in', {'library': name}),
    final String name => name,
  };

  Widget _panel() => WhileSeen(
    every: waitingLife,
    onTurn: () {
      if (_searched.isEmpty && _withRequests) {
        _session.mixed.checkDay();
      }
    },
    child: _shelves(),
  );

  Widget _shelves() => Observe(
    _session.preferences.searches,
    builder: (context, searches) => ShelvesView(
      key: ObjectKey(_shown),
      shelves: _shown,
      renewAbove: _searched.isEmpty && _withRequests ? _session.discover.renewSuggestions : null,
      largePictures: widget.largePictures,
      focusNode: _results,
      isAutofocused: false,
      above: [if (_searched.isEmpty && searches.isNotEmpty) _history(searches)],
      emptyMessage: _searched.isEmpty ? t('search_hint') : t('search_empty', {'term': _read(_searched)}),
      onOpen: _remember,
    ),
  );

  Section _history(List<String> searches) => buttonSection(
    context,
    id: 'history',
    title: t('search_history'),
    actions: [
      for (final term in searches) RowAction(label: term, onSelect: () => unawaited(_searchAgain(term))),
      RowAction(
        label: t('search_forget'),
        icon: AppIcons.delete,
        onSelect: () => _session.preferences.searches.value = const [],
      ),
    ],
  );
}
