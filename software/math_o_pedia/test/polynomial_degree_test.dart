import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katex/katex.dart';
import 'package:math_o_pedia/screens/polynomial_analyzer_screen.dart';
import 'package:math_o_pedia/widgets/global_calculus_keyboard.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<String> analyze(WidgetTester tester, String tex) async {
    await tester.pumpWidget(
      const MaterialApp(home: PolynomialAnalyzerScreen()),
    );
    await tester.pump();
    final field = tester.widget<CalculusMathField>(
      find.byType(CalculusMathField),
    );
    field.controller.clear();
    field.controller.addLeaf(tex);
    await tester.tap(find.text('Analyze Function'));
    await tester.pump();
    return tester.widget<Math>(find.byType(Math)).tex;
  }

  testWidgets('product reports degree and leading coefficient', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final product = await analyze(
      tester,
      r'(3*x^(9)+10)*(4*x^(2)-7)',
    );
    expect(product, contains(r'\textbf{Degree: } 11'));
    expect(product, contains(r'\textbf{Leading coefficient: } 12'));
    expect(product, isNot(contains(r'$degree')));

    final typed = await analyze(tester, r'(3x^{9}+10)(4x^{2}-7)');
    expect(typed, contains(r'\textbf{Degree: } 11'));
    expect(typed, contains(r'\textbf{Leading coefficient: } 12'));

    final cubic = await analyze(tester, r'-2*x^(3)-3*x^(2)-9');
    expect(cubic, contains(r'\textbf{Degree: } 3'));
    expect(cubic, contains(r'\textbf{Leading coefficient: } -2'));
  });
}
