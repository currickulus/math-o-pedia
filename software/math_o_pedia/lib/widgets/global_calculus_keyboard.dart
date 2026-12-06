import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_math_fork/flutter_math.dart' as fmath;
import 'package:math_keyboard_plus/math_keyboard_plus.dart';
// TeXArg is part of addFunction's signature but is not in the package export.
// ignore: implementation_imports
import 'package:math_keyboard_plus/src/foundation/node.dart';

/// Global notifier tracking whichever CalculusMathField currently has focus.
class CalculusKeyboardController {
  static final ValueNotifier<MathFieldEditingController?> activeField =
      ValueNotifier<MathFieldEditingController?>(null);

  static VoidCallback? onSubmitCallback;

  static void attach(
    MathFieldEditingController controller, {
    VoidCallback? onSubmit,
  }) {
    onSubmitCallback = onSubmit;
    _setActive(controller);
  }

  static void detach(MathFieldEditingController controller) {
    if (!identical(activeField.value, controller)) return;
    onSubmitCallback = null;
    // dispose() runs inside finalizeTree. Notifying the host there throws,
    // and the keyboard stays up bound to a field that is already gone.
    _setActive(null, onlyIf: controller);
  }

  static void hide() {
    onSubmitCallback = null;
    _setActive(null);
    FocusManager.instance.primaryFocus?.unfocus();
  }

  static void _setActive(
    MathFieldEditingController? next, {
    MathFieldEditingController? onlyIf,
  }) {
    void apply() {
      if (onlyIf != null && !identical(activeField.value, onlyIf)) return;
      if (identical(activeField.value, next)) return;
      activeField.value = next;
    }

    final phase = SchedulerBinding.instance.schedulerPhase;
    final treeLocked = phase == SchedulerPhase.persistentCallbacks ||
        phase == SchedulerPhase.midFrameMicrotasks;
    if (treeLocked) {
      SchedulerBinding.instance.addPostFrameCallback((_) => apply());
    } else {
      apply();
    }
  }
}

/// Math field controller that can put a power on a function name.
///
/// `\tan(` followed by `^` would otherwise build `\tan(^{}`, which TeX rejects.
/// The power is moved onto the name and the parenthesis stays for the argument,
/// so tan then a power reads `\tan^{}(`.
class CalculusMathController extends MathFieldEditingController {
  @override
  void addFunction(String tex, List<TeXArg> args) {
    final restoreParen = tex.startsWith('^') && _liftFunctionCall();
    super.addFunction(tex, args);
    if (!restoreParen) return;
    _openParenAfterPower(tex.endsWith('2'));
    notifyListeners();
  }

  /// Pulls `\name(` off the cursor so a following power attaches to `\name`.
  /// A call that already has a superscript, such as `\sin^{-1}(`, is wrapped
  /// instead. A second superscript on that name is invalid.
  bool _liftFunctionCall() {
    final node = currentNode;
    final pos = node.courserPosition;
    if (pos <= 0 || pos >= node.children.length) return false;
    if (node.children[pos] is! Cursor) return false;
    final prev = node.children[pos - 1];
    if (prev is! TeXLeaf) return false;
    final match = RegExp(r'^(\\[A-Za-z]+)(\^\{[^{}]*\})?(?:\(| )?$').firstMatch(
      prev.expression,
    );
    if (match == null) return false;
    final hadParen = prev.expression.endsWith('(');
    node.children.removeAt(pos - 1);
    node.courserPosition = pos - 1;
    final name = match.group(1)!;
    final sup = match.group(2);
    if (sup == null) {
      node.addTeX(TeXLeaf(name));
      return hadParen;
    }
    node.addTeX(const TeXLeaf('('));
    node.addTeX(TeXLeaf('$name$sup'));
    node.addTeX(const TeXLeaf(')'));
    return false;
  }

  void _openParenAfterPower(bool squared) {
    if (squared) {
      currentNode.addTeX(const TeXLeaf('('));
      return;
    }
    final pow = currentNode.parent;
    if (pow == null) return;
    final home = pow.parent;
    final index = home.children.indexOf(pow);
    if (index < 0) return;
    home.children.insert(index + 1, const TeXLeaf('('));
  }
}

/// Drop-in math input widget for ANY screen in the app.
/// Renders live LaTeX via MathField while routing input to the global keyboard.
class CalculusMathField extends StatefulWidget {
  final MathFieldEditingController controller;
  final String label;
  final String? hint;
  final String? helper;
  final VoidCallback? onSubmitted;
  final bool autofocus;

  const CalculusMathField({
    super.key,
    required this.controller,
    this.label = 'Math input',
    this.hint,
    this.helper,
    this.onSubmitted,
    this.autofocus = false,
  });

  @override
  State<CalculusMathField> createState() => _CalculusMathFieldState();
}

class _CalculusMathFieldState extends State<CalculusMathField> {
  late final FocusNode _focusNode;
  String _word = '';

  static const _names = <String, String>{
    'arcsin': r'\sin^{-1} ',
    'arccos': r'\cos^{-1} ',
    'arctan': r'\tan^{-1} ',
    'theta': r'\theta ',
    'sqrt': r'\sqrt ',
    'sinh': r'\sinh ',
    'cosh': r'\cosh ',
    'tanh': r'\tanh ',
    'sin': r'\sin ',
    'cos': r'\cos ',
    'tan': r'\tan ',
    'csc': r'\csc ',
    'sec': r'\sec ',
    'cot': r'\cot ',
    'ln': r'\ln ',
    'log': r'\log ',
    'pi': r'\pi ',
  };

  @override
  void initState() {
    super.initState();
    _focusNode = FocusNode();
    _focusNode.addListener(_handleFocusChange);
    if (widget.autofocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _focusNode.requestFocus();
          CalculusKeyboardController.attach(
            widget.controller,
            onSubmit: widget.onSubmitted,
          );
        }
      });
    }
  }

  void _handleFocusChange() {
    if (_focusNode.hasFocus) {
      CalculusKeyboardController.attach(
        widget.controller,
        onSubmit: widget.onSubmitted,
      );
    } else {
      _flushWord();
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    CalculusKeyboardController.detach(widget.controller);
    _focusNode.removeListener(_handleFocusChange);
    _focusNode.dispose();
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.backspace) {
      if (_word.isNotEmpty) _word = _word.substring(0, _word.length - 1);
      widget.controller.goBack(deleteMode: true);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.arrowDown) {
      _flushWord();
      widget.controller.goNext();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowUp) {
      _word = '';
      widget.controller.goBack();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      _flushWord();
      widget.onSubmitted?.call();
      return KeyEventResult.handled;
    }
    final ch = event.character;
    if (ch == null || ch.isEmpty) return KeyEventResult.ignored;
    _type(ch);
    return KeyEventResult.handled;
  }

  void _type(String raw) {
    final ch = raw.toLowerCase();
    _exitExponent(ch);
    if (RegExp(r'^[a-z]$').hasMatch(ch)) {
      if (_word.isEmpty && _tryUpgrade(ch)) return;
      _word += ch;
      widget.controller.addLeaf(ch);
      final exact = _names[_word];
      if (exact != null) {
        _commit(_word, exact);
      } else if (!_names.keys.any((name) => name.startsWith(_word))) {
        _word = '';
      }
      return;
    }
    _flushWord();
    if (ch == '^') {
      widget.controller.addFunction('^', const [TeXArg.braces]);
      return;
    }
    if (ch == '*') {
      widget.controller.addLeaf(r'\cdot');
      return;
    }
    if (ch == ' ') return;
    widget.controller.addLeaf(ch);
  }

  /// A finished name such as cos grows into cosh when the next letter fits.
  bool _tryUpgrade(String ch) {
    final node = widget.controller.currentNode;
    final pos = node.courserPosition;
    if (pos <= 0) return false;
    final prev = node.children[pos - 1];
    if (prev is! TeXLeaf) return false;
    String? name;
    for (final entry in _names.entries) {
      if (entry.value == prev.expression) {
        name = entry.key;
        break;
      }
    }
    if (name == null) return false;
    final longer = _names[name + ch];
    if (longer == null) return false;
    widget.controller.goBack(deleteMode: true);
    widget.controller.addLeaf(longer);
    return true;
  }

  void _flushWord() {
    if (_word.isEmpty) return;
    final exact = _names[_word];
    if (exact != null) {
      _commit(_word, exact);
    } else {
      _word = '';
    }
  }

  void _commit(String word, String tex) {
    final node = widget.controller.currentNode;
    final pos = node.courserPosition;
    if (pos < word.length) {
      _word = '';
      return;
    }
    for (var i = 0; i < word.length; i++) {
      final child = node.children[pos - word.length + i];
      if (child is! TeXLeaf || child.expression != word[i]) {
        _word = '';
        return;
      }
    }
    for (var i = 0; i < word.length; i++) {
      widget.controller.goBack(deleteMode: true);
    }
    widget.controller.addLeaf(tex);
    _word = '';
  }

  void _exitExponent(String ch) {
    if (RegExp(r'^[0-9.\-]$').hasMatch(ch)) return;
    final parent = widget.controller.currentNode.parent;
    if (parent is! TeXFunction || parent.expression != '^') return;
    widget.controller.goNext();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        _focusNode.requestFocus();
        CalculusKeyboardController.attach(
          widget.controller,
          onSubmit: widget.onSubmitted,
        );
      },
      child: Focus(
        focusNode: _focusNode,
        onKeyEvent: _onKey,
        child: ListenableBuilder(
          listenable: widget.controller,
          builder: (context, _) {
            final tex = widget.controller.root.buildTeXString(
              cursorColor: Theme.of(context).colorScheme.secondary,
            );
            return InputDecorator(
              isFocused: _focusNode.hasFocus,
              isEmpty: widget.controller.isEmpty,
              decoration: InputDecoration(
                labelText: widget.label,
                hintText: widget.hint,
                helperText: widget.helper,
                helperMaxLines: 2,
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: fmath.Math.tex(
                  tex,
                  options: fmath.MathOptions(
                    fontSize: 18,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Wrap MaterialApp's `builder` with this widget so the keyboard appears
/// automatically on EVERY screen whenever a CalculusMathField is tapped.
class GlobalCalculusKeyboardHost extends StatefulWidget {
  final Widget child;
  const GlobalCalculusKeyboardHost({super.key, required this.child});

  @override
  State<GlobalCalculusKeyboardHost> createState() =>
      _GlobalCalculusKeyboardHostState();
}

class _GlobalCalculusKeyboardHostState extends State<GlobalCalculusKeyboardHost>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _insert(MathFieldEditingController ctrl, _CalcKey key) {
    final parent = ctrl.currentNode.parent;
    final staysInPower =
        key.tex == '-' || RegExp(r'^[0-9.]$').hasMatch(key.tex);
    if (parent is TeXFunction && parent.expression == '^' && !staysInPower) {
      ctrl.goNext();
    }
    final args = key.args;
    if (args != null) {
      ctrl.addFunction(key.tex, args);
    } else {
      ctrl.addLeaf(key.tex);
    }
  }

  MathFieldEditingController? get _target =>
      CalculusKeyboardController.activeField.value;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<MathFieldEditingController?>(
      valueListenable: CalculusKeyboardController.activeField,
      builder: (context, activeCtrl, _) {
        return Column(
          children: [
            Expanded(child: widget.child),
            if (activeCtrl != null)
              SizedBox(
                height: 300,
                child: Material(
                  elevation: 16,
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  child: SafeArea(
                    top: false,
                    child: Focus(
                      canRequestFocus: false,
                      descendantsAreFocusable: false,
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: TabBar(
                                  controller: _tabController,
                                  isScrollable: true,
                                  tabAlignment: TabAlignment.start,
                                  labelPadding: const EdgeInsets.symmetric(
                                      horizontal: 10),
                                  tabs: const [
                                    Tab(text: 'Vars & Rel'),
                                    Tab(text: 'Calculus'),
                                    Tab(text: 'Trig & Alg'),
                                    Tab(text: 'Greek'),
                                  ],
                                ),
                              ),
                              IconButton(
                                icon: const Icon(
                                  Icons.arrow_back,
                                  size: 20,
                                  semanticLabel: 'Previous',
                                ),
                                onPressed: () => _target?.goBack(),
                              ),
                              IconButton(
                                icon: const Icon(
                                  Icons.arrow_forward,
                                  size: 20,
                                  semanticLabel: 'Next',
                                ),
                                onPressed: () => _target?.goNext(),
                              ),
                              IconButton(
                                icon: const Icon(
                                  Icons.backspace_outlined,
                                  size: 20,
                                  semanticLabel: 'Backspace',
                                ),
                                onPressed: () =>
                                    _target?.goBack(deleteMode: true),
                              ),
                              IconButton(
                                icon: const Icon(
                                  Icons.clear_all,
                                  size: 20,
                                  semanticLabel: 'Clear',
                                ),
                                onPressed: () => _target?.clear(),
                              ),
                              const IconButton(
                                icon: Icon(
                                  Icons.keyboard_hide,
                                  size: 22,
                                  semanticLabel: 'Hide Keyboard',
                                ),
                                onPressed: CalculusKeyboardController.hide,
                              ),
                            ],
                          ),
                          const Divider(height: 1),
                          Expanded(
                            child: TabBarView(
                              controller: _tabController,
                              children: [
                                _buildVarsAndNumbersTab(),
                                _buildGridTab(_calculusKeys, cols: 5),
                                _buildGridTab(_trigAlgKeys, cols: 5),
                                _buildGridTab(_greekKeys, cols: 6),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildVarsAndNumbersTab() {
    const leftKeys = <_CalcKey>[
      _CalcKey('x', 'x'),
      _CalcKey('y', 'y'),
      _CalcKey('t', 't'),
      _CalcKey('h', 'h'),
      _CalcKey('f(x)', 'f(x)'),
      _CalcKey('g(x)', 'g(x)'),
      _CalcKey('≥', r'\ge'),
      _CalcKey('≤', r'\le'),
      _CalcKey('=', '='),
      _CalcKey('<', '<'),
      _CalcKey('>', '>'),
      _CalcKey('≠', r'\neq'),
      _CalcKey('σ', r'\sigma'),
      _CalcKey('π', r'\pi'),
      _CalcKey('θ', r'\theta'),
      _CalcKey('∞', r'\infty'),
      _CalcKey('a/b', r'\frac', [TeXArg.braces, TeXArg.braces]),
      _CalcKey('xⁿ', '^', [TeXArg.braces]),
      _CalcKey('√', r'\sqrt', [TeXArg.braces]),
      _CalcKey('|x|', '|'),
    ];

    const numPadKeys = <_CalcKey>[
      _CalcKey('7', '7'),
      _CalcKey('8', '8'),
      _CalcKey('9', '9'),
      _CalcKey('÷', '/'),
      _CalcKey('4', '4'),
      _CalcKey('5', '5'),
      _CalcKey('6', '6'),
      _CalcKey('×', r'\cdot'),
      _CalcKey('1', '1'),
      _CalcKey('2', '2'),
      _CalcKey('3', '3'),
      _CalcKey('−', '-'),
      _CalcKey('0', '0'),
      _CalcKey('.', '.'),
      _CalcKey('(', '('),
      _CalcKey('+', '+'),
      _CalcKey(')', ')'),
      _CalcKey('[', '['),
      _CalcKey(']', ']'),
      _CalcKey('⏎', 'ENTER'),
    ];

    return Row(
      children: [
        Expanded(
          flex: 5,
          child: _buildGridTab(leftKeys, cols: 4),
        ),
        const VerticalDivider(width: 1),
        Expanded(
          flex: 4,
          child: _buildGridTab(numPadKeys, cols: 4),
        ),
      ],
    );
  }

  Widget _buildGridTab(
    List<_CalcKey> keys, {
    required int cols,
  }) {
    return GridView.builder(
      padding: const EdgeInsets.all(4),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: cols,
        mainAxisExtent: 40,
        crossAxisSpacing: 4,
        mainAxisSpacing: 4,
      ),
      itemCount: keys.length,
      itemBuilder: (context, i) {
        final k = keys[i];
        final isEnter = k.tex == 'ENTER';
        return Material(
          color: isEnter
              ? Theme.of(context).colorScheme.primary
              : Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(6),
          child: InkWell(
            borderRadius: BorderRadius.circular(6),
            onTap: () {
              final current = CalculusKeyboardController.activeField.value;
              if (current == null) return;
              if (isEnter) {
                CalculusKeyboardController.onSubmitCallback?.call();
                CalculusKeyboardController.hide();
              } else {
                _insert(current, k);
              }
            },
            child: Center(
              child: Text(
                k.label,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: isEnter
                      ? Theme.of(context).colorScheme.onPrimary
                      : Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _CalcKey {
  final String label;
  final String tex;
  final List<TeXArg>? args;
  const _CalcKey(this.label, this.tex, [this.args]);
}

const List<_CalcKey> _calculusKeys = [
  _CalcKey('d/dx', r'\frac{d}{dx}'),
  _CalcKey('d²/dx²', r'\frac{d^2}{dx^2}'),
  _CalcKey('dy/dx', r'\frac{dy}{dx}'),
  _CalcKey('∂/∂x', r'\frac{\partial}{\partial x}'),
  _CalcKey("f'(x)", "f'(x)"),
  _CalcKey('∫', r'\int'),
  _CalcKey('∫ₐᵇ', r'\int_{a}^{b}'),
  _CalcKey('∬', r'\iint'),
  _CalcKey('∮', r'\oint'),
  _CalcKey('dx', 'dx'),
  _CalcKey('lim x→a', r'\lim_{x \to a}'),
  _CalcKey('lim x→∞', r'\lim_{x \to \infty}'),
  _CalcKey('lim h→0', r'\lim_{h \to 0}'),
  _CalcKey('∑', r'\sum_{n=1}^{\infty}'),
  _CalcKey('∏', r'\prod_{n=1}^{\infty}'),
  _CalcKey('∇', r'\nabla'),
  _CalcKey('Δ', r'\Delta'),
  _CalcKey('eˣ', 'e^{}'),
  _CalcKey('ln', r'\ln '),
  _CalcKey('log', r'\log '),
];

const List<_CalcKey> _trigAlgKeys = [
  _CalcKey('sin', r'\sin '),
  _CalcKey('cos', r'\cos '),
  _CalcKey('tan', r'\tan '),
  _CalcKey('x²', '^2', [TeXArg.braces]),
  _CalcKey('xⁿ', '^', [TeXArg.braces]),
  _CalcKey('csc', r'\csc '),
  _CalcKey('sec', r'\sec '),
  _CalcKey('cot', r'\cot '),
  _CalcKey('√', r'\sqrt', [TeXArg.braces]),
  _CalcKey('ⁿ√', r'\sqrt', [TeXArg.brackets, TeXArg.braces]),
  _CalcKey('sin⁻¹', r'\sin^{-1} '),
  _CalcKey('cos⁻¹', r'\cos^{-1} '),
  _CalcKey('tan⁻¹', r'\tan^{-1} '),
  _CalcKey('a/b', r'\frac', [TeXArg.braces, TeXArg.braces]),
  _CalcKey('n!', '!'),
  _CalcKey('sinh', r'\sinh '),
  _CalcKey('cosh', r'\cosh '),
  _CalcKey('tanh', r'\tanh '),
  _CalcKey('±', r'\pm'),
  _CalcKey('≈', r'\approx'),
];

const List<_CalcKey> _greekKeys = [
  _CalcKey('α', r'\alpha'),
  _CalcKey('β', r'\beta'),
  _CalcKey('γ', r'\gamma'),
  _CalcKey('δ', r'\delta'),
  _CalcKey('ε', r'\epsilon'),
  _CalcKey('ζ', r'\zeta'),
  _CalcKey('η', r'\eta'),
  _CalcKey('θ', r'\theta'),
  _CalcKey('κ', r'\kappa'),
  _CalcKey('λ', r'\lambda'),
  _CalcKey('μ', r'\mu'),
  _CalcKey('ν', r'\nu'),
  _CalcKey('ξ', r'\xi'),
  _CalcKey('π', r'\pi'),
  _CalcKey('ρ', r'\rho'),
  _CalcKey('σ', r'\sigma'),
  _CalcKey('Σ', r'\Sigma'),
  _CalcKey('τ', r'\tau'),
  _CalcKey('φ', r'\phi'),
  _CalcKey('Φ', r'\Phi'),
  _CalcKey('ψ', r'\psi'),
  _CalcKey('ω', r'\omega'),
  _CalcKey('Ω', r'\Omega'),
  _CalcKey('∞', r'\infty'),
];
