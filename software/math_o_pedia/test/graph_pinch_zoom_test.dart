import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:math_o_pedia/widgets/graph_pinch_zoom.dart';

const _size = Size(400, 300);
const _insets = EdgeInsets.fromLTRB(44, 30, 44, 30);
const _base = GraphWindow(minX: -10, maxX: 10, minY: -10, maxY: 10);
const _center = Offset(200, 150);

GraphWindow _zoom({
  GraphWindow start = _base,
  GraphWindow base = _base,
  double scale = 2,
  Offset startFocal = _center,
  Offset focal = _center,
  bool clampToBase = true,
  double? minYSpan,
  double? maxYSpan,
}) {
  return applyChartZoom(
    start: start,
    base: base,
    scale: scale,
    startFocal: startFocal,
    focal: focal,
    size: _size,
    insets: _insets,
    clampToBase: clampToBase,
    minYSpan: minYSpan,
    maxYSpan: maxYSpan,
  );
}

void main() {
  test('zoom in around the center keeps the center', () {
    final next = _zoom();
    expect(next.minX, closeTo(-5, 1e-9));
    expect(next.maxX, closeTo(5, 1e-9));
    expect(next.minY, closeTo(-5, 1e-9));
    expect(next.maxY, closeTo(5, 1e-9));
  });

  test('zoom in at the left edge holds that edge', () {
    final next = _zoom(
      startFocal: const Offset(44, 150),
      focal: const Offset(44, 150),
    );
    expect(next.minX, closeTo(-10, 1e-9));
    expect(next.maxX, closeTo(0, 1e-9));
    expect(next.minY, closeTo(-5, 1e-9));
    expect(next.maxY, closeTo(5, 1e-9));
  });

  test('zoom out stops at the base window', () {
    final atBase = _zoom(scale: 0.5);
    expect(atBase.minX, _base.minX);
    expect(atBase.maxX, _base.maxX);
    expect(atBase.minY, _base.minY);
    expect(atBase.maxY, _base.maxY);

    const zoomed = GraphWindow(minX: -5, maxX: 5, minY: -5, maxY: 5);
    final back = _zoom(start: zoomed, scale: 0.25);
    expect(back.minX, closeTo(-10, 1e-9));
    expect(back.maxX, closeTo(10, 1e-9));
    expect(back.minY, closeTo(-10, 1e-9));
    expect(back.maxY, closeTo(10, 1e-9));
  });

  test('zoom in stops at the maximum magnification', () {
    final next = _zoom(scale: 1000);
    expect(next.ySpan, closeTo(_base.ySpan / 32, 1e-9));
    expect(next.xSpan, closeTo(_base.xSpan / 32, 1e-9));
  });

  test('pan stops at the edge of the base window', () {
    const zoomed = GraphWindow(minX: -5, maxX: 5, minY: -5, maxY: 5);
    final next = _zoom(
      start: zoomed,
      scale: 1,
      focal: const Offset(500, 150),
    );
    expect(next.minX, closeTo(-10, 1e-6));
    expect(next.xSpan, closeTo(10, 1e-6));
    expect(next.minX, greaterThanOrEqualTo(_base.minX - 1e-9));
  });

  test('unclamped zoom keeps the aspect and the span limits', () {
    final wide = _zoom(
      scale: 0.5,
      clampToBase: false,
      minYSpan: 0.2,
      maxYSpan: 2e6,
    );
    expect(wide.ySpan, closeTo(40, 1e-9));
    expect(wide.xSpan, closeTo(40, 1e-9));

    final tiny = _zoom(
      scale: 1000,
      clampToBase: false,
      minYSpan: 0.2,
      maxYSpan: 2e6,
    );
    expect(tiny.ySpan, closeTo(0.2, 1e-9));
  });

  test('grid step stays near a fifth of the span', () {
    expect(graphGridStep(10), 2);
    expect(graphGridStep(50), 10);
    expect(graphGridStep(25), 5);
    expect(graphGridStep(0), 1);
    expect(graphGridStep(double.nan), 1);
    expect(graphGridStep(double.infinity), 1);
  });

  testWidgets('two fingers zoom, one finger does not until zoomed', (tester) async {
    await tester.pumpWidget(_chartHost(-10, 10));
    expect(_window(tester), '-10.0000,10.0000,-10.0000,10.0000');

    final center = tester.getCenter(find.byType(GraphPinchZoom));
    final drag = await tester.startGesture(center);
    await drag.moveBy(const Offset(70, 0));
    await tester.pump();
    await drag.up();
    await tester.pump();
    expect(_window(tester), '-10.0000,10.0000,-10.0000,10.0000');

    final first = await tester.startGesture(center.translate(-20, 0));
    final second = await tester.startGesture(center.translate(20, 0));
    await first.moveTo(center.translate(-80, 0));
    await second.moveTo(center.translate(80, 0));
    await tester.pump();
    await first.up();
    await second.up();
    await tester.pump();

    final zoomed = _parts(tester);
    expect(zoomed[1] - zoomed[0], lessThan(14));
    expect(zoomed[3] - zoomed[2], lessThan(14));

    final beforePan = _parts(tester);
    final pan = await tester.startGesture(center);
    await pan.moveBy(const Offset(80, 0));
    await tester.pump();
    await pan.up();
    await tester.pump();
    final afterPan = _parts(tester);
    expect((afterPan[0] - beforePan[0]).abs(), greaterThan(0.2));

    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(center);
    await tester.pump();
    expect(_window(tester), '-10.0000,10.0000,-10.0000,10.0000');
    await tester.pump(const Duration(milliseconds: 400));
  });

  testWidgets('one finger still scrolls a list around an unzoomed chart', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: ListView(
        children: [
          const SizedBox(height: 40, child: Text('above')),
          SizedBox(height: 280, child: _zoomChild()),
          const SizedBox(height: 900, child: Text('below')),
        ],
      ),
    ));
    final before = tester.getTopLeft(find.text('below')).dy;
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(GraphPinchZoom)),
    );
    await gesture.moveBy(const Offset(0, -30));
    await gesture.moveBy(const Offset(0, -120));
    await tester.pump();
    expect(tester.getTopLeft(find.text('below')).dy, lessThan(before - 40));
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 400));
  });

  testWidgets('a new base window clears the zoom', (tester) async {
    await tester.pumpWidget(_chartHost(-10, 10));
    final center = tester.getCenter(find.byType(GraphPinchZoom));
    final first = await tester.startGesture(center.translate(-20, 0));
    final second = await tester.startGesture(center.translate(20, 0));
    await first.moveTo(center.translate(-80, 0));
    await second.moveTo(center.translate(80, 0));
    await tester.pump();
    await first.up();
    await second.up();
    await tester.pump(const Duration(milliseconds: 400));
    expect(_parts(tester)[1] - _parts(tester)[0], lessThan(14));

    await tester.pumpWidget(_chartHost(-20, 20));
    await tester.pump();
    expect(_window(tester), '-20.0000,20.0000,-10.0000,10.0000');
    await tester.pump(const Duration(milliseconds: 400));
  });
}

Widget _chartHost(double minX, double maxX) {
  return MaterialApp(
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: 400,
          height: 300,
          child: GraphPinchZoom(
            minX: minX,
            maxX: maxX,
            minY: -10,
            maxY: 10,
            builder: _label,
          ),
        ),
      ),
    ),
  );
}

Widget _zoomChild() {
  return const GraphPinchZoom(
    minX: -10,
    maxX: 10,
    minY: -10,
    maxY: 10,
    builder: _label,
  );
}

Widget _label(GraphWindow view) {
  return Text(
    '${view.minX.toStringAsFixed(4)},${view.maxX.toStringAsFixed(4)},'
    '${view.minY.toStringAsFixed(4)},${view.maxY.toStringAsFixed(4)}',
    key: const Key('window'),
  );
}

String _window(WidgetTester tester) {
  return tester.widget<Text>(find.byKey(const Key('window'))).data!;
}

List<double> _parts(WidgetTester tester) {
  return _window(tester).split(',').map(double.parse).toList();
}
