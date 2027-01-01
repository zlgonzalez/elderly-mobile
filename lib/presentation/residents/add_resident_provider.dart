import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_client.dart';
import '../../data/repositories/caregiver_access_repository.dart';
import '../../data/repositories/resident_repository.dart';
import '../../domain/entities/caregiver_access.dart';
import '../../domain/entities/resident.dart';
import '../auth/auth_provider.dart';
import '../family_portal/resident_provider.dart';

/// Generates a cryptographically random UUID v4 string without external packages (R3).
String generateIdempotencyKey() {
  final rnd = Random.secure();
  final bytes = List<int>.generate(16, (_) => rnd.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  String hex(int b) => b.toRadixString(16).padLeft(2, '0');
  final h = bytes.map(hex).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

/// Pure field-level validator for resident creation (FR-005, FR-008).
Map<String, String> validateCreateResidentFields({
  required String firstName,
  required String lastName,
  required DateTime? dateOfBirth,
  String? cognitiveStage,
  DateTime? now,
}) {
  final errors = <String, String>{};
  final f = firstName.trim();
  final l = lastName.trim();
  if (f.isEmpty) {
    errors['first_name'] = 'Please enter a first name.';
  } else if (f.runes.length > 100) {
    errors['first_name'] = 'First name must be 100 characters or fewer.';
  }
  if (l.isEmpty) {
    errors['last_name'] = 'Please enter a last name.';
  } else if (l.runes.length > 100) {
    errors['last_name'] = 'Last name must be 100 characters or fewer.';
  }
  final refNow = now ?? DateTime.now();
  final today = DateTime(refNow.year, refNow.month, refNow.day);
  final minDob = DateTime(1900, 1, 1);
  if (dateOfBirth == null) {
    errors['date_of_birth'] = 'Please choose a date of birth.';
  } else {
    final dob = DateTime(dateOfBirth.year, dateOfBirth.month, dateOfBirth.day);
    if (dob.isAfter(today)) {
      errors['date_of_birth'] = 'Date of birth cannot be in the future.';
    } else if (dob.isBefore(minDob)) {
      errors['date_of_birth'] = 'Date of birth must be on or after 1900-01-01.';
    } else {
      var age = today.year -
          dob.year -
          ((today.month < dob.month ||
                  (today.month == dob.month && today.day < dob.day))
              ? 1
              : 0);
      if (age > 120) {
        errors['date_of_birth'] = 'Age must be 120 years or younger.';
      }
    }
  }
  if (cognitiveStage != null && cognitiveStage.trim().isNotEmpty) {
    const allowed = {'mild', 'moderate', 'severe'};
    if (!allowed.contains(cognitiveStage.trim().toLowerCase())) {
      errors['cognitive_stage'] =
          'Please choose mild, moderate, or severe (or leave blank).';
    }
  }
  return errors;
}

class AddResidentDraft {
  final String firstName;
  final String lastName;
  final DateTime? dateOfBirth;
  final String? cognitiveStage;
  final String cognitiveCapability;
  final String physicalCapability;
  final List<String> motorLimitations;
  final List<String> interests;
  final List<String> conditions;
  final List<String> allergies;
  final String biography;
  final int currentStep;
  final String idempotencyKey;
  final bool isSubmitting;
  final Map<String, String> fieldErrors;
  final String? submitError;
  final Resident? createdResident;

  const AddResidentDraft({
    this.firstName = '',
    this.lastName = '',
    this.dateOfBirth,
    this.cognitiveStage,
    this.cognitiveCapability = '',
    this.physicalCapability = '',
    this.motorLimitations = const [],
    this.interests = const [],
    this.conditions = const [],
    this.allergies = const [],
    this.biography = '',
    this.currentStep = 0,
    required this.idempotencyKey,
    this.isSubmitting = false,
    this.fieldErrors = const {},
    this.submitError,
    this.createdResident,
  });

  bool get isDirty =>
      firstName.trim().isNotEmpty ||
      lastName.trim().isNotEmpty ||
      dateOfBirth != null ||
      cognitiveCapability.trim().isNotEmpty ||
      physicalCapability.trim().isNotEmpty ||
      biography.trim().isNotEmpty ||
      interests.isNotEmpty ||
      conditions.isNotEmpty ||
      allergies.isNotEmpty ||
      motorLimitations.isNotEmpty;

  bool get isStep1Valid => validateCreateResidentFields(
        firstName: firstName,
        lastName: lastName,
        dateOfBirth: dateOfBirth,
      ).isEmpty;

  AddResidentDraft copyWith({
    String? firstName,
    String? lastName,
    DateTime? dateOfBirth,
    String? cognitiveStage,
    bool clearCognitiveStage = false,
    String? cognitiveCapability,
    String? physicalCapability,
    List<String>? motorLimitations,
    List<String>? interests,
    List<String>? conditions,
    List<String>? allergies,
    String? biography,
    int? currentStep,
    String? idempotencyKey,
    bool? isSubmitting,
    Map<String, String>? fieldErrors,
    String? submitError,
    bool clearSubmitError = false,
    Resident? createdResident,
    bool clearCreatedResident = false,
  }) =>
      AddResidentDraft(
        firstName: firstName ?? this.firstName,
        lastName: lastName ?? this.lastName,
        dateOfBirth: dateOfBirth ?? this.dateOfBirth,
        cognitiveStage: clearCognitiveStage
            ? null
            : (cognitiveStage ?? this.cognitiveStage),
        cognitiveCapability: cognitiveCapability ?? this.cognitiveCapability,
        physicalCapability: physicalCapability ?? this.physicalCapability,
        motorLimitations: motorLimitations ?? this.motorLimitations,
        interests: interests ?? this.interests,
        conditions: conditions ?? this.conditions,
        allergies: allergies ?? this.allergies,
        biography: biography ?? this.biography,
        currentStep: currentStep ?? this.currentStep,
        idempotencyKey: idempotencyKey ?? this.idempotencyKey,
        isSubmitting: isSubmitting ?? this.isSubmitting,
        fieldErrors: fieldErrors ?? this.fieldErrors,
        submitError:
            clearSubmitError ? null : (submitError ?? this.submitError),
        createdResident: clearCreatedResident
            ? null
            : (createdResident ?? this.createdResident),
      );
}

class AddResidentDraftNotifier extends StateNotifier<AddResidentDraft> {
  final ResidentRepository _residentRepo;
  final ResidentRosterNotifier Function() _getRosterNotifier;

  AddResidentDraftNotifier(this._residentRepo, this._getRosterNotifier)
      : super(AddResidentDraft(idempotencyKey: generateIdempotencyKey()));

  void reset() {
    state = AddResidentDraft(idempotencyKey: generateIdempotencyKey());
  }

  void updateStep1({
    String? firstName,
    String? lastName,
    DateTime? dateOfBirth,
  }) {
    // Regenerate idempotency key when payload changes so intentional edits never collide with 409.
    state = state.copyWith(
      firstName: firstName,
      lastName: lastName,
      dateOfBirth: dateOfBirth,
      idempotencyKey: generateIdempotencyKey(),
      fieldErrors: const {},
      clearSubmitError: true,
    );
  }

  void updateStep2({
    String? cognitiveStage,
    bool clearCognitiveStage = false,
    String? cognitiveCapability,
    String? physicalCapability,
    List<String>? motorLimitations,
    List<String>? interests,
    List<String>? conditions,
    List<String>? allergies,
    String? biography,
  }) {
    state = state.copyWith(
      cognitiveStage: cognitiveStage,
      clearCognitiveStage: clearCognitiveStage,
      cognitiveCapability: cognitiveCapability,
      physicalCapability: physicalCapability,
      motorLimitations: motorLimitations,
      interests: interests,
      conditions: conditions,
      allergies: allergies,
      biography: biography,
      idempotencyKey: generateIdempotencyKey(),
      clearSubmitError: true,
    );
  }

  void setStep(int step) {
    state = state.copyWith(currentStep: step, clearSubmitError: true);
  }

  Future<Resident?> submit() async {
    if (state.isSubmitting) return null;
    final errors = validateCreateResidentFields(
      firstName: state.firstName,
      lastName: state.lastName,
      dateOfBirth: state.dateOfBirth,
      cognitiveStage: state.cognitiveStage,
    );
    if (errors.isNotEmpty) {
      state = state.copyWith(fieldErrors: errors, currentStep: 0);
      return null;
    }

    state = state.copyWith(
      isSubmitting: true,
      fieldErrors: const {},
      clearSubmitError: true,
    );

    try {
      final input = CreateResidentInput(
        firstName: state.firstName,
        lastName: state.lastName,
        dateOfBirth: state.dateOfBirth!,
        cognitiveStage: state.cognitiveStage,
        cognitiveCapability: state.cognitiveCapability,
        physicalCapability: state.physicalCapability,
        motorLimitations: state.motorLimitations,
        interests: state.interests,
        conditions: state.conditions,
        allergies: state.allergies,
        biography: state.biography,
      );
      final created = await _residentRepo.createResident(
        input,
        idempotencyKey: state.idempotencyKey,
      );
      _getRosterNotifier().addAndSelectResident(created);
      if (!mounted) return created;
      state = state.copyWith(isSubmitting: false, createdResident: created);
      return created;
    } on ApiException catch (e) {
      if (!mounted) return null;
      if (e.code == 'idempotency_key_reuse') {
        state = state.copyWith(
          isSubmitting: false,
          idempotencyKey: generateIdempotencyKey(),
          submitError: mapCaregiverAccessError(e),
        );
        return null;
      }
      state = state.copyWith(
        isSubmitting: false,
        fieldErrors: e.fields,
        submitError: e.fields.isEmpty ? mapCaregiverAccessError(e) : null,
      );
      return null;
    } catch (e) {
      if (!mounted) return null;
      state = state.copyWith(
        isSubmitting: false,
        submitError: mapCaregiverAccessError(e),
      );
      return null;
    }
  }
}

final addResidentDraftProvider =
    StateNotifierProvider<AddResidentDraftNotifier, AddResidentDraft>((ref) {
  ref.watch(authProvider.select((s) => s.user?.id));
  return AddResidentDraftNotifier(
    ref.watch(residentRepositoryProvider),
    () => ref.read(residentRosterProvider.notifier),
  );
});

/// Demo residents list & instant-add controller (US4, FR-021, FR-022).
final demoResidentsProvider =
    FutureProvider.autoDispose<List<DemoResidentSummary>>((ref) async {
  final repo = ref.watch(caregiverAccessRepositoryProvider);
  return repo.listDemoResidents();
});

/// Lookup & access-request controller for /residents/add/find (US3, FR-009–FR-014a).
class FindResidentState {
  final bool isSearching;
  final bool hasSearched;
  final ResidentLookupResult? result;
  final String? errorMessage;
  final int? retryAfterSeconds;
  final bool isSubmittingRequest;
  final CaregiverAccessRequest? submittedRequest;

  const FindResidentState({
    this.isSearching = false,
    this.hasSearched = false,
    this.result,
    this.errorMessage,
    this.retryAfterSeconds,
    this.isSubmittingRequest = false,
    this.submittedRequest,
  });

  FindResidentState copyWith({
    bool? isSearching,
    bool? hasSearched,
    ResidentLookupResult? result,
    bool clearResult = false,
    String? errorMessage,
    bool clearError = false,
    int? retryAfterSeconds,
    bool clearRetryAfter = false,
    bool? isSubmittingRequest,
    CaregiverAccessRequest? submittedRequest,
    bool clearSubmittedRequest = false,
  }) =>
      FindResidentState(
        isSearching: isSearching ?? this.isSearching,
        hasSearched: hasSearched ?? this.hasSearched,
        result: clearResult ? null : (result ?? this.result),
        errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
        retryAfterSeconds: clearRetryAfter
            ? null
            : (retryAfterSeconds ?? this.retryAfterSeconds),
        isSubmittingRequest: isSubmittingRequest ?? this.isSubmittingRequest,
        submittedRequest: clearSubmittedRequest
            ? null
            : (submittedRequest ?? this.submittedRequest),
      );
}

class FindResidentNotifier extends StateNotifier<FindResidentState> {
  final CaregiverAccessRepository _repo;
  final ResidentRosterNotifier Function() _getRosterNotifier;

  FindResidentNotifier(this._repo, this._getRosterNotifier)
      : super(const FindResidentState());

  void reset() {
    state = const FindResidentState();
  }

  Future<void> search({
    required String fullName,
    required String dateOfBirth,
  }) async {
    if (state.isSearching) return;
    state = state.copyWith(
      isSearching: true,
      clearError: true,
      clearRetryAfter: true,
      clearResult: true,
      clearSubmittedRequest: true,
    );
    try {
      final res = await _repo.lookupResident(
        fullName: fullName,
        dateOfBirth: dateOfBirth,
      );
      if (!mounted) return;
      state = state.copyWith(
        isSearching: false,
        hasSearched: true,
        result: res,
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      state = state.copyWith(
        isSearching: false,
        hasSearched: true,
        errorMessage: mapCaregiverAccessError(e),
        retryAfterSeconds: e.statusCode == 429 ? (e.retryAfterSeconds ?? 60) : null,
      );
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(
        isSearching: false,
        hasSearched: true,
        errorMessage: mapCaregiverAccessError(e),
      );
    }
  }

  Future<CaregiverAccessRequest?> submitAccessRequest({
    required String lookupToken,
    String? statedRole,
    String? message,
  }) async {
    if (state.isSubmittingRequest) return null;
    state = state.copyWith(
      isSubmittingRequest: true,
      clearError: true,
      clearRetryAfter: true,
    );
    try {
      final req = await _repo.createAccessRequest(
        lookupToken: lookupToken,
        statedRole: statedRole,
        message: message,
      );
      await _getRosterNotifier().refresh();
      if (!mounted) return req;
      state = state.copyWith(
        isSubmittingRequest: false,
        submittedRequest: req,
      );
      return req;
    } on ApiException catch (e) {
      if (!mounted) return null;
      state = state.copyWith(
        isSubmittingRequest: false,
        errorMessage: mapCaregiverAccessError(e),
        retryAfterSeconds: e.statusCode == 429 ? (e.retryAfterSeconds ?? 60) : null,
      );
      return null;
    } catch (e) {
      if (!mounted) return null;
      state = state.copyWith(
        isSubmittingRequest: false,
        errorMessage: mapCaregiverAccessError(e),
      );
      return null;
    }
  }
}

final findResidentProvider =
    StateNotifierProvider.autoDispose<FindResidentNotifier, FindResidentState>(
        (ref) {
  ref.watch(authProvider.select((s) => s.user?.id));
  return FindResidentNotifier(
    ref.watch(caregiverAccessRepositoryProvider),
    () => ref.read(residentRosterProvider.notifier),
  );
});
