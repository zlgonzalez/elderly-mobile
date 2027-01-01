import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/config/app_config.dart';
import '../../core/network/api_client.dart';
import '../../domain/entities/care_task.dart';
import '../../domain/entities/regimen_plan.dart';
import '../../domain/entities/resident.dart';
import '../../presentation/auth/auth_provider.dart';
import 'http_care_tasks_repository.dart';
import 'mock_care_tasks_repository.dart';

/// Exception thrown when a clinical safety gate, low-score confirmation gate,
/// or backend validation rejects a regimen operation.
class RegimenGateException implements Exception {
  final int statusCode;
  final String message;

  const RegimenGateException(this.statusCode, this.message);

  @override
  String toString() => message;
}

// [MICROSERVICE_INTEGRATION_POINT]: ActivityService - Activities & Tasks API
// Contract: GET /api/v1/activities/agenda/today?patient_id={uuid}
// Contract: GET /api/v1/family/feed?patient_id={uuid}
// Contract: POST /api/v1/activities/plan/generate
// Contract: POST /api/v1/activities/plan/{planId}/refine
// Contract: POST /api/v1/activities/plan/{planId}/apply
// Contract: PATCH /api/v1/activities/{taskId}/status
abstract class CareTasksRepository {
  Future<List<CareTask>> getTasks(String residentId);
  Future<CareTask> createTask(String residentId, CareTask task);
  Future<CareTask> updateTaskStatus({
    required String residentId,
    required String taskId,
    required TaskStatus status,
    String? completedBy,
    String? note,
    String? skipReason,
  });
  Future<RegimenPlan> generateWeeklyRegimen({
    required Resident resident,
    DateTime? weekStartDate,
    String? refinementInstruction,
    bool autoApply = false,
    bool forceBaseline = false,
  });
  Future<RegimenPlan> refineRegimen({
    required String residentId,
    required String planId,
    required String instruction,
    DateTime? weekStartDate,
  });
  Future<RegimenPlan> applyRegimen({
    required String residentId,
    required String planId,
    DateTime? weekStartDate,
    bool acknowledgeLowScore = false,
  });
  Future<RegimenBatchJob> enqueueWeeklyRegimen({
    required Resident resident,
    DateTime? weekStartDate,
    String? refinementInstruction,
    bool autoApply = false,
  });
  Future<RegimenBatchJob> enqueueRefinement({
    required String residentId,
    required String planId,
    required String instruction,
    DateTime? weekStartDate,
  });
  Future<RegimenBatchJob?> getActiveBatchJob(String residentId);
  Future<RegimenBatchJob> getBatchJob(String residentId, String jobId);
  Future<RegimenBatchJob> cancelBatchJob(String residentId, String jobId);
  Future<RegimenBatchJob> dismissBatchJob(String residentId, String jobId);
  Future<RegimenPlan> applyImmediateBaseline({
    required Resident resident,
    DateTime? weekStartDate,
    bool autoApply = true,
  });
}

final careTasksRepositoryProvider = Provider<CareTasksRepository>((ref) {
  ref.watch(authProvider.select((s) => s.user?.id));
  final config = ref.watch(appConfigProvider);
  if (config.useMockData) {
    return MockCareTasksRepository();
  }
  return HttpCareTasksRepository(apiClient: ref.watch(apiClientProvider));
});
