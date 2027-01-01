import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/network/api_client.dart';
import '../../data/repositories/memory_repository.dart';
import '../../domain/entities/memory_item.dart';
import '../family_portal/resident_provider.dart';

class MemoryBoxState {
  final List<MemoryItem> memories;
  final bool isLoading;
  final String? errorMessage;
  final String? selectedTag;
  final MemoryFormat? selectedFormat;
  final String searchQuery;

  const MemoryBoxState({
    this.memories = const [],
    this.isLoading = false,
    this.errorMessage,
    this.selectedTag,
    this.selectedFormat,
    this.searchQuery = '',
  });

  List<MemoryItem> get filteredMemories {
    return memories.where((item) {
      if (selectedFormat != null && item.format != selectedFormat) {
        return false;
      }
      if (selectedTag != null && !item.tags.contains(selectedTag)) {
        return false;
      }
      if (searchQuery.isNotEmpty) {
        final query = searchQuery.toLowerCase();
        final matchesTitle = item.title.toLowerCase().contains(query);
        final matchesContent = item.content?.toLowerCase().contains(query) ?? false;
        final matchesSharedBy = item.sharedBy.toLowerCase().contains(query);
        final matchesTags = item.tags.any((t) => t.toLowerCase().contains(query));
        if (!matchesTitle && !matchesContent && !matchesSharedBy && !matchesTags) {
          return false;
        }
      }
      return true;
    }).toList();
  }

  Set<String> get allTags {
    final tags = <String>{};
    for (final memory in memories) {
      tags.addAll(memory.tags);
    }
    return tags;
  }

  MemoryBoxState copyWith({
    List<MemoryItem>? memories,
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
    String? selectedTag,
    bool clearSelectedTag = false,
    MemoryFormat? selectedFormat,
    bool clearSelectedFormat = false,
    String? searchQuery,
  }) {
    return MemoryBoxState(
      memories: memories ?? this.memories,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      selectedTag: clearSelectedTag ? null : (selectedTag ?? this.selectedTag),
      selectedFormat: clearSelectedFormat ? null : (selectedFormat ?? this.selectedFormat),
      searchQuery: searchQuery ?? this.searchQuery,
    );
  }
}

class MemoryBoxNotifier extends StateNotifier<MemoryBoxState> {
  final MemoryRepository _repository;
  final String _residentId;
  int _loadToken = 0;

  MemoryBoxNotifier({
    required MemoryRepository repository,
    required String residentId,
  })  : _repository = repository,
        _residentId = residentId,
        super(MemoryBoxState(isLoading: residentId.isNotEmpty)) {
    if (_residentId.isNotEmpty) {
      loadMemories();
    }
  }

  Future<void> loadMemories() async {
    if (_residentId.isEmpty) {
      state = const MemoryBoxState(isLoading: false);
      return;
    }
    final token = ++_loadToken;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final items = await _repository.getMemories(_residentId);
      if (!mounted || token != _loadToken) return;
      state = state.copyWith(memories: items, isLoading: false, clearError: true);
    } catch (e) {
      if (!mounted || token != _loadToken) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: e is ApiException ? e.message : e.toString(),
      );
    }
  }

  void setFormatFilter(MemoryFormat? format) {
    if (state.selectedFormat == format) {
      state = state.copyWith(clearSelectedFormat: true);
    } else {
      state = state.copyWith(selectedFormat: format);
    }
  }

  void setTagFilter(String? tag) {
    if (state.selectedTag == tag) {
      state = state.copyWith(clearSelectedTag: true);
    } else {
      state = state.copyWith(selectedTag: tag);
    }
  }

  void setSearchQuery(String query) {
    state = state.copyWith(searchQuery: query);
  }

  Future<void> addMemory(MemoryItem memory) async {
    if (_residentId.isEmpty) return;
    ++_loadToken;
    final created = await _repository.createMemory(_residentId, memory);
    if (!mounted) return;
    state = state.copyWith(
      memories: [created, ...state.memories],
      clearError: true,
    );
  }

  Future<void> removeMemory(String memoryId) async {
    if (_residentId.isEmpty) return;
    ++_loadToken;
    final success = await _repository.deleteMemory(_residentId, memoryId);
    if (!mounted) return;
    if (success) {
      state = state.copyWith(
        memories: state.memories.where((m) => m.id != memoryId).toList(),
        clearError: true,
      );
    }
  }
}

final memoryBoxProvider = StateNotifierProvider<MemoryBoxNotifier, MemoryBoxState>((ref) {
  final repo = ref.watch(memoryRepositoryProvider);
  final residentId = ref.watch(activeResidentProvider.select((r) => r?.id)) ?? '';
  return MemoryBoxNotifier(repository: repo, residentId: residentId);
});
