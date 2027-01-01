import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/config/app_config.dart';
import '../../data/fixtures/resident_fixtures.dart';
import '../../data/repositories/caregiver_access_repository.dart';
import '../../data/repositories/resident_repository.dart';
import '../../domain/entities/caregiver_access.dart';
import '../../domain/entities/resident.dart';
import '../../domain/entities/user_profile.dart';
import '../auth/auth_provider.dart';

/// Holds the signed-in user's scoped resident roster and pending caregiver requests (FR-001–FR-003).
class ResidentRosterState {
  final List<Resident> accessible;
  final List<CaregiverAccessRequest> pendingRequests;
  final String? activeResidentId;
  final bool isLoading;
  final bool hasLoaded;
  final String? errorMessage;

  const ResidentRosterState({
    this.accessible = const [],
    this.pendingRequests = const [],
    this.activeResidentId,
    this.isLoading = false,
    this.hasLoaded = false,
    this.errorMessage,
  });

  Resident? get activeResident {
    if (accessible.isEmpty) return null;
    if (activeResidentId != null) {
      for (final r in accessible) {
        if (r.id == activeResidentId) return r;
      }
    }
    return accessible.first;
  }

  ResidentRosterState copyWith({
    List<Resident>? accessible,
    List<CaregiverAccessRequest>? pendingRequests,
    String? activeResidentId,
    bool clearActiveResident = false,
    bool? isLoading,
    bool? hasLoaded,
    String? errorMessage,
    bool clearError = false,
  }) {
    return ResidentRosterState(
      accessible: accessible ?? this.accessible,
      pendingRequests: pendingRequests ?? this.pendingRequests,
      activeResidentId: clearActiveResident
          ? null
          : (activeResidentId ?? this.activeResidentId),
      isLoading: isLoading ?? this.isLoading,
      hasLoaded: hasLoaded ?? this.hasLoaded,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class ResidentRosterNotifier extends StateNotifier<ResidentRosterState> {
  final ResidentRepository _residentRepo;
  final CaregiverAccessRepository _accessRepo;
  final bool _isCaregiver;
  final bool _isAuthenticated;
  final void Function(Resident)? _onActiveResidentChanged;
  int _refreshToken = 0;

  ResidentRosterNotifier({
    required ResidentRepository residentRepo,
    required CaregiverAccessRepository accessRepo,
    required bool isCaregiver,
    required bool isAuthenticated,
    void Function(Resident)? onActiveResidentChanged,
    bool autoLoad = true,
  })  : _residentRepo = residentRepo,
        _accessRepo = accessRepo,
        _isCaregiver = isCaregiver,
        _isAuthenticated = isAuthenticated,
        _onActiveResidentChanged = onActiveResidentChanged,
        super(const ResidentRosterState()) {
    if (autoLoad && _isAuthenticated) {
      refresh();
    }
  }

  Future<void> refresh({String? preferResidentId}) async {
    if (!mounted) return;
    final token = ++_refreshToken;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final residents = await _residentRepo.listResidents();
      List<CaregiverAccessRequest> pending = const [];
      if (_isCaregiver) {
        try {
          pending = await _accessRepo.listMyRequests(status: 'pending');
        } catch (_) {
          pending = state.pendingRequests;
        }
      }
      if (!mounted || token != _refreshToken) return;

      String? nextActiveId = preferResidentId ?? state.activeResidentId;
      if (residents.isEmpty) {
        nextActiveId = null;
      } else if (nextActiveId == null ||
          !residents.any((r) => r.id == nextActiveId)) {
        nextActiveId = residents.first.id;
      }

      state = state.copyWith(
        accessible: residents,
        pendingRequests: pending,
        activeResidentId: nextActiveId,
        clearActiveResident: nextActiveId == null,
        isLoading: false,
        hasLoaded: true,
      );

      final active = state.activeResident;
      if (active != null) {
        _onActiveResidentChanged?.call(active);
      }
    } catch (e) {
      if (!mounted || token != _refreshToken) return;
      state = state.copyWith(
        isLoading: false,
        hasLoaded: true,
        errorMessage: mapCaregiverAccessError(e),
      );
    }
  }

  void selectResident(Resident resident) {
    if (!state.accessible.any((r) => r.id == resident.id)) {
      return;
    }
    state = state.copyWith(activeResidentId: resident.id);
    _onActiveResidentChanged?.call(resident);
  }

  void addAndSelectResident(Resident resident) {
    final exists = state.accessible.any((r) => r.id == resident.id);
    final updated = exists
        ? state.accessible
            .map((r) => r.id == resident.id ? resident : r)
            .toList()
        : [resident, ...state.accessible];
    state = state.copyWith(
      accessible: updated,
      activeResidentId: resident.id,
      hasLoaded: true,
    );
    _onActiveResidentChanged?.call(resident);
  }

  /// Removes a resident whose access was revoked and falls back to the next accessible resident or null (FR-003a, FR-029).
  void handleAccessRevoked(String patientId) {
    final remaining =
        state.accessible.where((r) => r.id != patientId).toList();
    final nextId = remaining.isNotEmpty ? remaining.first.id : null;
    state = state.copyWith(
      accessible: remaining,
      activeResidentId: nextId,
      clearActiveResident: nextId == null,
      hasLoaded: true,
    );
    final active = state.activeResident;
    if (active != null) {
      _onActiveResidentChanged?.call(active);
    }
  }

  Future<void> cancelPendingRequest(String requestId) async {
    await _accessRepo.cancelRequest(requestId);
    if (!mounted) return;
    state = state.copyWith(
      pendingRequests:
          state.pendingRequests.where((r) => r.id != requestId).toList(),
    );
  }
}

class ResidentNotifier extends StateNotifier<Resident> {
  String _selectedResidentId;
  final ResidentRepository? _repository;

  ResidentNotifier([dynamic firstParam, Resident? initialResident])
      : _repository = firstParam is ResidentRepository ? firstParam : null,
        _selectedResidentId = (firstParam is Resident
                ? firstParam.id
                : (initialResident?.id ??
                    ResidentFixtures.margaretThompson.id)),
        super(firstParam is Resident
            ? firstParam
            : (initialResident ?? ResidentFixtures.margaretThompson));

  void selectResident(Resident resident) {
    _selectedResidentId = resident.id;
    state = resident;
  }

  Future<void> selectById(String id) async {
    _selectedResidentId = id;
    final repo = _repository;
    if (repo != null) {
      try {
        final resident = await repo.getResident(id);
        if (resident != null && mounted && _selectedResidentId == id) {
          state = resident;
          return;
        }
      } catch (_) {}
    }
  }

  /// Refreshes the currently active resident in-place from the active repository.
  Future<void> refreshCurrentResident() async {
    await selectById(state.id);
  }

  /// Persists cognitive & physical capability fields onto the resident profile.
  Future<Resident> updateCapabilities({
    required String cognitiveCapability,
    required String physicalCapability,
    String? cognitiveStage,
    List<String>? motorLimitations,
  }) async {
    final targetId = state.id;
    final updated = state.copyWith(
      cognitiveCapability: cognitiveCapability.trim(),
      physicalCapability: physicalCapability.trim(),
      cognitiveStage: cognitiveStage,
      motorLimitations: motorLimitations ?? state.motorLimitations,
    );
    final repo = _repository;
    if (repo != null) {
      await repo.updateResident(updated);
    }
    if (mounted && state.id == targetId) {
      state = updated;
    }
    return updated;
  }

  void resetToDemo() {
    _selectedResidentId = ResidentFixtures.margaretThompson.id;
    state = ResidentFixtures.margaretThompson;
  }
}

final residentProvider =
    StateNotifierProvider<ResidentNotifier, Resident>((ref) {
  ref.watch(authProvider.select((s) => s.user?.id));
  final repo = ref.watch(residentRepositoryProvider);
  return ResidentNotifier(repo);
});

final residentRosterProvider =
    StateNotifierProvider<ResidentRosterNotifier, ResidentRosterState>((ref) {
  final authIdentity = ref.watch(
    authProvider.select((s) => (s.user?.id, s.user?.role, s.user?.linkedResidentId)),
  );
  final residentRepo = ref.watch(residentRepositoryProvider);
  final accessRepo = ref.watch(caregiverAccessRepositoryProvider);
  final userId = authIdentity.$1;
  final userRole = authIdentity.$2;
  final linked = authIdentity.$3;
  final isCaregiver = userRole == UserRole.visitingCaregiver;
  final isAuthenticated = userId != null;

  final notifier = ResidentRosterNotifier(
    residentRepo: residentRepo,
    accessRepo: accessRepo,
    isCaregiver: isCaregiver,
    isAuthenticated: isAuthenticated,
    autoLoad: false,
    onActiveResidentChanged: (r) {
      ref.read(residentProvider.notifier).selectResident(r);
    },
  );
  if (isAuthenticated) {
    notifier.refresh(
      preferResidentId: (linked != null && linked.isNotEmpty) ? linked : null,
    );
  }
  return notifier;
});

/// Nullable active resident: returns null in live mode when the user has zero accessible residents (FR-002).
final activeResidentProvider = Provider<Resident?>((ref) {
  final config = ref.watch(appConfigProvider);
  final roster = ref.watch(residentRosterProvider);
  if (!config.useMockData) {
    return roster.activeResident;
  }
  if (roster.hasLoaded) {
    return roster.activeResident;
  }
  return ref.watch(residentProvider);
});
