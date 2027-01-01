import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../data/repositories/caregiver_access_repository.dart';
import '../../domain/entities/caregiver_access.dart';
import '../../domain/entities/user_profile.dart';
import '../auth/auth_provider.dart';
import '../family_portal/resident_provider.dart';
import '../notifications/notifications_provider.dart';

/// Family caregiver-management screen (/residents/:patientId/caregivers):
/// lists pending requests (Approve/Decline), active caregivers (Remove access),
/// and recent decisions (US5, FR-016, FR-019, FR-019a, FR-020).
class FamilyCaregiversScreen extends ConsumerStatefulWidget {
  final String patientId;

  const FamilyCaregiversScreen({super.key, required this.patientId});

  @override
  ConsumerState<FamilyCaregiversScreen> createState() =>
      _FamilyCaregiversScreenState();
}

class _FamilyCaregiversScreenState
    extends ConsumerState<FamilyCaregiversScreen> {
  FamilyCaregiverAccessView? _view;
  bool _loading = true;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final user = ref.read(authProvider).user;
      if (user?.role == UserRole.familyMember) {
        _load();
      } else {
        setState(() {
          _loading = false;
          _error =
              'Only approved family members can manage caregiver access for this resident.';
        });
      }
    });
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await ref
          .read(caregiverAccessRepositoryProvider)
          .getFamilyCaregiverAccess(widget.patientId);
      if (!mounted) return;
      setState(() {
        _view = data;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = mapCaregiverAccessError(e);
        _loading = false;
      });
    }
  }

  Future<void> _approve(FamilyPendingRequest req) async {
    if (_submitting) return;
    setState(() => _submitting = true);
    try {
      await ref.read(caregiverAccessRepositoryProvider).approveRequest(req.id);
      await ref.read(notificationsProvider.notifier).refresh();
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(mapCaregiverAccessError(e))),
      );
      await _load();
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _decline(FamilyPendingRequest req) async {
    if (_submitting) return;
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => _CaregiverReasonDialog(
        title: 'Decline ${req.caregiverName}?',
        confirmLabel: 'Decline',
      ),
    );
    if (reason == null || !mounted) return;

    setState(() => _submitting = true);
    try {
      await ref
          .read(caregiverAccessRepositoryProvider)
          .declineRequest(req.id, reason: reason);
      await ref.read(notificationsProvider.notifier).refresh();
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(mapCaregiverAccessError(e))),
      );
      await _load();
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _removeCaregiver(ActiveCaregiverEntry cg) async {
    if (_submitting) return;
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => _CaregiverReasonDialog(
        title: 'Remove ${cg.name}?',
        description:
            'They will immediately lose access to your loved one’s records and care actions. Existing records will remain safely with your loved one.',
        confirmLabel: 'Remove access',
        isDestructive: true,
      ),
    );
    if (reason == null || !mounted) return;

    setState(() => _submitting = true);
    try {
      await ref
          .read(caregiverAccessRepositoryProvider)
          .removeCaregiver(widget.patientId, cg.id, reason: reason);
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(mapCaregiverAccessError(e))),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  String _formatSince(DateTime since) {
    final local = since.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    return 'Since $y-$m-$d';
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).user;
    final isFamily = user?.role == UserRole.familyMember;
    final roster = ref.watch(residentRosterProvider);
    final hasResidentAccess = !roster.hasLoaded ||
        roster.accessible.any((r) => r.id == widget.patientId);

    if (!isFamily || !hasResidentAccess) {
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: AppColors.surface,
          foregroundColor: AppColors.textPrimary,
          elevation: 0,
          title: const Text(
            'Caregivers',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        body: const Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Only approved family members of this resident can view or manage caregiver access.',
            style: TextStyle(color: AppColors.textSecondary),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        title: const Text(
          'Caregivers',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? ListView(
                    padding: const EdgeInsets.all(24),
                    children: [
                      Text(_error!,
                          style: TextStyle(color: Colors.red.shade800)),
                      const SizedBox(height: 12),
                      FilledButton(onPressed: _load, child: const Text('Retry')),
                    ],
                  )
                : ListView(
                    padding: const EdgeInsets.all(20),
                    children: [
                      Text(
                        'Pending requests (${_view?.pending.length ?? 0})',
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 10),
                      if (_view == null || _view!.pending.isEmpty)
                        const Padding(
                          padding: EdgeInsets.only(bottom: 20),
                          child: Text(
                            'No pending requests right now.',
                            style: TextStyle(color: AppColors.textSecondary),
                          ),
                        )
                      else
                        ..._view!.pending.map(
                          (req) => Card(
                            margin: const EdgeInsets.only(bottom: 12),
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    req.caregiverName,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16,
                                    ),
                                  ),
                                  if (req.statedRole.isNotEmpty)
                                    Text(req.statedRole,
                                        style: const TextStyle(
                                            color: AppColors.textSecondary)),
                                  if (req.message.isNotEmpty) ...[
                                    const SizedBox(height: 6),
                                    Text(req.message),
                                  ],
                                  const SizedBox(height: 12),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: SizedBox(
                                          height: 48,
                                          child: OutlinedButton(
                                            onPressed: () => _decline(req),
                                            child: const Text('Decline'),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: SizedBox(
                                          height: 48,
                                          child: FilledButton(
                                            onPressed: () => _approve(req),
                                            style: FilledButton.styleFrom(
                                              backgroundColor:
                                                  AppColors.primary,
                                              foregroundColor: Colors.white,
                                            ),
                                            child: const Text('Approve'),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      const SizedBox(height: 12),
                      Text(
                        'Current caregivers (${_view?.caregivers.length ?? 0})',
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 10),
                      if (_view == null || _view!.caregivers.isEmpty)
                        const Text(
                          'No caregivers currently have access.',
                          style: TextStyle(color: AppColors.textSecondary),
                        )
                      else
                        ..._view!.caregivers.map(
                          (cg) => Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: ListTile(
                              title: Text(cg.name,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600)),
                              subtitle: Text(
                                [
                                  if (cg.statedRole.isNotEmpty) cg.statedRole,
                                  cg.accessSource,
                                  _formatSince(cg.since),
                                ].join(' · '),
                              ),
                              trailing: TextButton(
                                style: TextButton.styleFrom(
                                  minimumSize: const Size(48, 48),
                                  foregroundColor: Colors.red.shade700,
                                ),
                                onPressed: _submitting
                                    ? null
                                    : () => _removeCaregiver(cg),
                                child: const Text('Remove access'),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
      ),
    );
  }
}

class _CaregiverReasonDialog extends StatefulWidget {
  final String title;
  final String? description;
  final String confirmLabel;
  final bool isDestructive;

  const _CaregiverReasonDialog({
    required this.title,
    this.description,
    required this.confirmLabel,
    this.isDestructive = false,
  });

  @override
  State<_CaregiverReasonDialog> createState() => _CaregiverReasonDialogState();
}

class _CaregiverReasonDialogState extends State<_CaregiverReasonDialog> {
  final _reasonCtrl = TextEditingController();

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.description != null) ...[
            Text(widget.description!),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _reasonCtrl,
            maxLength: 280,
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
          style: widget.isDestructive
              ? FilledButton.styleFrom(backgroundColor: Colors.red.shade700)
              : null,
          onPressed: () => Navigator.of(context).pop(_reasonCtrl.text.trim()),
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}
