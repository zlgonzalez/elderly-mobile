import '../../core/network/api_client.dart';
import '../../domain/entities/memory_item.dart';
import '../fixtures/resident_fixtures.dart';
import 'memory_repository.dart';

class HttpMemoryRepository implements MemoryRepository {
  final ApiClient _apiClient;

  HttpMemoryRepository({required ApiClient apiClient}) : _apiClient = apiClient;

  @override
  Future<List<MemoryItem>> getMemories(String residentId) async {
    final patientUuid = ResidentFixtures.toBackendUuid(residentId);
    final res = await _apiClient
        .get('/memories', queryParameters: {'patient_id': patientUuid});
    if (res is List) {
      return res.map((item) {
        final m = item as Map<String, dynamic>;
        final tags = <String>[];
        if (m['category'] != null && m['category'].toString().isNotEmpty) {
          tags.add(
              '#${m['category'].toString().toLowerCase().replaceAll(' ', '')}');
        }
        if (m['era'] != null && m['era'].toString().isNotEmpty) {
          tags.add('#${m['era'].toString().toLowerCase().replaceAll(' ', '')}');
        }

        DateTime date = DateTime.now();
        if (m['date_str'] != null) {
          final parsed = DateTime.tryParse(m['date_str'].toString());
          if (parsed != null) date = parsed;
        } else if (m['created_at'] != null) {
          final parsed = DateTime.tryParse(m['created_at'].toString());
          if (parsed != null) date = parsed;
        }

        return MemoryItem(
          id: m['id']?.toString() ?? '',
          residentId: residentId,
          format:
              MemoryFormat.fromString(m['media_type']?.toString() ?? 'photo'),
          title: m['title']?.toString() ?? 'Untitled Memory',
          content: m['notes']?.toString(),
          mediaUrl: m['media_url'] != null &&
                  m['media_url'].toString().isNotEmpty
              ? _apiClient.resolveMediaUrl(m['media_url'].toString())
              : null,
          date: date,
          sharedBy: m['created_by']?.toString() ?? 'Family Member',
          tags: tags,
        );
      }).toList();
    }
    return const [];
  }

  @override
  Future<MemoryItem> createMemory(String residentId, MemoryItem memory) async {
    final patientUuid = ResidentFixtures.toBackendUuid(residentId);
    final category = memory.tags.isNotEmpty
        ? memory.tags.first.replaceAll('#', '')
        : 'Memories';

    final body = {
      'patient_id': patientUuid,
      'title': memory.title,
      'category': category,
      'media_type': memory.format.name,
      'media_url': memory.mediaUrl ?? '',
      'date_str': memory.date.toIso8601String(),
      'era':
          memory.tags.length > 1 ? memory.tags[1].replaceAll('#', '') : 'Family',
      'prompt_trigger': '',
      'notes': memory.content ?? '',
      'created_by': memory.sharedBy,
    };

    final res = await _apiClient.post('/memories', body: body);
    if (res is Map<String, dynamic>) {
      final id = res['id']?.toString() ?? memory.id;
      return memory.copyWith(id: id);
    }
    throw const ApiException(
      statusCode: 500,
      message: 'Unexpected response while creating memory.',
    );
  }

  @override
  Future<bool> deleteMemory(String residentId, String memoryId) async {
    final safeId = Uri.encodeComponent(memoryId);
    await _apiClient.delete('/memories/$safeId');
    return true;
  }
}
