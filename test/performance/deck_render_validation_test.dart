// Validation benchmark for nov5-analysis.md.
//
// Purpose: prove that a shrink-wrapped list inside a SingleChildScrollView
// builds every child, while a bounded/ lazy list only builds visible rows.
//
// - `production`  : the old mobile layout (SingleChildScrollView + Column +
//                   ResponsiveDeckGrid with shrinkWrap: true). Still used by
//                   Sales/Purchase until they get the same fix.
// - `fixed`       : the new Stock layout (bounded ListView.separated).
// - `lazy`        : control (ListView.builder in a bounded viewport).
//
// Run with:
//   flutter test test/performance/deck_render_validation_test.dart
//
// Numbers are debug-mode host numbers. They are NOT Android release frame
// timings; use them only to compare scaling between item counts.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stok_anandam/features/shared/item_deck_card.dart';
import 'package:stok_anandam/features/shared/responsive_deck_grid.dart';

Widget _card(int i) {
  return DataDeckCard(
    title: 'Product name $i',
    subtitle: 'Spesifikasi barang nomor $i',
    chip: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          child: const Text('ANC 12'),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 6),
          child: Text('|'),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          child: const Text('PPN'),
        ),
      ],
    ),
    rows: const [
      (label: 'Stok', value: '12'),
      (label: 'Harga Bottom', value: ' 1.250.000'),
      (label: 'Pricelist', value: ' 1.500.000'),
    ],
    onTap: () {},
  );
}

/// Old production layout: SingleChildScrollView + Column + shrinkWrap list.
Widget _productionLayout(int count) {
  return MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            ResponsiveDeckGrid(
              itemCount: count,
              itemBuilder: (context, i) => _card(i),
            ),
          ],
        ),
      ),
    ),
  );
}

/// New Stock layout: one bounded lazy list.
Widget _fixedLayout(int count) {
  return MaterialApp(
    home: Scaffold(
      body: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: count,
        separatorBuilder: (_, __) => const SizedBox(height: 6),
        itemBuilder: (context, i) => _card(i),
      ),
    ),
  );
}

/// Control: a genuinely lazy list in a bounded viewport.
Widget _lazyLayout(int count) {
  return MaterialApp(
    home: Scaffold(
      body: ListView.builder(
        itemCount: count,
        itemBuilder: (context, i) => _card(i),
      ),
    ),
  );
}

Future<int> _measure(WidgetTester tester, Widget widget) async {
  final sw = Stopwatch()..start();
  await tester.pumpWidget(widget);
  await tester.pump();
  sw.stop();
  return sw.elapsedMicroseconds;
}

void main() {
  testWidgets('deck rendering scales with item count (non-lazy)',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    // Warm-up: JIT, font fallback, theme resolution.
    await tester.pumpWidget(const SizedBox.shrink());
    await _measure(tester, _productionLayout(10));

    final results = <String, List<int>>{
      'production_10': [],
      'production_50': [],
      'production_100': [],
      'production_200': [],
      'fixed_10': [],
      'fixed_50': [],
      'fixed_100': [],
      'fixed_200': [],
      'lazy_10': [],
      'lazy_50': [],
      'lazy_100': [],
      'lazy_200': [],
    };

    for (var run = 0; run < 5; run++) {
      for (final count in [10, 50, 100, 200]) {
        results['production_$count']!
            .add(await _measure(tester, _productionLayout(count)));
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();

        results['fixed_$count']!
            .add(await _measure(tester, _fixedLayout(count)));
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();

        results['lazy_$count']!
            .add(await _measure(tester, _lazyLayout(count)));
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      }
    }

    String medianMs(List<int> values) {
      final sorted = [...values]..sort();
      return (sorted[sorted.length ~/ 2] / 1000).toStringAsFixed(1);
    }

    // ignore: avoid_print
    print('--- deck render validation (debug host, median of 5) ---');
    for (final entry in results.entries) {
      // ignore: avoid_print
      print('${entry.key.padRight(16)} ${medianMs(entry.value)} ms');
    }

    // Old layout grows with item count: that is the defect.
    final old50 = results['production_50']!;
    final old200 = results['production_200']!;
    expect(
      old200.reduce((a, b) => a > b ? a : b),
      greaterThan(old50.reduce((a, b) => a > b ? a : b)),
      reason: 'Shrink-wrapped deck should cost more at 200 items than at 50',
    );

    // New layout must be significantly cheaper than the old one at 200 items.
    final fixed200 = results['fixed_200']!.reduce((a, b) => a > b ? a : b);
    expect(
      fixed200,
      lessThan(old200.reduce((a, b) => a > b ? a : b)),
      reason: 'Bounded lazy list should beat the shrink-wrapped layout',
    );
  });
}
