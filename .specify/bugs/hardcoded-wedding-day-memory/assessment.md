# Bug Assessment: Hard-Coded "Wedding Day 1965" Latest Memory on Resident Profile Home

- **Slug**: hardcoded-wedding-day-memory
- **Created**: 2026-12-30T16:25:00-08:00
- **Source**: pasted text
- **Verdict**: valid
- **Severity**: medium

## Report (verbatim or summarized)

> I am always seeing Wedding Day 1965 for all residents in the first page of their profile so it seems like it has been hard-coded.

## Symptom

On the first page of a resident's profile (`FamilyPortalScreen`, `/portal`), the **Latest Memory** card always displays the hard-coded title `"Wedding Day 1965"` and subtitle `"June 11, 1965 · Shared by Sarah"` for every resident, regardless of which resident is selected or what memories exist in their Memory Box. Expected behavior is that the card reflects the active resident's actual latest memory from `memoryBoxProvider` (or shows an appropriate loading / empty state when the resident has no memories yet).

## Reproduction

1. Sign in as a caregiver with access to multiple residents (or create/switch to a resident other than Margaret Thompson).
2. Open the resident's profile home tab (`FamilyPortalScreen`, `/portal`).
3. Scroll down to the **Latest Memory** card.
4. Observe that `"Wedding Day 1965"` and `"June 11, 1965 · Shared by Sarah"` are shown unconditionally for every resident, even when the resident has different memories or no memories at all.

## Suspected Code Paths

- `lib/presentation/family_portal/family_portal_screen.dart:359-428` — The **Latest Memory** card hard-codes `'Wedding Day 1965'` (line 408), `'June 11, 1965 · Shared by Sarah'` (line 415), and `Icons.photo_library` (line 395) instead of reading from `memoryBoxProvider`.
- `lib/presentation/family_portal/family_portal_screen.dart:29-37` — `FamilyPortalScreen.build` watches `activeResidentProvider`, `authProvider`, and `notificationsProvider`, but never watches `memoryBoxProvider`.
- `lib/presentation/memory_box/memory_box_provider.dart:76-149` — `memoryBoxProvider` already scopes `MemoryBoxNotifier` to `residentProvider.select((r) => r.id)` and loads resident-specific `List<MemoryItem>` from `memoryRepositoryProvider` (`HttpMemoryRepository` / `MockMemoryRepository`).
- `lib/domain/entities/memory_item.dart:38-58` — `MemoryItem` exposes `title`, `date`, `sharedBy`, and `format` (`photo`, `story`, `letter`, `video`).

## Root Cause Hypothesis

**Confidence: high**

The **Latest Memory** card in `FamilyPortalScreen` was implemented with static placeholder text (`'Wedding Day 1965'` and `'June 11, 1965 · Shared by Sarah'`) from Margaret Thompson's demo persona and was never wired to `memoryBoxProvider`. Because it ignores the active resident's fetched memories, every resident sees Margaret's wedding day memory on their profile home screen.

## Proposed Remediation

**Preferred**:
1. Watch `memoryBoxProvider` in `FamilyPortalScreen.build` (and refresh `memoryBoxProvider.notifier.loadMemories()` on pull-to-refresh alongside roster/notifications).
2. Derive the latest memory for the active resident from `memoryState.memories` (selecting the most recent item by `date`, or `memories.first` if dates tie / already sorted newest-first).
3. Render the **Latest Memory** card dynamically:
   - **Loading state** (when `memoryState.isLoading && memoryState.memories.isEmpty`): show a compact loading indicator/placeholder.
   - **Empty state** (when `memoryState.memories.isEmpty`): show a warm empty prompt (e.g., `"No memories shared yet"` / `"Add photos, stories, or letters in Memory Box."`) with the `View All` / `Add Memory` action navigating to Memories.
   - **Populated state**: render `latest.title`, formatted date + `'Shared by ${latest.sharedBy}'` (omitting `Shared by` if empty), and a format-appropriate icon (`photo_library`, `auto_stories`, `mail_outline`, or `videocam`).
4. Add widget tests in `test/widget/family_portal_test.dart` covering:
   - A resident with custom memories displays their actual latest memory title and `sharedBy` (and does **not** display `'Wedding Day 1965'`).
   - A resident with no memories displays the empty state (and does **not** display `'Wedding Day 1965'`).

**Alternatives**:
- Hide the **Latest Memory** card entirely when `memoryState.memories.isEmpty` — *Trade-off*: removes the home-screen shortcut to the Memory Box for newly added residents.

**Files likely to change**:
- `lib/presentation/family_portal/family_portal_screen.dart`
- `test/widget/family_portal_test.dart`

**Tests to add or update**:
- `test/widget/family_portal_test.dart`: verify dynamic Latest Memory rendering per resident (custom memories vs. empty memories) and ensure `'Wedding Day 1965'` never leaks onto residents who do not have that memory.

## Risks & Considerations

- **Extra network call on `/portal`**: Watching `memoryBoxProvider` in `FamilyPortalScreen` triggers `GET /api/v1/memories` when `/portal` loads (in live mode). `MemoryBoxNotifier` already handles API errors safely without crashing, and `MockMemoryRepository` returns immediately in tests/mock mode.
- **Other hard-coded prototype cards on `FamilyPortalScreen`**: `WellbeingAlertBanner` (lines 135–143) and `Recent Mood` (lines 146–198) also contain static Margaret Thompson placeholder text, and `test/widget/family_portal_test.dart` currently asserts `'Lunch Intake Alert (50% Eaten)'`. Keep those out of scope for this bug fix and track separately if desired.
- **Existing tests**: `test/widget/family_portal_test.dart` and platform tests (`ios_family_portal_test.dart`, `android_family_portal_test.dart`) use `MockMemoryRepository` where Margaret Thompson's memories still exist, so existing assertions remain green.

## Open Questions

- None — root cause is directly confirmed in `lib/presentation/family_portal/family_portal_screen.dart:408-415`.
