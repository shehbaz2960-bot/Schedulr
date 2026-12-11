import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schedulr/main.dart';
import 'package:schedulr/widgets/gradient_button.dart';

void main() {
  testWidgets('Schedulr app starts', (WidgetTester tester) async {
    await tester.pumpWidget(const ProcessManagerApp());
    await tester.pump();

    expect(find.byType(MaterialApp), findsOneWidget);
  });

  testWidgets('GradientButton fits a 190 pixel container', (tester) async {
    var pressed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 190,
              child: GradientButton(
                text: 'Run Simulation',
                icon: Icons.play_arrow_rounded,
                onPressed: () => pressed = true,
              ),
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Run Simulation'));
    await tester.pump();
    expect(pressed, isTrue);
    expect(tester.takeException(), isNull);
  });
}
