import 'package:flutter/material.dart';
import 'widgets/global_calculus_keyboard.dart';
import 'screens/absolute_value_inequality_screen.dart';
import 'screens/common_core_arithmetic_screen.dart';
import 'screens/drill_string_screen.dart';
import 'screens/exp_log_screen.dart';
import 'screens/functions_screen.dart';
import 'screens/inflation_screen.dart';
import 'screens/matrix_operations_screen.dart';
import 'screens/mortar_screen.dart';
import 'screens/polynomials_screen.dart';
import 'screens/rational_functions_screen.dart';
import 'screens/trigonometry_screen.dart';
import 'screens/unemployment_screen.dart';
import 'screens/variation_screen.dart';

void main() => runApp(const MathOPediaApp());

class MathOPediaApp extends StatelessWidget {
  const MathOPediaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Math-O-Pedia',
      theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.indigo),
      builder: (context, child) => GlobalCalculusKeyboardHost(
        child: child ?? const SizedBox.shrink(),
      ),
      home: const HomeTree(),
    );
  }
}

class HomeTree extends StatelessWidget {
  const HomeTree({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Math-O-Pedia')),
      body: ListView(
        children: [
          ListTile(
            title: const Text('Common Core Arithmetic'),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => const CommonCoreArithmeticScreen()),
            ),
          ),
          ExpansionTile(
            title: const Text('Precalculus'),
            children: [
              _screen(context, 'Exponential & Logarithmic Functions',
                  const ExpLogScreen()),
              _screen(context, 'Trigonometry', const TrigonometryScreen()),
              _screen(
                  context, 'Matrix Operations', const MatrixOperationsScreen()),
              _screen(
                  context,
                  'Variation (Direct / Inverse / Joint / Combined)',
                  const VariationScreen()),
              _screen(context, 'Polynomials', const PolynomialsScreen()),
              _screen(context, 'Rational Functions',
                  const RationalFunctionsScreen()),
              _screen(context, 'Functions', const FunctionsScreen()),
              _screen(context, 'Absolute Value Inequality',
                  const AbsoluteValueInequalityScreen()),
            ],
          ),
          ExpansionTile(
            title: const Text('Professional Tools'),
            children: [
              _screen(context, 'Drill String Weight & Trip Risk',
                  const DrillStringScreen()),
              _screen(
                  context, '80 mm Mortar Calculations', const MortarScreen()),
              _screen(context, 'Unemployment Rates (U-3 / U-6)',
                  const UnemploymentScreen()),
              _screen(context, 'Inflation Model', const InflationScreen()),
            ],
          ),
        ],
      ),
    );
  }

  static ListTile _screen(BuildContext context, String title, Widget screen) {
    return ListTile(
      title: Text(title),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => screen),
      ),
    );
  }
}
