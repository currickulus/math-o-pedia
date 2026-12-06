import 'package:flutter/material.dart';

import 'polynomial_analyzer_screen.dart';
import 'polynomial_fit_screen.dart';

class PolynomialsScreen extends StatefulWidget {
  const PolynomialsScreen({super.key});

  @override
  State<PolynomialsScreen> createState() => _PolynomialsScreenState();
}

class _PolynomialsScreenState extends State<PolynomialsScreen> {
  int _group = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Polynomials'),
      ),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
            child: SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 0, label: Text('Analyzer')),
                ButtonSegment(value: 1, label: Text('Fit')),
              ],
              selected: {_group},
              onSelectionChanged: (s) => setState(() => _group = s.first),
            ),
          ),
          Expanded(
            child: IndexedStack(
              sizing: StackFit.expand,
              index: _group,
              children: const [
                PolynomialAnalyzerScreen(embedded: true),
                PolynomialFitScreen(embedded: true),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
