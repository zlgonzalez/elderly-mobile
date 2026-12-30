/// Input payload for creating a new resident (FR-005, FR-006).
class CreateResidentInput {
  final String firstName;
  final String lastName;
  final DateTime dateOfBirth;
  final String? cognitiveStage;
  final String? cognitiveCapability;
  final String? physicalCapability;
  final List<String> motorLimitations;
  final List<String> interests;
  final List<String> conditions;
  final List<String> allergies;
  final String? biography;

  const CreateResidentInput({
    required this.firstName,
    required this.lastName,
    required this.dateOfBirth,
    this.cognitiveStage,
    this.cognitiveCapability,
    this.physicalCapability,
    this.motorLimitations = const [],
    this.interests = const [],
    this.conditions = const [],
    this.allergies = const [],
    this.biography,
  });

  String get formattedDob {
    final y = dateOfBirth.year.toString().padLeft(4, '0');
    final m = dateOfBirth.month.toString().padLeft(2, '0');
    final d = dateOfBirth.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  Map<String, dynamic> toJson() => {
        'first_name': firstName.trim(),
        'last_name': lastName.trim(),
        'date_of_birth': formattedDob,
        if (cognitiveStage != null && cognitiveStage!.trim().isNotEmpty)
          'cognitive_stage': cognitiveStage!.trim(),
        if (cognitiveCapability != null && cognitiveCapability!.trim().isNotEmpty)
          'cognitive_capability': cognitiveCapability!.trim(),
        if (physicalCapability != null && physicalCapability!.trim().isNotEmpty)
          'physical_capability': physicalCapability!.trim(),
        if (motorLimitations.isNotEmpty) 'motor_limitations': motorLimitations,
        if (interests.isNotEmpty) 'interests': interests,
        if (conditions.isNotEmpty) 'conditions': conditions,
        if (allergies.isNotEmpty) 'allergies': allergies,
        if (biography != null && biography!.trim().isNotEmpty)
          'biography': biography!.trim(),
      };
}

/// Limited identifying summary returned before approval (FR-010).
class LookupResidentSummary {
  final String id;
  final String displayName;
  final int age;
  final String avatarUrl;
  final bool isDemo;

  const LookupResidentSummary({
    required this.id,
    required this.displayName,
    required this.age,
    this.avatarUrl = '',
    this.isDemo = false,
  });

  factory LookupResidentSummary.fromJson(Map<String, dynamic> json) =>
      LookupResidentSummary(
        id: json['id']?.toString() ?? '',
        displayName: json['display_name']?.toString() ?? '',
        age: (json['age'] as num?)?.toInt() ?? 0,
        avatarUrl: json['avatar_url']?.toString() ?? '',
        isDemo: json['is_demo'] as bool? ?? false,
      );
}

/// Result of POST /api/v1/patients/lookup (FR-009, FR-010, FR-011, FR-014a).
class ResidentLookupResult {
  final bool matched;
  final LookupResidentSummary? resident;
  final String relationship; // 'none' | 'already_yours' | 'request_pending'
  final bool approvalAvailable;
  final String? lookupToken;

  const ResidentLookupResult({
    required this.matched,
    this.resident,
    this.relationship = 'none',
    this.approvalAvailable = false,
    this.lookupToken,
  });

  const ResidentLookupResult.noMatch()
      : matched = false,
        resident = null,
        relationship = 'none',
        approvalAvailable = false,
        lookupToken = null;

  factory ResidentLookupResult.fromJson(Map<String, dynamic> json) {
    final result = json['result']?.toString() ?? 'no_match';
    if (result != 'match' || json['resident'] is! Map<String, dynamic>) {
      return const ResidentLookupResult.noMatch();
    }
    return ResidentLookupResult(
      matched: true,
      resident: LookupResidentSummary.fromJson(
        json['resident'] as Map<String, dynamic>,
      ),
      relationship: json['relationship']?.toString() ?? 'none',
      approvalAvailable: json['approval_available'] as bool? ?? false,
      lookupToken: json['lookup_token']?.toString(),
    );
  }
}

/// Demo resident item from GET /api/v1/patients/demo (FR-021, FR-022).
class DemoResidentSummary {
  final String id;
  final String displayName;
  final int age;
  final String avatarUrl;
  final bool isDemo;
  final bool added;

  const DemoResidentSummary({
    required this.id,
    required this.displayName,
    required this.age,
    this.avatarUrl = '',
    this.isDemo = true,
    this.added = false,
  });

  DemoResidentSummary copyWith({bool? added}) => DemoResidentSummary(
        id: id,
        displayName: displayName,
        age: age,
        avatarUrl: avatarUrl,
        isDemo: isDemo,
        added: added ?? this.added,
      );

  factory DemoResidentSummary.fromJson(Map<String, dynamic> json) =>
      DemoResidentSummary(
        id: json['id']?.toString() ?? '',
        displayName: json['display_name']?.toString() ?? '',
        age: (json['age'] as num?)?.toInt() ?? 0,
        avatarUrl: json['avatar_url']?.toString() ?? '',
        isDemo: json['is_demo'] as bool? ?? true,
        added: json['added'] as bool? ?? false,
      );
}

/// Caregiver-facing access request (never contains decidedBy, FR-012, FR-028).
class CaregiverAccessRequest {
  final String id;
  final String status; // 'pending' | 'approved' | 'declined' | 'expired' | 'cancelled'
  final LookupResidentSummary resident;
  final String statedRole;
  final String message;
  final DateTime createdAt;
  final DateTime expiresAt;
  final String? decisionReason;

  const CaregiverAccessRequest({
    required this.id,
    required this.status,
    required this.resident,
    this.statedRole = '',
    this.message = '',
    required this.createdAt,
    required this.expiresAt,
    this.decisionReason,
  });

  bool get isPending => status == 'pending';

  factory CaregiverAccessRequest.fromJson(Map<String, dynamic> json) {
    final resMap = json['resident'] is Map<String, dynamic>
        ? json['resident'] as Map<String, dynamic>
        : <String, dynamic>{};
    return CaregiverAccessRequest(
      id: json['id']?.toString() ?? '',
      status: json['status']?.toString() ?? 'pending',
      resident: LookupResidentSummary.fromJson(resMap),
      statedRole: json['stated_role']?.toString() ?? '',
      message: json['message']?.toString() ?? '',
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ??
          DateTime.now().toUtc(),
      expiresAt: DateTime.tryParse(json['expires_at']?.toString() ?? '') ??
          DateTime.now().toUtc().add(const Duration(days: 14)),
      decisionReason: json['decision_reason']?.toString(),
    );
  }
}

/// Pending caregiver request item visible to approved family members (FR-015, FR-016).
class FamilyPendingRequest {
  final String id;
  final String caregiverId;
  final String caregiverName;
  final String statedRole;
  final String message;
  final DateTime createdAt;
  final DateTime expiresAt;

  const FamilyPendingRequest({
    required this.id,
    required this.caregiverId,
    required this.caregiverName,
    this.statedRole = '',
    this.message = '',
    required this.createdAt,
    required this.expiresAt,
  });

  factory FamilyPendingRequest.fromJson(Map<String, dynamic> json) {
    final cg = json['caregiver'] is Map<String, dynamic>
        ? json['caregiver'] as Map<String, dynamic>
        : <String, dynamic>{};
    return FamilyPendingRequest(
      id: json['id']?.toString() ?? '',
      caregiverId: cg['id']?.toString() ?? '',
      caregiverName: cg['name']?.toString() ?? 'Caregiver',
      statedRole: json['stated_role']?.toString() ?? '',
      message: json['message']?.toString() ?? '',
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ??
          DateTime.now().toUtc(),
      expiresAt: DateTime.tryParse(json['expires_at']?.toString() ?? '') ??
          DateTime.now().toUtc().add(const Duration(days: 14)),
    );
  }
}

/// Active caregiver grant shown to approved family members (FR-019).
class ActiveCaregiverEntry {
  final String id;
  final String name;
  final String statedRole;
  final String accessSource;
  final DateTime since;

  const ActiveCaregiverEntry({
    required this.id,
    required this.name,
    this.statedRole = '',
    required this.accessSource,
    required this.since,
  });

  factory ActiveCaregiverEntry.fromJson(Map<String, dynamic> json) =>
      ActiveCaregiverEntry(
        id: json['id']?.toString() ?? '',
        name: json['name']?.toString() ?? 'Caregiver',
        statedRole: json['stated_role']?.toString() ?? '',
        accessSource: json['access_source']?.toString() ?? 'approved_request',
        since: DateTime.tryParse(json['since']?.toString() ?? '') ??
            DateTime.now().toUtc(),
      );
}

/// Settled decision summary visible to family (includes decider name & timestamp, FR-016a).
class FamilyDecisionSummary {
  final String id;
  final String status;
  final String? decidedByName;
  final DateTime? decidedAt;
  final String? decisionReason;

  const FamilyDecisionSummary({
    required this.id,
    required this.status,
    this.decidedByName,
    this.decidedAt,
    this.decisionReason,
  });

  factory FamilyDecisionSummary.fromJson(Map<String, dynamic> json) =>
      FamilyDecisionSummary(
        id: json['id']?.toString() ?? '',
        status: json['status']?.toString() ?? '',
        decidedByName: json['decided_by_name']?.toString(),
        decidedAt: json['decided_at'] != null
            ? DateTime.tryParse(json['decided_at'].toString())
            : null,
        decisionReason: json['decision_reason']?.toString(),
      );
}

/// Combined family view from GET /api/v1/patients/{patientId}/caregiver-access.
class FamilyCaregiverAccessView {
  final List<FamilyPendingRequest> pending;
  final List<ActiveCaregiverEntry> caregivers;
  final List<FamilyDecisionSummary> recentDecisions;

  const FamilyCaregiverAccessView({
    this.pending = const [],
    this.caregivers = const [],
    this.recentDecisions = const [],
  });

  factory FamilyCaregiverAccessView.fromJson(Map<String, dynamic> json) =>
      FamilyCaregiverAccessView(
        pending: (json['pending'] as List<dynamic>?)
                ?.map((e) =>
                    FamilyPendingRequest.fromJson(e as Map<String, dynamic>))
                .toList() ??
            const [],
        caregivers: (json['caregivers'] as List<dynamic>?)
                ?.map((e) =>
                    ActiveCaregiverEntry.fromJson(e as Map<String, dynamic>))
                .toList() ??
            const [],
        recentDecisions: (json['recent_decisions'] as List<dynamic>?)
                ?.map((e) =>
                    FamilyDecisionSummary.fromJson(e as Map<String, dynamic>))
                .toList() ??
            const [],
      );
}

/// Optional reason payload for removing a caregiver (FR-019a, <=280 chars).
class RemoveCaregiverInput {
  final String? reason;

  const RemoveCaregiverInput({this.reason});

  Map<String, dynamic>? toJson() {
    final trimmed = reason?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return {'reason': trimmed};
  }
}
