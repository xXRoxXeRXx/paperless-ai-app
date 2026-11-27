import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

/// [logical] rounded to the nearest whole number of physical pixels at
/// [devicePixelRatio], but at least one pixel when [logical] is positive:
/// for a gap, such as the hairline between list segments, that must not
/// leave edges between pixels.
double roundToPhysicalPixels(double logical, double devicePixelRatio) {
  final pixels = (logical * devicePixelRatio).roundToDouble();
  if (logical > 0 && pixels < 1) return 1 / devicePixelRatio;
  return pixels / devicePixelRatio;
}

/// Lays [child] out on whole physical pixels, child at the top left.
///
/// At a fractional pixel ratio (2.625 is common) many logical sizes, such
/// as 2dp or 12dp, end between physical pixels, and an edge or a line of
/// text there is anti-aliased across two pixels and renders soft. So the
/// child gets at most whole pixels of room, and this box rounds its size
/// up to whole pixels: every edge placed from a whole-pixel edge stays on
/// whole pixels.
///
/// With [alignToPixels] the child is also moved, by under half a pixel,
/// so its top left lands on a whole physical pixel of the screen, where
/// the content above or beside it left it in between. The position is
/// taken when it is painted, and only while nothing scales or rotates it.
class PixelSnapped extends SingleChildRenderObjectWidget {
  const PixelSnapped({super.key, this.alignToPixels = false, super.child});

  final bool alignToPixels;

  @override
  RenderPixelSnapped createRenderObject(BuildContext context) =>
      RenderPixelSnapped(MediaQuery.devicePixelRatioOf(context), alignToPixels);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderPixelSnapped renderObject,
  ) {
    renderObject
      ..devicePixelRatio = MediaQuery.devicePixelRatioOf(context)
      ..alignToPixels = alignToPixels;
  }
}

/// The render object of [PixelSnapped].
class RenderPixelSnapped extends RenderShiftedBox {
  RenderPixelSnapped(this._devicePixelRatio, this._alignToPixels) : super(null);

  double _devicePixelRatio;
  set devicePixelRatio(double value) {
    if (value == _devicePixelRatio) return;
    _devicePixelRatio = value;
    markNeedsLayout();
  }

  bool _alignToPixels;
  set alignToPixels(bool value) {
    if (value == _alignToPixels) return;
    _alignToPixels = value;
    markNeedsPaint();
  }

  // A hair of tolerance, so a size that is whole pixels but for rounding
  // errors is not pushed to the next pixel.
  double _up(double logical) =>
      (logical * _devicePixelRatio - 1e-6).ceilToDouble() / _devicePixelRatio;

  double _down(double logical) => logical.isFinite
      ? (logical * _devicePixelRatio + 1e-6).floorToDouble() / _devicePixelRatio
      : logical;

  BoxConstraints _childConstraints(BoxConstraints constraints) =>
      BoxConstraints(
        minWidth: _down(constraints.minWidth),
        maxWidth: _down(constraints.maxWidth),
        minHeight: _down(constraints.minHeight),
        maxHeight: _down(constraints.maxHeight),
      );

  Size _sizeFor(BoxConstraints constraints, Size childSize) =>
      constraints.constrain(Size(_up(childSize.width), _up(childSize.height)));

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = constraints.smallest;
      return;
    }
    child.layout(_childConstraints(constraints), parentUsesSize: true);
    size = _sizeFor(constraints, child.size);
    (child.parentData! as BoxParentData).offset = Offset.zero;
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final child = this.child;
    if (child == null) return constraints.smallest;
    return _sizeFor(
      constraints,
      child.getDryLayout(_childConstraints(constraints)),
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null) return;
    (child.parentData! as BoxParentData).offset = _alignToPixels
        ? _alignment()
        : Offset.zero;
    super.paint(context, offset);
  }

  /// How far the child moves so its top left lies on a whole physical
  /// pixel of the screen; nothing while it is scaled or rotated, or while
  /// an ancestor has no layout yet, as when a subtree moves to another
  /// place in the tree.
  Offset _alignment() {
    for (var node = parent; node != null; node = node.parent) {
      if (node is RenderBox && !node.hasSize) return Offset.zero;
    }
    final translation = MatrixUtils.getAsTranslation(getTransformTo(null));
    if (translation == null) return Offset.zero;
    double nudge(double logical) =>
        (logical * _devicePixelRatio).roundToDouble() / _devicePixelRatio -
        logical;
    return Offset(nudge(translation.dx), nudge(translation.dy));
  }
}
