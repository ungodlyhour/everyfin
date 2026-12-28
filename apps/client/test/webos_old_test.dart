@TestOn('linux')
library;

import 'package:flutter_test/flutter_test.dart';

import 'lg_films.dart';
import 'stand_ins/webos_stand_in.dart';

/// A TV from before webOS 26. In a file of its own, because a program has one library of that name.
void main() => describeFilms(FilmWay.service);
