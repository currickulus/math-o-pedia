import 'dart:math' as math;

class Rational {
  final int num;
  final int den;
  const Rational(this.num, this.den);

  factory Rational.fromDouble(double v, {int maxDen = 1000}) {
    if (v.isNaN || v.isInfinite) return const Rational(0, 1);
    final sign = v < 0 ? -1 : 1;
    v = v.abs();
    int h1 = 1, h2 = 0, k1 = 0, k2 = 1;
    double b = v;
    for (int i = 0; i < 20; i++) {
      final a = b.floor();
      final nh1 = a * h1 + h2;
      final nk1 = a * k1 + k2;
      if (nk1 > maxDen) break;
      h2 = h1;
      h1 = nh1;
      k2 = k1;
      k1 = nk1;
      final residual = b - a;
      if (residual.abs() < 1e-12) break;
      b = 1.0 / residual;
    }
    return Rational(sign * h1, k1 == 0 ? 1 : k1);
  }

  @override
  String toString() => den == 1 ? num.toString() : '$num/$den';

  /// KaTeX for this value, such as `3` or `\frac{2}{5}`.
  String get tex {
    if (den == 1) return num.toString();
    final sign = num < 0 ? '-' : '';
    return '$sign\\frac{${num.abs()}}{$den}';
  }

  /// Plain text for this value, such as `3` or `-2/5`.
  String get slash {
    if (den == 1) return num.toString();
    return '$num/$den';
  }
}

/// A rational for [v]. Whole numbers stay whole. Other values use the
/// closest fraction whose denominator is at most [maxDen].
Rational rationalOf(double v, {int maxDen = 1000000}) {
  if (!v.isFinite || v.abs() < 1e-12) return const Rational(0, 1);
  if ((v - v.roundToDouble()).abs() < 1e-9) return Rational(v.round(), 1);
  return Rational.fromDouble(v, maxDen: maxDen);
}

/// KaTeX rational. Non-finite values render as undefined.
String rationalTex(double v, {int maxDen = 1000000}) {
  if (!v.isFinite) return r'\text{undefined}';
  return rationalOf(v, maxDen: maxDen).tex;
}

/// Plain-text rational, for labels that are not math.
String rationalPlain(double v, {int maxDen = 1000000}) {
  if (!v.isFinite) return 'undefined';
  return rationalOf(v, maxDen: maxDen).slash;
}

/// A dollar amount, kept to the cent.
String moneyTex(double v) {
  if (!v.isFinite) return r'\text{undefined}';
  return v.toStringAsFixed(2);
}
