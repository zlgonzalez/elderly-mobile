import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/router/navigator_keys.dart';
import '../../data/repositories/care_tasks_repository.dart';
import '../../domain/entities/regimen_plan.dart';
import '../auth/auth_provider.dart';
import '../care_tasks/care_tasks_provider.dart';
import '../care_tasks/regimen_batch_provider.dart';
import '../care_tasks/widgets/regimen_preview_sheet.dart';
import '../family_portal/resident_provider.dart';
import '../notifications/notifications_provider.dart';
import 'sidebar_nav.dart';

class ResponsiveLayout extends ConsumerStatefulWidget {
  final StatefulNavigationShell navigationShell;

  const ResponsiveLayout({
    super.key,
    required this.navigationShell,
  });

  @override
  ConsumerState<ResponsiveLayout> createState() => _ResponsiveLayoutState();
}

class _ResponsiveLayoutState extends ConsumerState<ResponsiveLayout>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final residentId = ref.read(activeResidentProvider)?.id;
      if (residentId != null && residentId.isNotEmpty) {
        ref.read(regimenBatchProvider.notifier).refreshActiveJob(residentId);
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    rootScaffoldMessengerKey.currentState?.hideCurrentSnackBar();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted) return;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      ref.read(regimenBatchProvider.notifier).pausePolling();
      return;
    }
    if (state == AppLifecycleState.resumed) {
      ref.read(regimenBatchProvider.notifier).resumePolling();
      if (ref.read(authProvider).isAuthenticated) {
        ref.read(residentRosterProvider.notifier).refresh();
        ref.read(notificationsProvider.notifier).refresh();
        final residentId = ref.read(activeResidentProvider)?.id;
        if (residentId != null && residentId.isNotEmpty) {
          ref.read(regimenBatchProvider.notifier).refreshActiveJob(residentId);
        }
      }
    }
  }

  Future<void> _openBatchPreview(RegimenBatchCompletionEvent event) async {
    if (!mounted) return;
    if (ref.read(activeResidentProvider)?.id != event.residentId) {
      await ref.read(residentProvider.notifier).selectById(event.residentId);
      if (!mounted) return;
    }
    widget.navigationShell.goBranch(3);

    var plan = event.job.plan;
    if (plan == null) {
      await ref
          .read(regimenBatchProvider.notifier)
          .refreshActiveJob(event.residentId);
      if (!mounted) return;
      plan = ref
          .read(regimenBatchProvider)
          .jobForResident(event.residentId)
          ?.plan;
      if (plan == null) {
        try {
          final hydrated = await ref
              .read(careTasksRepositoryProvider)
              .getBatchJob(event.residentId, event.job.id);
          if (!mounted) return;
          plan = hydrated.plan;
        } catch (_) {}
      }
    }
    if (plan == null || !mounted) return;
    ref.read(careTasksProvider.notifier).setPreviewPlanFromBatch(plan);

    final navContext = rootNavigatorKey.currentContext;
    if (navContext == null || !navContext.mounted) return;
    await showModalBottomSheet<void>(
      context: navContext,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => const RegimenPreviewSheet(),
    );
  }

  void _handleCompletionEvent(RegimenBatchCompletionEvent event) {
    final messenger = rootScaffoldMessengerKey.currentState;
    if (messenger == null) return;

    messenger.hideCurrentSnackBar();
    if (event.job.status == BatchJobStatus.completed) {
      messenger.showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 6),
          content: Text(
            event.job.jobType == BatchJobType.refinement
                ? 'Refined 7-day regimen is ready for review.'
                : '7-day Montessori regimen is ready for review.',
          ),
          action: SnackBarAction(
            label: 'Review Plan',
            onPressed: () => _openBatchPreview(event),
          ),
        ),
      );
    } else if (event.job.status == BatchJobStatus.failed) {
      messenger.showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 6),
          content: Text(
            event.job.errorMessage?.isNotEmpty == true
                ? 'Regimen generation failed: ${event.job.errorMessage}'
                : 'Regimen generation failed. Open Care Tasks to retry or use baseline.',
          ),
          action: SnackBarAction(
            label: 'Open Tasks',
            onPressed: () async {
              if (!mounted) return;
              if (ref.read(activeResidentProvider)?.id != event.residentId) {
                await ref
                    .read(residentProvider.notifier)
                    .selectById(event.residentId);
                if (!mounted) return;
              }
              widget.navigationShell.goBranch(3);
            },
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<String?>(
      activeResidentProvider.select((r) => r?.id),
      (prev, next) {
        if (prev != next && next != null && next.isNotEmpty) {
          ref.read(regimenBatchProvider.notifier).refreshActiveJob(next);
        }
      },
    );

    ref.listen<RegimenBatchCompletionEvent?>(
      regimenBatchProvider.select((s) => s.lastCompletionEvent),
      (prev, next) {
        if (next != null && next.eventId != prev?.eventId) {
          _handleCompletionEvent(next);
        }
      },
    );

    final size = MediaQuery.of(context).size;
    final isLargeScreen = size.width >= 800;

    if (isLargeScreen) {
      return Scaffold(
        body: Row(
          children: [
            SidebarNav(navigationShell: widget.navigationShell),
            const VerticalDivider(thickness: 1, width: 1),
            Expanded(
              child: widget.navigationShell,
            ),
          ],
        ),
      );
    }

    return Scaffold(
      body: widget.navigationShell,
    );
  }
}
