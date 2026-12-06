import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katex/katex.dart';
import 'package:math_o_pedia/main.dart';
import 'package:math_o_pedia/screens/common_core_arithmetic_screen.dart';
import 'package:math_o_pedia/screens/exp_log_equations_screen.dart';
import 'package:math_o_pedia/screens/matrix_operations_screen.dart';
import 'package:math_o_pedia/screens/polynomial_analyzer_screen.dart';
import 'package:math_o_pedia/screens/trig_applications_screen.dart';
import 'package:math_o_pedia/widgets/global_calculus_keyboard.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> solve(WidgetTester tester) async {
    await tester.tap(find.text('Solve'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<void> openMode(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  void expectMath(WidgetTester tester, String snippet) {
    final math = tester.widget<Math>(find.byType(Math));
    expect(math.tex, contains(snippet), reason: math.tex);
    expect(find.text(math.tex), findsNothing, reason: math.tex);
  }

  testWidgets('Common Core Arithmetic is the first home item', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: HomeTree()));
    await tester.pumpAndSettle();

    expect(find.text('Common Core Arithmetic'), findsOneWidget);
    final firstTile = tester.widget<ListTile>(find.byType(ListTile).first);
    expect((firstTile.title as Text).data, 'Common Core Arithmetic');

    await tester.tap(find.text('Common Core Arithmetic'));
    await tester.pumpAndSettle();
    expect(find.byType(CommonCoreArithmeticScreen), findsOneWidget);
    expect(find.text('Show the squares'), findsOneWidget);
  });

  testWidgets('determinant and roots open inside their screens',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: MatrixOperationsScreen()));
    await tester.pumpAndSettle();
    expect(find.byType(MatrixOperationsScreen), findsOneWidget);
    expect(find.text('c₁A + c₂B'), findsOneWidget);
    await tester.tap(find.text('Determinant'));
    await tester.pumpAndSettle();
    expect(find.text('Compute Determinant'), findsOneWidget);
    expect(find.text('c₁A + c₂B'), findsNothing);

    await tester
        .pumpWidget(const MaterialApp(home: PolynomialAnalyzerScreen()));
    await tester.pumpAndSettle();
    expect(find.byType(PolynomialAnalyzerScreen), findsOneWidget);
    expect(find.text('Analyze Function'), findsOneWidget);
    await tester.tap(find.text('Roots & Division'));
    await tester.pumpAndSettle();
    expect(find.text('Find Zeros & Analyze'), findsOneWidget);
    expect(find.text('Analyze Function'), findsNothing);
  });

  testWidgets('trig sample problems', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 2200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: TrigApplicationsScreen()));
    await tester.pumpAndSettle();

    await solve(tester);
    expectMath(
        tester, r'\sin\left(-\frac{5\pi}{4}\right) = \frac{\sqrt{2}}{2}');
    expectMath(
        tester, r'\cos\left(-\frac{5\pi}{4}\right) = -\frac{\sqrt{2}}{2}');
    expectMath(tester, r'\tan\left(-\frac{5\pi}{4}\right) = -1');
    expectMath(tester, r'\textbf{Answer: } \frac{\sqrt{2}}{2}');

    await openMode(tester, 'Graphing');
    await solve(tester);
    expectMath(tester, r'\text{Period: } 4\pi');
    expectMath(tester, r'\frac{4\pi}{3}');
    expectMath(tester, 'left');

    Future<void> setMath(int index, String value) async {
      final field = tester.widget<CalculusMathField>(
        find.byType(CalculusMathField).at(index),
      );
      field.controller.clear();
      if (value.isNotEmpty) field.controller.addLeaf(value);
      await tester.pump();
    }

    await setMath(0, '-70');
    await setMath(1, '7');
    await setMath(2, '0');
    await setMath(3, '80');
    await solve(tester);
    expectMath(tester, r'80 - 70\cos\left(\frac{2\pi}{7}x\right)');
    expectMath(tester, r'\text{Period: } 7');

    await openMode(tester, 'Identities');
    await solve(tester);
    expectMath(
        tester, r'\frac{3}{8} - \frac{1}{2}\cos 2x + \frac{1}{8}\cos 4x');

    await openMode(tester, 'Equations');
    await solve(tester);
    expectMath(tester, r'\frac{3\pi}{4}');
    expectMath(tester, r'\frac{7\pi}{4}');

    await openMode(tester, 'Applications');
    await solve(tester);
    expectMath(tester, 'Ambiguous case');
  });

  testWidgets('a right triangle reports the six ratios as fractions',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 2200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: TrigApplicationsScreen()));
    await tester.pumpAndSettle();

    await openMode(tester, 'Applications');
    await tester.enterText(
      find.byType(TextField).at(0),
      'adjacent 15, hypotenuse 17',
    );
    await solve(tester);
    expectMath(tester, r'\sin = \frac{8}{17}');
    expectMath(tester, r'\cos = \frac{15}{17}');
    expectMath(tester, r'\tan = \frac{8}{15}');
    expectMath(tester, r'\csc = \frac{17}{8}');
    expectMath(tester, r'\sec = \frac{17}{15}');
    expectMath(tester, r'\cot = \frac{15}{8}');
  });

  testWidgets('oblique triangles report side c and the SAS area',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 2600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: TrigApplicationsScreen()));
    await tester.pumpAndSettle();

    await openMode(tester, 'Applications');
    await tester.ensureVisible(find.text('Solve'));
    await solve(tester);
    expectMath(tester, 'Ambiguous case');
    expectMath(tester, '72.9');
    expectMath(tester, '84.5');
    expectMath(tester, '14.4');
    expectMath(tester, '107.1');
    expectMath(tester, '50.3');
    expectMath(tester, '11.1');

    Future<void> setMath(int index, String value) async {
      final field = tester.widget<CalculusMathField>(
        find.byType(CalculusMathField).at(index),
      );
      field.controller.clear();
      if (value.isNotEmpty) field.controller.addLeaf(value);
      await tester.pump();
    }

    await setMath(3, '32');
    await setMath(4, '25');
    await setMath(5, '127');
    await tester.ensureVisible(find.text('Solve'));
    await solve(tester);
    expectMath(tester, '319.45');
    expectMath(tester, r'\textbf{Answer: } 319');
  });

  testWidgets('exp and log sample problems', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 2200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: ExpLogEquationsScreen()));
    await tester.pumpAndSettle();

    await solve(tester);
    expectMath(tester, r'x = -\frac{3}{7}');

    await openMode(tester, 'Other Methods');
    await solve(tester);
    expectMath(tester, r'\frac{9\ln 5 + \ln 7}{4\ln 7 - 2\ln 5}');

    await openMode(tester, 'Log Equations');
    await solve(tester);
    expectMath(tester, r'x = -50');
    expectMath(tester, r'\textbf{Valid solution: } x = 2');

    await openMode(tester, 'Applications');
    await solve(tester);
    expectMath(tester, '5.51');
    expectMath(tester, 'hours');

    await openMode(tester, 'Models');
    await solve(tester);
    expectMath(tester, '45.5');
    expectMath(tester, 'minutes');
  });
}
