import '../../domain/entities/caregiver_access.dart';
import '../../domain/entities/resident.dart';
import '../fixtures/resident_fixtures.dart';
import 'resident_repository.dart';

class MockResidentRepository implements ResidentRepository {
  final Map<String, Resident> _residents;
  final Map<String, Resident> _idempotencyCache = {};

  MockResidentRepository({List<Resident>? initialResidents})
      : _residents = {
          for (final r in (initialResidents ?? ResidentFixtures.allResidents))
            r.id: r,
        };

  @override
  Future<Resident?> getResident(String id) async {
    await Future.delayed(const Duration(milliseconds: 50));
    final fixtureId = ResidentFixtures.toFixtureId(id);
    return _residents[id] ?? _residents[fixtureId];
  }

  @override
  Future<List<Resident>> listResidents() async {
    await Future.delayed(const Duration(milliseconds: 50));
    return _residents.values.toList();
  }

  @override
  Future<Resident> createResident(
    CreateResidentInput input, {
    required String idempotencyKey,
  }) async {
    await Future.delayed(const Duration(milliseconds: 50));
    if (idempotencyKey.isNotEmpty &&
        _idempotencyCache.containsKey(idempotencyKey)) {
      return _idempotencyCache[idempotencyKey]!;
    }
    final now = DateTime.now();
    final dob = input.dateOfBirth;
    var age = now.year -
        dob.year -
        ((now.month < dob.month || (now.month == dob.month && now.day < dob.day))
            ? 1
            : 0);
    if (age < 0) age = 0;

    final created = Resident(
      id: 'mock-resident-${DateTime.now().microsecondsSinceEpoch}',
      name: '${input.firstName.trim()} ${input.lastName.trim()}',
      age: age,
      avatarUrl: '',
      biography: input.biography?.trim() ?? '',
      quote: '',
      education: '',
      interests: input.interests,
      milestones: const [],
      conditions: input.conditions,
      allergies: input.allergies,
      contacts: const [],
      cognitiveCapability: input.cognitiveCapability,
      physicalCapability: input.physicalCapability,
      cognitiveStage: input.cognitiveStage,
      motorLimitations: input.motorLimitations,
      accessSource: 'created',
      isDemo: false,
    );
    _residents[created.id] = created;
    if (idempotencyKey.isNotEmpty) {
      _idempotencyCache[idempotencyKey] = created;
    }
    return created;
  }

  @override
  Future<void> updateResident(Resident resident) async {
    _residents[resident.id] = resident;
  }

  void addExisting(Resident resident) {
    _residents[resident.id] = resident;
  }

  void removeById(String id) {
    _residents.remove(id);
  }

  void resetToDemo() {
    _residents
      ..clear()
      ..addEntries(ResidentFixtures.allResidents.map((r) => MapEntry(r.id, r)));
  }
}
