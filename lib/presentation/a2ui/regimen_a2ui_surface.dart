import 'package:a2ui_core/a2ui_core.dart';
import 'package:a2ui_flutter/a2ui_flutter.dart';
import 'package:a2ui_flutter/basic_catalog.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../domain/entities/care_task.dart';
import '../../domain/entities/regimen_plan.dart';
import 'kubo_regimen_catalog.dart';
import 'step_text_formatter.dart';

/// Translates Kubo domain models ([RegimenPlan], [CareTask]) into A2UI v1.0
/// message payloads targeting [kuboRegimenCatalogId].
abstract final class RegimenA2uiBlueprintBuilder {
  /// Builds an A2UI v1.0 `createSurface` payload for reviewing a generated
  /// 7-day [RegimenPlan] before applying it.
  static List<Map<String, Object?>> buildPlanPreviewMessages(
    RegimenPlan plan, {
    String surfaceId = 'regimen_preview',
  }) {
    final components = <Map<String, Object?>>[];
    final rootChildren = <String>[];

    // 1. Clinical scorecard + safety callout component
    final scorecard = plan.scorecard;
    if (scorecard != null ||
        plan.safetyFlags.isNotEmpty ||
        plan.hasCriticalSafetyBlock) {
      rootChildren.add('scorecard');
      components.add(<String, Object?>{
        'id': 'scorecard',
        'component': 'RegimenClinicalScorecard',
        'generationSource': plan.generationSource.displayName,
        if (scorecard != null) ...<String, Object?>{
          'compositeScore': scorecard.compositeScore,
          'cognitiveScore': scorecard.cognitiveAlignmentScore,
          'physicalScore': scorecard.physicalAccessibilityScore,
          'engagementScore': scorecard.purposefulEngagementScore,
          'safetyScore': scorecard.safetyControlOfErrorScore,
          'balanceScore': scorecard.modalityBalanceScore,
          'feedback': scorecard.feedback,
          'isLowScore': scorecard.isLowScore,
        },
        'isBlocked': plan.hasCriticalSafetyBlock,
        'safetyFlags': plan.safetyFlags,
      });
    }

    // 2. 7-day schedule + activity cards
    final grouped = plan.itemsGroupedByDay;
    final dayKeys = grouped.keys.toList()..sort();
    final activityIds = <String>[];
    var cardIndex = 0;

    for (final dayNum in dayKeys) {
      final dayItems = grouped[dayNum] ?? const <CareTask>[];
      for (var i = 0; i < dayItems.length; i++) {
        final task = dayItems[i];
        final compId = 'activity_${dayNum}_${cardIndex++}';
        activityIds.add(compId);
        components.add(
          _activityCardComponent(
            id: compId,
            task: task,
            dayNumber: dayNum,
            mode: 'preview',
            // Expand all activities on the first day so caregivers immediately
            // see full tray setup, materials, steps, and clinical guidance.
            initiallyExpanded: dayNum == dayKeys.first || i == 0,
          ),
        );
      }
    }

    if (activityIds.isNotEmpty) {
      rootChildren.add('schedule');
      components.add(<String, Object?>{
        'id': 'schedule',
        'component': 'RegimenDaySchedule',
        'dayNumbers': dayKeys,
        'children': activityIds,
      });
    }

    components.insert(0, <String, Object?>{
      'id': 'root',
      'component': 'Column',
      'align': 'stretch',
      'children': rootChildren,
    });

    return <Map<String, Object?>>[
      <String, Object?>{
        'version': A2uiProtocolVersion.v1_0.jsonValue,
        'createSurface': <String, Object?>{
          'surfaceId': surfaceId,
          'catalogId': kuboRegimenCatalogId,
          'components': components,
        },
      },
    ];
  }

  /// Builds an A2UI v1.0 `createSurface` payload for reviewing a single applied
  /// [CareTask] from the Care Tasks list.
  static List<Map<String, Object?>> buildTaskDetailMessages(
    CareTask task, {
    String surfaceId = 'task_detail',
    bool showActions = true,
  }) {
    final isPending = task.status == TaskStatus.pending;
    final rootCard = _activityCardComponent(
      id: 'root',
      task: task,
      dayNumber: task.dayNumber,
      mode: 'detail',
      initiallyExpanded: true,
      includeActions: showActions && isPending,
    );

    return <Map<String, Object?>>[
      <String, Object?>{
        'version': A2uiProtocolVersion.v1_0.jsonValue,
        'createSurface': <String, Object?>{
          'surfaceId': surfaceId,
          'catalogId': kuboRegimenCatalogId,
          'components': <Map<String, Object?>>[rootCard],
        },
      },
    ];
  }

  static Map<String, Object?> _activityCardComponent({
    required String id,
    required CareTask task,
    required int? dayNumber,
    required String mode,
    required bool initiallyExpanded,
    bool includeActions = false,
  }) {
    final domain = (task.montessoriDomain != null &&
            task.montessoriDomain!.trim().isNotEmpty)
        ? task.montessoriDomain!.trim()
        : task.category.displayName;

    return <String, Object?>{
      'id': id,
      'component': 'RegimenActivityCard',
      'activityId': task.id,
      'dayNumber': ?dayNumber,
      'time': task.time,
      'title': task.title,
      'description': task.description,
      'domain': domain,
      'category': task.category.displayName,
      'status': task.status.name,
      'mode': mode,
      'initiallyExpanded': initiallyExpanded,
      if (task.materialsTraySetup != null &&
          task.materialsTraySetup!.trim().isNotEmpty)
        'traySetup': task.materialsTraySetup!.trim(),
      'materials': task.materials,
      'steps': task.steps,
      if (task.scriptPrompt != null && task.scriptPrompt!.trim().isNotEmpty)
        'scriptPrompt': task.scriptPrompt!.trim(),
      if (task.dignityTip != null && task.dignityTip!.trim().isNotEmpty)
        'dignityTip': task.dignityTip!.trim(),
      if (task.safetyComfort != null && task.safetyComfort!.trim().isNotEmpty)
        'safetyComfort': task.safetyComfort!.trim(),
      if (task.historicalConnection != null &&
          task.historicalConnection!.trim().isNotEmpty)
        'historicalConnection': task.historicalConnection!.trim(),
      if (includeActions) ...<String, Object?>{
        'completeAction': <String, Object?>{
          'event': <String, Object?>{
            'name': 'mark_completed',
            'context': <String, Object?>{'taskId': task.id},
          },
        },
        'skipAction': <String, Object?>{
          'event': <String, Object?>{
            'name': 'skip_activity',
            'context': <String, Object?>{'taskId': task.id},
          },
        },
      },
    };
  }
}

/// Renders a Kubo Regimen A2UI v1.0 surface using the official `a2ui_flutter`
/// [A2uiSurface] renderer and [MessageProcessor].
class RegimenA2uiSurface extends StatefulWidget {
  final String surfaceId;
  final String contentKey;
  final List<Map<String, Object?>> messages;
  final void Function(A2uiRendererAction action)? onAction;
  final WidgetBuilder? fallbackBuilder;

  const RegimenA2uiSurface({
    super.key,
    required this.surfaceId,
    required this.contentKey,
    required this.messages,
    this.onAction,
    this.fallbackBuilder,
  });

  factory RegimenA2uiSurface.forPlan({
    Key? key,
    required RegimenPlan plan,
    void Function(A2uiRendererAction action)? onAction,
  }) {
    final surfaceId = 'regimen_preview_${plan.id}';
    return RegimenA2uiSurface(
      key: key,
      surfaceId: surfaceId,
      contentKey:
          '${plan.id}:${plan.items.length}:${plan.scorecard?.compositeScore}:${plan.safetyFlags.length}',
      messages: RegimenA2uiBlueprintBuilder.buildPlanPreviewMessages(
        plan,
        surfaceId: surfaceId,
      ),
      onAction: onAction,
    );
  }

  factory RegimenA2uiSurface.forTask({
    Key? key,
    required CareTask task,
    bool showActions = true,
    void Function(A2uiRendererAction action)? onAction,
  }) {
    final surfaceId = 'task_detail_${task.id}';
    return RegimenA2uiSurface(
      key: key,
      surfaceId: surfaceId,
      contentKey: '${task.id}:${task.status.name}:${task.steps.length}',
      messages: RegimenA2uiBlueprintBuilder.buildTaskDetailMessages(
        task,
        surfaceId: surfaceId,
        showActions: showActions,
      ),
      onAction: onAction,
      fallbackBuilder: (_) => _TaskDetailFallbackCard(task: task),
    );
  }

  @override
  State<RegimenA2uiSurface> createState() => _RegimenA2uiSurfaceState();
}

class _RegimenA2uiSurfaceState extends State<RegimenA2uiSurface> {
  late MessageProcessor<ComponentImplementation> _processor;
  SurfaceModel<ComponentImplementation>? _surface;

  @override
  void initState() {
    super.initState();
    _initProcessor();
  }

  void _initProcessor() {
    _processor = MessageProcessor<ComponentImplementation>(
      catalogs: [
        kuboRegimenCatalog(),
        basicCatalog(),
      ],
      defaultVersion: A2uiProtocolVersion.v1_0,
      onAction: (action) {
        widget.onAction?.call(action);
      },
      onError: (error) {
        if (kDebugMode) {
          debugPrint('[RegimenA2uiSurface] A2UI error: $error');
        }
      },
    );
    _processor.processMessages(widget.messages);
    _surface = _processor.model.getSurface(widget.surfaceId);
  }

  @override
  void didUpdateWidget(covariant RegimenA2uiSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.surfaceId != widget.surfaceId ||
        oldWidget.contentKey != widget.contentKey) {
      _processor.dispose();
      _initProcessor();
    }
  }

  @override
  void dispose() {
    _processor.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final surface = _surface;
    if (surface == null) {
      return widget.fallbackBuilder?.call(context) ?? const SizedBox.shrink();
    }
    return A2uiSurface(surface: surface);
  }
}

class _TaskDetailFallbackCard extends StatelessWidget {
  final CareTask task;

  const _TaskDetailFallbackCard({required this.task});

  @override
  Widget build(BuildContext context) {
    final parsedSteps =
        task.steps.map(parseFacilitationStep).toList(growable: false);
    return Container(
      key: const Key('task_detail_fallback_card'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            task.title,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          if (task.description.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              task.description,
              style: const TextStyle(
                fontSize: 13,
                height: 1.4,
                color: AppColors.textSecondary,
              ),
            ),
          ],
          if (task.materialsTraySetup?.trim().isNotEmpty ?? false) ...[
            const SizedBox(height: 12),
            Text(
              'Tray setup: ${task.materialsTraySetup!.trim()}',
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textPrimary,
              ),
            ),
          ],
          if (task.materials.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text(
              'Tray & Materials',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            ...task.materials.map(
              (m) => Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  '• $m',
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ),
          ],
          if (parsedSteps.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text(
              'Facilitation Steps',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            ...parsedSteps.asMap().entries.map(
                  (e) => Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      '${e.key + 1}. ${e.value.cleanedText}',
                      style: const TextStyle(
                        fontSize: 13,
                        height: 1.35,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ),
          ],
          if (task.scriptPrompt?.trim().isNotEmpty ?? false) ...[
            const SizedBox(height: 10),
            Text(
              'Prompt: "${task.scriptPrompt!.trim()}"',
              style: const TextStyle(
                fontSize: 13,
                fontStyle: FontStyle.italic,
                color: AppColors.textPrimary,
              ),
            ),
          ],
          if (task.dignityTip?.trim().isNotEmpty ?? false) ...[
            const SizedBox(height: 8),
            Text(
              'Dignity tip: ${task.dignityTip!.trim()}',
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textPrimary,
              ),
            ),
          ],
          if (task.safetyComfort?.trim().isNotEmpty ?? false) ...[
            const SizedBox(height: 8),
            Text(
              'Safety & comfort: ${task.safetyComfort!.trim()}',
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textPrimary,
              ),
            ),
          ],
          if (task.historicalConnection?.trim().isNotEmpty ?? false) ...[
            const SizedBox(height: 8),
            Text(
              'Memory link: ${task.historicalConnection!.trim()}',
              style: const TextStyle(
                fontSize: 13,
                fontStyle: FontStyle.italic,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
