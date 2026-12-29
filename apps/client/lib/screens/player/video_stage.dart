import 'dart:math';

import 'package:flutter/widgets.dart';

import '../../components/edges.dart';
import '../../components/room.dart';

/// How the controls of a video lie.
enum ControlsForm {
  /// At the lower edge of the picture, for keys and for a mouse. All of the app that is on a TV.
  bar,

  /// All over the picture, where fingers reach them.
  over,

  /// Below the picture, where they stay.
  below,
}

/// Where the picture of a video is on a page, and its controls. They stand below it where it leaves enough, and else they
/// lie over it.
@immutable
class VideoStage {
  const VideoStage._(this.form, this.picture, this.rest, {this.onStand = false});

  /// On a page of this [size], in its units. A picture is as wide as the page and no lower than one of 16:9, so that the
  /// controls of most films are in the same place. [aspect] is how wide the picture is for its height, and null while
  /// nobody knows. A page that [isFilled] shows nothing but the picture. At a desk the pointer brings the controls, so
  /// there only a page that [isSmall] has them below it.
  factory VideoStage.on(
    Size size, {
    double top = 0,
    double? aspect,
    Rect? hinge,
    bool isFilled = false,
    bool isSmall = true,
    required bool isTouched,
  }) {
    final page = Offset.zero & size;
    final whole = VideoStage._(isTouched ? ControlsForm.over : ControlsForm.bar, page, Rect.zero);
    final fold = hinge != null && hinge.width > hinge.height && hinge.top > top ? hinge : null;
    if (fold == null && (isFilled || !isTouched && !isSmall)) {
      return whole;
    }
    final height = size.width / min(_widest, aspect ?? _widest);
    final (end, start) = fold == null ? (top + height, top + height) : (fold.top, fold.bottom);
    return fold == null && size.height - start < Fold.leastBelow
        ? whole
        : VideoStage._(
            ControlsForm.below,
            Rect.fromLTRB(0, top, size.width, end),
            Rect.fromLTRB(0, start, size.width, size.height),
            onStand: fold != null,
          );
  }

  /// On the page around [context].
  factory VideoStage.of(
    BuildContext context, {
    double? width,
    required double? aspect,
    required bool isFilled,
    required bool isTouched,
  }) => VideoStage.on(
    Size(width ?? MediaQuery.widthOf(context), MediaQuery.heightOf(context)),
    top: Fold.of(context).across == null ? WithinEdges.of(context).top : 0,
    aspect: aspect,
    hinge: Room.hingeOf(context),
    isFilled: isFilled,
    isSmall: !Room.of(context).isWide,
    isTouched: isTouched,
  );

  /// All of a TV, and of a window in front of other apps.
  factory VideoStage.whole(BuildContext context) =>
      VideoStage._(ControlsForm.bar, Offset.zero & MediaQuery.sizeOf(context), Rect.zero);

  static const _widest = 16 / 9;

  /// The shape of nearly all films that are wider than that.
  static const _wideFilm = 2.39;

  final ControlsForm form;
  final bool onStand;
  final Rect picture;

  /// What there is below it, down to the edge of the page. Empty where the controls lie on the picture.
  final Rect rest;

  /// How high the black bars above and below a film can be in the [picture], where the controls stand below that. Many
  /// films have theirs in the file, where nobody knows of them. So any that is [aspect] wide for its height counts as a
  /// wide one, unless it is narrower than all of those.
  double barFor(double? aspect) {
    if (!isBelow) {
      return 0;
    }

    final shape = aspect ?? _widest;
    final isNarrow = shape < _widest * 0.98;
    return max(0, picture.height - picture.width / (isNarrow ? shape : max(shape, _wideFilm))) / 2;
  }

  bool get isBelow => form == ControlsForm.below;

  bool get isBar => form == ControlsForm.bar;

  @override
  bool operator ==(Object other) =>
      other is VideoStage &&
      other.form == form &&
      other.picture == picture &&
      other.rest == rest &&
      other.onStand == onStand;

  @override
  int get hashCode => Object.hash(form, picture, rest, onStand);
}
