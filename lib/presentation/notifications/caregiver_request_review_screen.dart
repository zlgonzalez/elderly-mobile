import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../data/repositories/caregiver_access_repository.dart';
import '../../domain/entities/caregiver_access.dart';
import '../../domain/entities/user_profile.dart';
import '../auth/auth_provider.dart';
import 'notifications_provider.dart';

/// Deep-link target (/caregiver-requests/:requestId) allowing an approved family
/// member to review and Approve or Decline a caregiver's access request (FR-015, FR-016, FR-020).
class CaregiverRequestReviewScreen extends ConsumerStatefulWidget {
  final String requestId;

  const CaregiverRequestReviewScreen({super.key, required this.requestId});

  @override
  ConsumerState<CaregiverRequestReviewScreen> createState() =>
      _CaregiverRequestReviewScreenState();
}

class _CaregiverRequestReviewScreenState
    extends ConsumerState<CaregiverRequestReviewScreen> {
  bool _submitting = false;
  FamilyDecisionSummary? _decision;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final notifs = ref.read(notificationsProvider).items;
      final hasMatch = notifs.any((n) => n.requestId == widget.requestId);
      if (!hasMatch) {
        ref.read(notificationsProvider.notifier).refresh();
      }
    });
  }

  Future<void> _approve() async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _statusMessage = null;
    });
    try {
      final res = await ref
          .read(caregiverAccessRepositoryProvider)
          .approveRequest(widget.requestId);
      await ref.read(notificationsProvider.notifier).refresh();
      if (!mounted) return;
      setState(() => _decision = res);
    } catch (e) {
      if (!mounted) return;
      setState(() => _statusMessage = mapCaregiverAccessError(e));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _decline() async {
    if (_submitting) return;
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => const _DeclineReasonDialog(),
    );
    if (reason == null || !mounted) return;

    setState(() {
      _submitting = true;
      _statusMessage = null;
    });
    try {
      final res = await ref
          .read(caregiverAccessRepositoryProvider)
          .declineRequest(widget.requestId, reason: reason);
      await ref.read(notificationsProvider.notifier).refresh();
      if (!mounted) return;
      setState(() => _decision = res);
    } catch (e) {
      if (!mounted) return;
      setState(() => _statusMessage = mapCaregiverAccessError(e));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).user;
    final isFamily = user?.role == UserRole.familyMember;
    final notifs = ref.watch(notificationsProvider).items;
    final matchingNotif =
        notifs.where((n) => n.requestId == widget.requestId).firstOrNull;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        title: const Text(
          'Caregiver access request',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.borderLight),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    matchingNotif?.title ?? 'Caregiver access request',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    matchingNotif?.body ??
                        'Approving lets this caregiver view your loved one’s care history, log daily care, and generate 7-day regimens. You can remove their access at any time.',
                    style: Theme.of(context)
                        .textTheme
                        .bodyLarge
                        ?.copyWith(color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 16),
                  if (_decision != null) ...[
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceVariant,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        _decision!.status == 'approved'
                            ? 'Request approved. The caregiver now has care access.'
                            : 'Request declined. The caregiver was not granted access.',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      height: 48,
                      child: FilledButton(
                        onPressed: () => context.go('/portal'),
                        child: const Text('Back to dashboard'),
                      ),
                    ),
                  ] else if (_statusMessage != null) ...[
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.amber.shade50,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.amber.shade300),
                      ),
                      child: Text(_statusMessage!),
                    ),
                  ] else if (matchingNotif != null && matchingNotif.isResolved) ...[
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceVariant,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Text(
                        'This caregiver access request has already been decided.',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      height: 48,
                      child: FilledButton(
                        onPressed: () => context.go('/portal'),
                        child: const Text('Back to dashboard'),
                      ),
                    ),
                  ] else if (!isFamily) ...[
                    const Text(
                      'Only an approved family member of this resident can approve or decline this request.',
                      style: TextStyle(color: AppColors.textSecondary),
                    ),
                  ] else ...[
                    Row(
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: 52,
                            child: OutlinedButton(
                              onPressed: _submitting ? null : _decline,
                              child: const Text('Decline'),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: SizedBox(
                            height: 52,
                            child: FilledButton(
                              onPressed: _submitting ? null : _approve,
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.primary,
                                foregroundColor: Colors.white,
                              ),
                              child: _submitting
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2, color: Colors.white),
                                    )
                                  : const Text('Approve'),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DeclineReasonDialog extends StatefulWidget {
  const _DeclineReasonDialog();

  @override
  State<_DeclineReasonDialog> createState() => _DeclineReasonDialogState();
}

class _DeclineReasonDialogState extends State<_DeclineReasonDialog> {
  final _reasonCtrl = TextEditingController();

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Decline access request?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'The caregiver will not gain any access. You can optionally share a short reason.',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _reasonCtrl,
            maxLength: 280,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Reason (optional)',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_reasonCtrl.text.trim()),
          child: const Text('Decline'),
        ),
      ],
    );
  }
}
