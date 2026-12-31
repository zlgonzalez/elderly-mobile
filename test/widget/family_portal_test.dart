import 'package:flutter_test/flutter_test.dart';
import 'package:elderly_mobile/data/repositories/memory_repository.dart';
import 'package:elderly_mobile/domain/entities/memory_item.dart';
import 'package:elderly_mobile/presentation/family_portal/family_portal_screen.dart';
import '../platform/platform_harness.dart';

void main() {
  testWidgets('FamilyPortalScreen renders status card, Their Story, and Montessori guide', (tester) async {
    await tester.pumpWidget(
      createPlatformTestWidget(
        child: const FamilyPortalScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Kubo North'), findsOneWidget);
    expect(find.text('Margaret Thompson'), findsOneWidget);
    expect(find.text('Their Story'), findsOneWidget);
    expect(find.text('Montessori Activity Guide'), findsOneWidget);
    expect(find.text('Ask Kubo North AI'), findsOneWidget);
    expect(find.text('Lunch Intake Alert (50% Eaten)'), findsOneWidget);
  });

  testWidgets(
      'FamilyPortalScreen renders active resident latest memory instead of hardcoded Wedding Day 1965',
      (tester) async {
    final repo = _FakeMemoryRepository([
      MemoryItem(
        id: 'mem_old',
        residentId: 'res_margaret',
        format: MemoryFormat.photo,
        title: 'Early Workshop Sketch',
        date: DateTime(1972, 4, 8),
        sharedBy: 'David',
      ),
      MemoryItem(
        id: 'mem_latest',
        residentId: 'res_margaret',
        format: MemoryFormat.story,
        title: 'Sunday Jazz in the Sunroom',
        date: DateTime(2026, 10, 14),
        sharedBy: 'Elena',
      ),
    ]);

    await tester.pumpWidget(
      createPlatformTestWidget(
        overrides: [
          memoryRepositoryProvider.overrideWithValue(repo),
        ],
        child: const FamilyPortalScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sunday Jazz in the Sunroom'), findsOneWidget);
    expect(find.text('October 14, 2026 · Shared by Elena'), findsOneWidget);
    expect(find.text('Wedding Day 1965'), findsNothing);
  });

  testWidgets(
      'FamilyPortalScreen renders empty state when resident has no memories',
      (tester) async {
    final repo = _FakeMemoryRepository(const []);

    await tester.pumpWidget(
      createPlatformTestWidget(
        overrides: [
          memoryRepositoryProvider.overrideWithValue(repo),
        ],
        child: const FamilyPortalScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No memories shared yet'), findsOneWidget);
    expect(find.text('Wedding Day 1965'), findsNothing);
  });
}

class _FakeMemoryRepository implements MemoryRepository {
  final List<MemoryItem> _items;

  _FakeMemoryRepository(this._items);

  @override
  Future<List<MemoryItem>> getMemories(String residentId) async => _items;

  @override
  Future<MemoryItem> createMemory(String residentId, MemoryItem memory) async =>
      memory;

  @override
  Future<bool> deleteMemory(String residentId, String memoryId) async => true;
}
