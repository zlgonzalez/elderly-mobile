import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../domain/entities/caregiver_access.dart';
import '../family_portal/resident_provider.dart';
import 'add_resident_provider.dart';

/// Exact-match resident lookup & family-approval request flow (/residents/add/find)
/// (US3, FR-009–FR-014a, FR-027, FR-028).
class FindResidentScreen extends ConsumerStatefulWidget {
  const FindResidentScreen({super.key});

  @override
  ConsumerState<FindResidentScreen> createState() => _FindResidentScreenState();
}

class _FindResidentScreenState extends ConsumerState<FindResidentScreen> {
  final _nameCtrl = TextEditingController();
  final _dobCtrl = TextEditingController();
  final _roleCtrl = TextEditingController();
  final _messageCtrl = TextEditingController();
  String? _localValidationError;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _dobCtrl.dispose();
    _roleCtrl.dispose();
    _messageCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDob() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(1945, 1, 1),
      firstDate: DateTime(1900, 1, 1),
      lastDate: DateTime.now(),
    );
    if (picked != null) {
      final y = picked.year.toString().padLeft(4, '0');
      final m = picked.month.toString().padLeft(2, '0');
      final d = picked.day.toString().padLeft(2, '0');
      _dobCtrl.text = '$y-$m-$d';
    }
  }

  void _onSearch() {
    final name = _nameCtrl.text.trim();
    final dob = _dobCtrl.text.trim();
    if (name.length < 3 || DateTime.tryParse(dob) == null) {
      setState(() {
        _localValidationError =
            'Please enter the resident’s full name and date of birth (YYYY-MM-DD).';
      });
      return;
    }
    setState(() => _localValidationError = null);
    ref
        .read(findResidentProvider.notifier)
        .search(fullName: name, dateOfBirth: dob);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(findResidentProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        title: const Text(
          'Find an existing resident',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: state.submittedRequest != null
                ? _RequestSentCard(
                    request: state.submittedRequest!,
                    onDone: () => context.go('/portal'),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Enter their exact full name and date of birth',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'To protect privacy, we only confirm exact matches and require family approval before sharing any care details.',
                        style: Theme.of(context)
                            .textTheme
                            .bodyMedium
                            ?.copyWith(color: AppColors.textSecondary),
                      ),
                      const SizedBox(height: 20),
                      TextField(
                        controller: _nameCtrl,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(
                          labelText: 'Full name *',
                          hintText: 'Robert Chen',
                          border: OutlineInputBorder(),
                          filled: true,
                          fillColor: AppColors.surface,
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _dobCtrl,
                        keyboardType: TextInputType.datetime,
                        decoration: InputDecoration(
                          labelText: 'Date of birth (YYYY-MM-DD) *',
                          hintText: '1946-03-02',
                          border: const OutlineInputBorder(),
                          filled: true,
                          fillColor: AppColors.surface,
                          suffixIcon: IconButton(
                            tooltip: 'Choose date of birth',
                            onPressed: _pickDob,
                            icon: const Icon(Icons.calendar_today_rounded),
                          ),
                        ),
                      ),
                      if (_localValidationError != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          _localValidationError!,
                          style: TextStyle(color: Colors.red.shade700),
                        ),
                      ],
                      const SizedBox(height: 16),
                      SizedBox(
                        height: 52,
                        child: FilledButton.icon(
                          onPressed: state.isSearching ? null : _onSearch,
                          icon: const Icon(Icons.search_rounded),
                          label: state.isSearching
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2, color: Colors.white),
                                )
                              : const Text('Search'),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                          ),
                        ),
                      ),
                      if (state.errorMessage != null) ...[
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.red.shade50,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.red.shade200),
                          ),
                          child: Text(
                            state.errorMessage!,
                            style: TextStyle(color: Colors.red.shade900),
                          ),
                        ),
                      ],
                      if (state.hasSearched && state.result != null) ...[
                        const SizedBox(height: 24),
                        if (!state.result!.matched ||
                            state.result!.resident == null)
                          _NoMatchCard(
                            onCheckDetails: () => ref
                                .read(findResidentProvider.notifier)
                                .reset(),
                            onAddNew: () => context.push('/residents/add/new'),
                          )
                        else
                          _MatchCard(
                            result: state.result!,
                            roleCtrl: _roleCtrl,
                            messageCtrl: _messageCtrl,
                            isSubmitting: state.isSubmittingRequest,
                            onSwitchToThem: () {
                              final roster = ref.read(residentRosterProvider);
                              final match = roster.accessible
                                  .where((r) =>
                                      r.id == state.result!.resident!.id)
                                  .firstOrNull;
                              if (match != null) {
                                ref
                                    .read(residentRosterProvider.notifier)
                                    .selectResident(match);
                              }
                              context.go('/portal');
                            },
                            onCheckDetails: () => ref
                                .read(findResidentProvider.notifier)
                                .reset(),
                            onAddNew: () => context.push('/residents/add/new'),
                            onRequestAccess: () {
                              final tok = state.result!.lookupToken ?? '';
                              ref
                                  .read(findResidentProvider.notifier)
                                  .submitAccessRequest(
                                    lookupToken: tok,
                                    statedRole: _roleCtrl.text,
                                    message: _messageCtrl.text,
                                  );
                            },
                          ),
                      ],
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _NoMatchCard extends StatelessWidget {
  final VoidCallback onCheckDetails;
  final VoidCallback onAddNew;

  const _NoMatchCard({
    required this.onCheckDetails,
    required this.onAddNew,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.borderLight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            "We couldn't find a match",
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
          ),
          const SizedBox(height: 8),
          Text(
            'Double-check the spelling of their full name and date of birth, or add them as a new resident.',
            style: Theme.of(context)
                .textTheme
                .bodyMedium
                ?.copyWith(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: OutlinedButton(
                    onPressed: onCheckDetails,
                    child: const Text('Check the details'),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: FilledButton(
                    onPressed: onAddNew,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                    ),
                    child: const Text('Add someone new'),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MatchCard extends StatelessWidget {
  final ResidentLookupResult result;
  final TextEditingController roleCtrl;
  final TextEditingController messageCtrl;
  final bool isSubmitting;
  final VoidCallback onSwitchToThem;
  final VoidCallback onCheckDetails;
  final VoidCallback onAddNew;
  final VoidCallback onRequestAccess;

  const _MatchCard({
    required this.result,
    required this.roleCtrl,
    required this.messageCtrl,
    required this.isSubmitting,
    required this.onSwitchToThem,
    required this.onCheckDetails,
    required this.onAddNew,
    required this.onRequestAccess,
  });

  @override
  Widget build(BuildContext context) {
    final res = result.resident!;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 26,
                backgroundColor: AppColors.primaryLight,
                backgroundImage: res.avatarUrl.startsWith('http')
                    ? NetworkImage(res.avatarUrl)
                    : null,
                child: !res.avatarUrl.startsWith('http')
                    ? Text(
                        res.displayName.isNotEmpty ? res.displayName[0] : 'R',
                        style: const TextStyle(
                          color: AppColors.primary,
                          fontWeight: FontWeight.bold,
                          fontSize: 20,
                        ),
                      )
                    : null,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      res.displayName,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    if (res.age > 0)
                      Text(
                        'Age ${res.age}',
                        style: const TextStyle(color: AppColors.textSecondary),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (result.relationship == 'already_yours') ...[
            const Text('Already in your care.'),
            const SizedBox(height: 12),
            SizedBox(
              height: 48,
              child: FilledButton(
                onPressed: onSwitchToThem,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Switch to them'),
              ),
            ),
          ] else if (result.relationship == 'request_pending') ...[
            const Text(
              'You already have a request waiting for family approval for this resident.',
            ),
          ] else if (!result.approvalAvailable) ...[
            const Text(
              'No family member is linked to approve requests for this resident yet. Please ask a family member to register first.',
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: OutlinedButton(
                      onPressed: onCheckDetails,
                      child: const Text('Check the details'),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: FilledButton(
                      onPressed: onAddNew,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                      ),
                      child: const Text('Add someone new'),
                    ),
                  ),
                ),
              ],
            ),
          ] else ...[
            TextField(
              controller: roleCtrl,
              maxLength: 80,
              decoration: const InputDecoration(
                labelText: 'Your role (optional)',
                hintText: 'e.g. Visiting nurse',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: messageCtrl,
              maxLength: 280,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Short note to family (optional)',
                hintText: 'Introduce yourself to the family',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 52,
              child: FilledButton(
                onPressed: isSubmitting ? null : onRequestAccess,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                ),
                child: isSubmitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : const Text('Request access'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RequestSentCard extends StatelessWidget {
  final CaregiverAccessRequest request;
  final VoidCallback onDone;

  const _RequestSentCard({required this.request, required this.onDone});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.borderLight),
      ),
      child: Column(
        children: [
          const Icon(Icons.mark_email_read_rounded,
              size: 48, color: AppColors.primary),
          const SizedBox(height: 16),
          Text(
            'Waiting for family approval',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 10),
          Text(
            'We notified the family of ${request.resident.displayName}. Once a family member approves, they will appear in your resident list automatically.',
            style: Theme.of(context)
                .textTheme
                .bodyLarge
                ?.copyWith(color: AppColors.textSecondary),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: FilledButton(
              onPressed: onDone,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
              ),
              child: const Text('Done'),
            ),
          ),
        ],
      ),
    );
  }
}
