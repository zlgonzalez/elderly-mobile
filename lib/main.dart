import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/config/app_config.dart';
import 'core/network/api_client.dart';
import 'core/security/inactivity_timeout_controller.dart';
import 'core/telemetry/telemetry_service.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/app_scroll_behavior.dart';
import 'core/router/app_router.dart';
import 'presentation/auth/auth_provider.dart';
import 'presentation/shared/inactivity_warning_dialog.dart';

export 'core/router/navigator_keys.dart' show rootScaffoldMessengerKey;

/// Chains font-error filtering with any previously registered async error handler
/// (such as TelemetryService's CrashInterceptor) so uncaught async crashes are never dropped.
ErrorCallback buildChainedPlatformErrorHandler(ErrorCallback? previousHandler) {
  return (Object error, StackTrace stack) {
    try {
      final msg = error.toString();
      if (msg.contains('google_fonts') || msg.contains('fonts.gstatic.com')) {
        return true;
      }
    } catch (_) {}
    return previousHandler?.call(error, stack) ?? false;
  };
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppConfigStorage.init();

  final initialConfig = AppConfig.fromEnvironment();
  TelemetryService.instance.initialize(
    ingestionUrl: initialConfig.telemetryIngestionUrl,
    appKey: initialConfig.telemetryAppKey,
    authTokenProvider: () => ApiClient.sharedAuthToken ?? '',
    privacySalt: initialConfig.telemetryPrivacySalt,
  );

  // FR-016: Chain (never overwrite) PlatformDispatcher.instance.onError so CrashInterceptor captures async crashes.
  final previousOnError = PlatformDispatcher.instance.onError;
  PlatformDispatcher.instance.onError =
      buildChainedPlatformErrorHandler(previousOnError);

  runApp(
    const ProviderScope(
      child: MontessoriCareApp(),
    ),
  );
}

class MontessoriCareApp extends ConsumerStatefulWidget {
  const MontessoriCareApp({super.key});

  @override
  ConsumerState<MontessoriCareApp> createState() => _MontessoriCareAppState();
}

class _MontessoriCareAppState extends ConsumerState<MontessoriCareApp>
    with WidgetsBindingObserver {
  InactivityTimeoutController? _inactivityController;
  final ValueNotifier<int> _warningSecondsNotifier = ValueNotifier<int>(60);
  DialogRoute<void>? _warningDialogRoute;
  bool _isLoggingOutForInactivity = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final config = ref.read(appConfigProvider);
      _ensureInactivityController(config.inactivityTimeout);
      if (ref.read(authProvider).isAuthenticated) {
        _inactivityController?.start();
      }
      ref
          .read(authProvider.notifier)
          .restoreSession(inactivityTimeout: config.inactivityTimeout);
    });
  }

  void _ensureInactivityController(Duration timeout) {
    if (_inactivityController != null &&
        _inactivityController!.timeout == timeout) {
      return;
    }
    _dismissInactivityWarningDialog();
    _inactivityController?.dispose();
    _inactivityController = InactivityTimeoutController(
      timeout: timeout,
      warningLeadTime: const Duration(seconds: 60),
      onWarningStart: _showInactivityWarningDialog,
      onWarningTick: (seconds) {
        _warningSecondsNotifier.value = seconds;
      },
      onWarningDismissed: _dismissInactivityWarningDialog,
      onActivityPersisted: (timestamp) {
        if (!mounted) return;
        ref.read(authProvider.notifier).recordActivity(timestamp);
      },
      onTimeout: _handleInactivityTimeout,
    );
  }

  void _showInactivityWarningDialog() {
    if (_warningDialogRoute != null || !mounted) return;
    final navState = rootNavigatorKey.currentState;
    final navContext = rootNavigatorKey.currentContext;
    if (navState == null || navContext == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && (_inactivityController?.isWarningVisible ?? false)) {
          _showInactivityWarningDialog();
        }
      });
      return;
    }

    final route = DialogRoute<void>(
      context: navContext,
      barrierDismissible: false,
      builder: (_) => InactivityWarningDialog(
        secondsRemaining: _warningSecondsNotifier,
        onStaySignedIn: () {
          _inactivityController?.recordActivity(fromWarningAction: true);
        },
        onSignOutNow: () {
          _inactivityController?.stop();
          _handleInactivityTimeout();
        },
      ),
    );
    _warningDialogRoute = route;
    navState.push(route).whenComplete(() {
      if (identical(_warningDialogRoute, route)) {
        _warningDialogRoute = null;
      }
    });
  }

  void _dismissInactivityWarningDialog() {
    final route = _warningDialogRoute;
    if (route == null) return;
    _warningDialogRoute = null;
    final navState = rootNavigatorKey.currentState;
    if (navState != null && route.isActive) {
      navState.removeRoute(route);
    }
  }

  Future<void> _handleInactivityTimeout() async {
    if (_isLoggingOutForInactivity) return;
    _isLoggingOutForInactivity = true;
    try {
      _inactivityController?.stop();
      _dismissInactivityWarningDialog();
      await ref.read(authProvider.notifier).logoutDueToInactivity();
      if (!mounted) return;
      ref.read(routerProvider).go('/');
    } finally {
      _isLoggingOutForInactivity = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _inactivityController?.handleLifecycleChange(state);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _warningDialogRoute = null;
    _inactivityController?.dispose();
    _warningSecondsNotifier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(routerProvider);

    ref.listen<Duration>(
      appConfigProvider.select((c) => c.inactivityTimeout),
      (_, timeout) {
        _ensureInactivityController(timeout);
        if (ref.read(authProvider).isAuthenticated) {
          _inactivityController?.start();
        }
      },
    );

    ref.listen<bool>(
      authProvider.select((s) => s.isAuthenticated),
      (_, isAuthenticated) {
        _ensureInactivityController(
          ref.read(appConfigProvider).inactivityTimeout,
        );
        if (isAuthenticated) {
          if (!(_inactivityController?.isActive ?? false)) {
            _inactivityController?.start();
          }
        } else {
          _inactivityController?.stop();
        }
      },
    );

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _inactivityController?.recordActivity(),
      onPointerMove: (_) => _inactivityController?.recordActivity(),
      child: MaterialApp.router(
        title: 'Kubo Care',
        scaffoldMessengerKey: rootScaffoldMessengerKey,
        theme: AppTheme.lightTheme,
        themeMode: ThemeMode.light,
        scrollBehavior: const AppScrollBehavior(),
        routerConfig: router,
        debugShowCheckedModeBanner: false,
      ),
    );
  }
}
