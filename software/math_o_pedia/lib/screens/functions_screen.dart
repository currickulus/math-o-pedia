import 'package:flutter/material.dart';

import 'analyze_graph_screen.dart';
import 'average_rate_screen.dart';
import 'domain_finder_screen.dart';
import 'funcion_operations_screen.dart';
import 'inverse_function_screen.dart';
import 'piecewise_screen.dart';
import 'transformation_screen.dart';

class FunctionsScreen extends StatefulWidget {
  const FunctionsScreen({super.key});

  @override
  State<FunctionsScreen> createState() => _FunctionsScreenState();
}

class _FunctionsScreenState extends State<FunctionsScreen> {
  int _group = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Functions'),
      ),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
            child: SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 0, label: Text('Domain')),
                ButtonSegment(value: 1, label: Text('Rate')),
                ButtonSegment(value: 2, label: Text('Graph')),
                ButtonSegment(value: 3, label: Text('Transform')),
                ButtonSegment(value: 4, label: Text('Operations')),
                ButtonSegment(value: 5, label: Text('Inverse')),
                ButtonSegment(value: 6, label: Text('Piecewise')),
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
                DomainFinderScreen(embedded: true),
                AverageRateScreen(embedded: true),
                AnalyzeGraphScreen(embedded: true),
                TransformationScreen(embedded: true),
                FunctionOperationsScreen(embedded: true),
                InverseFunctionScreen(embedded: true),
                PiecewiseScreen(embedded: true),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
