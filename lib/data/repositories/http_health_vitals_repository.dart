import '../../core/network/api_client.dart';
import '../../domain/entities/vital_sign.dart';
import '../fixtures/resident_fixtures.dart';
import 'health_vitals_repository.dart';

class HttpHealthVitalsRepository implements HealthVitalsRepository {
  final ApiClient _apiClient;
  final String? _vitalsTemplateId;

  HttpHealthVitalsRepository({
    required ApiClient apiClient,
    String? vitalsTemplateId,
  })  : _apiClient = apiClient,
        _vitalsTemplateId = vitalsTemplateId;

  @override
  Future<List<VitalSign>> getVitals(String residentId) async {
    final fixtureId = ResidentFixtures.toFixtureId(residentId);
    final patientUuid = Uri.encodeComponent(ResidentFixtures.toBackendUuid(residentId));
    final res = await _apiClient.get('/assessments/patient/$patientUuid');
    if (res is List) {
      final parsed = <VitalSign>[];
      for (final item in res) {
        if (item is Map<String, dynamic>) {
          final responses = item['responses'] as Map<String, dynamic>? ?? {};
          final templateType = item['template_type']?.toString() ?? '';
          if (!responses.containsKey('blood_pressure') &&
              templateType != 'vital_signs') {
            continue;
          }
          final rawTimestamp = item['recorded_at'] ??
              item['completed_at'] ??
              item['created_at'];
          final recordedBy = item['respondent_name']?.toString() ??
              responses['recorded_by']?.toString() ??
              'Clinical Staff';
          parsed.add(VitalSign(
            id: item['id']?.toString() ??
                'vit_${DateTime.now().millisecondsSinceEpoch}',
            residentId: fixtureId,
            timestamp: rawTimestamp != null
                ? (DateTime.tryParse(rawTimestamp.toString())?.toLocal() ??
                    DateTime.now())
                : DateTime.now(),
            bloodPressure:
                responses['blood_pressure']?.toString() ?? '120/80',
            heartRate:
                int.tryParse(responses['heart_rate']?.toString() ?? '72') ??
                    72,
            temperature: double.tryParse(
                    responses['temperature']?.toString() ?? '98.6') ??
                98.6,
            weight: double.tryParse(responses['weight']?.toString() ?? ''),
            mobilityLevel:
                responses['mobility']?.toString() ?? 'Independent',
            painLevel:
                int.tryParse(responses['pain_level']?.toString() ?? '0') ?? 0,
            recordedBy: recordedBy.isNotEmpty ? recordedBy : 'Clinical Staff',
            clinicalNotes: item['notes']?.toString(),
          ));
        }
      }
      return parsed;
    }
    return const [];
  }

  @override
  Future<VitalSign> recordVitals(String residentId, VitalSign vitals) async {
    final fixtureId = ResidentFixtures.toFixtureId(residentId);
    final patientUuid = ResidentFixtures.toBackendUuid(residentId);
    final res = await _apiClient.post(
      '/assessments',
      body: {
        'patient_id': patientUuid,
        'template_type': 'vital_signs',
        if (_vitalsTemplateId != null && _vitalsTemplateId.isNotEmpty)
          'template_id': _vitalsTemplateId,
        'respondent_type': 'caregiver',
        'respondent_name': vitals.recordedBy,
        'notes': vitals.clinicalNotes ?? 'Routine vital signs recorded.',
        'recorded_at': vitals.timestamp.toUtc().toIso8601String(),
        'responses': {
          'blood_pressure': vitals.bloodPressure,
          'heart_rate': vitals.heartRate,
          'temperature': vitals.temperature,
          'pain_level': vitals.painLevel,
          'recorded_by': vitals.recordedBy,
          if (vitals.weight != null) 'weight': vitals.weight,
          if (vitals.mobilityLevel != null) 'mobility': vitals.mobilityLevel,
        },
      },
    );
    final remoteId =
        (res is Map<String, dynamic> && res['id'] != null)
            ? res['id'].toString()
            : null;
    return remoteId != null
        ? vitals.copyWith(id: remoteId, residentId: fixtureId)
        : vitals.copyWith(residentId: fixtureId);
  }
}
