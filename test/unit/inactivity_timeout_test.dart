import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:elderly_mobile/core/security/inactivity_timeout_controller.dart';
import 'package:elderly_mobile/presentation/shared/inactivity_warning_dialog.dart';

void main() {
  group('Caregiver Inactivity Session Timeout (FR-011)', () {
    test('triggers warning in foreground, resets on Stay Signed In, and logs out on expiry', () async {
      bool warningStarted = false;
      bool warningDismissed = false;
      bool timedOut = false;

      final controller = InactivityTimeoutController(
        timeout: const Duration(milliseconds: 2200),
        warningLeadTime: const Duration(seconds: 2),
        onWarningStart: () => warningStarted = true,
        onWarningDismissed: () => warningDismissed = true,
        onTimeout: () => timedOut = true,
      );

      controller.start();
      await Future.delayed(const Duration(milliseconds: 350));
      expect(warningStarted, isTrue);
      expect(controller.isWarningVisible, isTrue);
      expect(timedOut, isFalse);

      // Explicit Stay Signed In dismisses warning and resets timer
      controller.recordActivity(fromWarningAction: true);
      expect(warningDismissed, isTrue);
      expect(controller.isWarningVisible, isFalse);

      // Let full timeout elapse
      await Future.delayed(const Duration(milliseconds: 2500));
      expect(timedOut, isTrue);
      controller.dispose();
    });

    test('immediately expires session upon resume if backgrounded past 15 minutes', () {
      DateTime fakeNow = DateTime(2026, 12, 22, 10, 0, 0);
      bool timedOut = false;

      final controller = InactivityTimeoutController(
        timeout: const Duration(minutes: 15),
        clock: () => fakeNow,
        onWarningStart: () {},
        onTimeout: () => timedOut = true,
      );

      controller.start();
      controller.handleLifecycleChange(AppLifecycleState.paused);

      // Advance clock by 16 minutes while backgrounded
      fakeNow = fakeNow.add(const Duration(minutes: 16));
      controller.handleLifecycleChange(AppLifecycleState.resumed);

      expect(timedOut, isTrue);
      controller.dispose();
    });

    testWidgets('InactivityWarningDialog renders countdown and invokes Stay Signed In / Sign Out',
        (tester) async {
      final seconds = ValueNotifier<int>(45);
      bool stayed = false;
      bool signedOut = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: InactivityWarningDialog(
              secondsRemaining: seconds,
              onStaySignedIn: () => stayed = true,
              onSignOutNow: () => signedOut = true,
            ),
          ),
        ),
      );

      expect(find.textContaining('45 seconds'), findsOneWidget);
      await tester.tap(find.byKey(const Key('inactivity_stay_signed_in_button')));
      expect(stayed, isTrue);

      await tester.tap(find.byKey(const Key('inactivity_sign_out_button')));
      expect(signedOut, isTrue);
      seconds.dispose();
    });
  });
}
