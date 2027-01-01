import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:elderly_mobile/data/fixtures/resident_fixtures.dart';
import 'package:elderly_mobile/data/repositories/caregiver_access_repository.dart';
import 'package:elderly_mobile/data/repositories/mock_auth_repository.dart';
import 'package:elderly_mobile/data/repositories/mock_caregiver_access_repository.dart';
import 'package:elderly_mobile/data/repositories/mock_resident_repository.dart';
import 'package:elderly_mobile/data/repositories/resident_repository.dart';
import 'package:elderly_mobile/domain/entities/caregiver_access.dart';
import 'package:elderly_mobile/domain/entities/user_profile.dart';
import 'package:elderly_mobile/presentation/auth/auth_provider.dart';
import 'package:elderly_mobile/presentation/residents/family_caregivers_screen.dart';
import 'package:elderly_mobile/presentation/residents/find_resident_screen.dart';

void main() {
  testWidgets('US3/FR-009–FR-014a: FindResidentScreen handles no-match, no-family, and valid request',
      (tester) async {
    final accessRepo = MockCaregiverAccessRepository();
    final residentRepo = MockResidentRepository(initialResidents: const []);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          caregiverAccessRepositoryProvider.overrideWithValue(accessRepo),
          residentRepositoryProvider.overrideWithValue(
            MockResidentRepository(
              initialResidents: [
                ResidentFixtures.margaretThompson.copyWith(id: 'pat-1'),
              ],
            ),
          ),
          residentRepositoryProvider.overrideWithValue(residentRepo),
        ],
        child: const MaterialApp(home: FindResidentScreen()),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Neutral no-match
    await tester.enterText(find.byType(TextField).at(0), 'Nobody Here');
    await tester.enterText(find.byType(TextField).at(1), '1945-01-01');
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    expect(find.text("We couldn't find a match"), findsOneWidget);

    // 2. Non-demo resident with no approved family (FR-014a)
    await tester.enterText(find.byType(TextField).at(0), 'Clara Oswald');
    await tester.enterText(find.byType(TextField).at(1), '1947-09-10');
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    expect(find.text('Clara O.'), findsOneWidget);
    expect(find.textContaining('No family member is linked'), findsOneWidget);
    expect(find.text('Request access'), findsNothing);

    // 3. Unique match with approved family → submit request → Waiting for family approval
    await tester.enterText(find.byType(TextField).at(0), 'Robert Chen');
    await tester.enterText(find.byType(TextField).at(1), '1946-03-02');
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    expect(find.text('Robert C.'), findsOneWidget);
    expect(find.text('Request access'), findsOneWidget);

    await tester.ensureVisible(find.text('Request access'));
    await tester.tap(find.text('Request access'));
    await tester.pumpAndSettle();
    expect(find.text('Waiting for family approval'), findsOneWidget);
  });

  testWidgets('US5/FR-016/FR-019: FamilyCaregiversScreen approves pending and removes active caregiver',
      (tester) async {
    final accessRepo = MockCaregiverAccessRepository(
      familyPending: [
        FamilyPendingRequest(
          id: 'req-1',
          caregiverId: 'cg-new',
          caregiverName: 'Nurse Jane',
          statedRole: 'Visiting nurse',
          message: 'Tuesdays',
          createdAt: DateTime.utc(2026, 12, 30),
          expiresAt: DateTime.utc(2027, 1, 13),
        ),
      ],
      activeCaregivers: [
        ActiveCaregiverEntry(
          id: 'cg-creator',
          name: 'Original Caregiver',
          accessSource: 'created',
          since: DateTime.utc(2026, 12, 1),
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(
            (_) => AuthNotifier(
              MockAuthRepository(),
              const AuthState(
                user: UserProfile(
                  id: 'fam-1',
                  username: 'sarah',
                  fullName: 'Sarah Thompson',
                  role: UserRole.familyMember,
                  relation: 'Daughter',
                  phone: '555-0100',
                  linkedResidentId: 'pat-1',
                ),
              ),
            ),
          ),
          caregiverAccessRepositoryProvider.overrideWithValue(accessRepo),
          residentRepositoryProvider.overrideWithValue(
            MockResidentRepository(
              initialResidents: [
                ResidentFixtures.margaretThompson.copyWith(id: 'pat-1'),
              ],
            ),
          ),
        ],
        child: const MaterialApp(
          home: FamilyCaregiversScreen(patientId: 'pat-1'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Nurse Jane'), findsOneWidget);
    expect(find.text('Original Caregiver'), findsOneWidget);

    // Approve pending
    await tester.tap(find.text('Approve'));
    await tester.pumpAndSettle();
    expect(find.text('No pending requests right now.'), findsOneWidget);

    // Remove creator caregiver with confirmation
    await tester.tap(find.text('Remove access'));
    await tester.pumpAndSettle();
    expect(find.text('Remove Original Caregiver?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Remove access'));
    await tester.pumpAndSettle();
    expect(find.text('No caregivers currently have access.'), findsOneWidget);
  });
}
