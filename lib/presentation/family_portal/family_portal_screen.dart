import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';
import '../../domain/entities/memory_item.dart';
import '../../domain/entities/user_profile.dart';
import '../auth/auth_provider.dart';
import '../health_vitals/meal_tracker_provider.dart';
import '../memory_box/memory_box_provider.dart';
import '../mood_journal/mood_journal_provider.dart';
import '../notifications/notifications_provider.dart';
import '../shared/no_residents_empty_state.dart';
import '../shared/resident_header.dart';
import '../shared/ask_kubo_floating_button.dart';
import 'resident_provider.dart';
import 'widgets/wellbeing_alert_banner.dart';

class FamilyPortalScreen extends ConsumerWidget {
  final VoidCallback? onNavigateToActivities;
  final VoidCallback? onNavigateToMemories;
  final VoidCallback? onOpenAiAssistant;
  final VoidCallback? onAskKuboTap;

  const FamilyPortalScreen({
    super.key,
    this.onNavigateToActivities,
    this.onNavigateToMemories,
    this.onOpenAiAssistant,
    this.onAskKuboTap,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final resident = ref.watch(activeResidentProvider);
    final user = ref.watch(authProvider).user;
    final isFamily = user?.role == UserRole.familyMember;
    final pendingFamilyNotices = ref.watch(
      notificationsProvider.select((s) => s.pendingFamilyAccessRequests),
    );
    final memoryState = ref.watch(memoryBoxProvider);
    final mealState = ref.watch(mealTrackerProvider);
    final moodState = ref.watch(moodJournalProvider);
    final lowIntakeMeal =
        mealState.todayMeals.where((m) => m.isLowIntake).firstOrNull;
    final latestMood = moodState.latest;
    final MemoryItem? latestMemory = memoryState.memories.isEmpty
        ? null
        : memoryState.memories.reduce(
            (a, b) => b.date.isAfter(a.date) ? b : a,
          );

    if (resident == null) {
      return Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: Column(
            children: [
              const ResidentHeader(activeTabIndex: 0),
              Expanded(
                child: NoResidentsEmptyState(
                  onRefresh: () async {
                    await ref.read(residentRosterProvider.notifier).refresh();
                    await ref.read(notificationsProvider.notifier).refresh();
                  },
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            const ResidentHeader(activeTabIndex: 0),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () async {
                  await ref.read(residentRosterProvider.notifier).refresh();
                  await ref.read(notificationsProvider.notifier).refresh();
                  await ref.read(memoryBoxProvider.notifier).loadMemories();
                },
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.only(bottom: 80),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (isFamily && pendingFamilyNotices.isNotEmpty)
                        Container(
                          margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceVariant,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: AppColors.primary),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.person_add_alt_1_rounded,
                                  color: AppColors.primary),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  pendingFamilyNotices.first.title,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                              ),
                              TextButton(
                                style: TextButton.styleFrom(
                                  minimumSize: const Size(48, 48),
                                ),
                                onPressed: () {
                                  final reqId =
                                      pendingFamilyNotices.first.requestId;
                                  if (reqId != null && reqId.isNotEmpty) {
                                    context.push('/caregiver-requests/$reqId');
                                  } else {
                                    context.push('/notifications');
                                  }
                                },
                                child: const Text('Review'),
                              ),
                            ],
                          ),
                        ),
                      if (isFamily)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(48, 48),
                              ),
                              onPressed: () => context
                                  .push('/residents/${resident.id}/caregivers'),
                              icon: const Icon(Icons.people_outline_rounded),
                              label: const Text('Caregivers'),
                            ),
                          ),
                        ),
                    // Dynamic wellbeing alert banner bound to active resident's low-intake meal
                    if (lowIntakeMeal != null)
                      WellbeingAlertBanner(
                        title:
                            '${lowIntakeMeal.mealType.label} Intake Alert (${lowIntakeMeal.actualIntakePercent}% Eaten)',
                        message:
                            '${resident.name} consumed ${lowIntakeMeal.actualIntakePercent}% of ${lowIntakeMeal.items.isNotEmpty ? lowIntakeMeal.items.map((i) => i.name).join(' & ') : 'their meal'}.',
                        onTap: () => context.go('/health'),
                      ),

                    // Recent Mood Status Card (bound dynamically to active resident's mood journal)
                    InkWell(
                      onTap: () => context.go('/mood'),
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        margin: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 6),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.borderLight),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: AppColors.surfaceVariant,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                latestMood?.mood.emoji ?? '☀️',
                                style: const TextStyle(fontSize: 24),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Recent Mood',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: AppColors.textSecondary,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    latestMood?.mood.label ??
                                        'No mood logged yet',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(
                                          fontWeight: FontWeight.bold,
                                        ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    latestMood != null
                                        ? 'Logged by ${latestMood.recordedBy}'
                                        : 'Tap to log a mood check-in',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(Icons.arrow_forward_ios,
                                size: 14, color: AppColors.textMuted),
                          ],
                        ),
                      ),
                    ),

                    // "Their Story" Card
                    Container(
                      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppColors.borderLight),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withAlpha(5),
                            blurRadius: 10,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Their Story',
                                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                      fontFamily: 'NotoSerif',
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.textPrimary,
                                    ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: AppColors.surfaceVariant,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Text(
                                  'Life Portrait',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            resident.biography,
                            style: const TextStyle(
                              fontSize: 14,
                              color: AppColors.textSecondary,
                              height: 1.4,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: AppColors.borderLight),
                            ),
                            child: Text(
                              '"${resident.quote}"',
                              style: const TextStyle(
                                fontStyle: FontStyle.italic,
                                color: AppColors.textPrimary,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: resident.interests.map((interest) {
                              return Chip(
                                label: Text(interest, style: const TextStyle(fontSize: 11)),
                                backgroundColor: AppColors.surfaceVariant,
                                side: BorderSide.none,
                                padding: const EdgeInsets.all(4),
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 16),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton.icon(
                              onPressed: () => context.push('/story'),
                              icon: const Icon(Icons.auto_stories, size: 18),
                              label: const Text('Their Full Story & Milestones'),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Montessori Guide Banner Card
                    Container(
                      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF2D6A4F), Color(0xFF40916C)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.white.withAlpha(50),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              'Personalised for ${resident.name.split(' ').first}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          const Text(
                            'Montessori Activity Guide',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 19,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Activities drawn from their life story and hobbies. Designed for purpose, dignity, and engagement.',
                            style: TextStyle(
                              color: Color(0xFFE8F5E9),
                              fontSize: 13,
                              height: 1.3,
                            ),
                          ),
                          const SizedBox(height: 14),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: AppColors.primary,
                            ),
                            onPressed: onNavigateToActivities,
                            child: const Text('Explore Montessori Guide →'),
                          ),
                        ],
                      ),
                    ),

                    // Latest Memory Card
                    Container(
                      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: AppColors.borderLight),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Latest Memory',
                                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.bold,
                                    ),
                              ),
                              TextButton(
                                onPressed: onNavigateToMemories,
                                child: const Text('View All'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          if (memoryState.isLoading && latestMemory == null)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 12),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                  SizedBox(width: 12),
                                  Text(
                                    'Loading latest memory...',
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          else if (latestMemory == null)
                            Row(
                              children: [
                                Container(
                                  width: 56,
                                  height: 56,
                                  decoration: BoxDecoration(
                                    color: AppColors.surfaceVariant,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Icon(
                                    Icons.photo_library_outlined,
                                    color: AppColors.textSecondary,
                                    size: 26,
                                  ),
                                ),
                                const SizedBox(width: 14),
                                const Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'No memories shared yet',
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 15,
                                        ),
                                      ),
                                      SizedBox(height: 2),
                                      Text(
                                        'Add photos, stories, or letters in Memory Box.',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            )
                          else
                            Row(
                              children: [
                                Container(
                                  width: 56,
                                  height: 56,
                                  decoration: BoxDecoration(
                                    color: AppColors.primaryLight,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(
                                    _memoryFormatIcon(latestMemory.format),
                                    color: AppColors.primary,
                                    size: 28,
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        latestMemory.title,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 15,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        _formatMemorySubtitle(latestMemory),
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            ),
          ],
        ),
      ),
      floatingActionButton: AskKuboFloatingButton(
        onPressed: onAskKuboTap ?? onOpenAiAssistant,
        contextScreen: 'Family Portal',
      ),
    );
  }

  static IconData _memoryFormatIcon(MemoryFormat format) {
    switch (format) {
      case MemoryFormat.photo:
        return Icons.photo_library;
      case MemoryFormat.story:
        return Icons.auto_stories;
      case MemoryFormat.letter:
        return Icons.mail_outline;
      case MemoryFormat.video:
        return Icons.videocam;
    }
  }

  static String _formatMemorySubtitle(MemoryItem memory) {
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    final dateStr =
        '${months[memory.date.month - 1]} ${memory.date.day}, ${memory.date.year}';
    final sharedBy = memory.sharedBy.trim();
    if (sharedBy.isEmpty) {
      return dateStr;
    }
    return '$dateStr · Shared by $sharedBy';
  }
}
