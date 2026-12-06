import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:math_o_pedia/main.dart';
import 'package:math_o_pedia/screens/analyze_graph_screen.dart';
import 'package:math_o_pedia/screens/average_rate_screen.dart';
import 'package:math_o_pedia/screens/domain_finder_screen.dart';
import 'package:math_o_pedia/screens/funcion_operations_screen.dart';
import 'package:math_o_pedia/screens/functions_screen.dart';
import 'package:math_o_pedia/screens/inverse_function_screen.dart';
import 'package:math_o_pedia/screens/piecewise_screen.dart';
import 'package:math_o_pedia/screens/polynomial_analyzer_screen.dart';
import 'package:math_o_pedia/screens/polynomial_fit_screen.dart';
import 'package:math_o_pedia/screens/polynomials_screen.dart';
import 'package:math_o_pedia/screens/transformation_screen.dart';
import 'package:math_o_pedia/screens/trig_applications_screen.dart';
import 'package:math_o_pedia/screens/trigonometry_screen.dart';
import 'package:math_o_pedia/screens/unit_circle_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  SegmentedButton<int> parentSegments(WidgetTester tester) {
    return tester.widget<SegmentedButton<int>>(
      find.byType(SegmentedButton<int>).first,
    );
  }

  testWidgets('Precalculus lists the eight grouped screens', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: HomeTree()));
    await tester.tap(find.text('Precalculus'));
    await tester.pumpAndSettle();

    const titles = [
      'Exponential & Logarithmic Functions',
      'Trigonometry',
      'Matrix Operations',
      'Variation (Direct / Inverse / Joint / Combined)',
      'Polynomials',
      'Rational Functions',
      'Functions',
      'Absolute Value Inequality',
    ];
    for (final title in titles) {
      expect(find.text(title), findsOneWidget);
    }
    expect(find.text('Unit Circle'), findsNothing);
    expect(find.text('Trig Applications & Identities'), findsNothing);
    expect(find.text('Polynomial & Quadratic Analyzer'), findsNothing);
    expect(find.text('Linear / Polynomial Fit'), findsNothing);
    expect(find.text('Domain Finder'), findsNothing);
    expect(find.text('Piecewise Functions'), findsNothing);

    await tester.tap(find.text('Trigonometry'));
    await tester.pumpAndSettle();
    expect(find.byType(TrigonometryScreen), findsOneWidget);
    expect(find.text('Unit Circle'), findsOneWidget);
    expect(find.byType(UnitCircleScreen), findsOneWidget);
    expect(find.text('negative = 0° (dashed radius)'), findsOneWidget);
    expect(
      find.text('coterminal = -360°, 360° (dashed arc)'),
      findsOneWidget,
    );
  });

  testWidgets('trigonometry switches to trig applications', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: TrigonometryScreen()));
    await tester.pumpAndSettle();

    expect(parentSegments(tester).selected, {0});
    expect(find.byType(UnitCircleScreen), findsOneWidget);
    expect(
      find.byType(TrigApplicationsScreen, skipOffstage: false),
      findsOneWidget,
    );

    await tester.tap(find.text('Trig'));
    await tester.pumpAndSettle();
    expect(parentSegments(tester).selected, {1});
    expect(find.text('Evaluating'), findsOneWidget);
  });

  testWidgets('polynomials switches to the fit workbench', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 2200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: PolynomialsScreen()));
    await tester.pumpAndSettle();

    expect(parentSegments(tester).selected, {0});
    expect(find.byType(PolynomialAnalyzerScreen), findsOneWidget);
    expect(
      find.byType(PolynomialFitScreen, skipOffstage: false),
      findsOneWidget,
    );
    expect(find.text('Analyze Function'), findsOneWidget);

    await tester.tap(find.text('Fit'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(parentSegments(tester).selected, {1});
    expect(find.byType(PolynomialFitScreen), findsOneWidget);
    expect(find.text('Points → Formula'), findsOneWidget);
  });

  testWidgets('functions switches groups', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: FunctionsScreen()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(parentSegments(tester).selected, {0});
    expect(find.byType(DomainFinderScreen), findsOneWidget);
    expect(
      find.byType(AverageRateScreen, skipOffstage: false),
      findsOneWidget,
    );
    expect(
      find.byType(PiecewiseScreen, skipOffstage: false),
      findsOneWidget,
    );
    expect(find.text('Find Domain'), findsOneWidget);

    await tester.tap(find.text('Rate'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(parentSegments(tester).selected, {1});
    expect(find.byType(AverageRateScreen), findsOneWidget);
    expect(find.text('Compute'), findsOneWidget);

    await tester.tap(find.text('Graph'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(parentSegments(tester).selected, {2});
    expect(find.byType(AnalyzeGraphScreen), findsOneWidget);

    await tester.tap(find.text('Transform'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(parentSegments(tester).selected, {3});
    expect(find.byType(TransformationScreen), findsOneWidget);

    await tester.tap(find.text('Operations'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(parentSegments(tester).selected, {4});
    expect(find.byType(FunctionOperationsScreen), findsOneWidget);

    await tester.tap(find.text('Inverse'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(parentSegments(tester).selected, {5});
    expect(find.byType(InverseFunctionScreen), findsOneWidget);

    await tester.tap(find.text('Piecewise'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(parentSegments(tester).selected, {6});
    expect(find.byType(PiecewiseScreen), findsOneWidget);
  });
}
