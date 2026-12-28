@TestOn('linux')
library;

import 'package:flutter_test/flutter_test.dart';

import 'lg_films.dart';
import 'stand_ins/webos_stand_in.dart';

void main() => describeFilms(FilmWay.library);
