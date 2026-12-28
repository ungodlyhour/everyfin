import 'dart:io';
import 'dart:math';
import 'dart:ui' show PlatformDispatcher;

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import 'kept_decoder.dart';
import 'tv_services.dart';

/// What the app might want to know from the TV one day. Which of it an app may ask is only known once one has.
final _questions = <(String, TvAnswer)>[
  // One by one, because the TV refuses a question for one name in it.
  for (final name in const [
    'tv.model.modelname',
    'tv.model.supportHDR',
    'tv.model.edidType',
    'tv.model.soundModeType',
    'tv.config.supportDolbyHDRContents',
    'tv.config.supportDolbyTVATMOS',
    'tv.hw.panelResolution',
    'tv.hw.displayType',
    'tv.hw.ddrSize',
    'tv.hw.SoCOutputFrameRate',
    'tv.nyx.platformVersion',
    'tv.nyx.firmwareVersion',
  ])
    (
      'com.webos.service.config/getConfigs',
      {
        'configNames': [name],
      },
    ),
  (
    'com.webos.service.tv.systemproperty/getSystemInfo',
    {
      'keys': ['modelName', 'sdkVersion', 'firmwareVersion', 'boardType', 'UHD', 'ddrSize'],
    },
  ),
  ('com.webos.settingsservice/getSystemSettings', {'key': 'localeInfo'}),
  (
    'com.webos.settingsservice/getSystemSettings',
    {
      'category': 'picture',
      'keys': ['pictureMode', 'dynamicRange'],
    },
  ),
  (
    'com.webos.settingsservice/getSystemSettings',
    {
      'category': 'sound',
      'keys': ['soundOutput', 'soundOutputDigital'],
    },
  ),
  (
    // What its owner calls the TV.
    'com.webos.settingsservice/getSystemSettings',
    {
      'category': 'network',
      'keys': ['deviceName'],
    },
  ),
  ('com.palm.systemservice/time/getSystemTime', {}),
  ('com.webos.service.tvpower/power/getPowerState', {}),
  ('com.webos.service.tvpower/power2/getPowerState', {}),
  ('com.webos.service.videooutput/getStatus', {}),
  ('com.webos.service.arccontroller/getARCState', {}),
];

/// What the TV decodes, if an app may read it.
const _codecs = '/etc/umediaserver/device_codec_capability_config.json';

/// How much the app has fetched, if it may read it. No more than that, because the second names who it speaks with.
const _traffic = ['/proc/net/dev', '/proc/net/tcp'];

/// Whom the TV trusts. Dart goes by that alone where there is anything, and by a list of its own where there is nothing.
const _certificates = '/etc/ssl/certs';

/// Where the data of the app goes when it cannot stay in the folder it is installed in, see `webos/runner/data_folder.cc`.
const _otherPlaces = ['/media/internal', '/media/developer'];

/// A longer line would be cut on its way.
const _longest = 1000;

/// The size of the picture, how often it changes, and the language. The open runner tells Flutter of no display, and
/// asking a view for its own throws then.
String describeScreen(PlatformDispatcher platform) {
  final view = platform.views.first;
  final rate = platform.displays.firstOrNull?.refreshRate;
  return '${view.physicalSize.width.round()} x ${view.physicalSize.height.round()} at ${view.devicePixelRatio}, '
      '${rate ?? 'unknown'} Hz, ${platform.locale.toLanguageTag()}';
}

/// Writes down what the TV says to every question, for development builds: nobody can look at it in another way.
Future<void> reportTv(TvServices services, Logger logger) async {
  logger.debug(
    'This TV: ${describeScreen(WidgetsBinding.instance.platformDispatcher)}, ${DateTime.now().timeZoneName}, '
    '${Platform.operatingSystemVersion}, Dart ${Platform.version}',
  );
  for (final (address, question) in _questions) {
    logger.debug('This TV: $address $question says ${await services.ask(address, question)}');
  }
  logger.debug('This TV: ${_read('/proc/meminfo').take(3).join(', ')}');
  for (final file in _traffic) {
    logger.debug('This TV: $file has ${_read(file).length} lines');
  }
  for (final place in _otherPlaces) {
    logger.debug('This TV: $place ${_tryToWrite(place)}');
  }
  logger.debug(
    'This TV: $chipFile ${_read(chipFile).join()}, its decoder is ${keepsDecoder() ? 'kept' : 'not known to be kept'}',
  );
  final certificates = Directory(_certificates);
  logger.debug(
    'This TV: $_certificates has ${certificates.existsSync() ? certificates.listSync().length : 'no'} files',
  );
  final codecs = _read(_codecs).map((line) => line.trim()).join();
  for (var i = 0; i < codecs.length; i += _longest) {
    logger.debug('This TV: $_codecs ${codecs.substring(i, min(i + _longest, codecs.length))}');
  }
}

/// The lines of a file, or in place of them why it has none.
List<String> _read(String file) {
  try {
    return File(file).readAsLinesSync();
  } on FileSystemException catch (error) {
    return ['cannot be read: ${error.osError?.message}'];
  }
}

String _tryToWrite(String folder) {
  try {
    Directory(folder).createTempSync('everyfin').deleteSync();
    return 'can hold data';
  } on FileSystemException catch (error) {
    return 'takes no data: ${error.osError?.message}';
  }
}
