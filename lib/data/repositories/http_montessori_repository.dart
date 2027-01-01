import '../../core/network/api_client.dart';
import '../../domain/entities/montessori_activity.dart';
import 'montessori_repository.dart';

class HttpMontessoriRepository implements MontessoriRepository {
  final ApiClient _apiClient;

  HttpMontessoriRepository({required ApiClient apiClient})
      : _apiClient = apiClient;

  @override
  Future<List<MontessoriActivity>> getActivities({
    MontessoriCategory? category,
    String? query,
  }) async {
    final queryParams = <String, dynamic>{};
    if (category != null) {
      queryParams['category'] = category.name;
    }
    if (query != null && query.trim().isNotEmpty) {
      queryParams['query'] = query.trim();
    }

    final res = await _apiClient.get(
      '/activities/montessori',
      queryParameters: queryParams.isNotEmpty ? queryParams : null,
    );
    if (res is List) {
      return res
          .map((item) =>
              MontessoriActivity.fromJson(item as Map<String, dynamic>))
          .toList();
    }
    return const [];
  }

  @override
  Future<MontessoriActivity?> getActivityById(String id) async {
    final safeId = Uri.encodeComponent(id);
    final res = await _apiClient.get('/activities/montessori/$safeId');
    if (res is Map<String, dynamic>) {
      return MontessoriActivity.fromJson(res);
    }
    return null;
  }
}
