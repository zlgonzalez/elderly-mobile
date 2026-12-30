import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/config/app_config.dart';
import '../../core/network/api_client.dart';
import '../../domain/entities/caregiver_access.dart';
import 'http_caregiver_access_repository.dart';
import 'mock_caregiver_access_repository.dart';

/// Maps backend error codes to plain-language, non-clinical user messages (FR-025).
String mapCaregiverAccessError(Object error) {
  if (error is ApiException) {
    if (error.isNetworkError || error.isTimeout) {
      return "We couldn't reach the server. Your details are still here — tap Retry.";
    }
    switch (error.code) {
      case 'rate_limited':
        final secs = error.retryAfterSeconds ?? 60;
        return "You've made too many searches. Please try again in $secs seconds.";
      case 'approval_unavailable':
        return 'No family member is linked to approve requests yet. Ask a family member to register first.';
      case 'already_has_access':
        return 'This resident is already in your care.';
      case 'cooldown_active':
        final secs = error.retryAfterSeconds ?? 3600;
        if (secs < 3600) {
          final mins = (secs / 60).ceil().clamp(1, 59);
          return 'Your previous request was declined recently. You can request again in $mins ${mins == 1 ? 'minute' : 'minutes'}.';
        }
        final hours = (secs / 3600).ceil();
        return 'Your previous request was declined recently. You can request again in $hours ${hours == 1 ? 'hour' : 'hours'}.';
      case 'pending_limit_reached':
        final limit = (error.body?['limit'] as num?)?.toInt() ?? 5;
        return 'You already have $limit pending requests. Cancel one before sending another.';
      case 'already_decided':
        final by = error.body?['decided_by_name']?.toString();
        if (by != null && by.isNotEmpty) {
          return 'This request was already decided by $by.';
        }
        return 'This request has already been decided.';
      case 'expired':
        return 'This request has expired.';
      case 'invalid_lookup_token':
        return 'Your search session timed out. Please search again.';
      case 'not_demo_resident':
        return "This resident isn't available as a demo resident.";
      case 'idempotency_key_reuse':
        return 'Those details changed since your last attempt. Please tap Save again.';
      case 'forbidden':
        return "You don't have permission to perform this action.";
      default:
        return error.message.isNotEmpty
            ? error.message
            : 'Something went wrong. Please try again.';
    }
  }
  return 'Something went wrong. Please try again.';
}

abstract class CaregiverAccessRepository {
  Future<ResidentLookupResult> lookupResident({
    required String fullName,
    required String dateOfBirth,
  });

  Future<List<DemoResidentSummary>> listDemoResidents();

  Future<void> addDemoResident(String patientId);

  Future<CaregiverAccessRequest> createAccessRequest({
    required String lookupToken,
    String? statedRole,
    String? message,
  });

  Future<List<CaregiverAccessRequest>> listMyRequests({String? status});

  Future<CaregiverAccessRequest> cancelRequest(String requestId);

  Future<FamilyCaregiverAccessView> getFamilyCaregiverAccess(String patientId);

  Future<FamilyDecisionSummary> approveRequest(String requestId);

  Future<FamilyDecisionSummary> declineRequest(String requestId,
      {String? reason});

  Future<void> removeCaregiver(String patientId, String caregiverId,
      {String? reason});
}

final caregiverAccessRepositoryProvider =
    Provider<CaregiverAccessRepository>((ref) {
  final config = ref.watch(appConfigProvider);
  if (config.useMockData) {
    return MockCaregiverAccessRepository();
  }
  return HttpCaregiverAccessRepository(apiClient: ref.watch(apiClientProvider));
});
