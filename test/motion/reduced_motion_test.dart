import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prody/core/motion/motion.dart';

double _opacityOf(WidgetTester t) {
  final o = find.ancestor(of: find.text('hi'), matching: find.byType(Opacity));
  return o.evaluate().isEmpty ? 1 : t.widget<Opacity>(o.first).opacity;
}

void main() {
  testWidgets('Reveal fades in over time', (t) async {
    await t.pumpWidget(const MaterialApp(home: Reveal(child: Text('hi'))));
    expect(_opacityOf(t), lessThan(0.1));
    await t.pump(const Duration(milliseconds: 200));
    await t.pump(const Duration(milliseconds: 400));
    expect(_opacityOf(t), 1);
  });

  testWidgets('Reveal shows content at once with reduced motion', (t) async {
    await t.pumpWidget(const MediaQuery(
      data: MediaQueryData(disableAnimations: true),
      child: MaterialApp(home: Reveal(child: Text('hi'))),
    ));
    expect(_opacityOf(t), 1);
  });

  testWidgets('CountUp jumps to the value with reduced motion', (t) async {
    await t.pumpWidget(MediaQuery(
      data: const MediaQueryData(disableAnimations: true),
      child: MaterialApp(home: CountUp(value: 44, builder: (_, v) => Text('$v'))),
    ));
    expect(find.text('44'), findsOneWidget);
  });
}
