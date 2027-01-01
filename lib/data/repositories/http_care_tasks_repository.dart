import 'package:flutter/foundation.dart';
import '../../core/config/app_config.dart';
import '../../core/network/api_client.dart';
import '../../domain/entities/care_task.dart';
import '../../domain/entities/regimen_plan.dart';
import '../../domain/entities/resident.dart';
import '../fixtures/resident_fixtures.dart';
import 'care_tasks_repository.dart';

class QueuedStatusRetry {
  final String residentId;
  final String taskId;
  final TaskStatus status;
  final String? note;
  final String? skipReason;
  final int attemptCount;
  final DateTime queuedAt;

  QueuedStatusRetry({
    required this.residentId,
    required this.taskId,
    required this.status,
    this.note,
    this.skipReason,
    this.attemptCount = 0,
    DateTime? queuedAt,
  }) : queuedAt = queuedAt ?? DateTime.now();

  QueuedStatusRetry incrementAttempt() => QueuedStatusRetry(
        residentId: residentId,
        taskId: taskId,
        status: status,
        note: note,
        skipReason: skipReason,
        attemptCount: attemptCount + 1,
        queuedAt: queuedAt,
      );
}

class HttpCareTasksRepository implements CareTasksRepository {
  static const int _maxRetryAttempts = 5;
  static const Duration _maxRetryAge = Duration(minutes: 15);

  final ApiClient _apiClient;
  final List<QueuedStatusRetry> _retryQueue = [];
  final Map<String, Future<CareTask>> _inFlightStatusUpdates = {};
  Future<void>? _flushInFlight;
  int _cacheEpoch = 0;

  HttpCareTasksRepository({required ApiClient apiClient})
      : _apiClient = apiClient;

  List<QueuedStatusRetry> get pendingRetryQueue =>
      List.unmodifiable(_retryQueue);

  void resetLocalCache({String? residentId}) {
    _cacheEpoch++;
    if (residentId != null) {
      final fixtureId = ResidentFixtures.toFixtureId(residentId);
      _retryQueue.removeWhere((q) => q.residentId == fixtureId);
      return;
    }
    _retryQueue.clear();
  }

  bool _isPermanentClientError(Object error) {
    if (error is ApiException) {
      return error.statusCode >= 400 &&
          error.statusCode < 500 &&
          error.statusCode != 408 &&
          error.statusCode != 429;
    }
    return false;
  }

  void _enqueueRetry(QueuedStatusRetry entry) {
    _retryQueue.removeWhere(
      (q) => q.residentId == entry.residentId && q.taskId == entry.taskId,
    );
    _retryQueue.add(entry);
  }

  Future<void> flushPendingStatusRetries() {
    if (_flushInFlight != null) {
      return _flushInFlight!;
    }
    if (_retryQueue.isEmpty) {
      return Future.value();
    }
    final future = _doFlushRetries();
    _flushInFlight = future;
    return future.whenComplete(() {
      if (identical(_flushInFlight, future)) {
        _flushInFlight = null;
      }
    });
  }

  Future<void> _doFlushRetries() async {
    final epochAtStart = _cacheEpoch;
    while (_retryQueue.isNotEmpty) {
      if (_cacheEpoch != epochAtStart) break;
      final now = DateTime.now();
      final pending = List<QueuedStatusRetry>.from(_retryQueue);
      _retryQueue.clear();
      var failedCount = 0;
      for (final entry in pending) {
        if (_cacheEpoch != epochAtStart) break;
        if (entry.attemptCount >= _maxRetryAttempts ||
            now.difference(entry.queuedAt) > _maxRetryAge) {
          continue;
        }
        try {
          await _sendPatchStatus(entry);
        } catch (e) {
          if (_cacheEpoch != epochAtStart || _isPermanentClientError(e)) {
            if (kDebugMode) {
              debugPrint(
                  '[HttpCareTasksRepository] dropping status retry for ${entry.taskId}: $e');
            }
            continue;
          }
          final nextEntry = entry.incrementAttempt();
          if (nextEntry.attemptCount >= _maxRetryAttempts) {
            continue;
          }
          // Preserve newer status queued while this flush was in flight.
          final hasNewer = _retryQueue.any(
            (q) => q.residentId == entry.residentId && q.taskId == entry.taskId,
          );
          if (!hasNewer) {
            _retryQueue.add(nextEntry);
          }
          failedCount++;
        }
      }
      if (failedCount > 0) {
        break;
      }
    }
  }

  @override
  Future<List<CareTask>> getTasks(String residentId) async {
    await flushPendingStatusRetries();
    final fixtureId = ResidentFixtures.toFixtureId(residentId);
    final patientUuid = ResidentFixtures.toBackendUuid(residentId);
    try {
      final agendaRes = await _apiClient.get(
        '/activities/agenda/today',
        queryParameters: {'patient_id': patientUuid},
      );

      if (agendaRes is List) {
        return agendaRes
            .map((json) =>
                _mapActivityItemToTask(json as Map<String, dynamic>, fixtureId))
            .toList();
      }
    } on ApiException catch (e) {
      if (e.statusCode != 404) rethrow;
      if (kDebugMode) {
        debugPrint(
            '[HttpCareTasksRepository] /activities/agenda/today returned 404, trying family feed');
      }
    }

    final feedRes = await _apiClient.get(
      '/family/feed',
      queryParameters: {'patient_id': patientUuid},
    );

    if (feedRes is List) {
      return feedRes
          .map((json) =>
              _mapActivityItemToTask(json as Map<String, dynamic>, fixtureId))
          .toList();
    }
    return const [];
  }

  @override
  Future<CareTask> createTask(String residentId, CareTask task) async {
    final fixtureId = ResidentFixtures.toFixtureId(residentId);
    final patientUuid = ResidentFixtures.toBackendUuid(residentId);
    final area = task.category == TaskCategory.physical
        ? 'Physical'
        : task.category == TaskCategory.social
            ? 'Social'
            : task.category == TaskCategory.purposeful
                ? 'Functional'
                : 'Cognitive';
    final res = await _apiClient.post(
      '/activities/items',
      body: {
        'patient_id': patientUuid,
        'title': task.title,
        'description': task.description,
        'montessori_area': area,
        'goal': task.completionNote ?? task.description,
        if (task.montessoriDomain != null &&
            task.montessoriDomain!.trim().isNotEmpty)
          'montessori_domain': task.montessoriDomain!.trim(),
        if (task.materials.isNotEmpty) 'materials': task.materials,
        if (task.materialsTraySetup != null &&
            task.materialsTraySetup!.trim().isNotEmpty)
          'materials_tray_setup': task.materialsTraySetup!.trim(),
        if (task.steps.isNotEmpty) 'steps': task.steps,
        if (task.scriptPrompt != null && task.scriptPrompt!.trim().isNotEmpty)
          'script_prompt': task.scriptPrompt!.trim(),
        if (task.dignityTip != null && task.dignityTip!.trim().isNotEmpty)
          'dignity_tip': task.dignityTip!.trim(),
        if (task.historicalConnection != null &&
            task.historicalConnection!.trim().isNotEmpty)
          'historical_connection': task.historicalConnection!.trim(),
        if (task.safetyComfort != null &&
            task.safetyComfort!.trim().isNotEmpty)
          'safety_comfort': task.safetyComfort!.trim(),
      },
    );
    if (res is Map<String, dynamic>) {
      final mapped = _mapActivityItemToTask(res, fixtureId);
      return mapped.copyWith(
        time: task.time,
        category: task.category,
        generationSource: 'manual',
        materials: mapped.materials.isNotEmpty ? mapped.materials : task.materials,
        materialsTraySetup:
            (mapped.materialsTraySetup?.trim().isNotEmpty ?? false)
                ? mapped.materialsTraySetup
                : task.materialsTraySetup,
        steps: mapped.steps.isNotEmpty ? mapped.steps : task.steps,
        scriptPrompt: (mapped.scriptPrompt?.trim().isNotEmpty ?? false)
            ? mapped.scriptPrompt
            : task.scriptPrompt,
        dignityTip: (mapped.dignityTip?.trim().isNotEmpty ?? false)
            ? mapped.dignityTip
            : task.dignityTip,
        historicalConnection:
            (mapped.historicalConnection?.trim().isNotEmpty ?? false)
                ? mapped.historicalConnection
                : task.historicalConnection,
        safetyComfort: (mapped.safetyComfort?.trim().isNotEmpty ?? false)
            ? mapped.safetyComfort
            : task.safetyComfort,
        montessoriDomain: (mapped.montessoriDomain?.trim().isNotEmpty ?? false)
            ? mapped.montessoriDomain
            : task.montessoriDomain,
      );
    }
    throw const ApiException(
      statusCode: 500,
      message: 'Unexpected response while creating care task.',
    );
  }

  @override
  Future<CareTask> updateTaskStatus({
    required String residentId,
    required String taskId,
    required TaskStatus status,
    String? completedBy,
    String? note,
    String? skipReason,
  }) async {
    final fixtureId = ResidentFixtures.toFixtureId(residentId);
    final lockKey = '$fixtureId:$taskId';
    final previous = _inFlightStatusUpdates[lockKey];

    Future<CareTask> runUpdate() async {
      if (previous != null) {
        try {
          await previous;
        } catch (_) {}
      }
      final isUuid = taskId.contains('-');
      if (isUuid) {
        final req = QueuedStatusRetry(
          residentId: fixtureId,
          taskId: taskId,
          status: status,
          note: note,
          skipReason: skipReason,
        );
        final epochAtUpdate = _cacheEpoch;
        // Drop any superseded queued update for this task BEFORE flushing older retries.
        _retryQueue.removeWhere(
          (q) => q.residentId == fixtureId && q.taskId == taskId,
        );
        try {
          await flushPendingStatusRetries();
          final res = await _sendPatchStatus(req);
          _retryQueue.removeWhere(
            (q) => q.residentId == fixtureId && q.taskId == taskId,
          );
          if (res is Map<String, dynamic>) {
            return _mapActivityItemToTask(res, fixtureId).copyWith(
              status: status,
              completedBy: completedBy,
              completionNote: note,
              skipReason: skipReason,
            );
          }
        } on ApiException catch (e) {
          if (_isPermanentClientError(e)) {
            throw RegimenGateException(e.statusCode, e.message);
          }
          if (_cacheEpoch == epochAtUpdate) {
            _enqueueRetry(req);
          }
          if (kDebugMode) {
            debugPrint(
                '[HttpCareTasksRepository] updateStatus queued for retry: $e');
          }
          rethrow;
        }
      }

      throw const ApiException(
        statusCode: 400,
        message: 'Unable to update task status on server.',
      );
    }

    final future = runUpdate();
    _inFlightStatusUpdates[lockKey] = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlightStatusUpdates[lockKey], future)) {
        _inFlightStatusUpdates.remove(lockKey);
      }
    }
  }

  Future<dynamic> _sendPatchStatus(QueuedStatusRetry entry) async {
    final statusStr = entry.status == TaskStatus.completed
        ? 'completed'
        : entry.status == TaskStatus.skipped
            ? 'skipped'
            : 'pending';
    return _apiClient.patch(
      '/activities/${Uri.encodeComponent(entry.taskId)}/status',
      body: {
        'status': statusStr,
        if (entry.note != null && entry.note!.isNotEmpty)
          'completion_note': entry.note,
        if (entry.skipReason != null && entry.skipReason!.isNotEmpty)
          'skip_reason': entry.skipReason,
      },
    );
  }

  @override
  Future<RegimenPlan> generateWeeklyRegimen({
    required Resident resident,
    DateTime? weekStartDate,
    String? refinementInstruction,
    bool autoApply = false,
    bool forceBaseline = false,
  }) async {
    final fixtureId = ResidentFixtures.toFixtureId(resident.id);
    final patientUuid = ResidentFixtures.toBackendUuid(resident.id);
    final start = (weekStartDate ?? DateTime.now().toUtc())
        .toIso8601String()
        .substring(0, 10);

    try {
      final res = await _apiClient.post(
        '/activities/plan/generate',
        timeout: AppConfig.regimenRequestTimeout,
        body: {
          'patient_id': patientUuid,
          'week_start_date': start,
          if (resident.cognitiveCapability != null)
            'cognitive_capability': resident.cognitiveCapability,
          if (resident.physicalCapability != null)
            'physical_capability': resident.physicalCapability,
          if (resident.cognitiveStage != null)
            'cognitive_stage': resident.cognitiveStage,
          if (resident.motorLimitations.isNotEmpty)
            'motor_limitations': resident.motorLimitations,
          if (refinementInstruction != null && refinementInstruction.isNotEmpty)
            'refinement_instruction': refinementInstruction,
          'auto_apply': autoApply,
          'force_baseline': forceBaseline,
        },
      );
      if (res is Map<String, dynamic>) {
        return _mapPlanResponse(res, fixtureId);
      }
      throw const RegimenGateException(
        502,
        'Unexpected response generating regimen.',
      );
    } on ApiException catch (e) {
      throw RegimenGateException(e.statusCode, e.message);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[HttpCareTasksRepository] generateWeeklyRegimen error: $e');
      }
      throw const RegimenGateException(
        503,
        'Unable to reach care service to generate regimen. Please try again.',
      );
    }
  }

  @override
  Future<RegimenPlan> refineRegimen({
    required String residentId,
    required String planId,
    required String instruction,
    DateTime? weekStartDate,
  }) async {
    final fixtureId = ResidentFixtures.toFixtureId(residentId);
    try {
      final res = await _apiClient.post(
        '/activities/plan/${Uri.encodeComponent(planId)}/refine',
        timeout: AppConfig.regimenRequestTimeout,
        body: {
          'refinement_instruction': instruction,
          if (weekStartDate != null)
            'week_start_date':
                weekStartDate.toIso8601String().substring(0, 10),
        },
      );
      if (res is Map<String, dynamic>) {
        return _mapPlanResponse(res, fixtureId);
      }
      throw const RegimenGateException(502, 'Unexpected response refining regimen.');
    } on ApiException catch (e) {
      throw RegimenGateException(e.statusCode, e.message);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[HttpCareTasksRepository] refineRegimen error: $e');
      }
      throw const RegimenGateException(
        503,
        'Unable to reach care service to refine regimen. Please try again.',
      );
    }
  }

  @override
  Future<RegimenPlan> applyRegimen({
    required String residentId,
    required String planId,
    DateTime? weekStartDate,
    bool acknowledgeLowScore = false,
  }) async {
    final fixtureId = ResidentFixtures.toFixtureId(residentId);
    try {
      final res = await _apiClient.post(
        '/activities/plan/${Uri.encodeComponent(planId)}/apply',
        body: {
          if (weekStartDate != null)
            'week_start_date':
                weekStartDate.toIso8601String().substring(0, 10),
          'acknowledge_low_score': acknowledgeLowScore,
        },
      );
      if (res is Map<String, dynamic>) {
        return _mapPlanResponse(res, fixtureId);
      }
      throw const RegimenGateException(502, 'Unexpected response applying regimen.');
    } on ApiException catch (e) {
      throw RegimenGateException(e.statusCode, e.message);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[HttpCareTasksRepository] applyRegimen error: $e');
      }
      throw const RegimenGateException(
        503,
        'Unable to reach care service to apply regimen. Please try again.',
      );
    }
  }

  @override
  Future<RegimenBatchJob> enqueueWeeklyRegimen({
    required Resident resident,
    DateTime? weekStartDate,
    String? refinementInstruction,
    bool autoApply = false,
  }) async {
    final fixtureId = ResidentFixtures.toFixtureId(resident.id);
    final patientUuid = ResidentFixtures.toBackendUuid(resident.id);
    final start = (weekStartDate ?? DateTime.now().toUtc())
        .toIso8601String()
        .substring(0, 10);

    try {
      final res = await _apiClient.post(
        '/activities/plan/jobs',
        timeout: AppConfig.batchRequestTimeout,
        body: {
          'patient_id': patientUuid,
          'week_start_date': start,
          if (resident.cognitiveCapability != null)
            'cognitive_capability': resident.cognitiveCapability,
          if (resident.physicalCapability != null)
            'physical_capability': resident.physicalCapability,
          if (resident.cognitiveStage != null)
            'cognitive_stage': resident.cognitiveStage,
          if (resident.motorLimitations.isNotEmpty)
            'motor_limitations': resident.motorLimitations,
          if (refinementInstruction != null && refinementInstruction.isNotEmpty)
            'refinement_instruction': refinementInstruction,
          'auto_apply': autoApply,
        },
      );
      if (res is Map<String, dynamic>) {
        return _mapBatchJobResponse(res, fixtureId);
      }
      throw const RegimenGateException(502, 'Unexpected response queueing regimen job.');
    } on ApiException catch (e) {
      if (e.statusCode == 409) {
        final activeRaw = e.body?['active_job'];
        final activeJob = activeRaw is Map<String, dynamic>
            ? _mapBatchJobResponse(activeRaw, fixtureId)
            : null;
        throw RegimenBatchConflictException(e.message, activeJob: activeJob);
      }
      throw RegimenGateException(e.statusCode, e.message);
    } catch (e) {
      if (e is RegimenBatchConflictException) rethrow;
      if (kDebugMode) {
        debugPrint('[HttpCareTasksRepository] enqueueWeeklyRegimen error: $e');
      }
      throw const RegimenGateException(
        503,
        'Unable to reach care service to queue regimen. Please try again.',
      );
    }
  }

  @override
  Future<RegimenBatchJob> enqueueRefinement({
    required String residentId,
    required String planId,
    required String instruction,
    DateTime? weekStartDate,
  }) async {
    final fixtureId = ResidentFixtures.toFixtureId(residentId);
    try {
      final res = await _apiClient.post(
        '/activities/plan/${Uri.encodeComponent(planId)}/refine/jobs',
        timeout: AppConfig.batchRequestTimeout,
        body: {
          'refinement_instruction': instruction,
          if (weekStartDate != null)
            'week_start_date': weekStartDate.toIso8601String().substring(0, 10),
        },
      );
      if (res is Map<String, dynamic>) {
        return _mapBatchJobResponse(res, fixtureId);
      }
      throw const RegimenGateException(502, 'Unexpected response queueing refinement job.');
    } on ApiException catch (e) {
      if (e.statusCode == 409) {
        final activeRaw = e.body?['active_job'];
        final activeJob = activeRaw is Map<String, dynamic>
            ? _mapBatchJobResponse(activeRaw, fixtureId)
            : null;
        throw RegimenBatchConflictException(e.message, activeJob: activeJob);
      }
      throw RegimenGateException(e.statusCode, e.message);
    } catch (e) {
      if (e is RegimenBatchConflictException) rethrow;
      if (kDebugMode) {
        debugPrint('[HttpCareTasksRepository] enqueueRefinement error: $e');
      }
      throw const RegimenGateException(
        503,
        'Unable to reach care service to queue refinement. Please try again.',
      );
    }
  }

  @override
  Future<RegimenBatchJob?> getActiveBatchJob(String residentId) async {
    final fixtureId = ResidentFixtures.toFixtureId(residentId);
    final patientUuid = ResidentFixtures.toBackendUuid(residentId);
    final res = await _apiClient.get(
      '/activities/plan/jobs/active',
      queryParameters: {'patient_id': patientUuid},
    );
    if (res is Map<String, dynamic>) {
      final rawJob = res['job'];
      if (rawJob is Map<String, dynamic>) {
        final job = _mapBatchJobResponse(rawJob, fixtureId);
        return _hydrateCompletedPlanIfMissing(job, fixtureId);
      }
      return null;
    }
    return null;
  }

  @override
  Future<RegimenBatchJob> getBatchJob(String residentId, String jobId) async {
    final fixtureId = ResidentFixtures.toFixtureId(residentId);
    final res = await _apiClient.get(
      '/activities/plan/jobs/${Uri.encodeComponent(jobId)}',
    );
    if (res is Map<String, dynamic>) {
      final job = _mapBatchJobResponse(res, fixtureId);
      return _hydrateCompletedPlanIfMissing(job, fixtureId);
    }
    throw const RegimenGateException(502, 'Unexpected batch job response.');
  }

  Future<RegimenBatchJob> _hydrateCompletedPlanIfMissing(
    RegimenBatchJob job,
    String fixtureId,
  ) async {
    if (!job.isCompleted ||
        job.plan != null ||
        job.planId == null ||
        job.planId!.isEmpty) {
      return job;
    }
    try {
      final planRes = await _apiClient.get(
        '/activities/plan/${Uri.encodeComponent(job.planId!)}',
      );
      if (planRes is Map<String, dynamic>) {
        return job.copyWith(plan: _mapPlanResponse(planRes, fixtureId));
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint(
          '[HttpCareTasksRepository] Failed to hydrate completed plan ${job.planId}: $e',
        );
      }
    }
    return job;
  }

  @override
  Future<RegimenBatchJob> cancelBatchJob(String residentId, String jobId) async {
    final fixtureId = ResidentFixtures.toFixtureId(residentId);
    try {
      final res = await _apiClient.post(
        '/activities/plan/jobs/${Uri.encodeComponent(jobId)}/cancel',
        timeout: AppConfig.batchRequestTimeout,
      );
      if (res is Map<String, dynamic>) {
        return _mapBatchJobResponse(res, fixtureId);
      }
      throw const RegimenGateException(502, 'Unexpected cancel response.');
    } on ApiException catch (e) {
      throw RegimenGateException(e.statusCode, e.message);
    }
  }

  @override
  Future<RegimenBatchJob> dismissBatchJob(String residentId, String jobId) async {
    final fixtureId = ResidentFixtures.toFixtureId(residentId);
    try {
      final res = await _apiClient.post(
        '/activities/plan/jobs/${Uri.encodeComponent(jobId)}/dismiss',
        timeout: AppConfig.batchRequestTimeout,
      );
      if (res is Map<String, dynamic>) {
        return _mapBatchJobResponse(res, fixtureId);
      }
      throw const RegimenGateException(502, 'Unexpected dismiss response.');
    } on ApiException catch (e) {
      throw RegimenGateException(e.statusCode, e.message);
    }
  }

  @override
  Future<RegimenPlan> applyImmediateBaseline({
    required Resident resident,
    DateTime? weekStartDate,
    bool autoApply = true,
  }) async {
    final fixtureId = ResidentFixtures.toFixtureId(resident.id);
    final patientUuid = ResidentFixtures.toBackendUuid(resident.id);
    final start = (weekStartDate ?? DateTime.now().toUtc())
        .toIso8601String()
        .substring(0, 10);
    try {
      final res = await _apiClient.post(
        '/activities/plan/baseline',
        timeout: AppConfig.batchRequestTimeout,
        body: {
          'patient_id': patientUuid,
          'week_start_date': start,
          'auto_apply': autoApply,
        },
      );
      if (res is Map<String, dynamic>) {
        return _mapPlanResponse(res, fixtureId);
      }
      throw const RegimenGateException(502, 'Unexpected baseline response.');
    } on ApiException catch (e) {
      throw RegimenGateException(e.statusCode, e.message);
    }
  }

  RegimenBatchJob _mapBatchJobResponse(
    Map<String, dynamic> json,
    String fixtureId,
  ) {
    final rawPlan = json['plan'];
    final mappedPlan = rawPlan is Map<String, dynamic>
        ? _mapPlanResponse(rawPlan, fixtureId)
        : null;
    return RegimenBatchJob.fromJson(
      json,
      residentId: fixtureId,
      mappedPlan: mappedPlan,
    );
  }

  RegimenPlan _mapPlanResponse(Map<String, dynamic> json, String fixtureId) {
    final rawItems = (json['items'] as List<dynamic>?) ?? const [];
    final mappedItems = <CareTask>[];
    for (final it in rawItems) {
      if (it is! Map<String, dynamic>) continue;
      try {
        mappedItems.add(_mapActivityItemToTask(it, fixtureId));
      } catch (e) {
        if (kDebugMode) {
          debugPrint('[HttpCareTasksRepository] Skipping malformed plan item: $e');
        }
      }
    }
    return RegimenPlan.fromJson(
      json,
      residentId: fixtureId,
      mappedItems: mappedItems,
    );
  }

  CareTask _mapActivityItemToTask(
      Map<String, dynamic> json, String residentId) {
    final id = json['id']?.toString() ??
        'task_${DateTime.now().millisecondsSinceEpoch}';
    final title = json['title']?.toString() ?? 'Care Task';
    final description =
        json['description']?.toString() ?? json['goal']?.toString() ?? '';
    final statusStr = (json['status']?.toString() ?? 'pending').toLowerCase();

    TaskStatus status;
    if (statusStr == 'completed') {
      status = TaskStatus.completed;
    } else if (statusStr == 'missed' || statusStr == 'skipped') {
      status = TaskStatus.skipped;
    } else {
      status = TaskStatus.pending;
    }

    final domainOrArea = json['montessori_domain']?.toString().isNotEmpty == true
        ? json['montessori_domain']?.toString()
        : json['montessori_area']?.toString();
    final category = MontessoriTaxonomyMapper.toTaskCategory(domainOrArea);

    String timeStr = '10:00 AM';
    if (json['scheduled_time'] != null) {
      final dt = DateTime.tryParse(json['scheduled_time'].toString());
      if (dt != null) {
        final hour = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
        final minute = dt.minute.toString().padLeft(2, '0');
        final ampm = dt.hour >= 12 ? 'PM' : 'AM';
        timeStr = '$hour:$minute $ampm';
      }
    }

    final dayOffset = (json['day_offset'] as num?)?.toInt();

    return CareTask(
      id: id,
      residentId: residentId,
      planId: json['plan_id']?.toString(),
      dayNumber: dayOffset != null ? dayOffset + 1 : null,
      title: title,
      description: description,
      time: timeStr,
      category: category,
      status: status,
      completedBy: json['completed_by']?.toString(),
      completionNote: json['completion_note']?.toString(),
      skipReason: json['skip_reason']?.toString(),
      materials: (json['materials'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      materialsTraySetup: json['materials_tray_setup']?.toString(),
      steps: (json['steps'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      scriptPrompt: json['script_prompt']?.toString(),
      dignityTip: json['dignity_tip']?.toString(),
      historicalConnection: json['historical_connection']?.toString(),
      safetyComfort: json['safety_comfort']?.toString(),
      montessoriDomain: domainOrArea,
      generationSource: json['generation_source']?.toString(),
    );
  }
}
