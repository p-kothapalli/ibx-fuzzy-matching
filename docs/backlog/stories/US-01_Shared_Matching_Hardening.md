# USER STORY 1: Shared matching hardening (read-only Apex)

> **Backlog ID:** US-01 · **Epic:** [EPIC-01](../epics/EPIC-01_Duplicate_Prevention_Screen_Guard.md) · **Feature:** [F-01 Shared matching engine hardening](../features/F-01_Shared_Matching_Engine.md)
> **Priority:** P0 · **Points:** 16 (XXL) · **Remaining dev days:** 4.5 · **Depends on:** — · **Blocks:** US-02, US-03, US-04, US-05
> **Build status (checked against this repository, 11 Dec 2026):** **Partly built.** Built: both match services, normalizers, selectors and tests; location caps (1,000-row slice, 2,000 other-location count, 2,000 group pool); the copied county value uses the `…Country` row key. **Not built in this repository:** the 80% line is still a constant in `PRM_DuplicateMatchNormalizer` (no Custom Metadata); CQ-3 (the location request carries no practice name, so same address + different practice name is still Confirmed); row limits on the group check's Tax ID / NPI queries; large-pool timing evidence. The existing-account no-match fix lives in a class outside this repository.
> **Authoring note:** the story below is the refined 11 Nov 2026 draft, unchanged. Identifiers in it were masked when it was published here. Where it disagrees with the build status above, the status line is the current fact.


**Persona:** Credentialing Specialist (Ancillary Cred Specialist on the Ancillary form)
**Priority:** P0 — every other story in the epic depends on it
**OmniScript:** None changed. The services are called from the PAR group step (`PRM/PractitionerParticipationForm/English`, active **v118** in QA), the PAR address form (`PRM/PractitionerParticipationAddressForm/English`, active **v61** in QA), Add Additional Groups and Ancillary group selection. No OmniScript version is built, activated or edited by this story.
**Integration Procedures:** None changed.
**LWC:** `prmSimilarLocationsPanel` + shared helper `prmLocationRowUtils` (small change: send the practice name and recheck when it changes — CQ-3). `prmSimilarRecordsPanel`, `prmLocationAddressTypeahead`, `prmTextElementOverrideForGroupSelection` and `prmGroupSelectionAncillaryProvider` are unchanged.
**Vertical:** PNM (Provider Network Management)
**Epic:** Stop duplicate groups and practice locations at entry (screen guard, all five forms)
**Depends on:** nothing. **Blocks:** US-2 (PAR group panel), US-3 (PAR location panel), US-4 (typeahead), US-5 (recheck after standardization).
**Relevant Requirements:** `Duplicate_Group_Check_Solution_Design.md` §7.2.4, §7.5, §7.9, §10.1, §12 (Gate 4) · `Practice_Location_Duplicate_Check_Solution_Design.md` §11.4–§11.11, §11.14, §14.1 (R18, R19, R25, R37), §16, §21 (CQ-3, CQ-26) · supersedes old-epic US-1 (`Duplicate_Group_Prevention_User_Stories.md`) for the existing-account fix

---

## Story

**As a** Credentialing Specialist,
**I want** the duplicate checks behind the group and location panels to use a similarity line the business can
tune without a release, to treat a same-address location under a different practice name as a warning rather than
a block, to stay fast on the largest groups we hold, and to stop failing silently when a group name is new,
**So that** the panels I will see on the live forms are accurate, quick and trustworthy from the first day.

**Why it matters:**

- **The 80% line is hard-coded.** The business agreed the 80% Probable line in the 2026-11-11 demo. Today it is a
  constant in Apex, so tuning it after go-live needs a code release. It moves into Custom Metadata at 80%.
- **The block on a practice-name change is too strong (CQ-3).** QA has the same address under one group and NPI
  with genuinely different practice names, for example R25 Mid-Atlantic Endoscopy Center, whose location is
  named "Ogletown-Stanton Road". Blocking these would stop legitimate new practice names. The ratified rule is
  that these show as Probable and stay advisory.
- **The biggest pools have never been timed.** Tax ID [tax-id] has **6,538** EIN identifiers (about 6,284
  groups) and AVR LAB SERVICES has **5,641** current practice locations, 5,636 of them at one street address
  (checked in QA, 2026-11-11). The group service has no pool limit as built, and its NPI lookup has no row
  limit.
- **The existing-account check has been failing on every new group name.** QA logged **21,330** "List has no rows
  for assignment to SObject" errors from `PRM_ExistingAccountService` between 2026-03-20 and 2026-11-04. The fix
  went to QA on 2026-11-04 and there have been **0** since. It has not reached production.
- **The location service coverage is 83%** (§16, recorded 2026-11-10). The production gate for this epic is ≥85%.

**What this story does not do (stated plainly, per the epic decision):** the checks are a screen-level guard only.
There is no re-check at submit, no decision record, no database unique key, no clean-up of existing duplicates and
no cover for non-OmniScript channels. A duplicate can still be created if a check fails open on a technical error,
if the record is created through another channel, or if two specialists enter the same new record at the same
time. There is no override of a Confirmed block, and "Not a duplicate" is remembered for the current session only.

---

## Scope

| Flow | OmniScript | Affected Step / Block | Data Source |
|---|---|---|---|
| PAR — group step | `PRM/PractitionerParticipationForm/English` v118 (unchanged) | Similar-groups panel (placed by US-2) | `PRM_DuplicateMatchService.findSimilar` / `viewDifferentAccounts` |
| PAR — address form | `PRM/PractitionerParticipationAddressForm/English` v61 (unchanged) | Similar-locations panel and typeahead (placed by US-3 / US-4) | `PRM_LocationDuplicateMatchService.findSimilarLocations` / `viewAllLocations` / `buildLocationSelection` / `searchGroupLocations` |
| PAR, Add Additional Groups, Ancillary — existing-account warning | v118 group step; Add Additional Groups; Ancillary group selection (all unchanged) | `prmTextElementOverrideForGroupSelection`, `prmGroupSelectionAncillaryProvider` | `PRM_ExistingAccountService.extractExistingAccount` |
| Shared configuration | — | — | `PRM_Constant__mdt` (two new rows) |

**In scope:**

1. Move the Probable similarity line (80) into Custom Metadata, separately for group names and location streets.
2. CQ-3: same group, same NPI and same address under a different practice name gives Probable, not Confirmed.
3. Raise `PRM_LocationDuplicateMatchService` coverage to ≥85%, with 0 DML asserted.
4. Large-pool timing in QA for the 6,284-group Tax ID and the 5,641-location AVR LAB SERVICES group, and the
   fallback if a target is missed.
5. CQ-26: the county key is already correct in source and in QA. Pin it with a test and include it in the
   Gate 4 JSON diff.
6. Ship the `PRM_ExistingAccountService` no-match fix to production and prove it on the live PAR, Add Additional
   Groups and Ancillary paths.

**Out of scope:** placing panels on any form (US-2, US-3), typeahead behaviour (US-4), the recheck after address
standardization (US-5), any OmniScript or IP change, any DML, and every item in the "does not do" paragraph above.

---

## Current State (from codebase)

Grounded on 2026-11-11 against `force-app/main/default/classes`, the org dependency index
(`scripts/dependency-graph/sf_deps.py`) and read-only QA queries (alias `[org-alias]`).

| Component | Where it stands | Gap this story closes |
|---|---|---|
| `PRM_DuplicateMatchNormalizer` | `public static final Integer NAME_SIMILARITY_THRESHOLD = 80;` is used twice in `scoreIfSimilar`: in the length pre-filter (`200 × min(bigrams) < threshold × total`) and in the result test. `PRM_LocationDuplicateMatchService.classifyFacility` reuses the same constant for the street line. Callers in the org: `PRM_DuplicateMatchService`, `PRM_DuplicateSubmitGuard`, `PRM_LocationDuplicateMatchService`, `PRM_AddressMatchNormalizer` and their tests | Line is in code, shared by groups and locations |
| `PRM_DuplicateMatchService` | `classifyRows` loads every EIN identifier for the Tax ID, every pool Account and `findAccountIdsByNpis`, then classifies the whole pool. No pool limit and no partial-search flag (the design §7.5 proposed both). Max 5 Probable shown | Untimed on the 6,284-group Tax ID |
| `PRM_DuplicateCandidateSelector` | `findEinIdentifiersByTaxIds` and `findAccountIdsByNpis` (`HealthcareFacility WHERE PRM_NpiId__c IN …`) have no `LIMIT`. Synthetic NPI [npi] has 47,890 facilities | A large NPI plus a large Tax ID can approach the 50,000-row limit, which fails open |
| `PRM_LocationDuplicateMatchService` | Deployed to QA 2026-11-11 01:07, identical to source. `LocationMatchRequest` has **no practice-name field**. `classifyFacility` gives Confirmed when the gates pass and street, city and unit are all equal; the practice name is not compared. 15 test methods in `PRM_LocationDuplicateMatchServiceTest` (11 when 83% was recorded); the org coverage aggregate currently reads 0 lines for every class, so it must be re-measured by a test run | No CQ-3 rule; coverage 83% |
| `PRM_LocationCandidateSelector` | All queries in user mode. Slice `LIMIT 1001`, other-locations count `LIMIT 2001`, group pool `LIMIT 2001` | Untimed on AVR LAB SERVICES |
| `addressValues` (inside the location service) | Already writes `PrimaryOfficeAddressCountry` (primary row) and `AdditionalAddressCounty` (additional row) from `Address.PRM_County__c`. The v61 element names match. Design §21 records CQ-26 as fixed in deploy `[sf-id]` | No test pins the key names |
| `PRM_ExistingAccountService` | Source returns all flags `false` when no Account has the entered name under the Tax ID, then picks Active → Pending → Terminated. `without sharing` and `WITH SYSTEM_MODE` kept. QA copy (2026-11-04) equals source. `PRM_ExistingAccountServiceTest` includes `testDifferentNameReturnsNoFlagsWithoutException` and the precedence tests. Callers in the org: `prmTextElementOverrideForGroupSelection`, `prmGroupSelectionAncillaryProvider` | Not in production |
| `PRM_Constant__mdt` | Existing Custom Metadata type with `PRM_ConstantValue__c` (Text 255), 43 rows. Established pattern: `PRM_Constant__mdt.getInstance('PRM_SkipPrecisely').PRM_ConstantValue__c` in `PRM_AddressTriggerHandler`, `PRM_CAQHValidationService`, `PRM_IntegrationSetup` | No duplicate-check rows |
| `PRM_DuplicateMatchWeight__mdt` | **Does not exist** (proposed in the group design §7.5 with 13 rows; listed as "not built" in the brief) | Not proposed again — see the design decision below |
| PAR address form v61 | Primary row `PrimaryOfficeAddressBlock` has **no practice-name element**. `GroupAddressBlock` has `GroupName` (label "Group Name", not required). Additional row has `AdditionalGroup` ("Additional Group or Practice Name", required, defaults to `%GroupAddressBlock|n:GroupName%`) | Primary-row practice name comes from the group name |

**Custom Metadata design decision.** Reuse `PRM_Constant__mdt` rather than create a new type. The only value that
must move is one number per check, and this type already holds the org's tunable constants with a tested read
pattern. Add two rows, each seeded `80`:

| DeveloperName | Label | Value | Read by |
|---|---|---|---|
| `PRM_DuplicateGroupNameProbablePct` | Duplicate check – group name Probable % | `80` | group name similarity (`PRM_DuplicateMatchService`, `PRM_DuplicateSubmitGuard` through the normalizer) |
| `PRM_DuplicateLocationStreetProbablePct` | Duplicate check – location street Probable % | `80` | location street similarity and the CQ-3 practice-name comparison (`PRM_LocationDuplicateMatchService`) |

The normalizer reads each row once per transaction with `getInstance` (no SOQL). It falls back to 80 when the row
is missing, blank, not a whole number, or outside 50–100, so a typing error cannot turn every group into Probable.
The rows can be edited in Setup without a deployment. `PRM_DuplicateMatchWeight__mdt` stays unbuilt: per-field
weights are not used by the as-built matching.

---

## Acceptance Criteria

**AC-1: The Probable line is 80% and can be changed without a release**
**Given** the duplicate-check settings hold 80% for group names and 80% for location streets
**When** a Credentialing Specialist enters a group name that is 80% similar to an existing group under the same Tax ID
**Then** the existing group is shown as Probable
**And** a group name that is 79% similar is not shown as Probable
**And** when an administrator changes the group-name setting to 85% in Setup, the 80% match is no longer shown as Probable on the next check, with no code release
**And** the location street setting behaves the same way for locations, independently of the group setting.

**AC-2: A broken setting falls back to 80%**
**Given** a duplicate-check setting is missing, blank, not a whole number, or outside 50–100
**When** a Credentialing Specialist runs a group or location check
**Then** the check uses 80%
**And** the check completes normally with no error shown.

**AC-3: Same address under a different practice name is a warning, not a block (CQ-3)**
**Given** a Credentialing Specialist is adding a location for an existing group
**And** that group already has a location with the same NPI and the same street address, city and suite
**When** the practice name entered for the new location is different from the existing location's practice name
**Then** the existing location is shown as Probable with the reason "Same address; practice name differs" and both names
**And** the Credentialing Specialist can continue to the next step
**And** if the practice names are the same, ignoring punctuation, case and legal endings such as "LLC" or "PC", the existing location is shown as Confirmed and the Credentialing Specialist is stopped as today
**And** if no practice name is entered, the existing location is shown as Confirmed as today.

**AC-4: The location check reruns when the practice name changes**
**Given** a location row shows a Confirmed or Probable result
**When** the Credentialing Specialist changes the practice name on that row
**Then** the row is checked again and shows the result for the new practice name.

**AC-5: The group check is fast on the largest Tax ID**
**Given** Tax ID [tax-id-D], which has about 6,284 groups in QA
**When** a Credentialing Specialist enters a group name under that Tax ID
**Then** the similar-groups result appears within 3 seconds
**And** the "view different groups" list opens its first page within 1 second
**And** across 20 sampled pairs of genuinely different groups under shared Tax IDs, none is shown as Confirmed.

**AC-6: The location check and the address search are fast on the largest group**
**Given** AVR LAB SERVICES, which has 5,641 current practice locations in QA, 5,636 of them at one street address
**When** a Credentialing Specialist enters that group's NPI and the shared street address, or types that address into Address Line 1
**Then** the similar-locations result appears within 2 seconds
**And** the address suggestions appear within 2 seconds and say that the group has more than 2,000 locations.

**AC-7: A large NPI does not break the group check**
**Given** a group NPI that has tens of thousands of practice locations
**When** a Credentialing Specialist enters a group under a large Tax ID with that NPI
**Then** the similar-groups result either appears normally or shows "We couldn't check for similar groups" and lets the Credentialing Specialist continue
**And** the Credentialing Specialist's entries are kept.

**AC-8: Reusing a location fills the county correctly (CQ-26)**
**Given** an existing location whose address has a county
**When** the Credentialing Specialist uses that existing location on the primary row or on an additional row
**Then** the county on that row shows the existing location's county.

**AC-9: A new group name no longer raises a hidden error**
**Given** an existing Tax ID that has groups, none of them with the name being entered
**When** a Credentialing Specialist enters a new group name under that Tax ID on PAR, Add Additional Groups or the Ancillary form
**Then** no existing-group warning is shown
**And** no error is recorded in the exception log.

**AC-10: Existing-group warnings are unchanged**
**Given** an existing group with the same name and Tax ID
**When** a Credentialing Specialist enters that group on PAR, Add Additional Groups or the Ancillary form
**Then** the same warning is shown as today
**And** when the same name exists as Active, Pending and Terminated, the Active group decides the warning, then Pending, then Terminated.

**AC-11: The checks never change data**
**Given** any group or location check, page, compare or "use this" action
**When** it runs
**Then** no record is created, changed or deleted, except an error entry in the exception log when a check fails.

---

## Technical Implementation (high-level)

This story creates and updates **no business records**; every service remains read-only (0 DML, except
`PRM_ExceptionLogger.logException` on failure). Pattern E per-object field specs therefore do not apply. The only
new metadata is two `PRM_Constant__mdt` records.

| Component | Type | Change | AC ref |
|---|---|---|---|
| `PRM_Constant__mdt.PRM_DuplicateGroupNameProbablePct` | Custom Metadata record (new) | `PRM_ConstantValue__c = 80`. File `customMetadata/PRM_Constant.PRM_DuplicateGroupNameProbablePct.md-meta.xml` | AC-1, AC-2 |
| `PRM_Constant__mdt.PRM_DuplicateLocationStreetProbablePct` | Custom Metadata record (new) | `PRM_ConstantValue__c = 80` | AC-1, AC-2, AC-3 |
| `PRM_DuplicateMatchNormalizer` | Apex (existing) | Keep `NAME_SIMILARITY_THRESHOLD = 80` as the default. Add `groupNameProbablePct()` and `locationStreetProbablePct()`: read the row with `getInstance`, parse, fall back to 80 when missing, blank, not an integer or outside 50–100; cache per transaction; `@TestVisible` override for tests. Add `scoreIfSimilar(coreA, coreB, threshold)` and use the threshold in **both** the length pre-filter and the result test; the existing two-argument form uses the group setting | AC-1, AC-2 |
| `PRM_DuplicateMatchService` | Apex (existing) | Use the group setting through the normalizer. No other logic change unless the Gate 4 timing fallback is triggered (row below) | AC-1, AC-5, AC-7 |
| `PRM_LocationDuplicateMatchService` | Apex (existing) | (a) Street Probable test in `classifyFacility` uses `locationStreetProbablePct()`. (b) Add `practiceName` to `LocationMatchRequest`. (c) CQ-3: only when the candidate belongs to the selected group and `practiceName` is not blank, compare it with the candidate's practice name (`PRM_PracticeName__c`, else `Name`). "Same" means equal `normalizeCoreName`, or Dice ≥ the location street setting (CQ-1.1). If different, a would-be Confirmed becomes Probable at 99% with reason "Same address; practice name differs (<entered> vs <existing>)" and `blocksNext = false`. (d) Include the normalized practice name in the probable fingerprint so a session "Not a duplicate" is not reused across names | AC-1, AC-3 |
| `prmLocationRowUtils` | LWC module (existing) | `readRowInputs` and `buildLocationRequest` add `practiceName`: `AdditionalGroup` on an additional row; `GroupAddressBlock` `GroupName` on the primary row (v61 has no primary practice-name element) | AC-3, AC-4 |
| `prmSimilarLocationsPanel` | LWC (existing) | Add the cleaned practice name to `rowSignature`, so a change reruns the check after the 400 ms debounce. Update Jest. This reverses location design BR-2 ("practice-name change does not recheck") — flagged in CQ-1.2 | AC-4 |
| `PRM_LocationDuplicateMatchServiceTest` | Apex test (existing) | New tests: both settings at 79/80/81 and fallback values; CQ-3 matrix (different, same after normalization, blank, other group); view-all second tier (`O:` cursor) over 3 pages with no repeats; `buildLocationSelection` rejections (other group, delegated, Facility classification, denied, multiple current addresses); ambiguous current address; restricted-user `System.runAs` (user-mode queries); `Limits.getDmlStatements() == 0` and SOQL ≤ 5 on every public method; county keys `PrimaryOfficeAddressCountry` / `AdditionalAddressCounty` in the hand-off payload. Target ≥85% (from 83%) | AC-3, AC-8, AC-11 |
| `PRM_DuplicateMatchNormalizerTest` | Apex test (existing) | Settings override at 79/80/81 and 85; fallback cases; pre-filter honours the setting | AC-1, AC-2 |
| `scripts/apex/duplicateCheckTiming.apex` | Anonymous Apex script (new, read-only) | Calls the four public methods with `Limits` snapshots for: Tax ID [tax-id] (`findSimilar`, `viewDifferentAccounts` page 1); AVR LAB SERVICES `[sf-id]`, NPI 1578381596, `187A Old Churchmans Rd` (`findSimilarLocations`, `searchGroupLocations` empty and `187A Old`); synthetic NPI [npi] with a large Tax ID; organic NPI [npi] (2,136). Records SOQL, rows, CPU, heap and wall time per call. Targets: group ≤3 s, SOQL ≤9, rows ≤13,000, CPU <2,000 ms (group design §7.2.4, §10.1); location <2 s, SOQL ≤5, CPU <1,500 ms, heap <2 MB (location §11.11); typeahead <2 s, CPU <1,000 ms (§11.14) | AC-5, AC-6, AC-7 |
| False-Confirmed sample | QA check (read-only) | 20 pairs of different groups under shared Tax IDs (from the duplicate analysis extracts) through `findSimilar`; record class per pair | AC-5 |
| Timing fallback (only if AC-5 or AC-7 misses) | Apex (conditional) | Add a third `PRM_Constant__mdt` row `PRM_DuplicateGroupPoolLimit` (2,000) and a `LIMIT` on `findEinIdentifiersByTaxIds` / `findAccountIdsByNpis`; when hit, score exact and name-token-sharing members first and show "Only part of this Tax ID was checked". Not estimated in the total | AC-5, AC-7 |
| `PRM_ExistingAccountService` + `PRM_ExistingAccountServiceTest` | Apex (existing, already fixed) | No code change. Include both in the production release; run the test class in the release validation; regression on the live v118 group step, Add Additional Groups and Ancillary in QA; after release, confirm no new "List has no rows" entries in the exception log (SOQL archive Query 1) | AC-9, AC-10 |
| Gate 4 | Evidence | Group R1–R9 pass; R8 (Tax ID [tax-id]) ≤3 s; 0 false Confirmed on 20 sampled pairs; location R18, R19, R25 (now Probable — see CQ-1.3) and R37 within targets; hand-off JSON diff includes the county keys | All |

**Org and safety notes.** No deployment or data change was made while writing this story. QA shows
`PRM/PractitionerParticipationFormPOC/English` **v1 active**, and v1 still has the three record-writing actions
(CQ-21). This story does not touch it; flagged for the owner. Any form version built by later stories is built in
the OmniStudio designer (Create Version → Activate) or by a DataPack, never by writing `OmniProcessCompilation`.

---

## Definition of done

- [ ] Two `PRM_Constant__mdt` rows exist at 80; changing a row in Setup changes the next check with no release (AC-1).
- [ ] Missing, blank, non-numeric and out-of-range values fall back to 80, proven by tests (AC-2).
- [ ] The length pre-filter and the result test both use the configured line.
- [ ] CQ-3 rule built, Jest and Apex tests pass; the practice-name change reruns the row (AC-3, AC-4).
- [ ] `PRM_LocationDuplicateMatchService` coverage ≥85%, measured by a test run with coverage (the org aggregate is currently stale); normalizers and `PRM_DuplicateMatchService` stay ≥85%.
- [ ] Every public method of both services asserts 0 DML and its SOQL budget.
- [ ] Timing script run in QA; results for every pool recorded in the location design §16 and the group design §12; targets met, or the fallback is agreed with the owner and built.
- [ ] 0 false Confirmed on the 20-pair sample.
- [ ] County keys pinned by a test and present in the Gate 4 JSON diff (AC-8).
- [ ] `PRM_ExistingAccountService` and its test are in the production release; regression on PAR, Add Additional Groups and Ancillary passes in QA; 0 new "List has no rows" log entries after release (AC-9, AC-10).
- [ ] Replay expectations R25 (and any other row CQ-3 changes) updated in the location design §14.1, with owner sign-off.
- [ ] Prettier, ESLint and the Apex tests pass; no `SeeAllData`; no hard-coded Ids in Apex.

---

## Clarification Questions (Before Implementation)

| # | Question | Recommendation | Default | Owner | Blocking? |
|---|---|---|---|---|---|
| CQ-1.1 | When are two practice names "the same" for CQ-3? | Equal after removing punctuation, case and legal endings, **or** at least as similar as the location street line (80). Catches "AtlantiCare Physician Group" vs "AtlantiCare Physician Group of Hospitals" (81%) | Normalized equal or ≥ 80% | Product Owner | Yes |
| CQ-1.2 | CQ-3 needs the panel to recheck when the practice name changes, which reverses location design BR-2. Confirm, and confirm this small LWC change belongs in US-1 rather than US-3 | Accept; keep it in US-1 so the rule and its input ship together | Recheck on change; in US-1 | Product Owner / Tech Lead | Yes |
| CQ-1.3 | The CQ-3 rule changes replay R25 from Confirmed to Probable when the entered practice name is the group name (the default on additional rows) and the existing location is named "Ogletown-Stanton Road". It also means a specialist can avoid a block by typing a different practice name. Accept both? | Accept, as ratified; record the new R25 expectation | R25 = Probable | Product Owner | Yes |
| CQ-1.4 | The PAR primary row has no practice-name field. Use the Group Name from the group address block, and skip the comparison when it is blank? | Yes | Group Name; blank → no comparison | Product Owner | No |
| CQ-1.5 | One shared setting for group and location lines, or two? | Two rows; the business may tune them separately | Two rows, both 80 | Product Owner | No |
| CQ-1.6 | Allowed range for the setting? | 50–100; anything else falls back to 80 | 50–100 | Tech Lead | No |
| CQ-1.7 | If the 6,284-group Tax ID or a large NPI misses the timing target, accept a pool limit with a "only part of this Tax ID was checked" note? | Yes, 2,000 members, configurable | Build only if Gate 4 misses | Product Owner | No (conditional) |
| CQ-1.8 | Is the synthetic NPI [npi] (47,890 facilities) present in production, or only in QA? | Check before Gate 4; if QA-only, record it as a QA stress case | QA stress case | Data Owner | No |
| CQ-1.9 | Can `PRM_ExistingAccountService` ship in the next production release ahead of the panels? | Yes; it is independent and removes ~21k log errors | Ship first | Release Manager | No |

---

## Impact Analysis

| Area | Impact |
|---|---|
| Callers (org dependency index) | Normalizer → `PRM_DuplicateMatchService`, `PRM_DuplicateSubmitGuard`, `PRM_LocationDuplicateMatchService`, `PRM_AddressMatchNormalizer` + tests. Location service → `prmSimilarLocationsPanel`, `prmLocationAddressTypeahead`. Group service → `prmSimilarRecordsPanel`, `PRM_DuplicateSubmitGuard`. Existing-account service → `prmTextElementOverrideForGroupSelection`, `prmGroupSelectionAncillaryProvider` |
| Behaviour change | At the seeded 80, group and location classes are unchanged except CQ-3. CQ-3 turns some location blocks into warnings (R25). Changing a setting changes the session "Not a duplicate" fingerprint, so a dismissed match may reappear once |
| Typeahead | Uses the same eligibility code but not the CQ-3 rule, which only affects classification; no visible change |
| Performance | One `getInstance` per setting per transaction, no SOQL. Timing work may lead to the conditional pool limit |
| Security | Unchanged: `with sharing`, user-mode queries, bind variables. `PRM_ExistingAccountService` stays `without sharing` / system mode (existing behaviour, not widened) |
| Data | None. No business record is written; the existing-account fix removes ~21k spurious log entries per eight months |
| Release | Two Custom Metadata records, three Apex classes, two tests, one LWC module, one LWC. No OmniScript, IP or permission-set change |
| Known risk | Group service has no pool limit and an unbounded NPI query (AC-7). Coverage aggregate in QA is stale; must be re-measured. CQ-21: POC v1 active with record-writing actions |

---

## Estimated Effort

| Component | Change Type | Size | Points | Notes |
|---|---|---|---|---|
| Two `PRM_Constant__mdt` records | New config | S | 1 | Existing type and read pattern |
| `PRM_DuplicateMatchNormalizer` settings reader + threshold-aware `scoreIfSimilar` + tests | Modify Apex | M | 2 | Pre-filter must honour the setting |
| `PRM_LocationDuplicateMatchService` street setting + CQ-3 rule + fingerprint | Modify Apex | L | 3 | New request field; reason text |
| `prmLocationRowUtils` + `prmSimilarLocationsPanel` practice-name input and recheck + Jest | Modify LWC | M | 2 | Primary row uses Group Name |
| Location service coverage 83% → ≥85% | Tests | L | 3 | Paging tier 2, hand-off rejections, runAs, DML/SOQL asserts |
| CQ-26 county-key pin + Gate 4 diff | Tests | S | 1 | Already fixed in source and QA |
| Large-pool timing script and QA runs (6,284-group Tax ID, AVR, large NPIs) + 20-pair false-Confirmed sample | Evidence | L | 3 | Read-only; results into both designs |
| `PRM_ExistingAccountService` production release + regression on three paths | Release | S | 1 | No code change; fix already in QA |

**Total Estimated Effort:** 16 points — XXL (AI-estimated — validate with team)

**Remaining dev days:** about **4.5 days**. The POC already built and deployed both services, the normalizers,
the typeahead, the county key and the existing-account fix, so no service is written from scratch. Add about
**2 days** only if Gate 4 triggers the pool-limit fallback (CQ-1.7), which is not in the total.
