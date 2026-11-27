import 'package:airshift/core/models.dart';
import 'package:airshift/main.dart';
import 'package:airshift/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Navigates 4 tabs, shifts & undoes plan, toggles EN/HI, enforces child AI lock', (tester) async {
    final controller = AirShiftController();
    await tester.pumpWidget(AirShiftApp(controller: controller));

    expect(find.text('168'), findsOneWidget);
    expect(find.text('Unhealthy'), findsOneWidget);

    await tester.tap(find.text('Scientific'));
    await tester.pumpAndSettle();
    expect(controller.mode, UserMode.scientific);

    await tester.tap(find.text('Plan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Shift Time').first);
    await tester.pumpAndSettle();
    expect(find.text('Undo'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(controller.planner.canUndo, isFalse);

    await tester.tap(find.text('Explore'));
    await tester.pumpAndSettle();
    expect(find.textContaining('24-Hour Diurnal Dispersion Curve'), findsOneWidget);

    controller.setMode(UserMode.child);
    await tester.tap(find.text('Ask AI'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Child-Friendly safety active'), findsOneWidget);
    final textField = tester.widget<TextField>(find.byType(TextField));
    expect(textField.enabled, isFalse);

    await tester.tap(find.text('EN | हिं'));
    await tester.pumpAndSettle();
    expect(controller.language, 'hi');
  });
}
