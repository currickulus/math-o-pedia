import 'package:flutter/material.dart';
import 'package:math_keyboard_plus/math_keyboard_plus.dart';
import 'package:math_expressions/math_expressions.dart';
import 'dart:math' as math;
import '../utils/latex_parser.dart';
import '../utils/rational.dart';
import '../widgets/global_calculus_keyboard.dart';

class UnitCircleScreen extends StatefulWidget {
  const UnitCircleScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<UnitCircleScreen> createState() => _UnitCircleScreenState();
}

class _UnitCircleScreenState extends State<UnitCircleScreen> {
  final MathFieldEditingController _math = CalculusMathController();
  double _angle = 0;

  void _applyInput() {
    final raw = _math.currentEditingValue().trim();
    if (raw.isEmpty) return;

    final solver = latexToSolver(raw.replaceAll('°', ''));
    try {
      final expr = GrammarParser().parse(solver);
      final cm = ContextModel()..bindVariableName('pi', Number(math.pi));
      final val = expr.evaluate(EvaluationType.REAL, cm);
      if (val is num && val.isFinite) {
        setState(() {
          _angle = (raw.contains('pi') || raw.contains('rad'))
              ? val.toDouble()
              : val.toDouble() * math.pi / 180;
        });
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final deg = _angle * 180 / math.pi;
    final s = math.sin(_angle);
    final c = math.cos(_angle);
    final t = math.tan(_angle);
    final pos = _positiveAngle(_angle);
    final neg = pos == 0 ? 0.0 : -pos;
    final coterminalNegative = pos - math.pi * 2;
    final coterminalPositive = pos + math.pi * 2;
    final body = Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: Row(
            children: [
              Expanded(
                child: CalculusMathField(
                  controller: _math,
                  label: 'Angle (e.g. 5π/6 or 150)',
                  onSubmitted: _applyInput,
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(onPressed: _applyInput, child: const Text('Set')),
            ],
          ),
        ),
        Expanded(
            child: CustomPaint(
                painter: _UnitCirclePainter(_angle),
                child: const SizedBox.expand())),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              Text(
                  'θ = ${rationalPlain(deg)}°  (${rationalPlain(_angle)} rad)'),
              Text('negative = ${_deg(neg)} (dashed radius)'),
              Text(
                  'coterminal = ${_deg(coterminalNegative)}, ${_deg(coterminalPositive)} (dashed arc)'),
              Text('sin = ${rationalPlain(s)}   cos = ${rationalPlain(c)}'),
              Text('tan = ${t.isFinite ? rationalPlain(t) : "undefined"}'),
              Slider(
                  value: _angle.clamp(0.0, 2 * math.pi),
                  min: 0,
                  max: 2 * math.pi,
                  onChanged: (v) => setState(() => _angle = v)),
            ],
          ),
        ),
      ],
    );
    if (widget.embedded) return body;
    return Scaffold(
      appBar: AppBar(title: const Text('Unit Circle')),
      body: body,
    );
  }

  String _deg(double radians) {
    final degrees = radians * 180 / math.pi;
    final nearest = degrees.roundToDouble();
    final shown = (degrees - nearest).abs() < 1e-6 ? nearest : degrees;
    return '${rationalPlain(shown)}°';
  }

  @override
  void dispose() {
    _math.dispose();
    super.dispose();
  }
}

/// Angle in `[0, 2π)` with the same terminal side as [angle].
double _positiveAngle(double angle) {
  final tau = math.pi * 2;
  var x = angle % tau;
  if (x < 0) x += tau;
  if (x.abs() < 1e-10 || (tau - x).abs() < 1e-10) return 0;
  return x;
}

class _UnitCirclePainter extends CustomPainter {
  final double angle;
  _UnitCirclePainter(this.angle);
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final r = math.min(size.width, size.height) * 0.4;
    final axis = Paint()
      ..color = const Color(0xFFC8C8C8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas.drawLine(Offset(center.dx - r - 16, center.dy),
        Offset(center.dx + r + 16, center.dy), axis);
    canvas.drawLine(Offset(center.dx, center.dy - r - 16),
        Offset(center.dx, center.dy + r + 16), axis);
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..color = Colors.black
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    final pos = _positiveAngle(angle);
    final neg = pos == 0 ? 0.0 : -pos;
    final blue = Paint()
      ..color = const Color(0xFF0064FF)
      ..strokeWidth = 2;
    // Negative angle: same amount of turn, clockwise, so a different ray.
    final nPoint = Offset(
      center.dx + r * math.cos(neg),
      center.dy - r * math.sin(neg),
    );
    _dash(canvas, center, nPoint, blue);
    final px = center.dx + r * math.cos(angle);
    final py = center.dy - r * math.sin(angle);
    final point = Offset(px, py);
    canvas.drawLine(center, point, blue);
    if (pos > 0.02) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: r * 0.2),
        0,
        -pos,
        false,
        Paint()
          ..color = const Color(0xFF0064FF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
    // Coterminal angle the other way: one full turn minus the positive angle.
    _dashArc(
      canvas,
      center,
      r * 0.34,
      pos == 0 ? -math.pi * 2 : pos - math.pi * 2,
      blue,
    );
    if ((nPoint - point).distance > 8) {
      canvas.drawCircle(nPoint, 4, Paint()..color = const Color(0xFF0064FF));
    }
    final dash = Paint()
      ..color = const Color(0xFF969696)
      ..strokeWidth = 1;
    _dash(canvas, point, Offset(px, center.dy), dash);
    _dash(canvas, point, Offset(center.dx, py), dash);
    // Tangent is perpendicular to the radius, same construction as the
    // website circle: half-length is 60 px on a radius of 150.
    final half = r * 60 / 150;
    final tx = math.sin(angle);
    final ty = math.cos(angle);
    final endA = Offset(px + half * tx, py + half * ty);
    final endB = Offset(px - half * tx, py - half * ty);
    canvas.drawLine(
      endA,
      endB,
      Paint()
        ..color = const Color(0xFF00C800)
        ..strokeWidth = 2,
    );
    final tip = Paint()..color = const Color(0xFF00C800);
    canvas.drawCircle(endA, 3, tip);
    canvas.drawCircle(endB, 3, tip);
    canvas.drawCircle(point, 5, Paint()..color = Colors.red);
  }

  void _dash(Canvas canvas, Offset a, Offset b, Paint paint) {
    const dash = 5.0;
    const gap = 5.0;
    final delta = b - a;
    final len = delta.distance;
    if (len < 1) return;
    final step = Offset(delta.dx / len, delta.dy / len);
    var t = 0.0;
    while (t < len) {
      final end = math.min(t + dash, len);
      canvas.drawLine(a + step * t, a + step * end, paint);
      t = end + gap;
    }
  }

  /// Dashed arc from the positive x-axis. Positive [sweep] is counterclockwise.
  void _dashArc(
      Canvas canvas, Offset center, double radius, double sweep, Paint paint) {
    if (radius < 1 || sweep.abs() < 0.01) return;
    const dash = 5.0;
    const gap = 5.0;
    final len = radius * sweep.abs();
    final dir = sweep > 0 ? 1.0 : -1.0;
    var traveled = 0.0;
    var drawing = true;
    var a = 0.0;
    while (traveled < len) {
      final seg = math.min(drawing ? dash : gap, len - traveled);
      final a2 = a + dir * seg / radius;
      if (drawing) {
        canvas.drawLine(
          Offset(center.dx + radius * math.cos(a),
              center.dy - radius * math.sin(a)),
          Offset(center.dx + radius * math.cos(a2),
              center.dy - radius * math.sin(a2)),
          paint,
        );
      }
      a = a2;
      traveled += seg;
      drawing = !drawing;
    }
  }

  @override
  bool shouldRepaint(covariant _UnitCirclePainter old) => old.angle != angle;
}
