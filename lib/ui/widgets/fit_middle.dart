import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

enum FitSlot { top, middle, bottom }

/// [top], [middle] and [bottom] stacked in a column [height] tall: [middle]
/// (a picture that keeps its proportions) takes at most what the other two
/// leave free, so the page fits without scrolling. If [minMiddle] is still too
/// much, everything is drawn a little smaller, down to [minScale]. Only past
/// that does the column outgrow [height] (the page then scrolls).
class FitMiddle extends SlottedMultiChildRenderObjectWidget<FitSlot, RenderBox> {
  const FitMiddle({
    super.key,
    required this.height,
    required this.top,
    required this.middle,
    required this.bottom,
    this.minMiddle = 120,
    this.minScale = 0.82,
  });

  final double height;
  final double minMiddle;
  final double minScale;
  final Widget top;
  final Widget middle;
  final Widget bottom;

  @override
  Iterable<FitSlot> get slots => FitSlot.values;

  @override
  Widget childForSlot(FitSlot slot) => switch (slot) {
    FitSlot.top => top,
    FitSlot.middle => middle,
    FitSlot.bottom => bottom,
  };

  @override
  SlottedContainerRenderObjectMixin<FitSlot, RenderBox> createRenderObject(BuildContext context) =>
      _RenderFitMiddle(height, minMiddle, minScale);

  @override
  void updateRenderObject(BuildContext context, SlottedContainerRenderObjectMixin<FitSlot, RenderBox> renderObject) =>
      (renderObject as _RenderFitMiddle)
        ..height = height
        ..minMiddle = minMiddle
        ..minScale = minScale;
}

class _RenderFitMiddle extends RenderBox with SlottedContainerRenderObjectMixin<FitSlot, RenderBox> {
  _RenderFitMiddle(this._height, this._minMiddle, this._minScale);

  double _height;
  set height(double v) {
    if (v == _height) return;
    _height = v;
    markNeedsLayout();
  }

  double _minMiddle;
  set minMiddle(double v) {
    if (v == _minMiddle) return;
    _minMiddle = v;
    markNeedsLayout();
  }

  double _minScale;
  set minScale(double v) {
    if (v == _minScale) return;
    _minScale = v;
    markNeedsLayout();
  }

  double _scale = 1;

  Matrix4 get _transform => Matrix4.diagonal3Values(_scale, _scale, 1);

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    _scale = 1;
    var tall = _column(width, _height);
    // Drawn smaller, the column is laid out wider by as much, so it still
    // fills the width. Some of it grows with that width: a second pass or two
    // take the last pixels off.
    for (var pass = 0; pass < 4 && tall > _height; pass++) {
      final s = _scale * _height / tall;
      if (s < _minScale) break;
      _scale = pass == 0 ? s : s - 0.001;
      tall = _column(width / _scale, _height / _scale) * _scale;
    }
    size = constraints.constrain(Size(width, tall));
  }

  /// Lays the column out [width] wide, aiming at [height]; returns its height.
  double _column(double width, double height) {
    final loose = BoxConstraints.tightFor(width: width);
    double lay(FitSlot slot, BoxConstraints c) => (childForSlot(slot)!..layout(c, parentUsesSize: true)).size.height;
    final top = lay(FitSlot.top, loose);
    final bottom = lay(FitSlot.bottom, loose);
    final middle = lay(FitSlot.middle, loose.copyWith(maxHeight: math.max(_minMiddle, height - top - bottom)));
    void place(FitSlot slot, double y) => (childForSlot(slot)!.parentData! as BoxParentData).offset = Offset(0, y);
    place(FitSlot.top, 0);
    place(FitSlot.middle, top);
    place(FitSlot.bottom, top + middle);
    return top + middle + bottom;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_scale == 1) {
      layer = null;
      _paintColumn(context, offset);
    } else {
      layer = context.pushTransform(
        needsCompositing,
        offset,
        _transform,
        _paintColumn,
        oldLayer: layer as TransformLayer?,
      );
    }
  }

  void _paintColumn(PaintingContext context, Offset offset) {
    for (final slot in FitSlot.values) {
      final child = childForSlot(slot)!;
      context.paintChild(child, offset + (child.parentData! as BoxParentData).offset);
    }
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    final at = (child.parentData! as BoxParentData).offset;
    transform
      ..multiply(_transform)
      ..translateByDouble(at.dx, at.dy, 0, 1);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) => result.addWithPaintTransform(
    transform: _transform,
    position: position,
    hitTest: (result, p) => _hitColumn(result, position: p),
  );

  bool _hitColumn(BoxHitTestResult result, {required Offset position}) {
    for (final slot in FitSlot.values.reversed) {
      final child = childForSlot(slot)!;
      final at = (child.parentData! as BoxParentData).offset;
      if (result.addWithPaintOffset(
        offset: at,
        position: position,
        hitTest: (result, p) => child.hitTest(result, position: p),
      )) {
        return true;
      }
    }
    return false;
  }
}
