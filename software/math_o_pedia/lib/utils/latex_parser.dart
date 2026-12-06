// lib/utils/latex_parser.dart

String latexToExpr(String latex) {
  var s = latex.trim();
  if (s.isEmpty) return s;

  // Strip math-field placeholder tokens
  s = s.replaceAll(RegExp(r'\\+boxed\s*\{[^}]*\}'), '');
  s = s.replaceAll(RegExp(r'\\+box\s*(\{\s*\})?'), '');
  s = s.replaceAll(RegExp(r'\\+placeholder\s*(\{\s*\})?'), '');
  s = s.replaceAll(RegExp(r'\\+text\{[^}]*\}'), '');
  s = s.replaceAllMapped(RegExp(r'\\+mathrm\{([^}]*)\}'), (m) => m[1]!);
  s = s.replaceAllMapped(RegExp(r'\\+operatorname\{([^}]*)\}'), (m) => m[1]!);

  s = s.trim();
  if (s.isEmpty) return s;

  // Strip leading function notation like "f(x) =" or "g(t) ="
  s = s.replaceFirst(RegExp(r'^[a-zA-Z]\s*\(\s*[a-zA-Z]\s*\)\s*='), '');

  s = s.replaceAll('−', '-');

  // Relations (handle both \ge and \geq forms)
  s = s
      .replaceAll(r'\geq', '>=')
      .replaceAll(r'\leq', '<=')
      .replaceAll(r'\ge', '>=')
      .replaceAll(r'\le', '<=')
      .replaceAll(r'\neq', '!=')
      .replaceAll(r'\gt', '>')
      .replaceAll(r'\lt', '<')
      .replaceAll('≥', '>=')
      .replaceAll('≤', '<=');

  s = s.replaceAllMapped(RegExp(r'\^\{([^}]*)\}'), (m) => '^(${m[1]})');
  s = s.replaceAllMapped(RegExp(r'\^(\d)'), (m) => '^(${m[1]})');

  // Balanced-brace replacements for \frac{...}{...} and \sqrt{...}
  s = _replaceFrac(s);
  s = _replaceSqrt(s);

  for (final fn in [
    'arcsin',
    'arccos',
    'arctan',
    'sinh',
    'cosh',
    'tanh',
    'sin',
    'cos',
    'tan',
    'csc',
    'sec',
    'cot',
    'log',
    'ln',
    'exp',
    'abs',
  ]) {
    s = s.replaceAll('\\$fn', fn);
  }

  s = s.replaceAll(r'\cdot', '*').replaceAll(r'\times', '*');
  s = s.replaceAll(r'\pi', 'pi');
  s = s.replaceAll(r'\sigma', 'sigma');
  s = s.replaceAll(r'\theta', 'theta');
  s = s.replaceAll(r'\left', '').replaceAll(r'\right', '');

  // Unwrap atom braces: {x} → x, {=} → =, {30} → 30
  final atom = RegExp(r'\{([a-zA-Z]+|[0-9.]+|[=+\-*/^])\}');
  while (atom.hasMatch(s)) {
    s = s.replaceAllMapped(atom, (m) => m[1]!);
  }
  s = s.replaceAllMapped(RegExp(r'\(\s*([=+\-*/^])\s*\)'), (m) => m[1]!);

  s = s.replaceAll('{', '(').replaceAll('}', ')');
// Normalize leading-dot decimals (.09 -> 0.09) so GrammarParser accepts them
  s = s.replaceAllMapped(RegExp(r'(?<!\d)\.(\d)'), (m) => '0.${m[1]}');
  // Implicit multiplication — safe for multi-letter functions (sin, sqrt, etc.)
  s = s.replaceAllMapped(
      RegExp(r'(\))\s*([a-zA-Z0-9(])'), (m) => '${m[1]}*${m[2]}');
  s = s.replaceAllMapped(
      RegExp(r'(\d)\s*([a-zA-Z(])'), (m) => '${m[1]}*${m[2]}');
  s = s.replaceAllMapped(
      RegExp(r'\b([a-zA-Z])\s*(\()'), (m) => '${m[1]}*${m[2]}');

  s = s
      .replaceAll('**', '*')
      .replaceAll('+*', '+')
      .replaceAll('-*', '-')
      .replaceAll('/*', '/');
  s = s.replaceAll('()', '0');
  return s.trim();
}

/// Extracts balanced `{...}` content starting at `openBraceIdx`.
/// Returns `(content, indexAfterClosingBrace)` or `null` if unbalanced.
(String, int)? _readBracedGroup(String s, int openBraceIdx) {
  if (openBraceIdx >= s.length || s[openBraceIdx] != '{') return null;
  int depth = 0;
  for (int i = openBraceIdx; i < s.length; i++) {
    if (s[i] == '{') {
      depth++;
    } else if (s[i] == '}') {
      depth--;
      if (depth == 0) {
        return (s.substring(openBraceIdx + 1, i), i + 1);
      }
    }
  }
  return null;
}

String _replaceFrac(String input) {
  var s = input;
  while (true) {
    final idx = s.indexOf(r'\frac');
    if (idx == -1) break;
    int pos = idx + 5;
    while (pos < s.length && s[pos] == ' ') {
      pos++;
    }
    final numGroup = _readBracedGroup(s, pos);
    if (numGroup == null) break;
    pos = numGroup.$2;
    while (pos < s.length && s[pos] == ' ') {
      pos++;
    }
    final denGroup = _readBracedGroup(s, pos);
    if (denGroup == null) break;

    final replacement = '((${numGroup.$1})/(${denGroup.$1}))';
    s = s.substring(0, idx) + replacement + s.substring(denGroup.$2);
  }
  return s;
}

String _replaceSqrt(String input) {
  var s = input;
  while (true) {
    final idx = s.indexOf(r'\sqrt');
    if (idx == -1) break;
    int pos = idx + 5;
    while (pos < s.length && s[pos] == ' ') {
      pos++;
    }

    String? rootIndex;
    if (pos < s.length && s[pos] == '[') {
      final closeBracket = s.indexOf(']', pos + 1);
      if (closeBracket == -1) break;
      rootIndex = s.substring(pos + 1, closeBracket).trim();
      pos = closeBracket + 1;
      while (pos < s.length && s[pos] == ' ') {
        pos++;
      }
    }

    final bodyGroup = _readBracedGroup(s, pos);
    if (bodyGroup == null) break;

    final replacement = (rootIndex != null && rootIndex.isNotEmpty)
        ? '((${bodyGroup.$1})^(1/($rootIndex)))'
        : 'sqrt(${bodyGroup.$1})';
    s = s.substring(0, idx) + replacement + s.substring(bodyGroup.$2);
  }
  return s;
}

String latexToSolver(String latex) => latexToExpr(latex);
