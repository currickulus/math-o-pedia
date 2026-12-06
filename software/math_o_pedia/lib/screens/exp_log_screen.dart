import 'package:flutter/material.dart';

import 'exp_log_equations_screen.dart';
import 'exponential_functions_screen.dart';
import 'logarithmic_functions_screen.dart';

class ExpLogScreen extends StatefulWidget {
  const ExpLogScreen({super.key});

  @override
  State<ExpLogScreen> createState() => _ExpLogScreenState();
}

class _ExpLogScreenState extends State<ExpLogScreen> {
  int _group = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Exponential & Logarithmic Functions'),
      ),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
            child: SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 0, label: Text('Exponential')),
                ButtonSegment(value: 1, label: Text('Logarithmic')),
                ButtonSegment(value: 2, label: Text('Equations')),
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
                ExponentialFunctionsScreen(embedded: true),
                LogarithmicFunctionsScreen(embedded: true),
                ExpLogEquationsScreen(embedded: true),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
