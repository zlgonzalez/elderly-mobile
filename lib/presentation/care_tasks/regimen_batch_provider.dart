import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/config/app_config.dart';
import '../../core/network/api_client.dart';
import '../../data/fixtures/resident_fixtures.dart';
import '../../data/repositories/care_tasks_repository.dart';
import '../../domain/entities/regimen_plan.dart';
import '../../domain/entities/resident.dart';
import '../auth/auth_provider.dart';
import '../family_portal/resident_provider.dart';
import 'care_tasks_provider.dart';

class RegimenBatchCompletionEvent {
  final int eventId;
  final String residentId;
  final RegimenBatchJob job;

  const RegimenBatchCompletionEvent({
    required this.eventId,
    required this.residentId,
    required this.job,
  });
}

class RegimenBatchState {
  final Map<String, RegimenBatchJob?> jobsByResident;
  final bool isSubmitting;
  final String? lastError;
  final RegimenBatchCompletionEvent? lastCompletionEvent;

  const RegimenBatchState({
    this.jobsByResident = const {},
    this.isSubmitting = false,
    this.lastError,
    this.lastCompletionEvent,
  });

  RegimenBatchJob? jobForResident(String residentId) {
    final key = ResidentFixtures.toFixtureId(residentId);
    return jobsByResident[key];
  }

  bool hasActiveJobFor(String residentId) =>
      jobForResident(residentId)?.isActive ?? false;

  bool get hasAnyActiveJob =>
      jobsByResident.values.any((job) => job != null && job.isActive);

  RegimenBatchState copyWith({
    Map<String, RegimenBatchJob?>? jobsByResident,
    bool? isSubmitting,
    String? lastError,
    bool clearError = false,
    RegimenBatchCompletionEvent? lastCompletionEvent,
  }) {
    return RegimenBatchState(
      jobsByResident: jobsByResident ?? this.jobsByResident,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      lastError: clearError ? null : (lastError ?? this.lastError),
      lastCompletionEvent: lastCompletionEvent ?? this.lastCompletionEvent,
    );
  }
}

class RegimenBatchNotifier extends StateNotifier<RegimenBatchState> {
  final CareTasksRepository _repository;
  final Ref _ref;
  final Duration _pollInterval;
  Timer? _pollTimer;
  bool _isPaused = false;
  int _eventSeq = 0;
  final Map<String, int> _residentOpVersion = {};
  final Set<String> _pollingResidents = {};

  RegimenBatchNotifier(
    this._repository,
    this._ref, {
    Duration? pollInterval,
  })  : _pollInterval = pollInterval ?? AppConfig.batchPollInterval,
        super(const RegimenBatchState());

  int _bumpVersion(String key) =>
      _residentOpVersion[key] = (_residentOpVersion[key] ?? 0) + 1;

  int _currentVersion(String key) => _residentOpVersion[key] ?? 0;

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  void pausePolling() {
    _isPaused = true;
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  void resumePolling() {
    _isPaused = false;
    _syncPollingTimer();
  }

  void _syncPollingTimer() {
    if (!mounted) return;
    if (!_isPaused && state.hasAnyActiveJob) {
      _pollTimer ??= Timer.periodic(_pollInterval, (_) => pollActiveJobs());
    } else {
      _pollTimer?.cancel();
      _pollTimer = null;
    }
  }

  Future<void> pollActiveJobs() async {
    if (!mounted || _isPaused) return;
    final activeResidentIds = state.jobsByResident.entries
        .where((e) => e.value != null && e.value!.isActive)
        .map((e) => e.key)
        .toList();
    for (final residentId in activeResidentIds) {
      await refreshActiveJob(residentId);
    }
  }

  Future<void> refreshActiveJob(String residentId) async {
    final key = ResidentFixtures.toFixtureId(residentId);
    if (_pollingResidents.contains(key)) return;
    _pollingResidents.add(key);
    final versionAtStart = _currentVersion(key);
    final previous = state.jobsByResident[key];
    try {
      var fetched = await _repository.getActiveBatchJob(key);
      if (previous != null &&
          previous.isActive &&
          (fetched == null ||
              (fetched.isCompleted &&
                  fetched.plan == null &&
                  fetched.planId != null))) {
        try {
          fetched = await _repository.getBatchJob(key, previous.id);
        } on ApiException catch (e) {
          if (e.statusCode == 403 || e.statusCode == 404) {
            if (mounted && _currentVersion(key) == versionAtStart) {
              clearResidentBannerLocally(key);
              _ref.read(residentRosterProvider.notifier).handleAccessRevoked(residentId);
            }
            return;
          }
          // Preserve fetched (or null) if direct job lookup fails transiently.
        } catch (_) {
          // Preserve fetched (or null) if direct job lookup fails transiently.
        }
      }
      if (!mounted || _currentVersion(key) != versionAtStart) return;
      _applyJobUpdate(key, previous, fetched);
    } on ApiException catch (e) {
      if (e.statusCode == 403 || e.statusCode == 404) {
        if (mounted && _currentVersion(key) == versionAtStart) {
          clearResidentBannerLocally(key);
          _ref.read(residentRosterProvider.notifier).handleAccessRevoked(residentId);
        }
      }
      // FR-007: Preserve last-known banner state on other transient polling errors.
    } catch (_) {
      // FR-007: Preserve last-known banner state on transient polling errors.
    } finally {
      _pollingResidents.remove(key);
    }
  }

  void _applyJobUpdate(
    String key,
    RegimenBatchJob? previous,
    RegimenBatchJob? next,
  ) {
    final updatedMap = Map<String, RegimenBatchJob?>.from(state.jobsByResident);
    updatedMap[key] = next;

    RegimenBatchCompletionEvent? event;
    if (previous != null &&
        previous.isActive &&
        next != null &&
        next.id == previous.id &&
        (next.isCompleted || next.isFailed)) {
      event = RegimenBatchCompletionEvent(
        eventId: ++_eventSeq,
        residentId: key,
        job: next,
      );
      final activeResident = _ref.read(activeResidentProvider);
      final isForActiveResident = activeResident != null
          ? ResidentFixtures.toFixtureId(activeResident.id) == key
          : (!_ref.read(authProvider).isAuthenticated &&
              ResidentFixtures.toFixtureId(_ref.read(residentProvider).id) ==
                  key);
      if (next.isCompleted && next.plan != null && isForActiveResident) {
        if (next.plan!.planStatus == 'applied') {
          _ref.read(careTasksProvider.notifier).loadTasks();
        } else {
          _ref
              .read(careTasksProvider.notifier)
              .setPreviewPlanFromBatch(next.plan!);
        }
      }
    }

    state = state.copyWith(
      jobsByResident: updatedMap,
      lastCompletionEvent: event,
    );
    _syncPollingTimer();
  }

  Future<RegimenBatchJob?> enqueueGeneration(
    Resident resident, {
    DateTime? weekStartDate,
  }) async {
    final key = ResidentFixtures.toFixtureId(resident.id);
    _bumpVersion(key);
    state = state.copyWith(isSubmitting: true, clearError: true);
    try {
      final job = await _repository.enqueueWeeklyRegimen(
        resident: resident,
        weekStartDate: weekStartDate,
        autoApply: false,
      );
      if (!mounted) return job;
      final updatedMap =
          Map<String, RegimenBatchJob?>.from(state.jobsByResident);
      updatedMap[key] = job;
      state = state.copyWith(
        jobsByResident: updatedMap,
        isSubmitting: false,
      );
      _syncPollingTimer();
      return job;
    } on RegimenBatchConflictException catch (e) {
      if (!mounted) return e.activeJob;
      final updatedMap =
          Map<String, RegimenBatchJob?>.from(state.jobsByResident);
      if (e.activeJob != null) {
        updatedMap[key] = e.activeJob;
      }
      state = state.copyWith(
        jobsByResident: updatedMap,
        isSubmitting: false,
        lastError: e.message,
      );
      _syncPollingTimer();
      return e.activeJob;
    } catch (e) {
      if (!mounted) rethrow;
      state = state.copyWith(
        isSubmitting: false,
        lastError: e.toString(),
      );
      rethrow;
    }
  }

  Future<RegimenBatchJob?> enqueueRefinement({
    required String residentId,
    required String planId,
    required String instruction,
    DateTime? weekStartDate,
  }) async {
    final key = ResidentFixtures.toFixtureId(residentId);
    _bumpVersion(key);
    state = state.copyWith(isSubmitting: true, clearError: true);
    try {
      final job = await _repository.enqueueRefinement(
        residentId: key,
        planId: planId,
        instruction: instruction,
        weekStartDate: weekStartDate,
      );
      if (!mounted) return job;
      final updatedMap =
          Map<String, RegimenBatchJob?>.from(state.jobsByResident);
      updatedMap[key] = job;
      state = state.copyWith(
        jobsByResident: updatedMap,
        isSubmitting: false,
      );
      _syncPollingTimer();
      return job;
    } on RegimenBatchConflictException catch (e) {
      if (!mounted) return e.activeJob;
      final updatedMap =
          Map<String, RegimenBatchJob?>.from(state.jobsByResident);
      if (e.activeJob != null) {
        updatedMap[key] = e.activeJob;
      }
      state = state.copyWith(
        jobsByResident: updatedMap,
        isSubmitting: false,
        lastError: e.message,
      );
      _syncPollingTimer();
      return e.activeJob;
    } catch (e) {
      if (!mounted) rethrow;
      state = state.copyWith(
        isSubmitting: false,
        lastError: e.toString(),
      );
      rethrow;
    }
  }

  Future<void> cancelActiveJob(String residentId) async {
    final key = ResidentFixtures.toFixtureId(residentId);
    final current = state.jobsByResident[key];
    if (current == null || !current.isActive) return;
    _bumpVersion(key);

    try {
      await _repository.cancelBatchJob(key, current.id);
      if (!mounted) return;
      final updatedMap =
          Map<String, RegimenBatchJob?>.from(state.jobsByResident);
      updatedMap[key] = null;
      state = state.copyWith(jobsByResident: updatedMap, clearError: true);
      _syncPollingTimer();
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(lastError: e.toString());
    }
  }

  Future<void> dismissJob(String residentId) async {
    final key = ResidentFixtures.toFixtureId(residentId);
    final current = state.jobsByResident[key];
    if (current == null || current.isActive) return;
    _bumpVersion(key);

    try {
      await _repository.dismissBatchJob(key, current.id);
      if (!mounted) return;
      final updatedMap =
          Map<String, RegimenBatchJob?>.from(state.jobsByResident);
      updatedMap[key] = null;
      state = state.copyWith(jobsByResident: updatedMap, clearError: true);
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(lastError: e.toString());
    }
  }

  void clearResidentBannerLocally(String residentId) {
    final key = ResidentFixtures.toFixtureId(residentId);
    _bumpVersion(key);
    if (!state.jobsByResident.containsKey(key)) return;
    final updatedMap = Map<String, RegimenBatchJob?>.from(state.jobsByResident);
    updatedMap[key] = null;
    state = state.copyWith(jobsByResident: updatedMap);
    _syncPollingTimer();
  }

  Future<RegimenPlan?> applyImmediateBaseline(
    Resident resident, {
    DateTime? weekStartDate,
  }) async {
    final key = ResidentFixtures.toFixtureId(resident.id);
    _bumpVersion(key);
    state = state.copyWith(isSubmitting: true, clearError: true);
    try {
      final plan = await _repository.applyImmediateBaseline(
        resident: resident,
        weekStartDate: weekStartDate,
        autoApply: true,
      );
      if (!mounted) return plan;
      final updatedMap =
          Map<String, RegimenBatchJob?>.from(state.jobsByResident);
      updatedMap[key] = null;
      state = state.copyWith(
        jobsByResident: updatedMap,
        isSubmitting: false,
      );
      _syncPollingTimer();
      await _ref.read(careTasksProvider.notifier).loadTasks();
      return plan;
    } catch (e) {
      if (!mounted) rethrow;
      state = state.copyWith(
        isSubmitting: false,
        lastError: e.toString(),
      );
      rethrow;
    }
  }

  Future<RegimenBatchJob?> retryFailedJob(Resident resident) async {
    final key = ResidentFixtures.toFixtureId(resident.id);
    final failedJob = state.jobsByResident[key];
    if (failedJob != null && failedJob.isFailed) {
      try {
        await _repository.dismissBatchJob(key, failedJob.id);
      } catch (_) {}
    }
    if (failedJob != null &&
        failedJob.jobType == BatchJobType.refinement &&
        failedJob.targetPlanId != null &&
        (failedJob.refinementInstruction?.isNotEmpty ?? false)) {
      return enqueueRefinement(
        residentId: key,
        planId: failedJob.targetPlanId!,
        instruction: failedJob.refinementInstruction!,
        weekStartDate: failedJob.weekStartDate,
      );
    }
    return enqueueGeneration(
      resident,
      weekStartDate: failedJob?.weekStartDate,
    );
  }
}

final regimenBatchProvider =
    StateNotifierProvider<RegimenBatchNotifier, RegimenBatchState>((ref) {
  ref.watch(authProvider.select((s) => s.user?.id));
  final repo = ref.watch(careTasksRepositoryProvider);
  return RegimenBatchNotifier(repo, ref);
});
