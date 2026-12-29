import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'harness.dart';

typedef _Json = Map<String, Object?>;

final simpleLibrary = jsonDecode(File('../../site/try/library.json').readAsStringSync()) as _Json;

Uint8List picture(String name) => File('../../site/try/pictures/$name.webp').readAsBytesSync();

void simplePictures(TestContext ctx, List<_Json> titles) {
  if (!Platform.environment.containsKey('SHOTS')) return;
  final byName = {
    for (final kind in ['items', 'channels'])
      for (final item in (simpleLibrary[kind]! as List<Object?>).cast<_Json>()) item['Name']: item['Pictures'],
  };
  ctx.servePictures().pictureFor = (uri) {
    if (uri.path.contains('/picture/')) return picture('kim-face-256');
    final item = titles.where((one) => uri.pathSegments.contains(one['Id'])).firstOrNull;
    if (item?['Name'] == 'Family photos') return picture('caminandes-llamigos-wide-640');
    if (byName[item?['Name']] case final _Json pictures) {
      final sizes = (pictures['Backdrop'] ?? pictures['Primary'])! as List<Object?>;
      return picture('${sizes.first}-${sizes.last}');
    }
    return null;
  };
  ctx.platform.videoFrame = Image.memory(picture('spring-behind-wide-1280'), fit: BoxFit.cover);
}

Future<void> simpleShot(TestContext ctx, String name) async {
  if (!Platform.environment.containsKey('SHOTS')) return;
  await ctx.settlePictures();
  await ctx.shoot(name);
}
