import 'client.dart';
import 'i18n.dart';
import 'platform/linux/linux_platform.dart';

void main(List<String> args) =>
    runClient(LinuxPlatform.load, on: args.contains('console') ? DeviceKind.console : DeviceKind.computer);
