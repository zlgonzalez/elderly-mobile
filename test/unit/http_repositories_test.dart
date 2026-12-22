import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:elderly_mobile/core/network/api_client.dart';
import 'package:elderly_mobile/data/repositories/http_resident_repository.dart';
import 'package:elderly_mobile/data/repositories/http_meal_repository.dart';
import 'package:elderly_mobile/data/repositories/http_mood_repository.dart';
import 'package:elderly_mobile/data/repositories/http_memory_repository.dart';
import 'package:elderly_mobile/data/repositories/http_ai_assistant_repository.dart';
import 'package:elderly_mobile/domain/entities/meal_log.dart';
import 'package:elderly_mobile/domain/entities/mood_entry.dart';
import 'package:elderly_mobile/domain/entities/memory_item.dart';

void main() {
  group('HTTP Repositories Fail-Closed & Contract Tests (FR-001)', () {
    late ApiClient apiClient;
    late DebugPrintCallback originalDebugPrint;

    setUp(() {
      originalDebugPrint = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) {};
      final mockClient = MockClient((request) async {
        throw http.ClientException('Offline');
      });
      apiClient = ApiClient(
        baseUrl: 'http://localhost:8080/api/v1',
        httpClient: mockClient,
      );
    });

    tearDown(() {
      debugPrint = originalDebugPrint;
    });

    test('HttpResidentRepository fails closed with ApiException when offline', () async {
      final repo = HttpResidentRepository(apiClient: apiClient);
      await expectLater(
        () => repo.getResident('res_margaret'),
        throwsA(isA<ApiException>()),
      );
      await expectLater(
        () => repo.listResidents(),
        throwsA(isA<ApiException>()),
      );
    });

    test('HttpMealRepository fails closed with ApiException when offline', () async {
      final repo = HttpMealRepository(apiClient: apiClient);
      await expectLater(
        () => repo.getFoodLibrary(),
        throwsA(isA<ApiException>()),
      );
      await expectLater(
        () => repo.getTodayMeals('res_margaret'),
        throwsA(isA<ApiException>()),
      );
      await expectLater(
        () => repo.logMeal(
          'res_margaret',
          MealLog(
            id: 'test_meal',
            residentId: 'res_margaret',
            mealType: MealType.dinner,
            timestamp: DateTime.now(),
            items: const [],
            actualIntakePercent: 80,
            recordedBy: 'Nurse',
          ),
        ),
        throwsA(isA<ApiException>()),
      );
    });

    test('HttpMoodRepository fails closed with ApiException when offline', () async {
      final repo = HttpMoodRepository(apiClient: apiClient);
      await expectLater(
        () => repo.getMoods('res_margaret'),
        throwsA(isA<ApiException>()),
      );
      await expectLater(
        () => repo.logMood(
          'res_margaret',
          MoodEntry(
            id: 'test_mood',
            residentId: 'res_margaret',
            mood: MoodType.happy,
            timestamp: DateTime.now(),
            recordedBy: 'Nurse',
            notes: 'Feeling great',
          ),
        ),
        throwsA(isA<ApiException>()),
      );
    });

    test('HttpMemoryRepository fails closed with ApiException when offline', () async {
      final repo = HttpMemoryRepository(apiClient: apiClient);
      await expectLater(
        () => repo.getMemories('res_margaret'),
        throwsA(isA<ApiException>()),
      );
      await expectLater(
        () => repo.createMemory(
          'res_margaret',
          MemoryItem(
            id: 'test_mem',
            residentId: 'res_margaret',
            format: MemoryFormat.photo,
            title: 'Special Memory',
            date: DateTime.now(),
            sharedBy: 'Daughter',
          ),
        ),
        throwsA(isA<ApiException>()),
      );
    });

    test('HttpAiAssistantRepository fails closed with ApiException when offline', () async {
      final repo = HttpAiAssistantRepository(apiClient: apiClient);
      await expectLater(
        () => repo.getResponse('What should I bring to visit Margaret?'),
        throwsA(isA<ApiException>()),
      );
      await expectLater(
        () => repo.streamResponse('Hello').toList(),
        throwsA(isA<ApiException>()),
      );
    });
  });
}
