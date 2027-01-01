import '../../core/network/api_client.dart';
import '../../domain/entities/caregiver_access.dart';
import '../../domain/entities/resident.dart';
import '../fixtures/resident_fixtures.dart';
import 'resident_repository.dart';

class HttpResidentRepository implements ResidentRepository {
  final ApiClient _apiClient;

  HttpResidentRepository({required ApiClient apiClient})
      : _apiClient = apiClient;

  @override
  Future<Resident?> getResident(String id) async {
    final backendUuid = Uri.encodeComponent(ResidentFixtures.toBackendUuid(id));
    final res = await _apiClient.get('/patients/$backendUuid');
    if (res is Map<String, dynamic>) {
      return _mapPatientToResident(res, fallbackId: id);
    }
    return null;
  }

  @override
  Future<List<Resident>> listResidents() async {
    final res = await _apiClient.get('/patients/');
    if (res is List) {
      return res.map((item) {
        final map = item as Map<String, dynamic>;
        final id = map['id']?.toString() ?? '';
        return _mapPatientToResident(map, fallbackId: id);
      }).toList();
    }
    return const [];
  }

  @override
  Future<Resident> createResident(
    CreateResidentInput input, {
    required String idempotencyKey,
  }) async {
    final res = await _apiClient.post(
      '/patients/',
      body: input.toJson(),
      extraHeaders: idempotencyKey.isNotEmpty
          ? {'Idempotency-Key': idempotencyKey}
          : null,
    );
    if (res is Map<String, dynamic>) {
      return _mapPatientToResident(res, fallbackId: res['id']?.toString() ?? '');
    }
    throw const ApiException(
      statusCode: 500,
      message: 'Unexpected response when creating resident.',
    );
  }

  @override
  Future<void> updateResident(Resident resident) async {
    final backendUuid =
        Uri.encodeComponent(ResidentFixtures.toBackendUuid(resident.id));
    await _apiClient.patch('/patients/$backendUuid', body: {
      'avatar_url': resident.avatarUrl,
      'biography': resident.biography,
      'quote': resident.quote,
      'education': resident.education,
      'interests': resident.interests,
      'milestones': resident.milestones.map((m) => m.toJson()).toList(),
      'conditions': resident.conditions,
      'allergies': resident.allergies,
      'contacts': resident.contacts.map((c) => c.toJson()).toList(),
      if (resident.cognitiveCapability != null)
        'cognitive_capability': resident.cognitiveCapability,
      if (resident.physicalCapability != null)
        'physical_capability': resident.physicalCapability,
      if (resident.cognitiveStage != null)
        'cognitive_stage': resident.cognitiveStage,
      'motor_limitations': resident.motorLimitations,
    });
  }

  /// Maps a backend patient JSON payload to a [Resident].
  /// Never substitutes fixture data for real (non-demo) residents (FR-001a).
  Resident _mapPatientToResident(
    Map<String, dynamic> data, {
    required String fallbackId,
  }) {
    final uuid = data['id']?.toString() ?? fallbackId;
    final isDemo = data['is_demo'] as bool? ?? false;

    final fullName = (data['full_name']?.toString().trim().isNotEmpty == true)
        ? data['full_name'].toString().trim()
        : '${data['first_name'] ?? ''} ${data['last_name'] ?? ''}'.trim();

    int age = 0;
    if (data['date_of_birth'] != null) {
      final dob = DateTime.tryParse(data['date_of_birth'].toString());
      if (dob != null) {
        final now = DateTime.now();
        age = now.year -
            dob.year -
            ((now.month < dob.month ||
                    (now.month == dob.month && now.day < dob.day))
                ? 1
                : 0);
        if (age < 0) age = 0;
      }
    }

    final rawAvatar = data['avatar_url']?.toString() ?? '';
    final avatarUrl =
        rawAvatar.isNotEmpty ? _apiClient.resolveMediaUrl(rawAvatar) : '';

    final interests = (data['interests'] is List)
        ? (data['interests'] as List).map((e) => e.toString()).toList()
        : <String>[];
    final milestones = (data['milestones'] is List)
        ? (data['milestones'] as List)
            .whereType<Map<String, dynamic>>()
            .map(Milestone.fromJson)
            .toList()
        : <Milestone>[];
    final conditions = (data['conditions'] is List)
        ? (data['conditions'] as List).map((e) => e.toString()).toList()
        : <String>[];
    final allergies = (data['allergies'] is List)
        ? (data['allergies'] as List).map((e) => e.toString()).toList()
        : <String>[];
    final contacts = (data['contacts'] is List)
        ? (data['contacts'] as List)
            .whereType<Map<String, dynamic>>()
            .map(ContactPerson.fromJson)
            .toList()
        : <ContactPerson>[];

    final cognitiveCap = (data['cognitive_capability'] as String?)?.trim();
    final physicalCap = (data['physical_capability'] as String?)?.trim();
    final cognitiveStage = (data['cognitive_stage'] as String?)?.trim();
    final motorLimitations = (data['motor_limitations'] is List)
        ? (data['motor_limitations'] as List).map((e) => e.toString()).toList()
        : const <String>[];

    return Resident(
      id: uuid,
      name: fullName.isNotEmpty ? fullName : 'Resident',
      age: age,
      avatarUrl: avatarUrl,
      biography: data['biography']?.toString() ?? '',
      quote: data['quote']?.toString() ?? '',
      education: data['education']?.toString() ?? '',
      interests: interests,
      milestones: milestones,
      conditions: conditions,
      allergies: allergies,
      contacts: contacts,
      cognitiveCapability:
          (cognitiveCap != null && cognitiveCap.isNotEmpty) ? cognitiveCap : null,
      physicalCapability:
          (physicalCap != null && physicalCap.isNotEmpty) ? physicalCap : null,
      cognitiveStage: (cognitiveStage != null && cognitiveStage.isNotEmpty)
          ? cognitiveStage
          : null,
      motorLimitations: motorLimitations,
      accessSource: data['access_source']?.toString(),
      isDemo: isDemo,
    );
  }
}
