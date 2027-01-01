import '../../core/network/api_client.dart';
import '../../domain/entities/caregiver_access.dart';
import 'caregiver_access_repository.dart';

class HttpCaregiverAccessRepository implements CaregiverAccessRepository {
  final ApiClient _apiClient;

  HttpCaregiverAccessRepository({required ApiClient apiClient})
      : _apiClient = apiClient;

  @override
  Future<ResidentLookupResult> lookupResident({
    required String fullName,
    required String dateOfBirth,
  }) async {
    final res = await _apiClient.post('/patients/lookup', body: {
      'full_name': fullName.trim(),
      'date_of_birth': dateOfBirth.trim(),
    });
    if (res is Map<String, dynamic>) {
      final parsed = ResidentLookupResult.fromJson(res);
      if (parsed.matched && parsed.resident != null) {
        final resolvedAvatar = parsed.resident!.avatarUrl.isNotEmpty
            ? _apiClient.resolveMediaUrl(parsed.resident!.avatarUrl)
            : '';
        return ResidentLookupResult(
          matched: true,
          resident: LookupResidentSummary(
            id: parsed.resident!.id,
            displayName: parsed.resident!.displayName,
            age: parsed.resident!.age,
            avatarUrl: resolvedAvatar,
            isDemo: parsed.resident!.isDemo,
          ),
          relationship: parsed.relationship,
          approvalAvailable: parsed.approvalAvailable,
          lookupToken: parsed.lookupToken,
        );
      }
      return parsed;
    }
    return const ResidentLookupResult.noMatch();
  }

  @override
  Future<List<DemoResidentSummary>> listDemoResidents() async {
    final res = await _apiClient.get('/patients/demo');
    if (res is Map<String, dynamic> && res['residents'] is List) {
      return (res['residents'] as List)
          .whereType<Map<String, dynamic>>()
          .map((item) {
        final d = DemoResidentSummary.fromJson(item);
        return DemoResidentSummary(
          id: d.id,
          displayName: d.displayName,
          age: d.age,
          avatarUrl:
              d.avatarUrl.isNotEmpty ? _apiClient.resolveMediaUrl(d.avatarUrl) : '',
          isDemo: d.isDemo,
          added: d.added,
        );
      }).toList();
    }
    return const [];
  }

  @override
  Future<void> addDemoResident(String patientId) async {
    final safeId = Uri.encodeComponent(patientId);
    await _apiClient.post('/patients/$safeId/demo-access');
  }

  @override
  Future<CaregiverAccessRequest> createAccessRequest({
    required String lookupToken,
    String? statedRole,
    String? message,
  }) async {
    final res = await _apiClient.post('/caregiver-access/requests', body: {
      'lookup_token': lookupToken,
      if (statedRole != null && statedRole.trim().isNotEmpty)
        'stated_role': statedRole.trim(),
      if (message != null && message.trim().isNotEmpty)
        'message': message.trim(),
    });
    if (res is Map<String, dynamic>) {
      return CaregiverAccessRequest.fromJson(res);
    }
    throw const ApiException(
      statusCode: 500,
      message: 'Unexpected response when creating access request.',
    );
  }

  @override
  Future<List<CaregiverAccessRequest>> listMyRequests({String? status}) async {
    final res = await _apiClient.get(
      '/caregiver-access/requests',
      queryParameters:
          (status != null && status.isNotEmpty) ? {'status': status} : null,
    );
    if (res is Map<String, dynamic> && res['requests'] is List) {
      return (res['requests'] as List)
          .whereType<Map<String, dynamic>>()
          .map(CaregiverAccessRequest.fromJson)
          .toList();
    }
    return const [];
  }

  @override
  Future<CaregiverAccessRequest> cancelRequest(String requestId) async {
    final safeId = Uri.encodeComponent(requestId);
    final res =
        await _apiClient.post('/caregiver-access/requests/$safeId/cancel');
    if (res is Map<String, dynamic>) {
      return CaregiverAccessRequest.fromJson(res);
    }
    throw const ApiException(
      statusCode: 500,
      message: 'Unexpected response when cancelling request.',
    );
  }

  @override
  Future<FamilyCaregiverAccessView> getFamilyCaregiverAccess(
      String patientId) async {
    final safeId = Uri.encodeComponent(patientId);
    final res = await _apiClient.get('/patients/$safeId/caregiver-access');
    if (res is Map<String, dynamic>) {
      return FamilyCaregiverAccessView.fromJson(res);
    }
    return const FamilyCaregiverAccessView();
  }

  @override
  Future<FamilyDecisionSummary> approveRequest(String requestId) async {
    final safeId = Uri.encodeComponent(requestId);
    final res =
        await _apiClient.post('/caregiver-access/requests/$safeId/approve');
    if (res is Map<String, dynamic>) {
      return FamilyDecisionSummary.fromJson(res);
    }
    return FamilyDecisionSummary(id: requestId, status: 'approved');
  }

  @override
  Future<FamilyDecisionSummary> declineRequest(
    String requestId, {
    String? reason,
  }) async {
    final safeId = Uri.encodeComponent(requestId);
    final res = await _apiClient.post(
      '/caregiver-access/requests/$safeId/decline',
      body: (reason != null && reason.trim().isNotEmpty)
          ? {'reason': reason.trim()}
          : null,
    );
    if (res is Map<String, dynamic>) {
      return FamilyDecisionSummary.fromJson(res);
    }
    return FamilyDecisionSummary(id: requestId, status: 'declined');
  }

  @override
  Future<void> removeCaregiver(
    String patientId,
    String caregiverId, {
    String? reason,
  }) async {
    final safePatientId = Uri.encodeComponent(patientId);
    final safeCaregiverId = Uri.encodeComponent(caregiverId);
    final payload = RemoveCaregiverInput(reason: reason).toJson();
    await _apiClient.delete(
      '/patients/$safePatientId/caregivers/$safeCaregiverId',
      body: payload,
    );
  }
}
