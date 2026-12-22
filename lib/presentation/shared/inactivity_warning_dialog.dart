import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';

/// Accessible 60-second pre-timeout warning dialog shown in the foreground
/// before automatic caregiver session logoff (FR-011).
class InactivityWarningDialog extends StatelessWidget {
  final ValueNotifier<int> secondsRemaining;
  final VoidCallback onStaySignedIn;
  final VoidCallback onSignOutNow;

  const InactivityWarningDialog({
    super.key,
    required this.secondsRemaining,
    required this.onStaySignedIn,
    required this.onSignOutNow,
  });

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.lock_clock, color: AppColors.primary, size: 24),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Session Expiring Soon',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                ),
              ),
            ),
          ],
        ),
        content: ValueListenableBuilder<int>(
          valueListenable: secondsRemaining,
          builder: (context, seconds, _) {
            return Text(
              'To protect resident health information, you will be signed out in $seconds seconds due to inactivity.',
              key: const Key('inactivity_countdown_text'),
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 14,
                height: 1.4,
              ),
            );
          },
        ),
        actions: [
          TextButton(
            key: const Key('inactivity_sign_out_button'),
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 48),
            ),
            onPressed: onSignOutNow,
            child: const Text('Sign Out'),
          ),
          ElevatedButton(
            key: const Key('inactivity_stay_signed_in_button'),
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(48, 48),
            ),
            onPressed: onStaySignedIn,
            child: const Text('Stay Signed In'),
          ),
        ],
      ),
    );
  }
}
