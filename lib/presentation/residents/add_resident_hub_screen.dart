import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../data/repositories/caregiver_access_repository.dart';
import '../../domain/entities/caregiver_access.dart';
import '../family_portal/resident_provider.dart';
import 'add_resident_provider.dart';

/// Hub screen (/residents/add) presenting the three clear paths:
/// 1. Add someone new, 2. Find an existing resident, 3. Try a demo resident (US2, US4, FR-021–FR-023).
class AddResidentHubScreen extends ConsumerStatefulWidget {
  const AddResidentHubScreen({super.key});

  @override
  ConsumerState<AddResidentHubScreen> createState() =>
      _AddResidentHubScreenState();
}

class _AddResidentHubScreenState extends ConsumerState<AddResidentHubScreen> {
  String? _addingDemoId;

  Future<void> _addDemo(DemoResidentSummary demo) async {
    setState(() => _addingDemoId = demo.id);
    try {
      final repo = ref.read(caregiverAccessRepositoryProvider);
      await repo.addDemoResident(demo.id);
      await ref
          .read(residentRosterProvider.notifier)
          .refresh(preferResidentId: demo.id);
      ref.invalidate(demoResidentsProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${demo.displayName} added to your care.'),
          backgroundColor: AppColors.primary,
        ),
      );
      context.go('/portal');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(mapCaregiverAccessError(e))),
      );
    } finally {
      if (mounted) {
        setState(() => _addingDemoId = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final demosAsync = ref.watch(demoResidentsProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        title: const Text(
          'Add a resident',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'How would you like to add a resident?',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Choose an option below to start managing daily care and routines.',
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                ),
                const SizedBox(height: 20),
                _ChoiceCard(
                  icon: Icons.person_add_alt_1_rounded,
                  title: 'Add someone new',
                  description:
                      'Create a new resident profile with their name and date of birth.',
                  onTap: () {
                    ref.read(addResidentDraftProvider.notifier).reset();
                    context.push('/residents/add/new');
                  },
                ),
                const SizedBox(height: 12),
                _ChoiceCard(
                  icon: Icons.search_rounded,
                  title: 'Find an existing resident',
                  description:
                      'Look up someone already registered and ask their family for access.',
                  onTap: () => context.push('/residents/add/find'),
                ),
                demosAsync.when(
                  data: (demos) {
                    if (demos.isEmpty) return const SizedBox.shrink();
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: 28),
                        Text(
                          'Try a demo resident',
                          style:
                              Theme.of(context).textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.textPrimary,
                                  ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Explore the full app instantly with a sample resident — no approval needed.',
                          style:
                              Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    color: AppColors.textSecondary,
                                  ),
                        ),
                        const SizedBox(height: 12),
                        ...demos.map(
                          (demo) => _DemoResidentTile(
                            demo: demo,
                            isAdding: _addingDemoId == demo.id,
                            onAdd: () => _addDemo(demo),
                          ),
                        ),
                      ],
                    );
                  },
                  loading: () => const Padding(
                    padding: EdgeInsets.only(top: 24),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  error: (_, __) => const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ChoiceCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;
  final VoidCallback onTap;

  const _ChoiceCard({
    required this.icon,
    required this.title,
    required this.description,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '$title. $description',
      child: Material(
        color: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppColors.borderLight),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: AppColors.surfaceVariant,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(icon, color: AppColors.primary, size: 28),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style:
                            Theme.of(context).textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.textPrimary,
                                ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        description,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: AppColors.textSecondary,
                            ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.textSecondary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DemoResidentTile extends StatelessWidget {
  final DemoResidentSummary demo;
  final bool isAdding;
  final VoidCallback onAdd;

  const _DemoResidentTile({
    required this.demo,
    required this.isAdding,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    final initial =
        demo.displayName.isNotEmpty ? demo.displayName[0].toUpperCase() : 'D';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AppColors.borderLight),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: AppColors.primaryLight,
                backgroundImage: demo.avatarUrl.startsWith('http')
                    ? NetworkImage(demo.avatarUrl)
                    : null,
                child: !demo.avatarUrl.startsWith('http')
                    ? Text(
                        initial,
                        style: const TextStyle(
                          color: AppColors.primary,
                          fontWeight: FontWeight.bold,
                        ),
                      )
                    : null,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            demo.displayName,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 16,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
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
                    ),
                    if (demo.age > 0)
                      Text(
                        'Age ${demo.age}',
                        style: const TextStyle(color: AppColors.textSecondary),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                height: 48,
                child: demo.added
                    ? OutlinedButton(
                        onPressed: null,
                        child: const Text('Added'),
                      )
                    : FilledButton(
                        onPressed: isAdding ? null : onAdd,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                        ),
                        child: isAdding
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Text('Add'),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
