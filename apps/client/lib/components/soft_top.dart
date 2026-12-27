import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../theme.dart';

/// Lets a list go out at its top, where it scrolls under words that stand on a picture. While nothing goes out, it is drawn
/// as if this was not there.
class SoftTop extends SingleChildRenderObjectWidget {
  const SoftTop({super.key, required this.scroll, required this.measure, required super.child});

  /// Tells when to [measure] again.
  final Listenable scroll;

  /// How far down from its top the list takes to be all there.
  final double Function() measure;

  @override
  RenderSoftTop createRenderObject(BuildContext context) => RenderSoftTop(scroll, measure);

  @override
  void updateRenderObject(BuildContext context, RenderSoftTop renderObject) => renderObject
    ..scroll = scroll
    ..measure = measure;
}

class RenderSoftTop extends RenderProxyBox {
  RenderSoftTop(this._scroll, this._measure);

  /// Nothing where all of the list is there.
  double get length => _length;
  double _length = 0;

  Listenable _scroll;
  set scroll(Listenable value) {
    if (value == _scroll) {
      return;
    }

    if (attached) {
      _scroll.removeListener(_follow);
      value.addListener(_follow);
    }
    _scroll = value;
  }

  double Function() _measure;
  set measure(double Function() value) {
    _measure = value;
    _follow();
  }

  void _follow() {
    final length = _measure();
    if (length == _length) {
      return;
    }

    if ((length > 0) != alwaysNeedsCompositing) {
      markNeedsCompositingBitsUpdate();
    }
    _length = length;
    markNeedsPaint();
  }

  @override
  bool get alwaysNeedsCompositing => _length > 0;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _scroll.addListener(_follow);
  }

  @override
  void detach() {
    _scroll.removeListener(_follow);
    super.detach();
  }

  @override
  void performLayout() {
    super.performLayout();
    _follow();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_length == 0) {
      layer = null;
      return super.paint(context, offset);
    }

    final mask = (layer as ShaderMaskLayer?) ?? ShaderMaskLayer();
    layer = mask
      ..blendMode = BlendMode.dstIn
      ..maskRect = offset & size
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Palette.clear, Palette.background],
      ).createShader(Offset.zero & Size(size.width, _length));
    context.pushLayer(mask, super.paint, offset);
  }
}
