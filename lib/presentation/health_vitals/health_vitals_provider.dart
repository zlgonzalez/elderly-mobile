import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/network/api_client.dart';
import '../../data/repositories/health_vitals_repository.dart';
import '../../domain/entities/vital_sign.dart';
import '../family_portal/resident_provider.dart';

class HealthVitalsState {
  final List<VitalSign> vitals;
  final bool isLoading;
  final String? errorMessage;

  const HealthVitalsState({
    this.vitals = const [],
    this.isLoading = false,
    this.errorMessage,
  });

  VitalSign? get latest => vitals.isNotEmpty ? vitals.first : null;
  bool get hasAbnormalVital => latest?.isAbnormal ?? false;

  HealthVitalsState copyWith({
    List<VitalSign>? vitals,
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
  }) {
    return HealthVitalsState(
      vitals: vitals ?? this.vitals,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class HealthVitalsNotifier extends StateNotifier<HealthVitalsState> {
  final HealthVitalsRepository _repository;
  final String _residentId;
  int _loadToken = 0;

  HealthVitalsNotifier({
    required HealthVitalsRepository repository,
    required String residentId,
  })  : _repository = repository,
        _residentId = residentId,
        super(HealthVitalsState(isLoading: residentId.isNotEmpty)) {
    if (_residentId.isNotEmpty) {
      loadVitals();
    }
  }

  Future<void> loadVitals() async {
    if (_residentId.isEmpty) {
      state = const HealthVitalsState(isLoading: false);
      return;
    }
    final token = ++_loadToken;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final items = await _repository.getVitals(_residentId);
      if (!mounted || token != _loadToken) return;
      state = state.copyWith(vitals: items, isLoading: false, clearError: true);
    } catch (e) {
      if (!mounted || token != _loadToken) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: e is ApiException ? e.message : e.toString(),
      );
    }
  }

  Future<void> recordVitals(VitalSign entry) async {
    if (_residentId.isEmpty) return;
    ++_loadToken;
    final created = await _repository.recordVitals(_residentId, entry);
    if (!mounted) return;
    state = state.copyWith(vitals: [created, ...state.vitals], clearError: true);
  }
}

final healthVitalsProvider = StateNotifierProvider<HealthVitalsNotifier, HealthVitalsState>((ref) {
  final repo = ref.watch(healthVitalsRepositoryProvider);
  final residentId = ref.watch(activeResidentProvider.select((r) => r?.id)) ?? '';
  return HealthVitalsNotifier(repository: repo, residentId: residentId);
});
