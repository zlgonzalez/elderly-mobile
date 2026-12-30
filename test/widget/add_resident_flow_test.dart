import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:elderly_mobile/data/repositories/caregiver_access_repository.dart';
import 'package:elderly_mobile/data/repositories/mock_caregiver_access_repository.dart';
import 'package:elderly_mobile/data/repositories/mock_resident_repository.dart';
import 'package:elderly_mobile/data/repositories/resident_repository.dart';
import 'package:elderly_mobile/domain/entities/caregiver_access.dart';
import 'package:elderly_mobile/presentation/residents/add_resident_hub_screen.dart';
import 'package:elderly_mobile/presentation/residents/create_resident_screen.dart';

void main() {
  testWidgets('US2/US4/FR-021/FR-023: AddResidentHubScreen shows 3 choices and demo badge',
      (tester) async {
    final accessRepo = MockCaregiverAccessRepository(
      demos: const [
        DemoResidentSummary(
          id: 'demo-1',
          displayName: 'Margaret T.',
          age: 82,
          isDemo: true,
          added: false,
        ),
        DemoResidentSummary(
          id: 'demo-2',
          displayName: 'Robert C.',
          age: 80,
          isDemo: true,
          added: true,
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          caregiverAccessRepositoryProvider.overrideWithValue(accessRepo),
        ],
        child: const MaterialApp(home: AddResidentHubScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Add someone new'), findsOneWidget);
    expect(find.text('Find an existing resident'), findsOneWidget);
    expect(find.text('Try a demo resident'), findsOneWidget);
    expect(find.text('Margaret T.'), findsOneWidget);
    expect(find.text('Demo'), findsNWidgets(2));
    expect(find.text('Add'), findsOneWidget);
    expect(find.text('Added'), findsOneWidget);
  });

  testWidgets('US2/FR-005–FR-008: CreateResidentScreen validates inline and offers 7-day regimen CTA on success',
      (tester) async {
    final residentRepo = MockResidentRepository(initialResidents: const []);
    final accessRepo = MockCaregiverAccessRepository();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          residentRepositoryProvider.overrideWithValue(residentRepo),
          caregiverAccessRepositoryProvider.overrideWithValue(accessRepo),
        ],
        child: const MaterialApp(home: CreateResidentScreen()),
      ),
    );
    await tester.pumpAndSettle();

    // Submit empty → inline validation errors
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Please enter a first name.'), findsOneWidget);
    expect(find.text('Please enter a last name.'), findsOneWidget);

    // Fill minimal required fields and submit
    await tester.enterText(find.byType(TextField).at(0), 'Eleanor');
    await tester.enterText(find.byType(TextField).at(1), 'Vance');
    await tester.enterText(find.byType(TextField).at(2), '1942-05-14');
    await tester.pumpAndSettle();

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Eleanor Vance is ready!'), findsOneWidget);
    expect(find.text('Generate their first 7-day regimen'), findsOneWidget);
  });
}
