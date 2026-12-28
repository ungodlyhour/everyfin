import 'dart:async';
import 'dart:io';

import 'package:core/core.dart';
import 'package:core/io.dart';
import 'package:flutter/services.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../platform.dart';
import '../shared/disk_folder.dart';
import '../shared/http_file_source.dart';

const _channel = MethodChannel('client/titles');

/// Titles on an iPhone or iPad, see `Titles.swift`. iOS starts no app for these, and shows nothing of them. It loads files
/// for one that sleeps or that it has ended. What the server makes piece by piece comes while the app runs, and for the half
/// minute that it has once it is out of sight.
class IosTitles implements TitleKeeping {
  IosTitles(this._logger, {required bool hasPower, required bool Function() isLineCostly})
    : mayLoadUnseen = Observable(hasPower),
      _isLineCostly = isLineCostly {
    _channel.setMethodCallHandler(
      (call) async => switch (call.method) {
        'wake' => _wakes.add(null),
        'power' => mayLoadUnseen.value = call.arguments as bool,
        _ => _loader.hear((call.arguments as Map).cast()),
      },
    );
  }

  final Logger _logger;
  final bool Function() _isLineCostly;
  final _wakes = StreamController<void>.broadcast();
  late final _loader = IosLoader(_logger);

  /// Whether something is on its way, and whether some of what was ordered for the night is.
  bool _isBusy = false;
  bool _isNightBusy = false;

  @override
  Stream<void> get placeChanges => const Stream.empty();

  @override
  Stream<void> get pauses => const Stream.empty();

  @override
  Stream<void> get wakes => _wakes.stream;

  @override
  Observable<bool> get isAskedFor => Observable(false);

  /// iOS finds the time for it by itself.
  @override
  final Observable<bool> mayLoadUnseen;

  @override
  Future<List<TitlePlace>> findPlaces() async => [await _findPlace()];

  static Future<TitlePlace> _findPlace() async {
    final place = (await _channel.invokeMapMethod<String, Object?>('place'))!;
    return TitlePlace(
      id: '',
      path: place['titles']! as String,
      free: place['free']! as int,
      total: place['total']! as int,
      isCard: false,
    );
  }

  @override
  DownloadFolder openFolder({required String Function() findChosen}) =>
      DiskFolder(findPlaces: findPlaces, findChosen: findChosen, measure: (_) async => (await _findPlace()).free);

  @override
  Fetcher openFetcher(DownloadFolder folder, {required DateTime Function() now}) => SystemFetcher(
    folder: folder,
    source: HttpFileSource(),
    loader: _loader,
    background: const IsolateBackground(),
    logger: _logger,
    now: now,
    isLineCostly: _isLineCostly,
  );

  @override
  Future<void> tell({required DownloadNews? asked, required DownloadNews? unasked}) {
    _isBusy = [asked, unasked].any((news) => news?.isRunning ?? false);
    return _tellBusy();
  }

  /// iOS gives the app some time for as long as that is so.
  Future<void> _tellBusy() => _channel.invokeMethod('busy', _isBusy || _isNightBusy);

  @override
  Future<void> askToShow() async {}

  /// iOS decides when that is. See `Refresh.swift`.
  @override
  Future<void> tellWaiting({required bool isWaiting}) => _channel.invokeMethod('waiting', isWaiting);

  /// What is on its way iOS loads by itself, and wakes the app once that is here. So there it only looks after it now and then.
  @override
  Future<void> tellNight(NightNews? news) async {
    await _channel.invokeMethod('night', switch (news) {
      null => null,
      NightNews(:final next) => next?.millisecondsSinceEpoch ?? 0,
    });
    _isNightBusy = news?.isRunning ?? false;
    await _tellBusy();
  }

  /// iOS would first ask people whether the app may say anything at all, and nothing else here does.
  @override
  Future<void> tellArrived(ArrivalNews? news) async {}
}

/// What iOS loads by itself. It lies in a folder of its own until the app has put it together.
class IosLoader implements SystemLoader {
  IosLoader(this._logger);

  final Logger _logger;
  final _reports = StreamController<LoadReport>.broadcast();
  late final Future<String> _folder = _channel
      .invokeMapMethod<String, Object?>('place')
      .then((place) => place!['loads']! as String);

  @override
  Stream<LoadReport> get reports => _reports.stream;

  void hear(Map<String, Object?> said) {
    if (said['reason'] case final String reason) {
      _logger.debug('iOS gave up on a file: $reason');
    }
    _reports.add(_read(said));
  }

  static LoadReport _read(Map<String, Object?> said) => LoadReport(
    id: said['id']! as String,
    phase: LoadPhase.values.byName(said['phase']! as String),
    facts: said['facts'] as String?,
    received: said['received'] as int? ?? 0,
    statusCode: said['statusCode'] as int?,
    total: said['total'] as int?,
  );

  @override
  Future<List<LoadReport>> recall() async => [
    for (final said in (await _channel.invokeListMethod<Map<Object?, Object?>>('recall'))!) _read(said.cast()),
  ];

  @override
  Future<void> begin(SystemLoad load) => _channel.invokeMethod('begin', {
    'id': load.id,
    'facts': load.facts,
    'uri': '${load.uri}',
    'authorization': load.authorization,
    'lane': load.lane.name,
    'mayCost': load.mayCost,
    if (load.part case (:final start, :final end)) 'range': 'bytes=$start-${end - 1}',
  });

  @override
  Future<void> drop(String id) => _channel.invokeMethod('drop', id);

  @override
  Stream<List<int>> read(String id, {required int start}) async* {
    yield* File('${await _folder}/$id')
        .openRead(start)
        .handleError(
          (Object error) => throw ServerUnreachable('What iOS has loaded is gone: $error'),
          test: (error) => error is FileSystemException,
        );
  }
}
