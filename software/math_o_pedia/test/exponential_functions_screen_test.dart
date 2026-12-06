import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katex/katex.dart';
import 'package:math_o_pedia/screens/exponential_functions_screen.dart';
import 'package:math_o_pedia/widgets/global_calculus_keyboard.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a negative horizontal shift moves the graph left',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const MaterialApp(home: ExponentialFunctionsScreen()),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Transforms'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Solve / Graph'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final math = tester.widget<Math>(find.byType(Math));
    expect(math.tex, contains(r'units to the } left'));
    expect(math.tex, isNot(contains(r'units to the } right')));
    expect(math.tex, contains(r'Stretched by a factor of'));
    expect(find.text(math.tex), findsNothing);
  });

  testWidgets('a factor smaller than 1 is a vertical compression',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const MaterialApp(home: ExponentialFunctionsScreen()),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Transforms'));
    await tester.pumpAndSettle();
    final kField = tester.widget<CalculusMathField>(
      find.byType(CalculusMathField).at(1),
    );
    kField.controller.clear();
    kField.controller.addLeaf('1/4');
    await tester.pump();
    await tester.tap(find.text('Solve / Graph'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final math = tester.widget<Math>(find.byType(Math));
    expect(math.tex, contains(r'Compressed by a factor of'));
    expect(math.tex, contains(r'\frac{1}{4}'));
    expect(math.tex, isNot(contains(r'Stretched by a factor of')));
    expect(find.text(math.tex), findsNothing);
  });
}
