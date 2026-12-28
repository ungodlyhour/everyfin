@Tags(['players'])
@TestOn('linux')
library;

import 'package:flutter_test/flutter_test.dart';

import '../stand_ins/webos_stand_in.dart';
import 'webos_test.dart';

/// The same on a TV from before webOS 26, whose media service has the films.
void main() => describeWebosPlayer(FilmWay.service);
