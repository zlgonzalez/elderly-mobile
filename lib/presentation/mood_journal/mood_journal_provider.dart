import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/network/api_client.dart';
import '../../data/repositories/mood_repository.dart';
import '../../domain/entities/mood_entry.dart';
import '../family_portal/resident_provider.dart';

class MoodJournalState {
  final List<MoodEntry> moods;
  final bool isLoading;
  final String? errorMessage;

  const MoodJournalState({
    this.moods = const [],
    this.isLoading = false,
    this.errorMessage,
  });

  MoodEntry? get latest => moods.isNotEmpty ? moods.first : null;

  MoodJournalState copyWith({
    List<MoodEntry>? moods,
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
  }) {
    return MoodJournalState(
      moods: moods ?? this.moods,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class MoodJournalNotifier extends StateNotifier<MoodJournalState> {
  final MoodRepository _repository;
  final String _residentId;
  int _loadToken = 0;

  MoodJournalNotifier({
    required MoodRepository repository,
    required String residentId,
  })  : _repository = repository,
        _residentId = residentId,
        super(MoodJournalState(isLoading: residentId.isNotEmpty)) {
    if (_residentId.isNotEmpty) {
      loadMoods();
    }
  }

  Future<void> loadMoods() async {
    if (_residentId.isEmpty) {
      state = const MoodJournalState(isLoading: false);
      return;
    }
    final token = ++_loadToken;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final items = await _repository.getMoods(_residentId);
      if (!mounted || token != _loadToken) return;
      state = state.copyWith(moods: items, isLoading: false, clearError: true);
    } catch (e) {
      if (!mounted || token != _loadToken) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: e is ApiException ? e.message : e.toString(),
      );
    }
  }

  Future<void> logMood(MoodEntry mood) async {
    if (_residentId.isEmpty) return;
    ++_loadToken;
    final created = await _repository.logMood(_residentId, mood);
    if (!mounted) return;
    state = state.copyWith(moods: [created, ...state.moods], clearError: true);
  }
}

final moodJournalProvider = StateNotifierProvider<MoodJournalNotifier, MoodJournalState>((ref) {
  final repo = ref.watch(moodRepositoryProvider);
  final residentId = ref.watch(activeResidentProvider.select((r) => r?.id)) ?? '';
  return MoodJournalNotifier(repository: repo, residentId: residentId);
});
