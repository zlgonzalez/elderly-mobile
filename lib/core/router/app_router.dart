import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../config/app_config.dart';
import '../../presentation/auth/demo_login_screen.dart';
import '../../presentation/auth/login_screen.dart';
import '../../presentation/auth/caregiver_signup_screen.dart';
import '../../presentation/auth/caregiver_finalize_signup_screen.dart';
import '../../presentation/auth/auth_provider.dart';
import '../../presentation/shared/responsive_layout.dart';
import '../../presentation/family_portal/family_portal_screen.dart';
import '../../presentation/their_story/their_story_screen.dart';
import '../../presentation/memory_box/memory_box_screen.dart';
import '../../presentation/mood_journal/mood_journal_screen.dart';
import '../../presentation/care_tasks/care_tasks_screen.dart';
import '../../presentation/health_vitals/health_vitals_screen.dart';
import '../../presentation/activity_guide/activity_guide_screen.dart';
import '../../presentation/ai_assistant/ai_assistant_drawer.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>();

class _RouterRefreshNotifier extends ChangeNotifier {
  void notify() => notifyListeners();
}

final routerProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier();
  ref.onDispose(refreshNotifier.dispose);

  // Re-evaluate GoRouter redirect whenever auth state or dev-tools flag changes
  // (e.g., cold-start restoreSession(), unrecoverable 401 logout, inactivity logout).
  ref.listen<bool>(
    authProvider.select((s) => s.isAuthenticated),
    (_, __) => refreshNotifier.notify(),
  );
  ref.listen<bool>(
    appConfigProvider.select((c) => c.isDevToolsEnabled),
    (_, __) => refreshNotifier.notify(),
  );

  final router = GoRouter(
    initialLocation: '/',
    navigatorKey: rootNavigatorKey,
    refreshListenable: refreshNotifier,
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginScreen(),
      ),
      if (kDebugMode)
        GoRoute(
          path: '/demo-login',
          builder: (context, state) => const DemoLoginScreen(),
        ),
      GoRoute(
        path: '/signup',
        builder: (context, state) => const CaregiverSignUpScreen(),
      ),
      GoRoute(
        path: '/signup/finalize',
        builder: (context, state) => CaregiverFinalizeSignUpScreen(
          initialEmail: state.uri.queryParameters['email'],
        ),
      ),
      GoRoute(
        path: '/story',
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const TheirStoryScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return ResponsiveLayout(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/portal',
                builder: (context, state) => FamilyPortalScreen(
                  onAskKuboTap: () => AiAssistantDrawer.show(context,
                      contextScreen: 'Family Portal'),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/memories',
                builder: (context, state) => MemoryBoxScreen(
                  onAskKuboTap: () => AiAssistantDrawer.show(context,
                      contextScreen: 'Memory Box'),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/mood',
                builder: (context, state) => MoodJournalScreen(
                  onAskKuboTap: () => AiAssistantDrawer.show(context,
                      contextScreen: 'Mood Journal'),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/tasks',
                builder: (context, state) => CareTasksScreen(
                  onAskKuboTap: () => AiAssistantDrawer.show(context,
                      contextScreen: 'Care Tasks'),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/health',
                builder: (context, state) => HealthVitalsScreen(
                  onAskKuboTap: () => AiAssistantDrawer.show(context,
                      contextScreen: 'Health & Vitals'),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/guide',
                builder: (context, state) => ActivityGuideScreen(
                  onAskKuboTap: () => AiAssistantDrawer.show(context,
                      contextScreen: 'Activity Guide'),
                ),
              ),
            ],
          ),
        ],
      ),
    ],
    redirect: (context, state) {
      final authState = ref.read(authProvider);
      final isLoggedIn = authState.user != null;
      final allowDevTools = ref.read(appConfigProvider).isDevToolsEnabled;
      final loc = state.matchedLocation;

      // Block /demo-login completely when dev tools are disabled (e.g., release builds).
      if (loc == '/demo-login' && !allowDevTools) {
        return isLoggedIn ? '/portal' : '/';
      }

      final isAuthPath = loc == '/' ||
          loc == '/login' ||
          loc == '/demo-login' ||
          loc == '/signup' ||
          loc == '/signup/finalize';

      if (!isLoggedIn && !isAuthPath) {
        return '/';
      }
      if (isLoggedIn && isAuthPath) {
        return '/portal';
      }
      return null;
    },
  );

  ref.onDispose(router.dispose);
  return router;
});
