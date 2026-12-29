import 'dart:ui' show DisplayFeature, DisplayFeatureState, DisplayFeatureType;

import 'package:core/core.dart';
import 'package:flutter/services.dart';

import '../platform.dart';

/// What is around the app at the moment, told by `Surroundings.swift` on an iPhone or iPad and by `Surroundings.kt` on
/// Android.
class Surroundings {
  Surroundings._(Map<Object?, Object?> description)
    : hasPage = Observable(_readPage(description)),
      atHand = Observable(_readAtHand(description)),
      windowRegions = Observable(_readRegions(description)) {
    _channel.setMethodCallHandler((call) async {
      final changed = call.arguments as Map<Object?, Object?>;
      hasPage.value = _readPage(changed);
      atHand.value = _readAtHand(changed);
      windowRegions.value = _readRegions(changed);
    });
  }

  static const _channel = MethodChannel('client/surroundings');

  static Future<Surroundings> look() async =>
      Surroundings._((await _channel.invokeMapMethod<Object?, Object?>('describe'))!);

  /// Whether there is anything to look at. Android can end the page of an app and leave the rest of it.
  final Observable<bool> hasPage;

  final Observable<AtHand> atHand;

  final Observable<WindowRegions?> windowRegions;

  static bool _readPage(Map<Object?, Object?> description) => description['hasPage'] as bool? ?? true;

  static AtHand _readAtHand(Map<Object?, Object?> description) => (
    touch: description['hasTouch'] as bool? ?? true,
    pointer: description['hasPointer']! as bool,
    keyboard: description['hasKeyboard']! as bool,
  );

  static WindowRegions? _readRegions(Map<Object?, Object?> description) {
    final buttons = switch (description['windowButtons']) {
      [final double x, final double y, final double w, final double h] => Rect.fromLTWH(x, y, w, h),
      _ => null,
    };
    final fold = switch (description['fold']) {
      [final double x, final double y, final double w, final double h, final bool bent] => _fold(
        Rect.fromLTWH(x, y, w, h),
        bent,
      ),
      _ => null,
    };
    final bars = switch (description['bars']) {
      [final bool isLeft, final double middle, final double top, final double bottom] => (
        isLeft: isLeft,
        middle: middle,
        top: top,
        bottom: bottom,
      ),
      _ => null,
    };
    return buttons == null && fold == null && bars == null ? null : (buttons: buttons, fold: fold, bars: bars);
  }

  /// The iPhone can still report the margins of the bend when it lies flat.
  static DisplayFeature _fold(Rect frame, bool bent) {
    final across = frame.width > frame.height;
    return DisplayFeature(
      bounds: bent
          ? frame
          : Rect.fromCenter(center: frame.center, width: across ? frame.width : 0, height: across ? 0 : frame.height),
      type: DisplayFeatureType.fold,
      state: bent ? DisplayFeatureState.postureHalfOpened : DisplayFeatureState.postureFlat,
    );
  }
}
