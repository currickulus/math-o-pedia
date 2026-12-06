export 'package:math_keyboard_plus/math_keyboard_plus.dart';

import 'package:math_keyboard_plus/math_keyboard_plus.dart';

import '../widgets/global_calculus_keyboard.dart';
import 'latex_parser.dart';

/// A math field whose starting value is [plain], shown as a fraction when it
/// is a simple `a/b`.
MathFieldEditingController seedMath(String plain) {
  final controller = CalculusMathController();
  final tex = _fractionTex(plain.trim());
  if (tex.isNotEmpty) controller.addLeaf(tex);
  return controller;
}

/// The expression as typed, including TeX from the math keyboard.
String mathFieldRaw(MathFieldEditingController controller) {
  return controller.currentEditingValue(placeholderWhenEmpty: false).trim();
}

/// A solver-friendly reading of a number field.
///
/// `\frac{11}{7}` comes back as `11/7`. Text that was typed as `11/7`,
/// `5pi/4`, or `8log_7(x)` is left unchanged.
String mathFieldSolver(MathFieldEditingController controller) {
  final raw = mathFieldRaw(controller);
  if (raw.isEmpty || !raw.contains('\\')) return raw;
  var solved = latexToSolver(raw).replaceAll(' ', '');
  final frac = RegExp(
    r'^([-+]?)\(\(([-+]?\d*\.?\d+)\)/\(([-+]?\d*\.?\d+)\)\)$',
  ).firstMatch(solved);
  if (frac != null) {
    return '${frac[1]}${frac[2]}/${frac[3]}';
  }
  return solved;
}

extension MathFieldReading on MathFieldEditingController {
  /// Solver reading of this field. A typed `\frac{11}{7}` is `11/7`.
  String get text => mathFieldSolver(this);
}

String _fractionTex(String plain) {
  final match = RegExp(r'^(-?)(\d+(?:\.\d+)?)/(\d+(?:\.\d+)?)$').firstMatch(
    plain,
  );
  if (match == null) return plain;
  return '${match[1]}\\frac{${match[2]}}{${match[3]}}';
}
