import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:math_o_pedia/screens/common_core_arithmetic_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> show(WidgetTester tester) async {
    await tester.tap(find.text('Show the squares'));
    await tester.pumpAndSettle();
  }

  Future<void> chooseOp(WidgetTester tester, String op) async {
    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text(op).last);
    await tester.pumpAndSettle();
  }

  testWidgets('multiplication draws the area-model squares', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const MaterialApp(home: CommonCoreArithmeticScreen()),
    );
    await tester.pumpAndSettle();

    await show(tester);

    expect(find.text('23.5 × 4.2'), findsOneWidget);
    for (final label in [
      '20',
      '3',
      '0.5',
      '4',
      '0.2',
      '80',
      '12',
      '0.6',
      '0.1',
      '98.7'
    ]) {
      expect(find.text(label), findsWidgets, reason: label);
    }
    expect(find.text('Add the squares'), findsOneWidget);
  });

  testWidgets('addition and subtraction keep the decimal in the answer square',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const MaterialApp(home: CommonCoreArithmeticScreen()),
    );
    await tester.pumpAndSettle();

    await chooseOp(tester, '+');
    await show(tester);
    expect(find.text('23.5 + 4.2'), findsOneWidget);
    expect(find.text('27.7'), findsOneWidget);

    await chooseOp(tester, '−');
    await show(tester);
    expect(find.text('23.5 − 4.2'), findsOneWidget);
    expect(find.text('19.3'), findsOneWidget);
    expect(find.text('13'), findsOneWidget);

    await tester.enterText(find.byType(TextField).at(0), '4.2');
    await tester.enterText(find.byType(TextField).at(1), '23.5');
    await show(tester);
    expect(find.text('4.2 − 23.5'), findsOneWidget);
    expect(find.text('−19.3'), findsOneWidget);
    expect(
      find.text('23.5 is larger, so the result is negative.'),
      findsOneWidget,
    );
  });

  testWidgets('division draws partial-quotient squares', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const MaterialApp(home: CommonCoreArithmeticScreen()),
    );
    await tester.pumpAndSettle();

    await chooseOp(tester, '÷');
    await show(tester);
    expect(find.text('23.5 ÷ 4.2'), findsOneWidget);
    expect(find.text('21'), findsOneWidget);
    expect(find.text('2.5'), findsWidgets);
    expect(find.text('5'), findsWidgets);
  });
}
