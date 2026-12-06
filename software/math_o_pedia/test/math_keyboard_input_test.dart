import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katex/katex.dart';
import 'package:math_o_pedia/screens/trig_applications_screen.dart';
import 'package:math_o_pedia/utils/math_input.dart';
import 'package:math_o_pedia/widgets/global_calculus_keyboard.dart';
// TeXArg is the argument marker addFunction expects.
// ignore: implementation_imports
import 'package:math_keyboard_plus/src/foundation/node.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> tapKey(WidgetTester tester, String label) async {
    final key = find.ancestor(
      of: find.text(label),
      matching: find.byType(InkWell),
    );
    await tester.ensureVisible(key);
    await tester.pump();
    await tester.tap(key);
    await tester.pump();
  }

  Future<void> openTab(WidgetTester tester, int index) async {
    tester.widget<TabBar>(find.byType(TabBar)).controller!.animateTo(index);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('keyboard inserts tan to a power and sin inverse',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final controller = CalculusMathController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => GlobalCalculusKeyboardHost(
        child: child ?? const SizedBox.shrink(),
      ),
      home: Scaffold(
        body: CalculusMathField(controller: controller),
      ),
    ));
    await tester.pump();

    await tester.tap(find.byType(CalculusMathField));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tapKey(tester, 'x');
    await openTab(tester, 2);
    await tapKey(tester, 'x²');
    expect(mathFieldRaw(controller), r'x^{2}');

    await tester.tap(find.byIcon(Icons.clear_all));
    await tester.pump();
    await tapKey(tester, 'tan');
    expect(mathFieldRaw(controller), r'\tan');
    await tapKey(tester, 'x²');
    expect(mathFieldRaw(controller), r'\tan^{2}');

    await tester.tap(find.byIcon(Icons.clear_all));
    await tester.pump();
    await tapKey(tester, 'tan');
    await tapKey(tester, 'xⁿ');
    await tester.sendKeyEvent(LogicalKeyboardKey.digit3, character: '3');
    await tester.pump();
    expect(mathFieldRaw(controller), r'\tan^{3}');

    await tester.tap(find.byIcon(Icons.clear_all));
    await tester.pump();
    await tapKey(tester, 'sin⁻¹');
    expect(mathFieldRaw(controller), r'\sin^{-1}');
    await openTab(tester, 3);
    await tapKey(tester, 'θ');
    expect(mathFieldRaw(controller), r'\sin^{-1} \theta');

    await openTab(tester, 2);
    await tester.tap(find.byIcon(Icons.clear_all));
    await tester.pump();
    for (final label in ['tan', 'sec', 'cos', 'csc']) {
      await tapKey(tester, label);
      final raw = mathFieldRaw(controller);
      expect(raw, '\\$label', reason: raw);
      final shown = tester
          .widgetList<RichText>(find.descendant(
            of: find.byType(CalculusMathField),
            matching: find.byType(RichText),
          ))
          .map((w) => w.text.toPlainText())
          .join();
      expect(shown, contains(label), reason: shown);
      if (label != 'sec') {
        expect(shown, isNot(contains('sec')), reason: shown);
      }
      controller.clear();
      await tester.pump();
    }

    await tapKey(tester, 'sec');
    await openTab(tester, 3);
    await tapKey(tester, 'θ');
    expect(mathFieldRaw(controller), r'\sec \theta');

    await tester.tap(find.byType(CalculusMathField));
    await tester.pump();
    controller.clear();
    await tester.pump();
    for (final step in ['t', 'a', 'n', '^', '3']) {
      await tester.sendKeyEvent(
        step == '^'
            ? LogicalKeyboardKey.digit6
            : step == '3'
                ? LogicalKeyboardKey.digit3
                : LogicalKeyboardKey(
                    LogicalKeyboardKey.keyA.keyId + (step.codeUnitAt(0) - 97)),
        character: step,
      );
      await tester.pump();
    }
    expect(mathFieldRaw(controller), r'\tan^{3}');

    controller.clear();
    await tester.pump();
    for (final step in ['s', 'i', 'n', '^', '-', '1']) {
      final logical = switch (step) {
        '^' => LogicalKeyboardKey.digit6,
        '-' => LogicalKeyboardKey.minus,
        '1' => LogicalKeyboardKey.digit1,
        _ => LogicalKeyboardKey(
            LogicalKeyboardKey.keyA.keyId + (step.codeUnitAt(0) - 97),
          ),
      };
      await tester.sendKeyEvent(logical, character: step);
      await tester.pump();
    }
    expect(mathFieldRaw(controller), r'\sin^{-1}');

    controller.clear();
    await tester.pump();
    for (final step in ['s', 'e', 'c', 't', 'h', 'e', 't', 'a']) {
      await tester.sendKeyEvent(
        LogicalKeyboardKey(
          LogicalKeyboardKey.keyA.keyId + (step.codeUnitAt(0) - 97),
        ),
        character: step,
      );
      await tester.pump();
    }
    expect(mathFieldRaw(controller), r'\sec \theta');

    controller.clear();
    await tester.pump();
    for (final step in ['c', 's', 'c']) {
      await tester.sendKeyEvent(
        LogicalKeyboardKey(
          LogicalKeyboardKey.keyA.keyId + (step.codeUnitAt(0) - 97),
        ),
        character: step,
      );
      await tester.pump();
    }
    expect(mathFieldRaw(controller), r'\csc');
  });

  testWidgets('typed tan cubed and sin to the fourth still solve',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 2200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: TrigApplicationsScreen()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('Equations'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final eq = tester
        .widget<CalculusMathField>(find.byType(CalculusMathField))
        .controller;
    eq.clear();
    eq.addLeaf(r'\tan(');
    eq.addFunction('^', [TeXArg.braces]);
    eq.addLeaf('3');
    eq.goNext();
    eq.goNext();
    eq.addLeaf('x');
    eq.addLeaf('=');
    eq.addLeaf(r'\tan(');
    eq.addLeaf('x');
    await tester.pump();
    expect(mathFieldRaw(eq), r'\tan^{3}(x=\tan(x');

    await tester.tap(find.text('Solve'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final math = tester.widget<Math>(find.byType(Math));
    expect(math.tex, contains(r'\frac{3\pi}{4}'));

    await tester.tap(find.text('Identities'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final expr = tester
        .widget<CalculusMathField>(find.byType(CalculusMathField))
        .controller;
    expr.clear();
    expr.addLeaf(r'\sin(');
    expr.addFunction('^', [TeXArg.braces]);
    expr.addLeaf('4');
    expr.goNext();
    expr.goNext();
    expr.addLeaf('x');
    await tester.pump();
    expect(mathFieldRaw(expr), r'\sin^{4}(x');

    await tester.tap(find.text('Solve'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final identity = tester.widget<Math>(find.byType(Math));
    expect(identity.tex, contains(r'\frac{3}{8}'));
  });
}
