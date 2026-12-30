import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../domain/entities/caregiver_access.dart';
import '../../domain/entities/resident.dart';
import '../../domain/entities/user_profile.dart';
import '../auth/auth_provider.dart';
import '../family_portal/resident_provider.dart';

/// Scoped resident switcher showing only residents the user can access,
/// a non-selectable "Waiting for approval" section for pending caregiver requests,
/// and an always-visible "Add a resident" CTA for caregivers (US1, FR-001–FR-004).
class ResidentSwitchModal extends ConsumerWidget {
  final VoidCallback? onAddResidentTap;

  const ResidentSwitchModal({super.key, this.onAddResidentTap});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => const ResidentSwitchModal(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final roster = ref.watch(residentRosterProvider);
    final activeResident = ref.watch(activeResidentProvider);
    final user = ref.watch(authProvider).user;
    final isCaregiver = user == null || user.role == UserRole.visitingCaregiver;

    return SafeArea(
      child: Material(
        color: AppColors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.82,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Switch resident',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: AppColors.textPrimary,
                            ),
                      ),
                    ),
                    Semantics(
                      label: 'Close resident switcher',
                      button: true,
                      child: IconButton(
                        constraints: const BoxConstraints(
                          minWidth: 48,
                          minHeight: 48,
                        ),
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (roster.isLoading && !roster.hasLoaded)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 24),
                            child: Center(child: CircularProgressIndicator()),
                          )
                        else if (roster.accessible.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            child: Text(
                              isCaregiver
                                  ? "You're not caring for anyone yet. Add your first resident below."
                                  : 'No residents linked yet.',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyMedium
                                  ?.copyWith(color: AppColors.textSecondary),
                              textAlign: TextAlign.center,
                            ),
                          )
                        else
                          ...roster.accessible.map(
                            (res) => _AccessibleResidentTile(
                              resident: res,
                              isSelected: activeResident?.id == res.id,
                              onTap: () {
                                ref
                                    .read(residentRosterProvider.notifier)
                                    .selectResident(res);
                                Navigator.of(context).maybePop();
                              },
                            ),
                          ),
                        if (isCaregiver && roster.pendingRequests.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          Text(
                            'Waiting for approval',
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textSecondary,
                                ),
                          ),
                          const SizedBox(height: 8),
                          ...roster.pendingRequests.map(
                            (req) => _PendingRequestTile(
                              request: req,
                              onCancel: () =>
                                  _confirmCancel(context, ref, req),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                if (isCaregiver) ...[
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 52,
                    child: FilledButton.icon(
                      onPressed: () {
                        if (onAddResidentTap != null) {
                          onAddResidentTap!();
                          return;
                        }
                        Navigator.of(context).maybePop();
                        context.push('/residents/add');
                      },
                      icon: const Icon(Icons.person_add_alt_1_rounded),
                      label: const Text('Add a resident'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        textStyle: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _confirmCancel(
    BuildContext context,
    WidgetRef ref,
    CaregiverAccessRequest req,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel access request?'),
        content: Text(
          'Withdraw your request to care for ${req.resident.displayName}? Family members will no longer be able to approve it.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Keep waiting'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Cancel request'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref
          .read(residentRosterProvider.notifier)
          .cancelPendingRequest(req.id);
    }
  }
}

class _AccessibleResidentTile extends StatelessWidget {
  final Resident resident;
  final bool isSelected;
  final VoidCallback onTap;

  const _AccessibleResidentTile({
    required this.resident,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final initial =
        resident.name.isNotEmpty ? resident.name[0].toUpperCase() : 'R';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: isSelected ? AppColors.surfaceVariant : AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: isSelected ? AppColors.primary : AppColors.borderLight,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: ListTile(
          minVerticalPadding: 12,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          leading: CircleAvatar(
            backgroundColor: AppColors.primaryLight,
            backgroundImage: resident.avatarUrl.startsWith('http')
                ? NetworkImage(resident.avatarUrl)
                : null,
            child: !resident.avatarUrl.startsWith('http')
                ? Text(
                    initial,
                    style: const TextStyle(
                      color: AppColors.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  )
                : null,
          ),
          title: Row(
            children: [
              Flexible(
                child: Text(
                  resident.name,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (resident.isDemo) ...[
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.primaryLight,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    'Demo',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ],
            ],
          ),
          subtitle: resident.age > 0 ? Text('Age ${resident.age}') : null,
          trailing: isSelected
              ? const Icon(Icons.check_circle_rounded, color: AppColors.primary)
              : const Icon(Icons.chevron_right_rounded,
                  color: AppColors.textSecondary),
          onTap: onTap,
        ),
      ),
    );
  }
}

class _PendingRequestTile extends StatelessWidget {
  final CaregiverAccessRequest request;
  final VoidCallback onCancel;

  const _PendingRequestTile({
    required this.request,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final res = request.resident;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: AppColors.surfaceVariant.withValues(alpha: 0.5),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: AppColors.borderLight),
        ),
        child: ListTile(
          minVerticalPadding: 10,
          enabled: false,
          leading: const CircleAvatar(
            backgroundColor: AppColors.borderLight,
            child: Icon(Icons.schedule_rounded, color: AppColors.textSecondary),
          ),
          title: Text(
            res.displayName,
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          subtitle: Text(
            res.age > 0
                ? 'Age ${res.age} · Waiting for family approval'
                : 'Waiting for family approval',
            style: const TextStyle(color: AppColors.textSecondary),
          ),
          trailing: TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 48),
            ),
            onPressed: onCancel,
            child: const Text('Cancel'),
          ),
        ),
      ),
    );
  }
}
