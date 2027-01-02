import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:elderly_mobile/core/config/app_config.dart';
import 'package:elderly_mobile/core/router/app_router.dart';
import 'package:elderly_mobile/data/repositories/mock_auth_repository.dart';
import 'package:elderly_mobile/domain/entities/user_profile.dart';
import 'package:elderly_mobile/presentation/auth/auth_provider.dart';
import 'package:elderly_mobile/presentation/care_tasks/care_tasks_screen.dart';
import 'package:elderly_mobile/presentation/health_vitals/health_vitals_screen.dart';
import 'package:elderly_mobile/presentation/memory_box/memory_box_screen.dart';
import 'package:elderly_mobile/presentation/mood_journal/mood_journal_screen.dart';
import '../platform/platform_harness.dart';

const _familyUser = UserProfile(
  id: 'fam_1',
  username: 'family',
  fullName: 'Sarah Thompson',
  role: UserRole.familyMember,
  relation: 'Daughter',
  phone: '555-0101',
  linkedResidentId: 'res_margaret',
);

const _caregiverUser = UserProfile(
  id: 'cg_1',
  username: 'caregiver',
  fullName: 'Nurse Jane',
  role: UserRole.visitingCaregiver,
  relation: 'Caregiver',
  phone: '555-0102',
  linkedResidentId: 'res_margaret',
);

void main() {
  group('Family role read-only clinical/care UI (H-05)', () {
    testWidgets('MemoryBoxScreen hides Add Memory button for familyMember',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        createPlatformTestWidget(
          overrides: [
            authProvider.overrideWith(
              (_) => AuthNotifier(
                MockAuthRepository(),
                const AuthState(user: _familyUser),
              ),
            ),
          ],
          child: const MemoryBoxScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Memory Box'), findsOneWidget);
      expect(find.text('Add Memory'), findsNothing);
      expect(find.text('Contribute first memory'), findsNothing);
    });

    testWidgets('MoodJournalScreen hides Log Current Mood button for familyMember',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        createPlatformTestWidget(
          overrides: [
            authProvider.overrideWith(
              (_) => AuthNotifier(
                MockAuthRepository(),
                const AuthState(user: _familyUser),
              ),
            ),
          ],
          child: const MoodJournalScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Weekly Mood Trends'), findsOneWidget);
      expect(find.text('Log Current Mood'), findsNothing);
    });

    testWidgets('HealthVitalsScreen hides Record Vitals and Save Meal Log for familyMember',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        createPlatformTestWidget(
          overrides: [
            authProvider.overrideWith(
              (_) => AuthNotifier(
                MockAuthRepository(),
                const AuthState(user: _familyUser),
              ),
            ),
          ],
          child: const HealthVitalsScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Medical Profile & Warnings'), findsOneWidget);
      expect(find.text('Recent Vitals History'), findsOneWidget);
      expect(find.text('Record Health Vitals'), findsNothing);
      expect(find.text('Save Meal Log'), findsNothing);
    });

    testWidgets('CareTasksScreen hides Add Task, Complete, and Skip for familyMember while keeping Details',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        createPlatformTestWidget(
          overrides: [
            authProvider.overrideWith(
              (_) => AuthNotifier(
                MockAuthRepository(),
                const AuthState(user: _familyUser),
              ),
            ),
          ],
          child: const CareTasksScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text("Today's Schedule"), findsOneWidget);
      expect(find.text('Add Task'), findsNothing);
      expect(find.text('Complete'), findsNothing);
      expect(find.text('Skip'), findsNothing);
      expect(find.text('Details'), findsWidgets);
    });
  });

  group('GoRouter RBAC role guards (M-15)', () {
    Future<String> navigateAs(
      WidgetTester tester,
      UserProfile user,
      String targetRoute,
    ) async {
      final container = ProviderContainer(
        overrides: [
          appConfigProvider.overrideWith(
            (_) => AppConfigNotifier(
              AppConfig.fromEnvironment().copyWith(useMockData: true),
            ),
          ),
          authProvider.overrideWith(
            (_) => AuthNotifier(
              MockAuthRepository(),
              AuthState(user: user),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final router = container.read(routerProvider);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      router.go(targetRoute);
      await tester.pumpAndSettle();

      return router.routerDelegate.currentConfiguration.uri.path;
    }

    testWidgets('redirects familyMember away from caregiver-only /residents/add* routes',
        (tester) async {
      expect(await navigateAs(tester, _familyUser, '/residents/add'), '/portal');
      expect(await navigateAs(tester, _familyUser, '/residents/add/new'), '/portal');
      expect(await navigateAs(tester, _familyUser, '/residents/add/find'), '/portal');
    });

    testWidgets('allows visitingCaregiver on /residents/add', (tester) async {
      expect(
        await navigateAs(tester, _caregiverUser, '/residents/add'),
        '/residents/add',
      );
    });

    testWidgets('redirects visitingCaregiver away from family-only caregiver-management routes',
        (tester) async {
      expect(
        await navigateAs(tester, _caregiverUser, '/residents/pat-1/caregivers'),
        '/portal',
      );
      expect(
        await navigateAs(tester, _caregiverUser, '/caregiver-requests/req-1'),
        '/portal',
      );
    });

    testWidgets('allows familyMember on /residents/:id/caregivers and /caregiver-requests/:id',
        (tester) async {
      expect(
        await navigateAs(tester, _familyUser, '/residents/pat-1/caregivers'),
        '/residents/pat-1/caregivers',
      );
      expect(
        await navigateAs(tester, _familyUser, '/caregiver-requests/req-1'),
        '/caregiver-requests/req-1',
      );
    });
  });
}
