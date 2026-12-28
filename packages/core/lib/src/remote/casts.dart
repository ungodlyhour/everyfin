import 'dart:async';
import 'dart:convert';

import 'package:cast/fcast.dart' show FCastLine, CastException;
import 'package:jellyfin_api/jellyfin_api.dart';

import '../accounts/account.dart';
import '../constants.dart';
import '../library/item_facts.dart';
import '../observable.dart';
import '../playback/open_streams.dart';
import '../playback/playback.dart';
import '../ports.dart';
import 'cast_address.dart';
import 'cast_carrier.dart';
import 'cast_link.dart';
import 'cast_news.dart';
import 'cast_page.dart';
import 'cast_server.dart';
import 'cast_sign_in.dart';
import 'cast_way.dart';
import 'everyfin_cast_link.dart';
import 'everyfin_page.dart';
import 'fcast_link.dart';
import 'google_cast.dart';
import 'google_stage.dart';
import 'jellyfin_cast_link.dart';
import 'remote_link.dart';
import 'remote_question.dart';

/// What leads to [device] for one time that it is used. When that cannot show that it is real, [mayTrust] asks the person
/// whether they want it all the same. It is null when they do.
typedef CarryCast = CastCarrier Function(CastNeighbour device, {required Future<bool> Function()? mayTrust});

/// A page as Google calls it, and whether it is our own.
typedef _Page = ({String id, bool isOwn});

/// What was sent to a Chromecast, to go on with it from here after the app was gone.
class _Kept {
  const _Kept(
    this.device, {
    required this.sent,
    required this.page,
    required this.bitrate,
    required this.isTrusted,
    required this.usesPersonal,
    this.isLeft = false,
  });

  final CastNeighbour device;
  final CastSent sent;
  final String page;
  final int bitrate;

  /// Whether the person wants it there although the device could not show that it is real.
  final bool isTrusted;

  /// Only a page admitted after a refusal may rejoin with the person's sign-in.
  final bool usesPersonal;

  /// Whether the person chose to play elsewhere, so that nothing goes there again before they choose it.
  final bool isLeft;

  _Page get _place => (id: page, isOwn: sent.run != null);

  static _Kept? read(String? text) {
    if (text == null) {
      return null;
    }

    final json = jsonDecode(text) as Json;
    return _Kept(
      (
        id: json['id']! as String,
        name: json['name']! as String,
        model: json['model']! as String,
        address: json['address']! as String,
        port: json['port']! as int,
        hasPicture: json['hasPicture']! as bool,
        fcast: null,
        playing: '',
      ),
      sent: CastSent(
        [for (final id in (json['items']! as List).cast<String>()) BaseItemDto.of(id: id)],
        index: json['index'] as int? ?? 0,
        from: (json['from'] as int? ?? 0).ticks,
        tracks: TrackChoice(
          sourceId: json['source'] as String?,
          audioIndex: json['audio'] as int?,
          subtitleIndex: json['subtitle'] as int?,
        ),
        conversion: json['conversion'] as String?,
        run: json['run'] as String?,
      ),
      page: json['page']! as String,
      bitrate: json['bitrate']! as int,
      isTrusted: json['isTrusted']! as bool,
      usesPersonal: json['usesPersonal'] == true,
      isLeft: json['isLeft'] == true,
    );
  }

  _Kept get asLeft => _Kept(
    device,
    sent: sent,
    page: page,
    bitrate: bitrate,
    isTrusted: isTrusted,
    usesPersonal: usesPersonal,
    isLeft: true,
  );

  String write() => jsonEncode({
    'id': device.id,
    'name': device.name,
    'model': device.model,
    'address': device.address,
    'port': device.port,
    'hasPicture': device.hasPicture,
    'items': [for (final item in sent.items) item.id],
    'index': sent.index,
    'from': sent.from.inTicks,
    'source': ?sent.tracks.sourceId,
    'audio': ?sent.tracks.audioIndex,
    'subtitle': ?sent.tracks.subtitleIndex,
    'conversion': ?sent.conversion,
    'run': ?sent.run,
    'page': page,
    'bitrate': bitrate,
    'isTrusted': isTrusted,
    if (usesPersonal) 'usesPersonal': true,
    if (isLeft) 'isLeft': true,
  });
}

/// One time that a device is used.
class _Cast {
  _Cast(this.device, {required Future<bool> Function() mayTrust}) : _mayTrust = mayTrust, isShown = true;

  _Cast.again(_Kept kept)
    : device = kept.device,
      page = kept._place,
      bitrate = kept.bitrate,
      isTrusted = kept.isTrusted,
      _mayTrust = null,
      isShown = false;

  final CastNeighbour device;

  /// Null until it is chosen.
  _Page? page;

  /// Asks the person. Null when nobody is there to answer.
  final Future<bool> Function()? _mayTrust;
  bool isTrusted = false;
  bool maySharePersonal = false;

  /// See [_Kept.isLeft]. The page may still be told something after that.
  bool isLeft = false;

  /// Whether anybody waits for it, and wants to know how it goes.
  bool isShown;

  /// As the device gets to it.
  Uri? server;

  /// The most that it may get, in bits per second.
  int? bitrate;

  /// The device says that nobody uses it, so its page may come before anything is to play.
  bool isFree = false;

  /// Has the token that the server lets the device in with. Null until that is needed.
  Future<String>? entry;

  Future<bool> askForTrust() async => isTrusted = await _mayTrust?.call() ?? false;
}

/// The Chromecast that somebody plays on from here. There is one at a time.
class Casts {
  /// [carry] leads to a device. [findBitrate] tells the most that it may get in bits per second, null when nobody has
  /// chosen that, and [findPage] which page the server wants to be there. Where the app has [google], our own page comes
  /// before that on every device that knows it, and hears from [findWishes] what the person likes. Google's terms (3.4.2)
  /// let nothing else lead there, so without that code there is no such page.
  Casts({
    required this.isOn,
    required JellyfinClient client,
    required Account account,
    required CastSignIn signIn,
    OpenStreams? streams,
    required CastAddress address,
    required KeyValueStore store,
    required CarryCast carry,
    Future<FCastLine> Function(CastNeighbour device)? openFCast,
    GoogleCast? google,
    required Future<int?> Function() findBitrate,
    required String? Function() findPage,
    required CastWishes Function() findWishes,
    required Duration Function() steady,
    required Logger logger,
  }) : _client = client,
       _account = account,
       _server = CastServer(client: client, userId: account.userId, logger: logger),
       _signIn = signIn,
       _streams = streams ?? OpenStreams(),
       _address = address,
       _store = store,
       _carry = carry,
       _openFCast = openFCast,
       _google = google,
       _findBitrate = findBitrate,
       _findPage = findPage,
       _findWishes = findWishes,
       _steady = steady,
       _logger = logger;

  /// Whether the person of this device wants any of it. Otherwise nothing here gets to a Chromecast, whatever is asked.
  final Observable<bool> isOn;

  /// Null while nobody is there to answer. Then a device in doubt gets nothing.
  RemoteAsker? asker;
  final JellyfinClient _client;
  final Account _account;
  final CastServer _server;
  final CastSignIn _signIn;
  final OpenStreams _streams;
  final CastAddress _address;
  final KeyValueStore _store;
  final CarryCast _carry;
  final Future<FCastLine> Function(CastNeighbour device)? _openFCast;
  final GoogleCast? _google;
  final Future<int?> Function() _findBitrate;
  final String? Function() _findPage;
  final CastWishes Function() _findWishes;
  final Duration Function() _steady;
  final Logger _logger;

  /// How it goes with the device that was chosen last. A trouble stays here until something else is chosen, and there is
  /// nothing here when nothing is under way.
  final news = Observable<CastNews?>(null);

  /// The last one, which may still be on its way out.
  CastLink? _link;
  ({FCastLink link, _Cast cast, CastNews? previous})? _candidate;

  CastWay? _way;
  _Cast? _cast;
  int _turns = 0;

  /// The one that the sign-in for devices belongs to, and that ends it.
  _Cast? _letIn;

  /// Devices that do not know our own page, or on which it did not come up. They are not asked for it again while the app
  /// runs.
  final _passedOver = <String>{};

  /// Below the name of the person, so it goes when they do.
  String get _key => '${_account.id}/castDevice';

  /// Has [device] play for this person from now on, and goes on with what they have on there already. Nothing begins there
  /// before the first title, unless nobody uses the device. Null when nothing came of it, and then [news] says why.
  Future<CastWay?> open(CastNeighbour device) async {
    if (device.fcast == null ? !isOn.value : _openFCast == null) {
      return null;
    }

    _discardCandidate();
    final askedAt = _steady();
    final previous = _link?.isLeft == false ? news.value : null;
    news.value = CastNews(device, step: CastStep.connecting);
    final cast = _Cast(device, mayTrust: () => asker?.call(DoubtQuestion(device)) ?? Future.value(false));
    if (device.fcast != null) {
      return _openReceiver(cast, previous);
    }
    final link = await _prepare(cast);
    if (link == null) {
      return null;
    }

    final way = _lead(link..askedAt = askedAt, cast);
    if (cast.isFree) {
      // Nobody waits for it, so nobody hears when it does not come.
      way.prepare().onError((error, _) => _logger.debug('The page does not come before a title: $error')).ignore();
    }
    return way;
  }

  Future<CastWay?> _openReceiver(_Cast cast, CastNews? previous) async {
    _turns++;
    final device = cast.device;
    late final FCastLink link;
    link = FCastLink(
      device: device,
      client: _client,
      logger: _logger,
      streams: _streams,
      letIn: (cancelled) => _admitReceiver(cast, cancelled),
      onStep: (step) => _tell(link, cast, step: step),
      onTrouble: (trouble) => _tell(link, cast, trouble: trouble),
    );
    _candidate = (link: link, cast: cast, previous: previous);
    try {
      final server = await _address.find(
        _client.baseUrl,
        serverId: _account.serverId,
        device: device.address,
        usesLocalNames: true,
      );
      if (server == null) {
        _abandon(link, cast, 'Only this device gets to the server', CastTrouble.outOfReach);
        return null;
      }
      cast.server = server;
      cast.bitrate = await _findBitrate() ?? castBitrate;
      if (link.isLeft) {
        return null;
      }
      final line = await _openFCast!(device);
      if (link.isLeft) {
        line.cut();
        return null;
      }
      link.connect(line);
      return _wayTo(link, cast);
    } on Exception catch (error) {
      _abandon(link, cast, error, error is CastException ? CastTrouble.unanswered : _findTrouble(error));
      return null;
    } finally {
      if (link.isLeft && _candidate?.link == link) _discardCandidate();
    }
  }

  void _discardCandidate() {
    final pending = _candidate;
    if (pending == null) return;
    _candidate = null;
    pending.link.close();
    final previous = pending.previous;
    if (previous != null && _link?.isLeft == false && (isOn.value || previous.device.fcast != null)) {
      news.value = previous;
    } else if (news.value?.trouble == null) {
      news.value = null;
    }
  }

  /// Only after consent can the former device be left.
  bool chooseReceiver(CastWay way, {required bool accepted}) {
    final pending = _candidate;
    if (pending == null || pending.link != way.link) return false;
    if (!accepted || pending.link.isLeft) {
      _discardCandidate();
      return false;
    }
    _candidate = null;
    _leavePage();
    _way?.close();
    _link?.close();
    _cast = pending.cast;
    _link = pending.link;
    _way = way;
    return true;
  }

  CastWay _lead(CastLink link, _Cast cast) => _way = _wayTo(link, cast);
  CastWay _wayTo(CastLink link, _Cast cast) => CastWay(
    link,
    findDoubt: (link, {required isChoosing}) => _findDoubt(link, cast, isChoosing: isChoosing),
    ask: (question) => asker?.call(question) ?? Future.value(true),
    goWithout: (link) => _goWithout(link, cast),
    onFailed: (error) => _tell(_link!, cast, trouble: _findTrouble(error)),
  );

  /// What would end if something of this person began there now. Null when that is nothing, or nobody knows of it.
  Future<InsteadQuestion?> _findDoubt(CastLink link, _Cast cast, {required bool isChoosing}) async {
    if (link is! PageLink) {
      return link.isTheirs
          ? InsteadQuestion(link.device.name, device: link.device, app: 'FCast', title: link.title)
          : null;
    }
    final carrier = link.carrier;
    final _Cast(:device, :page) = cast;
    bool isIdle() => carrier.hasPage && !link.isTheirs && !(isChoosing && link.session.nowPlayingItem != null);
    if (isIdle()) {
      return null;
    }

    final watching = _server.findWatcher(device.address).timeout(castSilence, onTimeout: () => null)..ignore();
    CastShown? shown;
    try {
      shown = carrier.hasPage ? null : (await carrier.look()).shown;
      if (shown?.id == page!.id) {
        // Somebody has put it there since.
        await link.meet();
      }
    } on Exception catch (error) {
      _logger.debug('Could not look at what is on the Chromecast: $error');
    }
    if (isIdle()) {
      return null;
    }

    final watcher = await watching;
    if (!carrier.hasPage && shown == null && watcher == null) {
      return null;
    }

    return InsteadQuestion(
      device.name,
      device: device,
      app: shown?.name ?? (carrier.hasPage ? (page!.isOwn ? _client.identity.client : 'Jellyfin') : watcher?.client),
      title: link.title ?? watcher?.nowPlayingItem?.name,
      person: watcher?.userId == _account.userId ? null : watcher?.userName,
    );
  }

  /// Has the page there for what is about to begin. Returns whether it came, and otherwise [news] says why not.
  Future<bool> prepare(CastWay way) async {
    final cast = _candidate?.cast ?? _cast!;
    _tell(way.link, cast, step: CastStep.starting);
    try {
      await way.prepare();
      return true;
    } on RemoteLinkFailed {
      return false;
    } on Exception catch (error) {
      _abandon(way.link, cast, error, _findTrouble(error));
      return false;
    }
  }

  /// Null when the person did not want it.
  static CastTrouble? _findTrouble(Exception error) => switch (error) {
    CastFailure(kind: CastFailureKind.declined) => null,
    CastFailure() => CastTrouble.unanswered,
    RequestRejected(isUnauthorized: true) => CastTrouble.signedOut,
    // It may also be that something else answers for the server.
    _ => CastTrouble.serverAway,
  };

  /// Goes on with Jellyfin's page where ours does not come up. Null when that leads nowhere either, and when nobody wants
  /// it any more.
  Future<PageLink?> _goWithout(CastLink link, _Cast cast) async {
    if (link != _link || link.isLeft) {
      return null;
    }

    _logger.debug('Our own page does not come up on the Chromecast');
    _passedOver.add(cast.device.id);
    cast.page = _theirs;
    // The sign-in of the device is as good for the other page.
    _letIn = null;
    return _prepare(cast);
  }

  Future<PageLink?> _prepare(_Cast cast) async {
    final link = await _enter(cast);
    if (link == null) {
      return null;
    }

    try {
      if (!await _reach(link, cast)) {
        _abandon(link, cast, 'Only this device gets to the server', CastTrouble.outOfReach);
        return null;
      }

      await _join(link, cast) ? null : await _look(link, cast);
      return link;
    } on Exception catch (error) {
      if (error is CastPageAbsent || cast.page!.isOwn && _isRefusal(error)) {
        return _goWithout(link, cast);
      }

      _abandon(link, cast, error, _findTrouble(error));
      return null;
    }
  }

  static bool _isRefusal(Exception error) => error is CastFailure && error.kind == CastFailureKind.refused;

  /// Never ours, whatever a server names.
  _Page get _theirs => (
    id: switch (_findPage()) {
      null || everyfinCastPage => jellyfinCastPage,
      final page => page,
    },
    isOwn: false,
  );

  /// Goes on with what this person left playing on a device, and starts nothing there. Null when it is over, and when the
  /// device does not answer. Nobody has asked for it, so there is no news of that. [patience] is how long the next of
  /// several titles may take to begin.
  Future<CastWay?> rejoin({Duration patience = remoteGapLimit}) async {
    final kept = _readKept();
    final link = kept == null || kept.isLeft ? null : await _rejoin(kept, patience: patience);
    return link == null ? null : _lead(link, _cast!);
  }

  /// An idle page there goes only when somebody [isAsking], however this ends.
  Future<CastLink?> _rejoin(_Kept kept, {required Duration patience, bool isAsking = false}) async {
    // Google's code may be gone from here since, and nothing else leads to our own page.
    if (!isOn.value || _tokenOf(kept) == null || kept._place.isOwn && _google == null) {
      return null;
    }

    final cast = _Cast.again(kept);
    final link = await _enter(cast, isPageKept: !isAsking);
    if (link == null) {
      return null;
    }

    try {
      if (await _reach(link, cast) && await _join(link, cast, patience: patience)) {
        cast.isShown = true;
        return link..isPageKept = false;
      }

      // In another network there may be another device at its address.
      final isOver = await _server.isOn() == false;
      _letIn = isOver && !link.isLeft ? cast : _letIn;
    } on Exception catch (error) {
      _logger.debug('Could not get back to the Chromecast: $error');
    }
    link.close();
    return null;
  }

  /// Lets go of the device. What plays there plays on. When it [isChosen], [rejoin] does not go back there.
  void leave({bool isChosen = false}) {
    _turns++;
    _discardCandidate();
    _way?.close();
    _way = null;
    _link?.close();
    news.value = null;
    if (isChosen) _leavePage();
  }

  void _leavePage() {
    if (!_signIn.isCurrent) return;
    _cast?.isLeft = true;
    final kept = _readKept();
    kept == null || kept.isLeft ? null : unawaited(_store.write(_key, kept.asLeft.write()));
  }

  /// They want none of it any more, and have left what there was.
  void quit() => unawaited(_google?.quit());

  /// The device being connected can be different from the one still under control.
  bool get hasPage => _link is PageLink && !_link!.isLeft;

  Future<void> leaveReceiver() async {
    _discardCandidate();
    if (_link case final FCastLink receiver) await receiver.leave();
  }

  /// Nobody sees or hears anything of it for a while, and the program may stand still. What is there stays, without a line.
  Future<void> rest() async => await _way?.rest();

  void wake() => _way?.wake();

  /// Ends what plays there for this person, and then the sign-in of the device. That has to come before their own ends:
  /// the page tells the server where the film stopped, and has no other where the server makes none. What somebody else has
  /// cast plays on.
  Future<void> signOut() async {
    await Future.wait([
      _signIn.recover(),
      _signOut(),
      _streams.whenReturned(_client.token),
    ]).timeout(lastReportLimit, onTimeout: () => []);
  }

  Future<void> _signOut() async {
    _discardCandidate();
    if (_link case final FCastLink receiver) {
      if (!receiver.isLeft && !receiver.isTheirs) await receiver.control(PlaystateCommand.stop);
      await receiver.leave();
      if (!_signIn.isCurrent) {
        leave();
        return;
      }
    }
    final open = (_link?.isLeft ?? true) ? null : _link;
    final kept = _readKept();
    // The device that is chosen need not be the one that has something of this person on.
    final link = kept == null || open != null && _cast == _letIn
        ? open
        : await _rejoin(kept, patience: Duration.zero, isAsking: true);
    try {
      link == null || link.isTheirs ? null : await link.control(PlaystateCommand.stop);
    } on RemoteLinkFailed catch (error) {
      _logger.debug('Could not stop the Chromecast: $error');
    }
    leave();
    await link?.leave();
    await _signIn.end();
  }

  /// A new one in place of the last. Null when yet another was chosen before that was gone.
  Future<int> _leaveLast(_Cast cast) async {
    final turn = ++_turns;
    final last = _link;
    if (last is PageLink && last.device.id != cast.device.id) {
      last.carrier.callOff();
    }
    if (last is PageLink) {
      await last.leave().timeout(castReportLimit + castStopLimit, onTimeout: () {});
    } else {
      last?.close();
    }
    if (turn == _turns && last is PageLink && last.device.id == cast.device.id) {
      last.carrier.leave();
    }
    return turn;
  }

  Future<PageLink?> _enter(_Cast cast, {bool isPageKept = false}) async {
    final turn = await _leaveLast(cast);
    if (turn != _turns) {
      return null;
    }
    cast.isTrusted |= _findKept(cast.device)?.isTrusted ?? false;
    var carrier = _newCarrier(cast, isOwn: cast.page?.isOwn ?? _google != null);
    cast.page ??= carrier is GoogleStage ? await _choosePage(cast.device, carrier) : _theirs;
    if (turn != _turns) {
      carrier.leave();
      return null;
    }

    if (carrier is GoogleStage && !cast.page!.isOwn) {
      carrier.leave();
      carrier = _newCarrier(cast, isOwn: false);
    }
    _cast = cast;
    return _link = _create(cast, carrier)..isPageKept = isPageKept;
  }

  CastCarrier _newCarrier(_Cast cast, {required bool isOwn}) => switch (_google) {
    final GoogleCast google when isOwn => GoogleStage(
      cast.device,
      google: google,
      newLine: () => _carry(cast.device, mayTrust: null),
      steady: _steady,
      logger: _logger,
    ),
    _ => _carry(cast.device, mayTrust: cast.isTrusted ? null : cast.askForTrust),
  };

  /// What plays there for this person goes on, on whichever page that is. Otherwise it is our own, where the device knows
  /// that and has a place for all that it shows.
  Future<_Page> _choosePage(CastNeighbour device, CastCarrier carrier) async {
    if (!device.hasPicture || device.model.contains(castHubModel) || _passedOver.contains(device.id)) {
      return _theirs;
    }

    try {
      final kept = _findKept(device);
      if (kept != null && (await carrier.look()).shown?.id == kept.page) {
        return kept._place;
      }

      if (!isOn.value) {
        // They have switched it off since, and asking would wake Google's code again.
        return _theirs;
      }

      if (await carrier.knows(_google!.page)) {
        return (id: _google.page, isOwn: true);
      }
      _passedOver.add(device.id);
    } on CastFailure catch (error) {
      _logger.debug('Could not ask the Chromecast for our own page: $error');
      error.kind == CastFailureKind.unreachable ? null : _passedOver.add(device.id);
    }
    return _theirs;
  }

  _Kept? _readKept() => _Kept.read(_store.read(_key));

  /// What was sent last, if that went to [device].
  _Kept? _findKept(CastNeighbour device) {
    final kept = _readKept();
    return kept?.device.id == device.id ? kept : null;
  }

  PageLink _create(_Cast cast, CastCarrier carrier) {
    late final PageLink link;
    void tellStep(CastStep step) => _tell(link, cast, step: step);
    void tellTrouble(CastTrouble trouble) => _tell(link, cast, trouble: trouble);
    // One that took too long to leave has lost its place to another.
    void keep(CastSent sent) => link == _link && _signIn.isCurrent ? unawaited(_keep(cast, sent)) : null;
    Future<void> forget({required bool isDone}) => isDone && cast == _letIn ? _forget() : Future.value();
    return link = cast.page!.isOwn
        ? EveryfinCastLink(
            device: cast.device,
            carrier: carrier,
            version: _client.identity.version,
            findWishes: _findWishes,
            letIn: () => _admit(link, cast),
            onStep: tellStep,
            onTrouble: tellTrouble,
            onSent: keep,
            onLeft: forget,
            steady: _steady,
            logger: _logger,
          )
        : JellyfinCastLink(
            device: cast.device,
            carrier: carrier,
            server: _server,
            letIn: () => _admit(link, cast),
            onStep: tellStep,
            onTrouble: tellTrouble,
            onSent: keep,
            onLeft: forget,
            steady: _steady,
            logger: _logger,
          );
  }

  void _tell(CastLink link, _Cast cast, {CastStep? step, CastTrouble? trouble}) {
    final last = news.value;
    final isKnown = trouble == null && last?.device.id == cast.device.id && last?.step == step;
    // Whoever has left wants to hear nothing more, except why it let go by itself.
    final isWanted = link == (_candidate?.link ?? _link) && (!link.isLeft || trouble == CastTrouble.gone);
    if (isWanted && cast.isShown && !isKnown) {
      news.value = CastNews(cast.device, step: step, trouble: trouble, server: cast.server);
    }
  }

  void _abandon(CastLink link, _Cast cast, Object reason, CastTrouble? trouble) {
    _logger.debug(
      link is FCastLink
          ? 'Could not play on the FCast receiver: ${reason.runtimeType}'
          : 'Could not play on the Chromecast: $reason',
    );
    if (link == (_candidate?.link ?? _link) && !link.isLeft) {
      news.value = trouble == null ? null : CastNews(cast.device, trouble: trouble, server: cast.server);
    }
    link.close();
  }

  /// Makes the line, and finds out how the device gets to the server. Returns whether it does at all.
  Future<bool> _reach(PageLink link, _Cast cast) async {
    final server = _address.find(_client.baseUrl, serverId: _account.serverId, device: cast.device.address)..ignore();
    final bitrate = (cast.bitrate == null ? _findBitrate() : Future.value(cast.bitrate))..ignore();
    await link.carrier.open(cast.page!.id);
    final found = await server;
    cast
      ..server = found ?? _client.baseUrl
      ..bitrate = await bitrate ?? castBitrate;
    // Before admission the page needs its server and device identity only.
    link.sender = _speakFor(cast, _tokenOf(_findKept(cast.device)) ?? '');
    return found != null;
  }

  CastSender _speakFor(_Cast cast, String token) => CastSender(
    server: cast.server!,
    serverId: _account.serverId,
    userId: _account.userId,
    token: token,
    device: cast.device.name,
    // Ours says who it is. The other one makes that of the name, or leaves it to the token.
    deviceId: cast.page?.isOwn != false ? _signIn.ownDeviceId : findCastId(cast.device.name) ?? _signIn.deviceId,
    bitrate: cast.bitrate!,
  );

  String? _tokenOf(_Kept? kept) {
    if (kept == null || !_signIn.isCurrent) return null;
    return kept.usesPersonal ? _client.token : _signIn.token;
  }

  /// Goes on with what was sent there before. Returns whether that is still on.
  Future<bool> _join(PageLink link, _Cast cast, {Duration patience = Duration.zero}) async {
    final kept = _findKept(cast.device);
    final token = _tokenOf(kept);
    if (kept == null || token == null || !await link.join(kept.sent, patience: patience)) {
      return false;
    }

    await link.carrier.vouch();
    _letIn = cast;
    // It has been let in with that.
    cast.maySharePersonal = kept.usesPersonal;
    cast.entry = Future.value(token);
    await link.greet();
    return true;
  }

  /// A page may come to a device that nobody uses. It would end whatever else is on, and a new sign-in would end what this
  /// person has on elsewhere.
  Future<void> _look(PageLink link, _Cast cast) async {
    final wasTrusted = cast.isTrusted;
    final looking = link.carrier.look()..ignore();
    await link.carrier.vouch();
    // While the person was asked about it, somebody else may have begun something there.
    final (:shown, :isFree) = await (cast.isTrusted == wasTrusted ? looking : link.carrier.look());
    if (shown?.id == cast.page!.id) {
      await link.meet();
    }
    final kept = _readKept();
    // On another page than this one it may still be on. Otherwise it is over, and so is its sign-in when this lets go of the device.
    final isStillOn = kept?.page != cast.page!.id && shown?.id == kept?.page;
    _letIn = kept?.device.id == cast.device.id && !isStillOn ? cast : _letIn;
    cast.isFree = isFree && (kept == null || kept.device.id == cast.device.id);
  }

  Future<void> _admit(PageLink link, _Cast cast) async {
    bool ownsPage() => isOn.value && _cast == cast && _signIn.isCurrent;
    bool wanted() => ownsPage() && _link?.isLeft == false;
    const gone = CastFailure(CastFailureKind.unreachable, 'The device is left');
    // A page already admitted can finish a change of tracks as its controller leaves.
    if (!ownsPage() || link.isLeft && cast.entry == null) throw gone;
    _letIn = cast;
    Future<String> enter() async {
      final own = await _signIn.renew(name: cast.device.name, isWanted: wanted);
      if (!wanted()) throw gone;
      cast.maySharePersonal = own == null;
      return own ?? _client.token ?? (throw const CastFailure(CastFailureKind.refused, 'Signed out'));
    }

    final entry = cast.entry ??= enter();
    try {
      final token = await entry;
      if (!ownsPage()) throw gone;
      link.sender = _speakFor(cast, token);
    } on Exception {
      cast.entry = null;
      rethrow;
    }
  }

  Future<String> _receiverToken(_Cast cast, String? own, Future<bool> withdrawn) async {
    final secure = cast.server!.isScheme('https');
    final personal = own == null;
    final warn = !secure || cast.device.fcast!.fingerprint == null;
    if (personal ? !cast.maySharePersonal : warn && !cast.isTrusted) {
      final question = DoubtQuestion(cast.device, isPersonal: personal, isServerSecure: secure);
      final answer = asker?.call(question) ?? Future.value(false);
      if (!await Future.any([answer, withdrawn])) {
        throw const CastFailure(CastFailureKind.declined, 'Declined');
      }
      cast.maySharePersonal = personal;
      cast.isTrusted = true;
    }
    return own ?? _client.token ?? (throw const CastFailure(CastFailureKind.refused, 'Signed out'));
  }

  /// A receiver owns only this sign-in. Even a question that is still open must leave the
  /// page on the Chromecast and its saved sign-in alone.
  Future<FCastAdmission> _admitReceiver(_Cast cast, Future<void> cancelled) async {
    final login = _signIn.forReceiver();
    var left = false;
    final withdrawn = cancelled.then((_) {
      left = true;
      return false;
    });
    try {
      final own = await login.renew(name: cast.device.name);
      const declined = CastFailure(CastFailureKind.declined, 'Declined');
      if (left) throw declined;
      final token = await _receiverToken(cast, own, withdrawn);
      if (left) throw declined;
      return (
        sender: CastSender(
          server: cast.server!,
          serverId: _account.serverId,
          userId: _account.userId,
          token: token,
          device: cast.device.name,
          deviceId: login.ownDeviceId,
          bitrate: cast.bitrate!,
        ),
        end: login.releaseReceiver,
      );
    } on Exception {
      await login.releaseReceiver();
      rethrow;
    }
  }

  Future<void> _keep(_Cast cast, CastSent sent) => _store.write(
    _key,
    _Kept(
      cast.device,
      sent: sent,
      page: cast.page!.id,
      bitrate: cast.bitrate!,
      isTrusted: cast.isTrusted,
      usesPersonal: cast.maySharePersonal,
      isLeft: cast.isLeft,
    ).write(),
  );

  Future<void> _forget() async {
    if (!_signIn.isCurrent) return;
    await _store.write(_key, null);
    await _signIn.end();
  }
}
