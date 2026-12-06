import 'package:flutter/material.dart';

import 'trig_applications_screen.dart';
import 'unit_circle_screen.dart';

class TrigonometryScreen extends StatefulWidget {
  const TrigonometryScreen({super.key});

  @override
  State<TrigonometryScreen> createState() => _TrigonometryScreenState();
}

class _TrigonometryScreenState extends State<TrigonometryScreen> {
  int _group = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Trigonometry'),
      ),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
            child: SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 0, label: Text('Unit Circle')),
                ButtonSegment(value: 1, label: Text('Trig')),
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
                UnitCircleScreen(embedded: true),
                TrigApplicationsScreen(embedded: true),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
