import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:elderly_mobile/presentation/shared/resident_switch_modal.dart';

void main() {
  // Pre-implement TDD Red spec test (US1, FR-004):
  // The caregiver resident switcher MUST include an always-visible "Add a resident" action.
  testWidgets('US1/FR-004: ResidentSwitchModal shows Add a resident action', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: ResidentSwitchModal(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Add a resident'), findsOneWidget);
  });
}
