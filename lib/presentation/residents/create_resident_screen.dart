import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import 'add_resident_provider.dart';

/// Two-step progressive resident creation screen (/residents/add/new).
/// Step 1: First name, Last name, Date of birth (required).
/// Step 2: Optional care details (cognitive stage, abilities, interests, conditions, allergies, bio).
/// Preserves input on failure and prompts before discarding dirty drafts (US2, FR-005–FR-008b, FR-024).
class CreateResidentScreen extends ConsumerStatefulWidget {
  const CreateResidentScreen({super.key});

  @override
  ConsumerState<CreateResidentScreen> createState() =>
      _CreateResidentScreenState();
}

class _CreateResidentScreenState extends ConsumerState<CreateResidentScreen> {
  late final TextEditingController _firstNameCtrl;
  late final TextEditingController _lastNameCtrl;
  late final TextEditingController _dobCtrl;
  late final TextEditingController _cogCapCtrl;
  late final TextEditingController _physCapCtrl;
  late final TextEditingController _interestsCtrl;
  late final TextEditingController _conditionsCtrl;
  late final TextEditingController _allergiesCtrl;
  late final TextEditingController _bioCtrl;

  @override
  void initState() {
    super.initState();
    final draft = ref.read(addResidentDraftProvider);
    _firstNameCtrl = TextEditingController(text: draft.firstName);
    _lastNameCtrl = TextEditingController(text: draft.lastName);
    _dobCtrl = TextEditingController(
      text: draft.dateOfBirth != null ? _formatDate(draft.dateOfBirth!) : '',
    );
    _cogCapCtrl = TextEditingController(text: draft.cognitiveCapability);
    _physCapCtrl = TextEditingController(text: draft.physicalCapability);
    _interestsCtrl = TextEditingController(text: draft.interests.join(', '));
    _conditionsCtrl = TextEditingController(text: draft.conditions.join(', '));
    _allergiesCtrl = TextEditingController(text: draft.allergies.join(', '));
    _bioCtrl = TextEditingController(text: draft.biography);
  }

  @override
  void dispose() {
    _firstNameCtrl.dispose();
    _lastNameCtrl.dispose();
    _dobCtrl.dispose();
    _cogCapCtrl.dispose();
    _physCapCtrl.dispose();
    _interestsCtrl.dispose();
    _conditionsCtrl.dispose();
    _allergiesCtrl.dispose();
    _bioCtrl.dispose();
    super.dispose();
  }

  String _formatDate(DateTime d) {
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y-$m-$day';
  }

  List<String> _splitCsv(String raw) => raw
      .split(',')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();

  Future<void> _pickDob() async {
    final current =
        ref.read(addResidentDraftProvider).dateOfBirth ?? DateTime(1945, 1, 1);
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(1900, 1, 1),
      lastDate: DateTime.now(),
    );
    if (picked != null) {
      _dobCtrl.text = _formatDate(picked);
      ref
          .read(addResidentDraftProvider.notifier)
          .updateStep1(dateOfBirth: picked);
    }
  }

  Future<bool> _confirmDiscardIfDirty() async {
    final draft = ref.read(addResidentDraftProvider);
    if (!draft.isDirty || draft.createdResident != null) return true;
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Discard unsaved details?'),
        content: const Text(
          'You have entered details for this resident. Leaving now will discard what you typed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Keep editing'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (discard == true) {
      ref.read(addResidentDraftProvider.notifier).reset();
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final draft = ref.watch(addResidentDraftProvider);
    final notifier = ref.read(addResidentDraftProvider.notifier);

    if (draft.createdResident != null) {
      return _SuccessView(
        residentName: draft.createdResident!.name,
        onGenerateRegimen: () {
          notifier.reset();
          context.go('/tasks');
        },
        onGoDashboard: () {
          notifier.reset();
          context.go('/portal');
        },
      );
    }

    return PopScope(
      canPop: !draft.isDirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final ok = await _confirmDiscardIfDirty();
        if (ok && context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: AppColors.surface,
          foregroundColor: AppColors.textPrimary,
          elevation: 0,
          title: Text(
            draft.currentStep == 0
                ? 'Add someone new (1 of 2)'
                : 'Care details · Optional (2 of 2)',
            style: const TextStyle(fontWeight: FontWeight.bold),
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
                  LinearProgressIndicator(
                    value: draft.currentStep == 0 ? 0.5 : 1.0,
                    backgroundColor: AppColors.borderLight,
                    color: AppColors.primary,
                    minHeight: 6,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  const SizedBox(height: 20),
                  if (draft.submitError != null) ...[
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.red.shade50,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.red.shade200),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.error_outline_rounded,
                              color: Colors.red.shade700),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              draft.submitError!,
                              style: TextStyle(color: Colors.red.shade900),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (draft.currentStep == 0)
                    _buildStep1(context, draft, notifier)
                  else
                    _buildStep2(context, draft, notifier),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStep1(
    BuildContext context,
    AddResidentDraft draft,
    AddResidentDraftNotifier notifier,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Essential details',
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
        ),
        const SizedBox(height: 6),
        Text(
          'Only these three fields are required. You can add care preferences now or later.',
          style: Theme.of(context)
              .textTheme
              .bodyMedium
              ?.copyWith(color: AppColors.textSecondary),
        ),
        const SizedBox(height: 20),
        TextField(
          controller: _firstNameCtrl,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            labelText: 'First name *',
            errorText: draft.fieldErrors['first_name'],
            border: const OutlineInputBorder(),
            filled: true,
            fillColor: AppColors.surface,
          ),
          onChanged: (v) => notifier.updateStep1(firstName: v),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _lastNameCtrl,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            labelText: 'Last name *',
            errorText: draft.fieldErrors['last_name'],
            border: const OutlineInputBorder(),
            filled: true,
            fillColor: AppColors.surface,
          ),
          onChanged: (v) => notifier.updateStep1(lastName: v),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _dobCtrl,
          keyboardType: TextInputType.datetime,
          decoration: InputDecoration(
            labelText: 'Date of birth (YYYY-MM-DD) *',
            hintText: '1942-05-14',
            errorText: draft.fieldErrors['date_of_birth'],
            border: const OutlineInputBorder(),
            filled: true,
            fillColor: AppColors.surface,
            suffixIcon: IconButton(
              tooltip: 'Choose date of birth',
              onPressed: _pickDob,
              icon: const Icon(Icons.calendar_today_rounded),
            ),
          ),
          onChanged: (v) {
            final parsed = DateTime.tryParse(v.trim());
            if (parsed != null) {
              notifier.updateStep1(dateOfBirth: parsed);
            }
          },
        ),
        const SizedBox(height: 24),
        SizedBox(
          height: 52,
          child: FilledButton(
            onPressed: draft.isSubmitting ? null : () => notifier.submit(),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
            ),
            child: draft.isSubmitting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  )
                : const Text(
                    'Save',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 52,
          child: OutlinedButton(
            onPressed: draft.isSubmitting
                ? null
                : () {
                    final errs = validateCreateResidentFields(
                      firstName: draft.firstName,
                      lastName: draft.lastName,
                      dateOfBirth: draft.dateOfBirth,
                    );
                    if (errs.isNotEmpty) {
                      notifier.submit();
                      return;
                    }
                    notifier.setStep(1);
                  },
            child: const Text('Add care details (optional) →'),
          ),
        ),
      ],
    );
  }

  Widget _buildStep2(
    BuildContext context,
    AddResidentDraft draft,
    AddResidentDraftNotifier notifier,
  ) {
    const stages = ['mild', 'moderate', 'severe'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Optional care profile',
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
        ),
        const SizedBox(height: 6),
        Text(
          'These details help personalize 7-day Montessori care regimens.',
          style: Theme.of(context)
              .textTheme
              .bodyMedium
              ?.copyWith(color: AppColors.textSecondary),
        ),
        const SizedBox(height: 16),
        Text(
          'Cognitive stage',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: stages.map((stage) {
            final selected = draft.cognitiveStage == stage;
            return ChoiceChip(
              label: Text(stage[0].toUpperCase() + stage.substring(1)),
              selected: selected,
              onSelected: (isSel) => notifier.updateStep2(
                cognitiveStage: isSel ? stage : null,
                clearCognitiveStage: !isSel,
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _cogCapCtrl,
          decoration: const InputDecoration(
            labelText: 'Cognitive ability (optional)',
            border: OutlineInputBorder(),
            filled: true,
            fillColor: AppColors.surface,
          ),
          onChanged: (v) => notifier.updateStep2(cognitiveCapability: v),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _physCapCtrl,
          decoration: const InputDecoration(
            labelText: 'Physical ability (optional)',
            border: OutlineInputBorder(),
            filled: true,
            fillColor: AppColors.surface,
          ),
          onChanged: (v) => notifier.updateStep2(physicalCapability: v),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _interestsCtrl,
          decoration: const InputDecoration(
            labelText: 'Interests (comma-separated, optional)',
            hintText: 'Gardening, Music, Baking',
            border: OutlineInputBorder(),
            filled: true,
            fillColor: AppColors.surface,
          ),
          onChanged: (v) => notifier.updateStep2(interests: _splitCsv(v)),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _conditionsCtrl,
          decoration: const InputDecoration(
            labelText: 'Conditions (comma-separated, optional)',
            border: OutlineInputBorder(),
            filled: true,
            fillColor: AppColors.surface,
          ),
          onChanged: (v) => notifier.updateStep2(conditions: _splitCsv(v)),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _allergiesCtrl,
          decoration: const InputDecoration(
            labelText: 'Allergies (comma-separated, optional)',
            border: OutlineInputBorder(),
            filled: true,
            fillColor: AppColors.surface,
          ),
          onChanged: (v) => notifier.updateStep2(allergies: _splitCsv(v)),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _bioCtrl,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Short biography (optional)',
            border: OutlineInputBorder(),
            filled: true,
            fillColor: AppColors.surface,
          ),
          onChanged: (v) => notifier.updateStep2(biography: v),
        ),
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 52,
                child: OutlinedButton(
                  onPressed:
                      draft.isSubmitting ? null : () => notifier.setStep(0),
                  child: const Text('← Back'),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: SizedBox(
                height: 52,
                child: FilledButton(
                  onPressed:
                      draft.isSubmitting ? null : () => notifier.submit(),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                  ),
                  child: draft.isSubmitting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white),
                        )
                      : const Text(
                          'Save resident',
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w600),
                        ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _SuccessView extends StatelessWidget {
  final String residentName;
  final VoidCallback onGenerateRegimen;
  final VoidCallback onGoDashboard;

  const _SuccessView({
    required this.residentName,
    required this.onGenerateRegimen,
    required this.onGoDashboard,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 80,
                    height: 80,
                    decoration: BoxDecoration(
                      color: AppColors.surfaceVariant,
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: const Icon(
                      Icons.check_circle_rounded,
                      size: 44,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    '$residentName is ready!',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'They are now selected as your active resident. You can generate a personalized 7-day care regimen right away.',
                    style: Theme.of(context)
                        .textTheme
                        .bodyLarge
                        ?.copyWith(color: AppColors.textSecondary),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 28),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: FilledButton.icon(
                      onPressed: onGenerateRegimen,
                      icon: const Icon(Icons.auto_awesome_rounded),
                      label: const Text('Generate their first 7-day regimen'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: OutlinedButton(
                      onPressed: onGoDashboard,
                      child: const Text('Go to dashboard'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
