import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// Visible window of a cartesian chart.
class GraphWindow {
  const GraphWindow({
    required this.minX,
    required this.maxX,
    required this.minY,
    required this.maxY,
  });

  final double minX;
  final double maxX;
  final double minY;
  final double maxY;

  double get xSpan => maxX - minX;
  double get ySpan => maxY - minY;

  @override
  bool operator ==(Object other) {
    return other is GraphWindow &&
        other.minX == minX &&
        other.maxX == maxX &&
        other.minY == minY &&
        other.maxY == maxY;
  }

  @override
  int get hashCode => Object.hash(minX, maxX, minY, maxY);
}

/// Grid spacing that stays readable as the visible span changes.
double graphGridStep(double span) {
  if (!span.isFinite || span <= 0) return 1;
  final rough = span / 5;
  final exponent = math.pow(10, (math.log(rough) / math.ln10).floor()).toDouble();
  final fraction = rough / exponent;
  final nice = fraction < 1.5
      ? 1.0
      : fraction < 3.5
          ? 2.0
          : fraction < 7.5
              ? 5.0
              : 10.0;
  return nice * exponent;
}

/// Zoom and pan [start] by a pinch.
///
/// [scale] greater than 1 zooms in. [startFocal] is the finger centroid when
/// the gesture began, and [focal] is the centroid now, both in the coordinate
/// space of [size]. [insets] is the axis-title margin inside that box.
///
/// When [clampToBase] is set, the window cannot grow past [base] or shrink
/// past `base / maxZoom`, and a pan stops at the edge of [base]. Otherwise
/// the vertical span is limited to [minYSpan]..[maxYSpan] and both axes keep
/// the aspect ratio of [start].
GraphWindow applyChartZoom({
  required GraphWindow start,
  required GraphWindow base,
  required double scale,
  required Offset startFocal,
  required Offset focal,
  required Size size,
  required EdgeInsets insets,
  bool clampToBase = true,
  double maxZoom = 32,
  double? minYSpan,
  double? maxYSpan,
}) {
  if (!start.xSpan.isFinite ||
      !start.ySpan.isFinite ||
      start.xSpan <= 0 ||
      start.ySpan <= 0) {
    return start;
  }
  final safeScale = scale.isFinite && scale > 0 ? scale : 1.0;
  var factor = 1 / safeScale;
  if (clampToBase && base.ySpan > 0) {
    final spanY = (start.ySpan * factor).clamp(base.ySpan / maxZoom, base.ySpan);
    factor = spanY / start.ySpan;
  } else if (minYSpan != null || maxYSpan != null) {
    final spanY = (start.ySpan * factor).clamp(
      minYSpan ?? 0,
      maxYSpan ?? double.infinity,
    );
    factor = spanY / start.ySpan;
  }
  final spanX = start.xSpan * factor;
  final spanY = start.ySpan * factor;

  final plotW = math.max(1.0, size.width - insets.horizontal);
  final plotH = math.max(1.0, size.height - insets.vertical);
  double fracX(double dx) => ((dx - insets.left) / plotW).clamp(0.0, 1.0);
  double fracY(double dy) => ((dy - insets.top) / plotH).clamp(0.0, 1.0);

  final anchorX = start.minX + fracX(startFocal.dx) * start.xSpan;
  final anchorY = start.maxY - fracY(startFocal.dy) * start.ySpan;
  var minX = anchorX - fracX(focal.dx) * spanX;
  var maxY = anchorY + fracY(focal.dy) * spanY;
  var maxX = minX + spanX;
  var minY = maxY - spanY;

  if (clampToBase) {
    if (spanX >= base.xSpan) {
      minX = base.minX;
      maxX = base.maxX;
    } else {
      if (minX < base.minX) {
        minX = base.minX;
        maxX = minX + spanX;
      }
      if (maxX > base.maxX) {
        maxX = base.maxX;
        minX = maxX - spanX;
      }
    }
    if (spanY >= base.ySpan) {
      minY = base.minY;
      maxY = base.maxY;
    } else {
      if (minY < base.minY) {
        minY = base.minY;
        maxY = minY + spanY;
      }
      if (maxY > base.maxY) {
        maxY = base.maxY;
        minY = maxY - spanY;
      }
    }
  }

  return GraphWindow(minX: minX, maxX: maxX, minY: minY, maxY: maxY);
}

/// Pinch-to-zoom and, once zoomed, one-finger pan for an `fl_chart` graph.
///
/// A single finger does not claim the gesture until the chart is zoomed, so a
/// surrounding list can still scroll. A second finger pinches. Double-tap
/// returns to [minX], [maxX], [minY], and [maxY].
class GraphPinchZoom extends StatefulWidget {
  const GraphPinchZoom({
    super.key,
    required this.minX,
    required this.maxX,
    required this.minY,
    required this.maxY,
    required this.builder,
    this.insets = const EdgeInsets.fromLTRB(44, 30, 44, 30),
    this.maxZoom = 32,
  });

  final double minX;
  final double maxX;
  final double minY;
  final double maxY;
  final EdgeInsets insets;
  final double maxZoom;
  final Widget Function(GraphWindow view) builder;

  @override
  State<GraphPinchZoom> createState() => _GraphPinchZoomState();
}

class _GraphPinchZoomState extends State<GraphPinchZoom> {
  late GraphWindow _view;

  GraphWindow get _base => GraphWindow(
        minX: widget.minX,
        maxX: widget.maxX,
        minY: widget.minY,
        maxY: widget.maxY,
      );

  bool get _zoomed {
    const eps = 1e-6;
    return (_view.xSpan - _base.xSpan).abs() > eps ||
        (_view.ySpan - _base.ySpan).abs() > eps ||
        (_view.minX - _base.minX).abs() > eps ||
        (_view.minY - _base.minY).abs() > eps;
  }

  @override
  void initState() {
    super.initState();
    _view = _base;
  }

  @override
  void didUpdateWidget(GraphPinchZoom oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.minX != widget.minX ||
        oldWidget.maxX != widget.maxX ||
        oldWidget.minY != widget.minY ||
        oldWidget.maxY != widget.maxY) {
      _view = _base;
    }
  }

  void _apply({
    required GraphWindow start,
    required double scale,
    required Offset startFocal,
    required Offset focal,
    required Size size,
  }) {
    final next = applyChartZoom(
      start: start,
      base: _base,
      scale: scale,
      startFocal: startFocal,
      focal: focal,
      size: size,
      insets: widget.insets,
      maxZoom: widget.maxZoom,
    );
    if (next == _view) return;
    setState(() => _view = next);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        if (!size.width.isFinite ||
            !size.height.isFinite ||
            size.width <= 0 ||
            size.height <= 0) {
          return widget.builder(_view);
        }
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerSignal: (event) {
            if (event is! PointerScrollEvent) return;
            GestureBinding.instance.pointerSignalResolver.register(event, (signal) {
              final scroll = signal as PointerScrollEvent;
              if (!mounted) return;
              final scale = scroll.scrollDelta.dy > 0 ? 1 / 1.12 : 1.12;
              _apply(
                start: _view,
                scale: scale,
                startFocal: scroll.localPosition,
                focal: scroll.localPosition,
                size: size,
              );
            });
          },
          child: RawGestureDetector(
            behavior: HitTestBehavior.opaque,
            gestures: <Type, GestureRecognizerFactory>{
              _ChartScaleRecognizer: GestureRecognizerFactoryWithHandlers<
                  _ChartScaleRecognizer>(
                () => _ChartScaleRecognizer(),
                (recognizer) {
                  recognizer.panEnabled = _zoomed;
                  recognizer.onUpdate = (details) {
                    _apply(
                      start: _view,
                      scale: details.scale,
                      startFocal:
                          details.localFocalPoint - details.focalPointDelta,
                      focal: details.localFocalPoint,
                      size: size,
                    );
                  };
                },
              ),
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onDoubleTap: () {
                if (_view == _base) return;
                setState(() => _view = _base);
              },
              child: widget.builder(_view),
            ),
          ),
        );
      },
    );
  }
}

/// Accepts a two-finger pinch immediately. A one-finger drag is accepted only
/// when [panEnabled] is set, so an unzoomed chart still lets its parent scroll.
class _ChartScaleRecognizer extends OneSequenceGestureRecognizer {
  bool panEnabled = false;
  GestureScaleUpdateCallback? onUpdate;

  final Map<int, Offset> _points = {};
  final Map<int, Offset> _downs = {};
  bool _active = false;
  bool _settled = false;
  Offset _lastFocal = Offset.zero;
  double _lastSpan = 0;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    startTrackingPointer(event.pointer, event.transform);
    _points[event.pointer] = event.localPosition;
    _downs[event.pointer] = event.localPosition;
    if (_points.length >= 2) {
      _lastSpan = _span;
      _lastFocal = _focal;
      if (!_active) resolve(GestureDisposition.accepted);
    }
  }

  @override
  void handleEvent(PointerEvent event) {
    if (!_points.containsKey(event.pointer)) return;
    if (event is PointerMoveEvent) {
      _points[event.pointer] = event.localPosition;
      if (!_active && !_settled && _points.length == 1) {
        final down = _downs[event.pointer];
        if (down != null && (event.localPosition - down).distance > kTouchSlop) {
          if (panEnabled) {
            resolve(GestureDisposition.accepted);
            // The finger is already past the slop. Count that movement.
            _lastFocal = down;
          } else {
            resolve(GestureDisposition.rejected);
          }
        }
      }
      if (_active) _emit();
    } else if (event is PointerUpEvent || event is PointerCancelEvent) {
      _points.remove(event.pointer);
      _downs.remove(event.pointer);
      if (_active && _points.isNotEmpty) {
        _lastFocal = _focal;
        _lastSpan = _span;
      }
      stopTrackingPointer(event.pointer);
    }
  }

  @override
  void acceptGesture(int pointer) {
    _settled = true;
    if (_active || _points.isEmpty) return;
    _active = true;
    _lastFocal = _focal;
    _lastSpan = _span;
  }

  @override
  void rejectGesture(int pointer) {
    _settled = true;
    _points.remove(pointer);
    _downs.remove(pointer);
    stopTrackingPointer(pointer);
  }

  @override
  void didStopTrackingLastPointer(int pointer) {
    if (!_settled) resolve(GestureDisposition.rejected);
    _active = false;
    _settled = false;
    _points.clear();
    _downs.clear();
  }

  Offset get _focal {
    var sum = Offset.zero;
    for (final point in _points.values) {
      sum += point;
    }
    return sum / _points.length.toDouble();
  }

  double get _span {
    if (_points.length < 2) return 0;
    final points = _points.values.toList();
    return (points[0] - points[1]).distance;
  }

  void _emit() {
    final focal = _focal;
    var scale = 1.0;
    if (_points.length >= 2) {
      final span = _span;
      if (_lastSpan > 1 && span > 0) scale = span / _lastSpan;
      _lastSpan = span;
    }
    final delta = focal - _lastFocal;
    _lastFocal = focal;
    onUpdate?.call(ScaleUpdateDetails(
      focalPoint: focal,
      localFocalPoint: focal,
      scale: scale,
      horizontalScale: scale,
      verticalScale: scale,
      pointerCount: _points.length,
      focalPointDelta: delta,
    ));
  }

  @override
  String get debugDescription => 'chart-pinch';
}
