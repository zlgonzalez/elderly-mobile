import 'dart:async';
import '../../core/network/api_client.dart';
import '../fixtures/resident_fixtures.dart';
import 'ai_assistant_repository.dart';

class HttpAiAssistantRepository implements AiAssistantRepository {
  final ApiClient _apiClient;

  HttpAiAssistantRepository({required ApiClient apiClient})
      : _apiClient = apiClient;

  @override
  Stream<String> streamResponse(
    String prompt, {
    String? residentContext,
    String? screenContext,
  }) async* {
    final fullAnswer = await getResponse(
      prompt,
      residentContext: residentContext,
      screenContext: screenContext,
    );

    final words = fullAnswer.split(' ');
    for (int i = 0; i < words.length; i++) {
      yield '${words[i]}${i == words.length - 1 ? '' : ' '}';
      await Future.delayed(const Duration(milliseconds: 20));
    }
  }

  @override
  Future<String> getResponse(
    String prompt, {
    String? residentContext,
    String? screenContext,
  }) async {
    final patientUuid = residentContext != null && residentContext.isNotEmpty
        ? ResidentFixtures.toBackendUuid(residentContext)
        : '';

    final res = await _apiClient.post('/ai/chat', body: {
      if (patientUuid.isNotEmpty) 'patient_id': patientUuid,
      if (screenContext != null && screenContext.isNotEmpty)
        'screen_context': screenContext,
      'message': prompt,
    });

    if (res is Map<String, dynamic> && res['reply'] != null) {
      return res['reply'].toString();
    }
    throw const ApiException(
      statusCode: 500,
      message: 'Unexpected response from AI assistant.',
    );
  }
}
