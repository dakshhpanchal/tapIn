import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';

/// A piece of text as it is painted, in [root]'s coordinates.
class PaintedText {
  final Rect box;
  final RenderObject owner;
  final String text;

  /// How much of it is inside what clips it, 1 for all.
  final double shown;

  const PaintedText(this.box, this.owner, this.text, [this.shown = 1]);

  @override
  String toString() =>
      '"$text" ${box.left.toStringAsFixed(1)},${box.top.toStringAsFixed(1)} '
      '${box.width.toStringAsFixed(1)}x${box.height.toStringAsFixed(1)}';
}

/// Notes where text is drawn and leaves the rest undrawn.
class _Notes implements Canvas {
  final List<(Rect, double)> found = [];
  final List<(Matrix4, Rect?)> _saved = [];
  Matrix4 _at = Matrix4.identity();
  Rect? _clip;

  @override
  void save() => _saved.add((_at.clone(), _clip));
  @override
  void saveLayer(Rect? bounds, Paint paint) => save();
  @override
  void restore() {
    if (_saved.isEmpty) return;
    final last = _saved.removeLast();
    _at = last.$1;
    _clip = last.$2;
  }

  @override
  int getSaveCount() => _saved.length + 1;
  @override
  void restoreToCount(int count) {
    while (_saved.length >= count && _saved.isNotEmpty) {
      restore();
    }
  }

  @override
  void translate(double dx, double dy) =>
      _at.multiply(Matrix4.translationValues(dx, dy, 0));
  @override
  void scale(double sx, [double? sy]) =>
      _at.multiply(Matrix4.diagonal3Values(sx, sy ?? sx, 1));
  @override
  void rotate(double radians) => _at.multiply(Matrix4.rotationZ(radians));
  @override
  void transform(Float64List m) => _at.multiply(Matrix4.fromFloat64List(m));
  @override
  void clipRect(
    Rect rect, {
    ui.ClipOp clipOp = ui.ClipOp.intersect,
    bool doAntiAlias = true,
  }) {
    if (clipOp != ui.ClipOp.intersect) return;
    final r = MatrixUtils.transformRect(_at, rect);
    _clip = _clip?.intersect(r) ?? r;
  }

  @override
  void drawParagraph(ui.Paragraph p, Offset offset) {
    for (final line in p.computeLineMetrics()) {
      if (line.width <= 0) continue;
      // The letters themselves: no room above capitals or below the baseline's
      // tails counted, so lines set close together are not a clash.
      final ink = Rect.fromLTRB(
        line.left,
        line.baseline - line.ascent * 0.72,
        line.left + line.width,
        line.baseline + line.descent * 0.25,
      ).shift(offset);
      var r = MatrixUtils.transformRect(_at, ink);
      final whole = r.width * r.height;
      final clip = _clip;
      if (clip != null) r = r.intersect(clip);
      if (r.width <= 0 || r.height <= 0) continue;
      found.add((r, whole == 0 ? 1 : r.width * r.height / whole));
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

/// Paints one render object, not what is under it.
class _Alone extends PaintingContext {
  _Alone(this._canvas) : super(ContainerLayer(), Rect.largest);
  final Canvas _canvas;

  @override
  Canvas get canvas => _canvas;
  @override
  void paintChild(RenderObject child, Offset offset) {}
  @override
  void addLayer(Layer layer) {}
  @override
  void pushLayer(
    ContainerLayer childLayer,
    PaintingContextCallback painter,
    Offset offset, {
    Rect? childPaintBounds,
  }) => painter(this, offset);
  @override
  PaintingContext createChildContext(ContainerLayer child, Rect bounds) => this;
  @override
  // ignore: must_call_super
  void stopRecordingIfNeeded() {}
}

bool _opaque(RenderBox o) {
  if (o is RenderPhysicalModel) return o.color.a == 1;
  if (o is RenderPhysicalShape) return o.color.a == 1;
  if (o is RenderDecoratedBox) {
    final d = o.decoration;
    return o.position == DecorationPosition.background &&
        d is BoxDecoration &&
        d.color?.a == 1;
  }
  return false;
}

/// Everything written on the screen under [root], charts included.
List<PaintedText> paintedTexts(RenderObject root, {Rect? within}) {
  final result = <PaintedText>[];
  // [scrolled] is where a list ends: text cut there only needs scrolling.
  void visit(RenderObject o, Rect? clip, Rect? scrolled) {
    if (o is RenderOpacity && o.opacity == 0) return;
    if (o is RenderAnimatedOpacity && o.opacity.value == 0) return;
    if (o is RenderOffstage && o.offstage) return;
    if (o is RenderBox && !o.hasSize) return;
    if (o is RenderBox && _opaque(o)) {
      final box = MatrixUtils.transformRect(
        o.getTransformTo(root),
        Offset.zero & o.size,
      );
      result.removeWhere((t) {
        final hidden = box.intersect(t.box);
        return hidden.width > 0 &&
            hidden.height > 0 &&
            hidden.width * hidden.height > t.box.width * t.box.height * 0.9;
      });
    }
    if (o is RenderBox) {
      final notes = _Notes();
      try {
        o.paint(_Alone(notes), Offset.zero);
      } catch (_) {
        // Some need their real layer; they hold no text of their own.
      }
      if (notes.found.isNotEmpty) {
        final to = o.getTransformTo(root);
        final what = o is RenderParagraph
            ? o.text.toPlainText()
            : o is RenderEditable
            ? o.plainText
            : o.runtimeType.toString();
        for (final (r, shown) in notes.found) {
          var box = MatrixUtils.transformRect(to, r);
          final whole = box.width * box.height;
          if (clip != null) box = box.intersect(clip);
          if (box.width <= 0.5 || box.height <= 0.5) continue;
          final part = shown * box.width * box.height / whole;
          if (scrolled != null) box = box.intersect(scrolled);
          if (box.width <= 0.5 || box.height <= 0.5) continue;
          result.add(
            PaintedText(box, o, what, part),
          );
        }
      }
    }
    o.visitChildrenForSemantics((child) {
      final own = o.describeApproximatePaintClip(child);
      var next = clip;
      var list = scrolled;
      if (own != null) {
        final r = MatrixUtils.transformRect(o.getTransformTo(root), own);
        if (o is RenderAbstractViewport) {
          list = list?.intersect(r) ?? r;
        } else {
          next = next?.intersect(r) ?? r;
        }
      }
      visit(child, next, list);
    });
  }

  visit(root, within, null);
  return result;
}

/// Pairs of texts drawn over each other by more than [slack] both ways, or, with
/// a negative [slack], closer than that side by side.
List<(PaintedText, PaintedText)> textClashes(
  List<PaintedText> texts, {
  double slack = 0.6,
}) {
  final result = <(PaintedText, PaintedText)>[];
  for (var i = 0; i < texts.length; i++) {
    for (var j = i + 1; j < texts.length; j++) {
      final cut = texts[i].box.intersect(texts[j].box);
      if (cut.width > slack && cut.height > slack.abs()) {
        result.add((texts[i], texts[j]));
      }
    }
  }
  return result;
}
