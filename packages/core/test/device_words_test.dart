import 'package:core/core.dart';
import 'package:core/device_words.dart';
import 'package:core/server_words.dart';
import 'package:core/words.dart';
import 'package:test/test.dart';

void main() {
  setUp(() {
    final previous = english;
    addTearDown(() => english = previous);
    english = {
      'as_the_file': 'As in the file',
      'mono': 'Mono',
      'stereo': 'Stereo',
      'automatic': 'Automatic',
      'server_restarting': 'Your server is restarting',
      'plugin_installed': '{name} is installed',
    };
  });

  test('Each limit for what the server makes has a name', () {
    expect(convertedWidths.map(describeConvertedWidth), ['As in the file', '4K', '1080p', '720p', '480p', '360p']);
    expect(convertedChannels.map(describeConvertedChannels), ['As in the file', 'Mono', 'Stereo', '5.1', '7.1']);
    expect(['', 'hevc'].map(describeConvertedCodec), ['Automatic', 'HEVC']);
  });

  test('A notice names the plugin that it is about', () {
    expect(describeNotice(const ServerNotice(ServerNoticeKind.restarting)), 'Your server is restarting');
    expect(describeNotice(const ServerNotice(ServerNoticeKind.pluginInstalled, name: 'Seerr')), 'Seerr is installed');
  });
}
