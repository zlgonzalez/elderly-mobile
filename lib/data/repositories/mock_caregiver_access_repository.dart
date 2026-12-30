import '../../core/network/api_client.dart';
import '../../domain/entities/caregiver_access.dart';
import '../fixtures/resident_fixtures.dart';
import 'caregiver_access_repository.dart';

class MockCaregiverAccessRepository implements CaregiverAccessRepository {
  final List<DemoResidentSummary> _demos;
  final List<CaregiverAccessRequest> _myRequests;
  final List<FamilyPendingRequest> _familyPending;
  final List<ActiveCaregiverEntry> _activeCaregivers;
  final List<FamilyDecisionSummary> _recentDecisions;

  MockCaregiverAccessRepository({
    List<DemoResidentSummary>? demos,
    List<CaregiverAccessRequest>? myRequests,
    List<FamilyPendingRequest>? familyPending,
    List<ActiveCaregiverEntry>? activeCaregivers,
    List<FamilyDecisionSummary>? recentDecisions,
  })  : _demos = List.of(
          demos ??
              ResidentFixtures.allResidents
                  .map(
                    (r) => DemoResidentSummary(
                      id: r.id,
                      displayName: _toLimitedName(r.name),
                      age: r.age,
                      avatarUrl: r.avatarUrl,
                      isDemo: true,
                      added: false,
                    ),
                  )
                  .toList(),
        ),
        _myRequests = List.of(myRequests ?? const []),
        _familyPending = List.of(familyPending ?? const []),
        _activeCaregivers = List.of(activeCaregivers ?? const []),
        _recentDecisions = List.of(recentDecisions ?? const []);

  static String _toLimitedName(String fullName) {
    final parts = fullName.trim().split(RegExp(r'\s+'));
    if (parts.length < 2) return fullName;
    return '${parts.first} ${parts.last[0]}.';
  }

  @override
  Future<ResidentLookupResult> lookupResident({
    required String fullName,
    required String dateOfBirth,
  }) async {
    await Future.delayed(const Duration(milliseconds: 30));
    final normalized =
        fullName.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    if (normalized == 'robert chen' && dateOfBirth.trim() == '1946-03-02') {
      return const ResidentLookupResult(
        matched: true,
        resident: LookupResidentSummary(
          id: '062510e3-b81a-4421-9576-56c72ff29f18',
          displayName: 'Robert C.',
          age: 80,
          isDemo: false,
        ),
        relationship: 'none',
        approvalAvailable: true,
        lookupToken: 'mock-lookup-token-robert',
      );
    }
    if (normalized == 'clara oswald' && dateOfBirth.trim() == '1947-09-10') {
      return const ResidentLookupResult(
        matched: true,
        resident: LookupResidentSummary(
          id: 'mock-no-family-clara',
          displayName: 'Clara O.',
          age: 79,
          isDemo: false,
        ),
        relationship: 'none',
        approvalAvailable: false,
        lookupToken: null,
      );
    }
    return const ResidentLookupResult.noMatch();
  }

  @override
  Future<List<DemoResidentSummary>> listDemoResidents() async {
    await Future.delayed(const Duration(milliseconds: 20));
    return List.unmodifiable(_demos);
  }

  @override
  Future<void> addDemoResident(String patientId) async {
    await Future.delayed(const Duration(milliseconds: 20));
    final idx = _demos.indexWhere((d) => d.id == patientId);
    if (idx < 0) {
      throw const ApiException(
        statusCode: 422,
        message: 'resident is not a demo resident',
        body: {'code': 'not_demo_resident'},
      );
    }
    _demos[idx] = _demos[idx].copyWith(added: true);
  }

  @override
  Future<CaregiverAccessRequest> createAccessRequest({
    required String lookupToken,
    String? statedRole,
    String? message,
  }) async {
    await Future.delayed(const Duration(milliseconds: 30));
    if (lookupToken.isEmpty) {
      throw const ApiException(
        statusCode: 403,
        message: 'invalid lookup token',
        body: {'code': 'invalid_lookup_token'},
      );
    }
    final now = DateTime.now().toUtc();
    final req = CaregiverAccessRequest(
      id: 'mock-req-${now.microsecondsSinceEpoch}',
      status: 'pending',
      resident: const LookupResidentSummary(
        id: '062510e3-b81a-4421-9576-56c72ff29f18',
        displayName: 'Robert C.',
        age: 80,
      ),
      statedRole: statedRole?.trim() ?? '',
      message: message?.trim() ?? '',
      createdAt: now,
      expiresAt: now.add(const Duration(days: 14)),
    );
    _myRequests.insert(0, req);
    return req;
  }

  @override
  Future<List<CaregiverAccessRequest>> listMyRequests({String? status}) async {
    await Future.delayed(const Duration(milliseconds: 20));
    if (status == null || status.isEmpty) {
      return List.unmodifiable(_myRequests);
    }
    return _myRequests.where((r) => r.status == status).toList();
  }

  @override
  Future<CaregiverAccessRequest> cancelRequest(String requestId) async {
    await Future.delayed(const Duration(milliseconds: 20));
    final idx = _myRequests.indexWhere((r) => r.id == requestId);
    if (idx < 0) {
      throw const ApiException(
        statusCode: 404,
        message: 'not found',
        body: {'code': 'not_found'},
      );
    }
    final old = _myRequests[idx];
    final updated = CaregiverAccessRequest(
      id: old.id,
      status: 'cancelled',
      resident: old.resident,
      statedRole: old.statedRole,
      message: old.message,
      createdAt: old.createdAt,
      expiresAt: old.expiresAt,
    );
    _myRequests[idx] = updated;
    return updated;
  }

  @override
  Future<FamilyCaregiverAccessView> getFamilyCaregiverAccess(
      String patientId) async {
    await Future.delayed(const Duration(milliseconds: 20));
    return FamilyCaregiverAccessView(
      pending: List.unmodifiable(_familyPending),
      caregivers: List.unmodifiable(_activeCaregivers),
      recentDecisions: List.unmodifiable(_recentDecisions),
    );
  }

  @override
  Future<FamilyDecisionSummary> approveRequest(String requestId) async {
    await Future.delayed(const Duration(milliseconds: 20));
    _familyPending.removeWhere((p) => p.id == requestId);
    final summary = FamilyDecisionSummary(
      id: requestId,
      status: 'approved',
      decidedByName: 'Sarah Thompson',
      decidedAt: DateTime.now().toUtc(),
    );
    _recentDecisions.insert(0, summary);
    return summary;
  }

  @override
  Future<FamilyDecisionSummary> declineRequest(String requestId,
      {String? reason}) async {
    await Future.delayed(const Duration(milliseconds: 20));
    _familyPending.removeWhere((p) => p.id == requestId);
    final summary = FamilyDecisionSummary(
      id: requestId,
      status: 'declined',
      decidedByName: 'Sarah Thompson',
      decidedAt: DateTime.now().toUtc(),
      decisionReason: reason,
    );
    _recentDecisions.insert(0, summary);
    return summary;
  }

  @override
  Future<void> removeCaregiver(String patientId, String caregiverId,
      {String? reason}) async {
    await Future.delayed(const Duration(milliseconds: 20));
    _activeCaregivers.removeWhere((c) => c.id == caregiverId);
  }
}
