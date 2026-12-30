import 'package:flutter_test/flutter_test.dart';

import 'package:elderly_mobile/data/repositories/mock_caregiver_access_repository.dart';
import 'package:elderly_mobile/data/repositories/mock_resident_repository.dart';
import 'package:elderly_mobile/domain/entities/resident.dart';
import 'package:elderly_mobile/presentation/family_portal/resident_provider.dart';
import 'package:elderly_mobile/presentation/residents/add_resident_provider.dart';

void main() {
  test('US1/FR-001/FR-002: empty roster never falls back to fixtures',
      () async {
    final residentRepo = MockResidentRepository(initialResidents: const []);
    final accessRepo = MockCaregiverAccessRepository();

    final notifier = ResidentRosterNotifier(
      residentRepo: residentRepo,
      accessRepo: accessRepo,
      isCaregiver: true,
      isAuthenticated: true,
      autoLoad: false,
    );

    await notifier.refresh();
    expect(notifier.state.accessible, isEmpty);
    expect(notifier.state.activeResident, isNull);
    expect(notifier.state.hasLoaded, true);
  });

  test('US1/FR-003a/FR-029: handleAccessRevoked falls back to next resident or null',
      () async {
    const r1 = Resident(
      id: 'res-1',
      name: 'Eleanor Vance',
      age: 84,
      avatarUrl: '',
      biography: '',
      quote: '',
      education: '',
      interests: [],
      milestones: [],
      conditions: [],
      allergies: [],
      contacts: [],
    );
    const r2 = Resident(
      id: 'res-2',
      name: 'Arthur Pendelton',
      age: 86,
      avatarUrl: '',
      biography: '',
      quote: '',
      education: '',
      interests: [],
      milestones: [],
      conditions: [],
      allergies: [],
      contacts: [],
    );

    final notifier = ResidentRosterNotifier(
      residentRepo: MockResidentRepository(initialResidents: const [r1, r2]),
      accessRepo: MockCaregiverAccessRepository(),
      isCaregiver: true,
      isAuthenticated: true,
      autoLoad: false,
    );

    await notifier.refresh();
    expect(notifier.state.activeResident?.id, 'res-1');

    notifier.handleAccessRevoked('res-1');
    expect(notifier.state.accessible.map((r) => r.id), ['res-2']);
    expect(notifier.state.activeResident?.id, 'res-2');

    notifier.handleAccessRevoked('res-2');
    expect(notifier.state.accessible, isEmpty);
    expect(notifier.state.activeResident, isNull);
  });

  test('US2/FR-005/FR-008: validateCreateResidentFields enforces exact boundaries',
      () {
    final now = DateTime(2026, 12, 30);

    // Valid minimal input
    expect(
      validateCreateResidentFields(
        firstName: 'Eleanor',
        lastName: 'Vance',
        dateOfBirth: DateTime(1942, 5, 14),
        now: now,
      ),
      isEmpty,
    );

    // Blank names & future DOB rejected
    final errs = validateCreateResidentFields(
      firstName: '   ',
      lastName: '',
      dateOfBirth: DateTime(2099, 1, 1),
      now: now,
    );
    expect(errs.keys, containsAll(['first_name', 'last_name', 'date_of_birth']));

    // 100 chars allowed, 101 chars rejected
    expect(
      validateCreateResidentFields(
        firstName: 'a' * 100,
        lastName: 'b' * 100,
        dateOfBirth: DateTime(1945, 1, 1),
        now: now,
      ),
      isEmpty,
    );
    final tooLong = validateCreateResidentFields(
      firstName: 'a' * 101,
      lastName: 'b' * 101,
      dateOfBirth: DateTime(1899, 12, 31),
      now: now,
    );
    expect(tooLong.keys,
        containsAll(['first_name', 'last_name', 'date_of_birth']));

    // Unique UUID v4 idempotency keys
    final k1 = generateIdempotencyKey();
    final k2 = generateIdempotencyKey();
    expect(k1, isNot(equals(k2)));
    expect(k1.length, 36);
  });
}
