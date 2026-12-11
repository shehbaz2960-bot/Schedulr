import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schedulr/main.dart';

void main() {
  testWidgets('Schedulr app starts', (WidgetTester tester) async {
    await tester.pumpWidget(const ProcessManagerApp());
    await tester.pump();

    expect(find.byType(MaterialApp), findsOneWidget);
  });
}
