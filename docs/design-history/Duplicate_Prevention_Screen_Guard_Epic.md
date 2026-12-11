# Duplicate Prevention Screen Guard — Stop duplicate groups and practice locations at entry (Epic, 10 stories)

**Date:** 2026-11-11
**Vertical:** Provider Network Management (PNM)
**Status:** Draft for refinement — AI-generated, validate with the team
**Persona:** Credentialing Specialist (Ancillary Cred Specialist on the Ancillary form)
**2027 mapping:** CF-14 Ongoing Maintenance/Improvements (draws from the unnamed reserve)
**Supersedes in part:** [`Duplicate_Group_Prevention_User_Stories.md`](./Duplicate_Group_Prevention_User_Stories.md) (2026-10-28, pre-POC). Its US-1 bug analysis and host table are reused here; its decision log (US-3) and submit re-check (US-5) are **not** in this epic.
**Design sources:** [`Duplicate_Group_Check_Solution_Design.md`](./Duplicate_Group_Check_Solution_Design.md) · [`Practice_Location_Duplicate_Check_Solution_Design.md`](./Practice_Location_Duplicate_Check_Solution_Design.md) · [`Demo_Script_Duplicate_Group_And_Location.md`](./Demo_Script_Duplicate_Group_And_Location.md)
**SOQL evidence:** [`../SOQL/2026-11-11_DuplicatePreventionScreenGuardEpic.md`](../SOQL/2026-11-11_DuplicatePreventionScreenGuardEpic.md)

---

## Epic summary

The business saw a working demo of two checks on the PAR form's POC copy in QA:

- **Similar groups** on the Group step. An exact match (same Tax ID and same name) blocks Next. A close match (80% or more) shows its score and must be reviewed. "Use this group" reuses the existing group.
- **Similar locations** on every address row, plus an **Address Line 1 typeahead** that lists the chosen group's existing locations.

This epic turns that demo into production behaviour on the forms where a specialist enters a group or a location. It is a **screen-level guard only**:

- It consists of the screen components plus their read-only Apex.
- It adds no submit-time re-check and no decision log.
- It writes no records.

> **Limitation, stated plainly.** A duplicate can still be created when the check fails open (timeout or error), through another channel (data loads, MuleSoft, the standalone Add Location action), or when two specialists submit at once. Submit-time enforcement is a follow-on epic.

### Decisions captured for this epic (2026-11-11)

| Topic | Decision |
|---|---|
| Scope | Screen guard only: LWCs + read-only Apex, hardened and wired into the live forms |
| Hosts | PAR, Add Additional Groups, Off-Cycle, Delegated Practitioner Creation (group + location checks); Ancillary (**group check only**; its location check is a follow-on) |
| Probable line | 80%, held in `PRM_Constant__mdt` so it can be tuned without a deploy |
| Probable group match | **Must be reviewed before Next** ("Use this group" or "Not a duplicate" with a reason), as built in the POC |
| Probable location match | Advisory; never blocks |
| Same group + NPI + address, different practice name (CQ-3) | **Probable**, not Confirmed. On PAR rows the Group Name is the comparison value because rows have no practice-name field. Accepted risk: a different typed name avoids the block, and replay R25 changes from Confirmed to Probable |
| Confirmed override | None |
| "Not a duplicate" | Remembered only in that form's data; no audit object |
| Delegated host, Confirmed non-delegated location | Shown with the reason, warns only, never blocks |
| Estimation | Story points (S=1, M=2, L=3, XL=5, XXL=8+) plus remaining developer-days, crediting what the POC built |

### Stories and dependency order

| # | Story | Depends on | Size | Points | Remaining dev days |
|---|---|---|---|---|---|
| US-1 | Shared matching hardening (read-only Apex) | — | XXL | 16 | 4.5 |
| US-2 | Similar groups panel on the live PAR form | US-1 | XXL | 13 | 4.0 |
| US-3 | Similar locations panel on the PAR address form | US-1 | XXL | 18 | 7.0 |
| US-4 | Address Line 1 typeahead on the PAR address form | US-3 | XL | 12 | 4.0 |
| US-5 | Recheck locations after address standardization (conditional on Gate 3) | US-3 | XXL (M if not triggered) | 14 (2) | 5.0 (1.0) |
| US-6 | Add Additional Groups rollout | US-2, US-3, US-4 | XXL | 13 | 3.5 |
| US-7 | Off-Cycle Credentialing rollout | US-2, US-3, US-4 | XXL | 17 | 4.5 |
| US-8 | Delegated Practitioner Creation rollout | US-2, US-3, US-4 | XXL | 24 | 6.5 |
| US-9 | Ancillary rollout — "Similar providers" (group check only) | US-2 | XXL | 15 | 4.5 |
| US-10 | Release readiness (accessibility, restricted users, replay, production build, rollback, POC clean-up, fail-open logging) | all | XXL | 24 | 7.5 |
| | **Total** | | | **166** (154 if US-5 is not triggered) | **51.0** (47.0) |

Contingencies, not in the total: +2 days if US-1's large-pool timing misses its target; +1.5 days if US-2's Gate 3 finds a payload mismatch; +1 day if US-3 needs the Gate 2 or Gate 4 fallback. Worst case is about **55.5 developer-days**.

```mermaid
flowchart LR
  US1[US-1 Matching hardening] --> US2[US-2 Groups panel - PAR]
  US1 --> US3[US-3 Locations panel - PAR]
  US3 --> US4[US-4 Line 1 typeahead - PAR]
  US3 --> US5[US-5 Recheck after standardization - conditional]
  US2 --> US6[US-6 Add Additional Groups]
  US3 --> US6
  US4 --> US6
  US2 --> US7[US-7 Off-Cycle]
  US4 --> US7
  US2 --> US8[US-8 Delegated]
  US4 --> US8
  US2 --> US9[US-9 Ancillary - groups only]
  US6 --> US10[US-10 Release readiness]
  US7 --> US10
  US8 --> US10
  US9 --> US10
  US5 --> US10
```

### Release sequencing rules

1. **US-3 and US-4 ship as one address-form version, with one activation.** PAR's address form is also embedded by Add Additional Groups and by the POC copy, so activating it changes all three at once. Smoke-test Add Additional Groups before that activation.
2. **Cut every new form version from the version that is active at build time,** and merge with other stories already planning the same version:
   - PAR: the Denied/Terminated reuse and solo-practitioner stories.
   - Add Additional Groups v8: the per-submission group cap and the solo-practitioner restriction.
   - Off-Cycle: other Off-Cycle version stories.
   - Delegated: the async intake cutover.
3. Build production versions in the OmniStudio designer (Create Version → Activate) or deploy them as a DataPack. **Never** write `OmniProcessCompilation` directly; that is how the POC copies were made.

### Findings from story grounding that change the earlier design

| Finding | Where handled |
|---|---|
| The shared location helper `prmLocationRowUtils` hard-codes PAR's `PractionerGroup` spelling; Off-Cycle uses `PractitionerGroup`, so the panels would find no group there | US-7 |
| Delegated locations are the inverse of PAR: the Delegated picker offers only locations with an active Delegated info code. The service needs a Delegated mode, using the live info code because the stored flag and the info code disagree on 130 QA locations | US-8 |
| The Delegated type-ahead returns different keys, so "Use this group" needs a Delegated payload | US-8 |
| Ancillary doesn't embed the PAR address form, and its save process wouldn't read the location hand-off | US-9 (follow-on logged) |
| `prmSimilarRecordsPanel` can't be configured for a step without a block, and "group" is hard-coded in its wording | US-9 |
| The panel's error text promises a submit re-check that doesn't exist | US-2 |
| None of the three components logs a fail-open timeout | US-10 |
| `PRM_AncillaryCredSpecialist` doesn't grant the duplicate-check classes | US-9, US-10 |
| The group check has no pool limit, and its NPI lookup has no row limit (a synthetic 47,890-facility NPI is close to the 50,000-row limit) | US-1 |
| The CQ-26 county key fix and the `PRM_ExistingAccountService` no-match fix are already in QA (0 "no rows" errors since the fix; 21,330 before) | US-1 (production release + regression only) |
| The typeahead Apex and LWC are already deployed to QA, with 19 Jest tests passing | US-4 (gaps only) |

### Safety flag (not changed by this epic's authoring)

On 2026-11-11, QA showed `PRM/PractitionerParticipationFormPOC/English` **v1 active**. v1 still contains the three record-writing actions (CQ-21), so anyone testing that copy can create real records. US-10 recommends deactivating v1 now and removing the POC copies before production.

### Out of scope (follow-up epics)

- Submit-time re-check (`PRM_DuplicateSubmitGuard` exists but is not wired) and concurrency protection.
- Duplicate decision log object.
- Database unique key on a normalized group key, and clean-up of the existing 1,585 duplicate group clusters.
- Non-OmniScript creation paths (Add Location LWC, MuleSoft upserts, data loads).
- **Ancillary location check** (follow-on story to be written).
- Address equivalences (`SAINT/ST`, ordinals, routes) and "ZIP first" for very large groups (CQ-23).

### Overlap with existing requirements

| Document | Overlap | Handling |
|---|---|---|
| `Duplicate_Group_Prevention_User_Stories.md` | Same problem, pre-POC design | Superseded in part (banner added). Its US-3 decision log and US-5 submit re-check move to the follow-on enforcement epic |
| `../PAR_DeniedTerminated_RecordReuse_User_Stories.md` | Changes the same PAR Group step | Merge into one PAR version (sequencing rule 2). Terminated exact matches block with "contact PDM" until those stories land |
| `../PARFormRedesign/` | Redesigned Group/Address manager | If the redesign replaces these steps, host the panels inside it |
| `docs/implementation-plan/` async Practitioner Creation intake | Delegated host cutover | US-8: the cutover must carry the Delegated hand-off keys |

---
---


# USER STORY 1: Shared matching hardening (read-only Apex)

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

---
---

# USER STORY 2: Similar groups panel on the live PAR form

**Persona:** Credentialing Specialist
**Priority:** P0
**OmniScript:** `PRM/PractitionerParticipationForm/English` — active **v118** in QA → new version (expected **v119**) built in the OmniStudio designer
**Integration Procedures:** None changed. The group type-ahead IP `PRM_IPExtractGroupNameBasedOnTINNPI` (called by element `IPExtractGroupName`) and the submit chain `PRM_CreateParFormRecordsContainer` → `PRM_CreateParFormRecords` are untouched.
**LWC:** `prmSimilarRecordsPanel` (existing, small change) · `prmTextElementOverrideForGroupSelection` (existing, unchanged — receives the hand-off)
**Epic:** Stop duplicate groups and practice locations at entry (screen guard, all five forms)
**Depends on:** US-1 (shared matching hardening: 80% line in Custom Metadata, large-pool timing, existing-account no-match fix)
**Relevant Requirements:** `Duplicate_Group_Check_Solution_Design.md` §6, §7.1, §7.8, §12 (Gates 1–3) · `Duplicate_Group_Check_POC_Designer_Steps.md` Part B and Part C · `Demo_Script_Duplicate_Group_And_Location.md` §3 (G1–G7) · supersedes old-epic US-4 (`Duplicate_Group_Prevention_User_Stories.md`) for the screen behaviour

---

## Story

**As a** Credentialing Specialist,
**I want** the PAR Group step to show me existing groups that match the one I am entering, stop me when it is
the same group, warn me when it is a close match, and let me reuse the existing group in one click,
**So that** I stop creating second copies of groups that already exist, without being slowed down when the
group is genuinely new.

**Why it matters:** QA holds 1,585 duplicate groups (1,821 extra Accounts); 768 were created by a person on a
form while the original already existed, and 92% of those differ only by punctuation, "&"/"and" or a mix — the
current exact-name warning never fires for them. The business saw the panel catch these cases in the
2026-11-11 demo on a throwaway copy of the form. This story puts it on the real PAR form.

**What this story does not do (stated plainly, per the epic decision):** it is a screen-level guard only.
There is no re-check at submit, no decision log, and no database unique key. A duplicate can still be created
if the check fails open on a technical error, if the group is created through another channel, or if two
specialists enter the same new group at the same time.

---

## Scope

| Flow | OmniScript | Affected Step / Block | Data Source |
|---|---|---|---|
| PAR (Practitioner Participation) | `PRM/PractitionerParticipationForm/English` v118 → new version | Step `PractionerGroup` → Block `GroupInformation` (repeat, `repeatLimit` 4) | `PRM_DuplicateMatchService.findSimilar` / `viewDifferentAccounts` (read-only Apex, built in the POC) |

**In scope:** the new PAR version (panel placed, `DuplicateAccountError` retired), the LWC changes listed in
Technical Implementation, proof of POC Gates 1, 2 and 3 on the new version, PAR regression, activation and rollback.

**Out of scope:** matching rules and timing (US-1), the location panel and typeahead on the embedded address
form (US-3, US-4), other forms (US-6 to US-9), accessibility sign-off and removing the POC copies (US-10),
submit-time re-check and decision log (epic decision — not built). `PRM_DuplicateSubmitGuard` exists in the
org but stays unwired.

---

## Current State (from codebase and QA, verified 2026-11-11)

### PAR OmniScript — QA active v118 (`[sf-id]`, last modified 2026-10-08)

Block `GroupInformation` (repeat, limit 4) elements in order (from `OmniProcessElement`):

| Seq | Element | Type | Note |
|---|---|---|---|
| 0 / 1 | `GroupNPI` / `GroupTaxId` | Text | Required inputs the panel reads |
| 2 | `TextElemOverrideForGroupSelection` | Text Block → LWC override `prmTextElementOverrideForGroupSelection` | Opens the Group Selection modal when an existing group is chosen |
| 3 | `pnc` | Formula | |
| 4 | `NpiErrorBlock` | Text Block | |
| 5 | `CheckDelegatedGroup` | IP Action | **Inactive** in v118 |
| 6 | `DelegatedGroupMessage` | Validation | |
| 7 | `FetchDelegatedGroup` | Line Break | |
| 8 | `GroupTypeAhead` | Type Ahead Block (child `IPExtractGroupName`, input `IsPNC = %IsPNCGroup%`) | Panel goes directly after this |
| 9 | `DuplicateAccountError` | Validation | **To retire.** Shows when `accountDuplicate = true` AND `AccountSelected` blank AND `SelectedAccountName` not blank. Message: "An existing Vendor Account with the same Tax ID exists, please select from the drop-down." |
| 10–33 | `LineBreak12`, `AutoSelectedAddress`, `SoloPractitionerValidation` (12.5), `UseAutoSelectedFacility`, `MSG_PNCGroup`, formulas `SelectedAccountName`, `AccountSelected`, `isDenialGroup`, `Group`, …, `PrimaryGroupSpecialty`, … | various | Unchanged |

Step-level formula `PractionerGroup:IsPNCGroup` = `IF(%PractitionerParticipationQuestion5% == "Yes", true, false)`.
The step also embeds `PRM/PractitionerParticipationAddressForm/English` (seq 36) — handled by US-3/US-4.

### `prmSimilarRecordsPanel` (deployed to QA, placed only in the POC copy)

- **Pattern:** Text Block **LWC override** (`OmniscriptBaseMixin(OmniscriptTextBlock)`), not a Custom LWC element —
  a Custom LWC element does not receive live data-JSON updates in this org (Designer Steps, "Why a Custom LWC
  element showed nothing"). This supersedes design §7.1.1/§7.1.2 (Custom LWC element + `customAttributes`).
- **Defaults** match PAR: step `PractionerGroup`, block `GroupInformation`, `GroupTaxId`, `GroupNPI`,
  `GroupTypeAhead-Block:GroupTypeAhead`, `GroupTypeAhead-Block:ExistingGroupId`, PNC read from
  `PractionerGroup:IsPNCGroup`, `sourceflow` = `PRM/PractitionerParticipationForm/English`, 5 Probable cards.
- **Row resolution:** `parseRowNumber` uses a substring parse of `JSONPath` (safe past row 9).
- **Searches only when** Tax ID = 9 digits, NPI = 10 digits and normalized name ≥ 3 characters; 400 ms debounce,
  8 s timeout, stale responses dropped by sequence number.
- **States** written to the row node `SimilarGroups.status`: `usedExisting`, `incomplete`, `searching`, `clear`,
  `confirmedOpen`, `probableOpen`, `probableReviewed`, `error`.
- **Next gate (`@api checkValidity`)** passes only for `usedExisting`, `clear`, `probableReviewed`, `error`.
  So today **an unreviewed Probable blocks Next** (Jest: "blocks a Probable match until reviewed as not a
  duplicate"), and `incomplete` / `searching` block too.
- **"Not a duplicate"** = reason picklist (2 reasons + Other with mandatory comment), stored session-only in
  `SimilarGroups.review` with request/probable fingerprints; restored on resume only when both fingerprints match.
- **"Use this group"** writes the candidate's `selectionPayload` into the row's `GroupTypeAhead-Block` via
  `omniApplyCallResp` and sets `usedExisting`. Payload (built in `PRM_DuplicateMatchService.buildSelectionPayload`):
  `GroupTypeAhead`, `AccountName`, `ExistingGroupId`, `TINID`, `CaseManagerId`, `CaseManagerNumber`, `PNC`,
  `Pending`, `IsActive`, plus `ExistingGroupIsActive` / `ExistingGroupEffFrom` for non-PNC.
  **Note:** the service *mirrors* the type-ahead's TINID rule (`selectTinId`) rather than calling
  `PRM_OmniUtils.getAccountMap` as design D5 intended — which is exactly why Gate 3 must be proven by a diff.
- **Error message today:** "We couldn't check for similar groups. You can continue; the group will be checked
  again at submit." — the second half is **no longer true** under the screen-only scope and must change.
- **Candidates:** Vendor record type, not Administrative, not error records. **Delegated-only groups are not
  excluded** (design P-3 recommended excluding them).

### `prmTextElementOverrideForGroupSelection` (unchanged, receives the hand-off)

- In its `jsonData` setter, when the row has `GroupNPI` + `GroupTaxId` + `GroupTypeAhead-Block:ExistingGroupId`
  and any differs from its cache, it runs DataRaptor `PRMDRCheckIfGroupIsDelegated`; if delegated = "Yes" it stops
  (the `DelegatedGroupMessage` validation shows); otherwise `fetchGroupData` calls
  `PRM_PARProviderSearch.getParProviderSearchData` and then: one location → auto-selects and saves; several →
  opens the Group Selection modal; none for the NPI → `clickClose` (new-location path).
- It also calls `PRM_ExistingAccountService.extractExistingAccount` when `SelectedAccountName` changes and writes
  `accountTermed` / `accountDuplicate` to the row — `accountDuplicate` feeds only `DuplicateAccountError`.
- When Tax ID or NPI changes it clears the row's `GroupTypeAhead-Block`, which returns the panel to search.
- Row index uses the single-character parse `charAt(lastIndexOf(":") - 1)`; safe for PAR's 5 rows.

### Org dependency index (`sf_deps.py callers`)

- `PRM_DuplicateMatchService` ← `PRM_DuplicateMatchServiceTest`, `PRM_DuplicateSubmitGuard`, `prmSimilarRecordsPanel`.
- `PRM_ExistingAccountService` ← `PRM_ExistingAccountServiceTest`, `prmGroupSelectionAncillaryProvider`, `prmTextElementOverrideForGroupSelection`.
- `prmSimilarRecordsPanel` ← none (OmniScript LWC overrides are not tracked by the index — expected).

### QA safety note (flag only — do not change QA)

On 2026-11-11 `PRM/PractitionerParticipationFormPOC/English` **v1 is active** (modified 14:06 UTC) and v2 is
inactive. v1 still has the three record-writing actions (`CreateParFormRecords`, `ExistingPrimaryAddressLogic`,
`RA_CreateCaseManagerAssociationsFinal`) — CQ-21. The demo ran on v2. Anyone testing the POC copy in QA today
can create real records.

---

## Acceptance Criteria

> Behavioural ACs use Pattern A in business language. Example data comes from the demo (verified in QA
> 2026-11-10); re-verify before QA because QA data drifts (the Nov-5 terminated example was reactivated a day later).

**AC-1 — Similar groups appear under the group name as the specialist types**

**Given** a Credentialing Specialist is on the PAR Group step, has entered a 9-digit group Tax ID and a 10-digit
group NPI, and is typing a group name without picking from the Group Name drop-down,
**When** they pause typing for about half a second,
**Then** a "Similar groups" section appears directly below Group Name for that group row only,
**And** each match card shows the group name, a Confirmed or Probable label, why it matched (for example "Same Tax ID", "Same legal name after normalization", "Name is 84% similar", "Same NPI" or "NPI differs"), the vendor number, Tax ID, participation status, effective-from date, and who created it and when.

**AC-2 — An exact match after tidying blocks Next (demo G1)**

**Given** a Credentialing Specialist enters Tax ID [tax-id-C], NPI [npi] and the name "union general surgery." in a new group row,
**When** the panel finishes checking,
**Then** "Union General Surgery" is shown as a Confirmed match with a "Use this group" button,
**And** pressing Next keeps them on the Group step with the message "This group already exists. Select "Use this group" to continue with the existing group.",
**And** no option to override or create the group anyway is offered.

**AC-3 — An existing duplicate is shown as more than one Confirmed card (demo G2)**

**Given** a Credentialing Specialist enters Tax ID [tax-id-G], NPI [npi] and the name "Biometrics, Inc.",
**When** the panel finishes checking,
**Then** both existing groups "Biometrics, Inc" and "Biometrics, Inc." are shown as Confirmed,
**And** Next stays blocked until one of them is used.

**AC-4 — A close match must be reviewed before Next (demo G3, G5)**

**Given** a Credentialing Specialist enters Tax ID [tax-id-H], NPI [npi] and the name "East Bay Pediatric Adolescent Medicine Associates",
**When** the panel finishes checking,
**Then** the close matches are shown as Probable with their similarity percentage and a warning banner,
**And** Next stays blocked for that row until the specialist either uses one of the shown groups or marks the group as not a duplicate (AC-5).

**AC-5 — "Not a duplicate" releases the row for this form only**

**Given** a Probable match is shown in a group row,
**When** the Credentialing Specialist chooses "Not a duplicate", picks a reason (and enters a comment when the reason is Other) and confirms,
**Then** the row shows "Reviewed — not a duplicate" with the reason,
**And** the reason is kept with this form only — it is not saved anywhere else and is not visible on any other form or request.

**AC-6 — Choosing Other without a comment is rejected**

**Given** a Credentialing Specialist has opened "Not a duplicate" and chosen the reason Other,
**When** they confirm without entering a comment,
**Then** the review is not accepted and the message "Select a reason. A comment is required when the reason is Other." is shown.

**AC-7 — "Use this group" behaves exactly like a manual pick from the drop-down (Gate 3)**

**Given** the Similar groups section shows a reusable Confirmed or Probable group,
**When** the Credentialing Specialist presses "Use this group",
**Then** Group Name shows the existing group's name and the row is treated as an existing-group selection,
**And** the same follow-up happens as when that group is picked from the Group Name drop-down: the Group Selection window opens when the group has several practice locations for the NPI, the single location is selected automatically when it has one, and the new-location path is taken when it has none,
**And** the information the form holds for that row is identical to a manual drop-down pick of the same group, so the records later created at submit are the same.

**AC-8 — Reusing a delegated group gives the same delegated message as a manual pick**

**Given** a match shown in the panel belongs to a delegated group,
**When** the Credentialing Specialist presses "Use this group",
**Then** the form shows the same delegated-group message, and stops in the same way, as when that group is picked from the drop-down.

**AC-9 — A terminated exact match blocks with no Use button (demo G6)**

**Given** a Credentialing Specialist enters Tax ID [tax-id-B], NPI [npi] and the name "PCN Medical Group LLC",
**When** the panel finishes checking,
**Then** the group is shown as Confirmed, marked Terminated, with no "Use this group" button and a reason that it is not available for new requests,
**And** Next stays blocked for that row.

**AC-10 — Nothing similar: no noise, but the Tax ID's groups can be browsed (demo G4, G7)**

**Given** a Credentialing Specialist enters Tax ID [tax-id-E], NPI [npi] and the name "Northstar Family Medicine LLC",
**When** the panel finishes checking,
**Then** the section says no similar groups were found and Next is not blocked,
**And** a "View all 28 groups with this Tax ID and NPI" link opens a list of 25 groups, and "Load more" adds the remaining 3.

**AC-11 — Each group row is checked and gated on its own (Gates 1 and 2)**

**Given** a Credentialing Specialist has three group rows where row 1 is a Confirmed duplicate, row 2 is clear and row 3 has a Probable match,
**When** they press Next,
**Then** they stay on the Group step with the blocking message shown on row 1 only,
**And** rows 2 and 3 show their own results unaffected,
**And** once row 1 uses the existing group, Next proceeds even though row 3 still shows its warning.

**AC-12 — A group already picked from the drop-down is left alone**

**Given** the Credentialing Specialist picked an existing group from the Group Name drop-down,
**When** the row refreshes,
**Then** the Similar groups section does not search and does not block Next.

**AC-13 — Changing the Tax ID, NPI or name checks the row again**

**Given** a row shows results, a "Not a duplicate" review, or a group used from the panel,
**When** the Credentialing Specialist changes that row's Tax ID, NPI or group name (or uses Change Group),
**Then** the earlier result and review are discarded and the row is checked again.

**AC-14 — Save for later and resume keep each row's state**

**Given** the Credentialing Specialist has a row with a "Not a duplicate" review and another row that used an existing group,
**When** they Save for later and later resume the form,
**Then** each row is checked again and shows the same result,
**And** the review is restored without asking again if the matches are unchanged, and is asked for again if the matches have changed.

**AC-15 — Previous and Save for later are never blocked**

**Given** a row has an unresolved Confirmed match,
**When** the Credentialing Specialist presses Previous or Save for later,
**Then** the action completes normally.

**AC-16 — The check fails open on a technical problem**

**Given** the similar-groups check cannot complete within 8 seconds or returns an error,
**When** the row's result is shown,
**Then** the section says "We couldn't check for similar groups. You can continue, but a duplicate may still be created." with a Retry option,
**And** Next is not blocked by the panel.

**AC-17 — The old exact-match warning no longer appears**

**Given** the new PAR version is active,
**When** a Credentialing Specialist types a name that exactly matches an existing group under the same Tax ID,
**Then** the message "An existing Vendor Account with the same Tax ID exists, please select from the drop-down." never appears,
**And** the Similar groups section handles the case instead (AC-2).

**AC-18 — PAR still works exactly as before for everything the panel does not touch**

**Given** the new PAR version is active,
**When** a Credentialing Specialist completes and submits PAR with an existing group picked from the drop-down, a genuinely new group, a PNC group, a delegated group and a solo-practitioner case,
**Then** the Group Selection window, Change Group, the delegated, PNC and solo-practitioner messages, Save for later and the records created at submit behave exactly as on the previous version.

---

## Technical Implementation (high-level)

No records are created or updated by this story (screen guard, zero DML; the panel's Apex is read-only), so
Pattern E field specifications are not needed.

| Component | Type | Change | AC ref |
|---|---|---|---|
| `PRM/PractitionerParticipationForm/English` | New OmniScript version from **v118** via the OmniStudio designer (**Create Version → Activate**) — never by writing `OmniProcessCompilation` | Step `PractionerGroup` → Block `GroupInformation`: add a **Text Block** named exactly `SimilarGroups` directly below Type Ahead Block `GroupTypeAhead` (seq 8), at block level (not inside the type-ahead block); Text empty; **LWC Component Override** = `prmSimilarRecordsPanel`; no custom attributes (defaults match PAR). Set Validation `DuplicateAccountError` (seq 9) inactive (delete if the designer shows no Active flag; v118 keeps it for rollback). Leave `TextElemOverrideForGroupSelection`, `DelegatedGroupMessage`, `MSG_PNCGroup`, `AccountSelected`, `SelectedAccountName`, `SoloPractitionerValidation` unchanged. Do **not** add Designer Steps Part B step 4 (`DuplicateGroupsBlockedScreen`) — that belongs to the out-of-scope submit guard. | AC-1, AC-11, AC-17 |
| `prmSimilarRecordsPanel` | Modified LWC | (1) Keep the built Next gate: an unreviewed Probable blocks Next until "Use this group" or "Not a duplicate" (decision 2026-11-11). (2) Replace the error copy "…will be checked again at submit" with "…You can continue, but a duplicate may still be created." (aligned with `prmSimilarLocationsPanel`). (3) Remove the header comment claiming `PRM_DuplicateSubmitGuard` is authoritative. No change to row resolution, hand-off or View all. | AC-4, AC-5, AC-11, AC-16 |
| `prmSimilarRecordsPanel/__tests__` | Jest | Keep "blocks a Probable match until reviewed"; assert the new error copy; keep the resume-fingerprint and row-12 parse tests. | AC-4, AC-14, AC-16 |
| Gate 1 — per-row state | QA proof on the new version (Preview, before activation) | Three rows; `GroupInformation[0].SimilarGroups.status` and `[2]…status` differ and survive Save for later → resume. Record whether `GroupTypeAhead` updates per keystroke or on blur. | AC-11, AC-14 |
| Gate 2 — per-row Next gate | QA proof | Row 1 Confirmed, row 2 clear → Next blocked; resolving row 1 releases it. Confirms the engine calls `checkValidity()` on every repeated Text Block override instance. | AC-2, AC-11 |
| Gate 3 — hand-off parity | QA proof (the main risk) | In row A press "Use this group"; in row B pick the same group from the type-ahead. Diff both rows' JSON after the override settles: `GroupTypeAhead-Block` (all keys incl. `TINID`, `CaseManagerId`, `PNC`, `Pending`, `ExistingGroupIsActive`, `ExistingGroupEffFrom`), plus row-level `SelectedAccountName`, `AccountSelected`, `ExistingGroupId`, `ExistingGroupSelected`, `PrimaryFacilityDetails`, `AdditionalFacilityDetails`, `MailingAddressForGroup`, `BillingAddress`, `pnc`, `DelegateGroup`, `accountTermed`. Repeat for: PNC (question 5 = Yes; no `ExistingGroupIsActive`/`ExistingGroupEffFrom`), a group with 1 / many / 0 locations for the NPI, a delegated group, a Probable card and a View-all card. Then, on the activated version in QA, submit both paths with the same group and compare created records field by field. Fallback if it fails: Gate 3 row in design §12. | AC-7, AC-8 |
| `PRM_DuplicateMatchService` | Existing Apex (no change in this story) | `findSimilar` / `viewDifferentAccounts`, user mode, read-only. Probable line comes from Custom Metadata after US-1. | AC-1–AC-4, AC-9, AC-10 |
| `prmTextElementOverrideForGroupSelection` | Existing LWC (no change) | Receives the hand-off; regression only. Its `accountDuplicate` write becomes unused on PAR once `DuplicateAccountError` is retired — leave it (`accountTermed` is still read). | AC-7, AC-18 |
| Activation and rollback | Release step | Retrieve v118 fresh from QA before editing (repo holds PAR up to v117). Coordinate with any other PAR version in flight (Denied/Terminated reuse, solo-practitioner restriction) so the new version is cut from the latest active. Rollback = reactivate v118. | AC-18 |

**Remaining risks to watch in Gate 3:** (a) the panel and the override both write the row with
`omniApplyCallResp`; the override builds its write from a snapshot of `PractionerGroup` taken in its setter, so
confirm it does not erase the panel's `SimilarGroups` node; (b) the service mirrors the type-ahead's TINID rule
instead of calling `PRM_OmniUtils` — any difference shows up as a `TINID` mismatch and would make the Data Mapper
treat the Tax ID as new; (c) the extra `SimilarGroups` node now travels to `PRM_CreateParFormRecords` in
`%PractionerGroup%` — confirm it is ignored (AC-18).

---

## Definition of done

- [ ] New PAR version (from v118) built in the designer, `SimilarGroups` placed after `GroupTypeAhead`, `DuplicateAccountError` inactive; activated in QA; v118 kept for rollback.
- [ ] Gates 1, 2 and 3 recorded with screenshots and the JSON diff (Gate 3 incl. PNC, 1/many/0 locations, delegated, Probable and View-all cards).
- [ ] Field-by-field comparison of records created by a "Use this group" submit vs a type-ahead-pick submit of the same group shows no difference.
- [ ] Demo cases G1–G7 re-run on the live PAR version give the results in AC-2 to AC-10 (re-verify the example data first).
- [ ] An unreviewed Probable blocks Next until "Use this group" or "Not a duplicate"; "Not a duplicate" is stored only in the form's data and survives Save for later/resume per AC-14.
- [ ] Fail-open shows the new message and does not block Next (simulate with an 8 s timeout or a forced Apex error).
- [ ] Jest suite for `prmSimilarRecordsPanel` passes; ESLint and Prettier clean.
- [ ] PAR regression (AC-18) passes; no new errors in `PRM_ExceptionLog__c` from `PRM_DuplicateMatchService.findSimilar` during the run.

---

## Clarification Questions (Before Implementation)

| # | Question | Recommendation | Default | Owner | Blocking? |
|---|---|---|---|---|---|
| 1 | **Decided 2026-11-11:** a Probable group match needs a review before Next (as built). It is the only friction against near-duplicates because there is no submit re-check. Note this differs from locations, where Probable is advisory, and from the demo line "a close match doesn't stop the form". | Keep as built | Review required | Product Owner | Closed |
| 2 | "Not a duplicate" records nothing outside the form. Is that enough for the reviewer? | Keep session-only; an audit object is out of this epic | Keep | Product Owner | No |
| 3 | Delegated-only groups are shown as candidates; design P-3 recommended excluding them. If shown, "Use this group" leads to the delegated message (AC-8). | Keep showing them on PAR — the specialist learns the group exists and gets the existing delegated message | Show | Product Owner | No |
| 4 | Terminated exact match (demo G6): is "no Use button, Next blocked, contact PDM to reactivate" the final route until the Denied/Terminated reuse stories land? (design P-2) | Yes | Block | Product Owner + PDM | No |
| 5 | The panel also holds Next while the Tax ID, NPI or name is incomplete and for up to 8 s while searching. Acceptable? (The fields are already required.) | Yes | Keep | Product Owner | No |
| 6 | If Gate 3 shows a JSON difference (most likely `TINID`), fix in `PRM_DuplicateMatchService` by calling the type-ahead's own method, or accept? | Fix in Apex before activation (+1–2 days, folded into US-1 if still open) | Fix | Tech lead | Yes, if Gate 3 fails |
| 7 | Is any other PAR version being prepared from v118 (Denied/Terminated reuse, other fixes)? | Sequence the releases; cut this version from whatever is active at build time | Sequence | Release manager | Yes |

---

## Impact Analysis

| Component | Type | Impact Level | Description |
|---|---|---|---|
| `PRM/PractitionerParticipationForm/English` | OmniScript | HIGH | New version; new element on the Group step; one validation retired |
| `prmSimilarRecordsPanel` | LWC | MEDIUM | Error copy and comment change only; Next gate unchanged |
| `prmTextElementOverrideForGroupSelection` | LWC | MEDIUM | Unchanged code; now also triggered by the panel's hand-off; regression risk on row writes |
| `PRM_ExistingAccountService` | Apex | LOW | Still called by the override; its duplicate flag is no longer shown on PAR (fix ships in US-1) |
| `PRM_CreateParFormRecordsContainer` / `PRM_CreateParFormRecords` | IP | LOW | Unchanged; receive one extra JSON node per row |
| `PRM_IPExtractGroupNameBasedOnTINNPI` | IP | LOW | Unchanged; Gate 3 compares against its output |
| US-6 Add Additional Groups | Story | MEDIUM | Reuses this placement and the Gate 3 result |

---

## Estimated Effort

| Component | Change Type | Size | Points | Notes |
|---|---|---|---|---|
| PAR new version (place panel, retire validation) | OmniScript element | M | 2 | Designer work; retrieve v118 first |
| `prmSimilarRecordsPanel` error copy + comment | LWC | S | 1 | Copy change only; POC already built the panel and its Next gate |
| Jest updates | LWC test | S | 1 | Add copy assertions |
| Gates 1 and 2 on the live repeat block | QA proof | M | 2 | Includes Save for later/resume |
| Gate 3 parity (JSON diff + created-record diff, all variants) | QA proof | L | 3 | Highest risk; may trigger CQ-6 fix |
| PAR regression (AC-18) | QA | L | 3 | Existing, new, PNC, delegated, solo, termed |
| Activation, rollback runbook, version coordination | Release | S | 1 | |

**Total Estimated Effort:** 13 points — XXL (AI-estimated — validate with team)

**Remaining dev days:** about **4.0 developer-days** (LWC + Jest 0.5, OmniScript version 0.5, Gates 1–3 incl. diffs 1.5,
regression 1.0, activation 0.5). The POC already built and deployed the panel, its Apex and tests, so none of that
is re-counted. Add **+1.5 days** if Gate 3 finds a payload mismatch (CQ-6).

---
---

# USER STORY 3: Similar locations panel on the PAR address form

**Persona:** Credentialing Specialist
**Priority:** P1
**OmniScript:** `PRM/PractitionerParticipationAddressForm/English` — new version created in the OmniStudio designer from active **v61** (embedded by `PRM/PractitionerParticipationForm/English` v118 and by `PRM/AddAdditionalGroups/English` v7)
**Integration Procedures:** N/A — no IP is added or changed. Existing `PRM_DuplicateAddCheck` v4 (old Boolean check) is left in place and must coexist (Gate 7).
**LWC:** `prmSimilarLocationsPanel` (built in POC), shared helper `prmLocationRowUtils` (built in POC)
**Apex (read-only, consumed):** `PRM_LocationDuplicateMatchService` (`findSimilarLocations`, `viewAllLocations`, `buildLocationSelection`), `PRM_LocationCandidateSelector`, `PRM_AddressMatchNormalizer`, `PRM_DuplicateMatchNormalizer`
**Relevant Requirements:** Epic "Stop duplicate groups and practice locations at entry (screen guard, all five forms)"; `Practice_Location_Duplicate_Check_Solution_Design.md` BR-1…BR-17, §8, §11.2, §11.8–§11.13, §11.15, §14.1 R1–R28, §15 Gates 1, 2, 4, 5, 6, 7; `_stories/BRIEF.md` decisions of 2026-11-11. **Depends on US-1** (80% line in Custom Metadata, CQ-3 rule, ≥ 85% coverage, CQ-26 county fix).

---

## Story

**As a** Credentialing Specialist entering practice locations on a PAR request,
**I want** each primary and additional location row on the address screen to show me existing locations of the same NPI at the same (or a very similar) address while I type, and to stop me from moving on when I am re-entering a location my selected group already has,
**So that** I reuse the existing practice location instead of creating a duplicate one, without having to go back to the Group step.

**Why it matters:** Today's only guard is an exact-text Boolean check that runs after the address screen and compares phone too, so `1945 Corlies Avenue` against a stored `1945 Corlies Ave` passes and a duplicate Practice Location is created at submit. QA holds 4,266 same-NPI, same-address clusters inside a single group (9,057 rows) that were created this way or are legitimate siblings; this story stops the preventable ones at the moment of entry.

**Limitation (stated plainly):** this is a screen-level guard only. A fail-open error, another channel (Account Creation, PDM, data loads), the unchanged submit path, or two specialists entering the same location at once can still create a duplicate. There is no submit-time re-check, no decision log, no database unique key and no clean-up of existing duplicates in this epic.

---

## Scope

| Flow | OmniScript | Affected Step | Data Source |
|------|------------|--------------|-------------|
| PAR (Practitioner Participation) | `PRM/PractitionerParticipationAddressForm/English` new version from v61 | `PractitionerAddress` → `GroupAddressBlock` → `PrimaryOfficeAddressBlock` (primary row) | `prmSimilarLocationsPanel` → `PRM_LocationDuplicateMatchService.findSimilarLocations` / `viewAllLocations` / `buildLocationSelection` |
| PAR | same | `PractitionerAddress` → `GroupAddressBlock` → `AdditionalAddressesBlock` → `AdditionalAddress` (additional rows, repeat limit 9) | same |
| PAR | same | `AddressValidation` → `Messaging1` (old message) | `DuplicateAddressCheck` (IP `PRM_DuplicateAddCheck` v4) — unchanged, coexistence only |
| Add Additional Groups (side effect) | `PRM/AddAdditionalGroups/English` v7 embeds the same address form | same rows | Inherits the panel the moment the new address-form version is activated (see Impact Analysis; verified by US-6) |

**In scope:** the per-row panel on the primary row and every additional row in every group; Confirmed blocks Next for that row only when the match is reusable; Probable is advisory (including the CQ-3 different-practice-name case); Use this location hand-off including the primary-row mirror into the Group step; View all; Compare; error fail-open; Gate 1, 2, 4, 5, 6, 7 evidence; coexistence with the old Boolean check.

**Out of scope:** Address Line 1 typeahead (US-4); re-check after Precisely standardization / Gate 3 (US-5); other hosts (US-6…US-9); "Not a duplicate" on locations (not offered — Confirmed has no override, Probable needs no dismissal); submit-time enforcement; any record creation.

---

## Current State (from codebase)

Verified 2026-11-11 against QA (`[org-alias]`) and `force-app/main/default/`.

### OmniScript versions

| Asset | Active version | Id | Note |
| --- | --- | --- | --- |
| `PRM/PractitionerParticipationAddressForm/English` | **v61** | `[sf-id]` | 137 elements; last modified **2026-11-10 10:16 UTC by Anil Kumar Thipireddy** (another developer). **v62** (`[sf-id]`, Mintu Mathew, 2026-09-18) is inactive and unrelated — do **not** build from it. The designer's "Create Version" from v61 is expected to produce **v63**. |
| `PRM/PractitionerParticipationForm/English` (host) | v118 | `[sf-id]` | Embeds the address form by SubType (element `PractitionerParticipationAddressForm`), so it resolves to whichever version is active. |
| `PRM/AddAdditionalGroups/English` | v7 | `[sf-id]` | Also embeds `PractitionerParticipationAddressForm` (element of the same name). |
| `PRM/PractitionerParticipationAddressFormLocPOC/English` | v1 (active) | `[sf-id]` | POC copy (built by API). Holds `SimilarPrimaryLocations` / `SimilarAdditionalLocations` Text Blocks at seq 13.5 with override `prmSimilarLocationsPanel`. Reference only — production must be rebuilt through the designer (§11.15). |
| `PRM/PractitionerParticipationFormPOC/English` | **v1 active**, v2 inactive | `[sf-id]` / `[sf-id]` | **Safety flag (CQ-21):** v1 still contains the three record-writing actions and embeds the *production* address-form SubType, so it will pick up this story's new version on activation. Flag only — not changed by this story (US-10 resolves). |

### Address form v61 — row elements the panel sits between

- **Primary row** (`PrimaryOfficeAddressBlock`): `PrimaryOfficeAddressNPI` (0) … `PrimaryOfficeAddressLine1` (7), `…Line2` (8), `…City` (9), `…State` (10, Select), `PrimaryOfficeAddressCountry` (11, the county Select — note the "Country" spelling), `PrimaryOfficeZip` (12), `PrimaryOfficeZipFour` (13), `PrimaryOfficePhone` (14) …
- **Additional row** (`AdditionalAddress`): `AdditionalGroup` (0), `AdditionalAddressNPI` (1) … `AdditionalAddressLine1` (7) … `AdditionalAddressCounty` (11), `AdditionalAddressZip` (12), `AdditionalAddressZipPlusFour` (13), `AdditionalAddressPhone` (14) …
- **No practice-name input exists on either row** in v61 (no element named `*PracticeName*` in the rows or in host v118; only `MailingGroupPracticeName` in `MailingAddressBlock`). Practice-name keys (`PrimaryPracticeName`, `AdditionalAddressPracticeName`) exist only as JSON written by the Group-step picker for an existing selection. This matters for CQ-3 (see CQ-1 below).
- **Old Boolean check:** `DuplicateAddressCheck` (Integration Procedure Action, seq 3, `PRM_DuplicateAddCheck`, shown when `RunAddCheck = true`) runs after the address step; `Messaging1` (Validation, first element of `AddressValidation`) blocks **Confirm for the whole submission** with "A Practice Location with the same Address, Phone & NPI exists for the Vendor Account, please navigate to Group screen to select the existing Practice Location."

### `prmSimilarLocationsPanel` (LWC, deployed to QA 2026-11-10 23:27 UTC)

- Text Block override extending `OmniscriptBaseMixin`; `runtimeNamespace omnistudio`, API 59.0.
- Row resolution, inputs, other-row list, request building, selection/restore patches live in `prmLocationRowUtils` (per-level regex path parsing, object-or-array safe).
- Debounce 400 ms, timeout 8 s, states `idle / incomplete / poBox / searching / clear / probable / confirmedBlock / confirmedAdvisory / error`; `@api checkValidity()` returns false only in the blocking states (eligible Confirmed, or Searching ≤ 8 s).
- Writes JSON only on Use this location (target row, plus `GroupInformation|g` for a primary row); no panel state in JSON.
- Jest: `prmSimilarLocationsPanel.test.js` passes (with the typeahead suite, 19 tests passing on 2026-11-11).
- `buildLocationRequest` sends NPI, group NPI, selected group Id, address parts and other rows — it sends **no practice name** today.

### `PRM_LocationDuplicateMatchService` (Apex, `with sharing`, deployed 2026-11-11 01:07 UTC, deployed body = source, 1,042 lines)

- `findSimilarLocations`: NPI → address-narrowed slice (`LIMIT 1001`) → current-address resolution (§11.5, multi-select `Primary;Mailing` handled) → classification (house/state/ZIP5 gates; Confirmed = street + city + unit equal; Probable = street score ≥ `PRM_DuplicateMatchNormalizer.NAME_SIMILARITY_THRESHOLD` (80, a **constant** — US-1 moves it to Custom Metadata) or same street with unit/city difference) → `blocksNext` only if a Confirmed candidate is reusable.
- **CQ-3 is not implemented yet:** classification ignores practice name; a same-group/NPI/address match with a different practice name is still Confirmed and blocks. US-1 owns the service change.
- Not-reusable reasons (`reuseReason`): "Already on this request", "Belongs to another group: <name>", "Facility NPI does not match the group NPI", "Delegated location — not available for this request", "Facility classification — select it from the Group step", "Denied location — reapply from the Group step", "More than one current address on record…", "Current address could not be determined", "No current address", "A new group has no location to reuse".
- `buildLocationSelection`: re-reads and re-checks eligibility, returns `addressRowValues`, `groupBlockValues` (`ExistingGroupSelected = true`, `IsDeniedPrimaryLocation = false`) and `groupInformationValues` (`ExistingGroupSelected`, `newPracLoc = false`, `IsPrimaryPracticeSelected`, `IsDeniedPrimaryLocation`, `PrimaryFacilityDetails`). County on the primary row is written to `PrimaryOfficeAddressCountry` (CQ-26 fixed in source and in the deployed body).
- `FacilityDetails` is built by the service itself and **omits** `UpdatedAddressType`, `AddressType` and `PNC` that `PRM_PARProviderSearch.transformAddresses` produces; capabilities, taxonomies, `ShowInDirectory`, assistive aid, `MailingAddressForGroup` and `BillingAddress` are not produced — Gate 4 decides.
- Org dependency index (`sf_deps.py callers PRM_LocationDuplicateMatchService`): `PRM_LocationDuplicateMatchServiceTest`, `prmLocationAddressTypeahead`, `prmSimilarLocationsPanel`. The OmniScript → LWC override link is not in the index (expected; verified with `OmniProcessElement` instead).
- Apex access: `PRM_CredentialingUser` (also inside `PRM_BusinessAdminPSG`).

### Gate evidence

No Gate 0–8 evidence has been recorded. Gate 4 (hand-off parity) is a known gap.

---

## Acceptance Criteria

> Pattern A throughout. "Row" = one practice location entry (the primary location or one additional location) inside one group on the PAR address screen. "Existing group" = a group the specialist chose on the Group step. Messages in quotes are the on-screen text.

**AC-1 — The panel waits for enough information**

**Given** a Credentialing Specialist is entering a new practice location on a PAR request
**When** the row's NPI is not 10 digits, the street address has no street number, the state is not chosen, or the ZIP code is not 5 digits
**Then** the row's "Similar locations" area shows the hint "Enter the NPI, street number and street, state and ZIP to check for existing locations."
**And** no search is run and Next is not held back by the panel

**AC-2 — PO Box addresses are not checked**

**Given** a Credentialing Specialist enters a PO Box or rural-route street address on a new row
**When** the row is evaluated
**Then** the panel shows "PO Box addresses are not checked for duplicates."
**And** Next is not held back by the panel

**AC-3 — Confirmed duplicate of the selected group blocks Next for that row only**

**Given** a Credentialing Specialist chose an existing group and is typing a new location in group 2, additional location 3
**And** that group already has a current location with the same NPI, the same practice name, and the same street number, street, suite, city, state and ZIP after spelling differences such as "Avenue" and "Ave" are ignored
**When** the check completes
**Then** that location is shown as "Confirmed — 100%" with its location number, practice name, group and address
**And** the message reads "This location already exists for this NPI and group. Use the existing location or change the address."
**And** pressing Next on the address screen is refused with that message shown on group 2, additional location 3 only
**And** every other row, in every group, can still be completed normally

**AC-4 — The Confirmed block is released by changing the address or NPI**

**Given** a row is blocked by a Confirmed match
**When** the Credentialing Specialist changes the NPI, street number, street, suite, city, state or ZIP so that the location no longer matches, and pauses typing
**Then** the old result is cleared and a new check runs
**And** a reply that belongs to the earlier address is ignored
**And** Next is no longer blocked by that row

**AC-5 — Changing only phone or fax does not recheck**

**Given** the panel has shown a result for a row
**When** the Credentialing Specialist changes only the phone, phone extension or fax
**Then** no new check runs and the result stays as it was

**AC-6 — Probable match at the tunable similarity line is advisory**

**Given** an existing location has the same NPI, street number, state and ZIP, and a street that is at least as similar as the agreed similarity line (80% today), or the same street with a missing or different suite, or a different city name in the same ZIP
**When** the check completes
**Then** it is shown as "Probable" with its percentage (never 100%) and the reason, for example "Street is similar (88%)" or "Suite missing on the entered address"
**And** Next is not blocked
**And** the Credentialing Specialist is not asked to dismiss it

**AC-7 — Same group, NPI and address but a different practice name is Probable, not Confirmed (CQ-3)**

**Given** a Credentialing Specialist chose an existing group and is entering a new location
**And** that group already has a current location with the same NPI and the same address but a different practice name (for example one of the six AtlantiCare locations at 106 Court House South Dennis Rd Ste 200)
**When** the check completes
**Then** that location is shown as "Probable" with the reason "Same address, different practice name (<existing name>)"
**And** Next is not blocked by it
**And** Use this location is still offered for it

**AC-8 — Confirmed locations that cannot be reused never block**

**Given** every Confirmed location for a row belongs to another group, is delegated, is a facility-type location, is denied, has more than one current address on record, has an NPI different from the group NPI, or is already on this request
**When** the check completes
**Then** each is shown as Confirmed with its reason and without a Use this location action
**And** the message reads "A matching location exists but can't be used for this group. Review it before continuing."
**And** Next is not blocked

**AC-9 — A brand-new group is never blocked**

**Given** a Credentialing Specialist is entering a brand-new group (no existing group chosen on the Group step)
**When** a row matches an existing location of the same NPI and address
**Then** the match is shown with the reason "A new group has no location to reuse"
**And** Next is not blocked

**AC-10 — Every Confirmed match is shown; Probable is limited to five**

**Given** a row has several matches
**When** the panel shows results
**Then** every Confirmed location is shown, Confirmed first, then up to five Probable locations, each ordered from highest to lowest percentage and in the same order on every repeat search
**And** "and N more similar" appears when there are more than five Probable locations
**And** a "View all" link shows how many other locations exist under this NPI

**AC-11 — View all lists every other location under the NPI**

**Given** a row shows a "View all" link
**When** the Credentialing Specialist opens View all and selects "Load more" until the end
**Then** the window lists the other current locations for this NPI 25 at a time, with a percentage where the street number, state and ZIP match, highest first
**And** no location is repeated or skipped across pages
**And** the count reads "2,000+" when there are more than 2,000
**And** reusable locations offer Use this location
**And** closing the window returns keyboard focus to the View all link

**AC-12 — Compare shows the existing location's current address**

**Given** a result is shown
**When** the Credentialing Specialist expands Compare
**Then** the entered address and the existing location's current address appear side by side, field by field, with each difference marked in words (not only by colour)
**And** the NPI, location number, practice name, group, status and effective dates are shown
**And** an address that only survives in the location's old record key is never shown or matched

**AC-13 — Use this location on an additional row**

**Given** a reusable location is shown for group 2, additional location 3 (in the panel or in View all)
**When** the Credentialing Specialist selects Use this location
**Then** the row becomes that existing location exactly as if it had been chosen in the Group-step location picker: address, phone and practice name filled in and read-only
**And** the Next block on that row is released and the panel goes quiet
**And** every other row, every other group, and the addresses already prepared for later steps are unchanged
**And** no Salesforce record is created or changed

**AC-14 — Use this location on a primary row is remembered by the Group step**

**Given** a Credentialing Specialist chose an existing group, closed the Group-step location picker without picking, and the primary row of that group matches a reusable Confirmed location
**When** they select Use this location, then go Previous to the Group step and Next back to the address screen
**Then** the Group step shows that location as the group's selected primary location
**And** the address screen rebuilds the same read-only primary row, not an editable one
**And** the request carries the same information as if the location had been picked in the Group-step picker

**AC-15 — The hand-off refuses a location that changed meanwhile**

**Given** a reusable location is shown
**And** it has since been ended, moved, or otherwise made unusable
**When** the Credentialing Specialist selects Use this location
**Then** the row is not changed
**And** the message reads "This location can no longer be used. The results were refreshed."
**And** the check runs again

**AC-16 — Rows that already hold an existing location stay quiet**

**Given** a row already holds an existing location (picked in the Group step or by Use this location), or is a denied location being re-entered from the Group step
**When** the address screen is shown
**Then** that row's panel does not search, show results or block

**AC-17 — Same new address in two rows is a notice only**

**Given** two new rows in the same request have the same NPI and address
**When** the second row is checked
**Then** it shows "The same location is also entered in <group and row>"
**And** Next is not blocked by that notice

**AC-18 — Back, Save for Later and resume re-check current data**

**Given** a row was blocked by a Confirmed match
**When** the Credentialing Specialist goes back and returns to the address screen, or saves for later and resumes
**Then** the row is checked again against current data
**And** the block is re-established only if the match still applies

**AC-19 — The check is held for at most 8 seconds, then fails open**

**Given** a Credentialing Specialist presses Next while a row's check is still running
**When** the check has not answered within 8 seconds, or it fails
**Then** the entered values are kept
**And** the message reads "We couldn't check for existing locations. You can continue, but a duplicate may still be created." with a Retry action
**And** Next is allowed
**And** Retry runs the check again

**AC-20 — The old duplicate message and the panel never contradict each other**

**Given** the existing address-duplicate message on the address confirmation screen is still in place
**When** the Credentialing Specialist works through the replay cases R1, R16, R17 and R22
**Then** the old message either agrees with the panel or stays silent
**And** any case where the panel lets the specialist continue but the old message stops Confirm is listed with its explanation (row NPI different from group NPI, a phone difference, or a location the panel cannot reuse) and accepted by the Product Owner

**AC-21 — Keyboard and screen-reader users get the same information**

**Given** a Credentialing Specialist using only a keyboard or a screen reader
**When** results, the block message, Compare, View all or an error appear
**Then** each is reachable and announced
**And** "Confirmed" and "Probable" are stated in text, the View all window traps and then restores focus, and no meaning depends on colour alone

**AC-22 — Locations the specialist cannot see are never revealed**

**Given** a Credentialing Specialist without access to a matching location
**When** the row is checked
**Then** that location is not shown and does not block them
**And** no entered address or NPI appears in the error log

---

## Technical Implementation (high-level)

No record-creating outcomes exist in this story (screen guard, zero DML), so Pattern E field specifications are not needed.

| Component | Type | Change | AC ref |
|---|---|---|---|
| `PRM/PractitionerParticipationAddressForm/English` | OmniScript — **new version via the OmniStudio designer** (Create Version from v61 → expected v63 → Activate after gates). Never by writing `OmniProcessCompilation` or cloning by API (§11.15). Re-verify v61 is still active and unchanged on the day of build. | Add Text Block `SimilarPrimaryLocations` (label "Similar locations", `lwcComponentOverride: prmSimilarLocationsPanel`) inside `PrimaryOfficeAddressBlock` between `PrimaryOfficeZipFour` (13) and `PrimaryOfficePhone` (14); add `SimilarAdditionalLocations` (same override) inside `AdditionalAddress` between `AdditionalAddressZipPlusFour` (13) and `AdditionalAddressPhone` (14). Mirror the LocPOC placement (seq 13.5). Leave `DuplicateAddressCheck` and `Messaging1` untouched. | AC-1…AC-19 |
| Same version — Gate 2 fallback only | Validation elements | Only if Gate 2 shows `checkValidity()` does not stop Next per row: add `DuplicatePrimaryLocationBlock` / `DuplicateAdditionalLocationBlock` (type Requirement) after each panel, failing on `…:DuplicateLocationCheck:blocksNext = true`; panel then writes that key on block/release transitions only. Prove nested `|n` resolution first. | AC-3, AC-4 |
| `prmSimilarLocationsPanel` + `prmLocationRowUtils` | LWC (existing, POC) | Harden, don't rebuild: (1) send the comparison practice name for CQ-3 (source per CQ-1 below — on PAR there is no practice-name input); (2) render the new CQ-3 Probable reason from the service; (3) align the "already on this request" wording (CQ-27, server already returns "Already on this request"); (4) apply any Gate 1 finding (keystroke vs blur, object vs array); (5) Jest for each change. | AC-6, AC-7, AC-8, AC-17 |
| `PRM_LocationDuplicateMatchService` | Apex (existing) | **No new matching logic in this story** — CQ-3 classification, the Custom Metadata similarity line and ≥ 85% coverage come from US-1. This story changes only the hand-off if Gate 4 shows a diff: add `UpdatedAddressType`, `AddressType`, `PNC` to `FacilityDetails` (or call `PRM_PARProviderSearch.transformAddresses`), and close any capability / taxonomy / `MailingAddressForGroup` / `BillingAddress` gap — or apply the Gate 4 fallback (primary-row Use becomes guidance: "Go back to the Group step, select Change group, choose PL #…"). | AC-13, AC-14, AC-15 |
| Gate evidence pack | QA Preview of the new version (no submit) | Gate 1 (independent state at both repeat levels; siblings and `locationsToUpsert` unchanged), Gate 2 (per-row Next block, ≤ 8 s Searching hold), Gate 4 (field-by-field JSON diff Use vs picker for R20 and R21 incl. Previous → Next), Gate 5 (R12, R13 no false Confirmed; `[sf-id]` reusable), Gate 6 (R18 all 6 Confirmed; R19 within §11.11; View all pages 1–3 stable), Gate 7 (R1, R16, R17, R22 vs `Messaging1`). Record pass/fail, screenshots, request/result fingerprints. | AC-3, AC-10, AC-11, AC-13, AC-14, AC-20 |
| Replay R1–R28 | QA | Re-run on the new version (re-check records with SOQL archive 2026-11-09 Query 9 first). R7–R9 boundary depends on the Custom Metadata line from US-1. Add a CQ-3 replay row (AtlantiCare, R18 address) — expected Probable for each different-practice-name sibling. | All |
| `PRM_CredentialingUser` | Permission set | No change (class access already granted). Restricted-user run proves AC-22. | AC-22 |
| `DuplicateAddressCheck` / `Messaging1` | IP action / Validation | No change unless Gate 7 fails and the Product Owner decides otherwise (CQ-4). | AC-20 |

Design source of truth for keys and paths: solution design §8.3–§8.5, §11.9–§11.10, §13.

---

## Definition of done

- [ ] v61 re-verified as the active, unchanged base on the day of build; new version created and activated **through the designer** (or a DataPack), with its compiled definition produced by the platform.
- [ ] Both panels render on the primary row and on every additional row of every group in Preview of the PAR host v118 (and do not break Add Additional Groups v7 — smoke check, full evidence in US-6).
- [ ] Gates 1, 2, 4, 5, 6 and 7 recorded pass/fail with evidence; any fallback applied (Gate 2 Validations, Gate 4 primary-row guidance, Gate 7 change) documented in the solution design.
- [ ] R1–R28 plus the CQ-3 AtlantiCare row pass on the new version; 0 false Confirmed blocks.
- [ ] Probable line read from Custom Metadata (US-1) and the CQ-3 Probable reason shown (AC-7).
- [ ] Use this location on additional (R21) and primary (R20) rows produces an empty field-by-field diff against a real picker selection, including after Previous → Next — or the documented fallback is live.
- [ ] Fail-open (R26, R27) and Save for Later (R28) verified.
- [ ] Keyboard / screen-reader pass and restricted-user pass; no address or NPI in `PRM_ExceptionLog__c`.
- [ ] Jest updated for every panel change and green; Apex coverage gate (≥ 85%) owned by US-1 is green before activation.
- [ ] Precisely comparison, `locationsToUpsert`, primary-location validations, taxonomy / assistive-aid overrides and the submit path regress cleanly (submit is not exercised from Preview).
- [ ] Limitation statement acknowledged by the Product Owner in writing.

---

## Clarification Questions (Before Implementation)

| # | Question | Recommendation | Default | Owner | Blocking? |
|---|---|---|---|---|---|
| 1 | **CQ-3 on PAR has no entered practice name.** Address form v61 and host v118 have no practice-name input on a new location row. Which value is "the practice name" of the location being entered? | Use the practice name the new location will be created with at submit (trace `CreateParFormRecords`; most likely the selected group's account name / DBA) and pass it from the panel. | Selected group's account name | Product Owner + Tech lead | **Yes** — AC-7 cannot be built or tested without it |
| 2 | How different must practice names be to downgrade to Probable — any normalized difference, or below the 80% name line? | Normalized names not equal (reuse the group name normalizer); exact canonical equality stays the only path to Confirmed. | Not equal after normalization | Product Owner (rule lives in US-1) | **Yes** (with US-1) |
| 3 | Activating the new address-form version also changes **Add Additional Groups** v7 (and the POC host v1) at the same moment, because they embed it by SubType. Do we activate once US-6 smoke evidence exists, or accept the simultaneous rollout? | Run the US-6 Add Additional Groups smoke (Group step paths, repeat limit 4, Use on primary/additional) in Preview **before** activating; activate once. | Activate after the smoke check | Dev lead + Product Owner | **Yes** (activation) |
| 4 | If Gate 7 finds a case where the panel says continue but the old message blocks Confirm (e.g. delegated or Facility-type location under the same group, which the old check does not exclude) — keep the old check? | Keep it active; document the cases; retiring it is a separate decision after US-10. | Keep active (CQ-14) | Tech lead + Product Owner | Gate 7 |
| 5 | Should US-3 and US-4 ship in **one** new address-form version? | Yes — build both in the same designer version and activate once after Gates 1, 2, 4–8, to avoid two production activations of a form another developer is also editing. | One version | Dev lead | No |
| 6 | Wording for a location already used on another row: "Already on this request" (built) or "Already on this request: Group g, additional location m" (CQ-27)? | Add the row label in both panel and typeahead. | "Already on this request" as built | Product Owner | No |
| 7 | Gate 4 fallback: if primary-row Use cannot reproduce capabilities / taxonomies / mailing / billing from the picker, is primary-row guidance acceptable for production? | Yes; additional-row Use stays. | Guidance | Product Owner | Gate 4 |
| 8 | Is v61 still the base when the build starts (it was edited 2026-11-09 and 2026-11-10 by another developer)? | Re-run the version query on the day; rebase if a v61 edit or a newer active version appears. | Re-verify | Dev lead | **Yes** (day of build) |

---

## Impact Analysis

| Component | Type | Impact Level | Description |
|---|---|---|---|
| `PRM/PractitionerParticipationAddressForm/English` (new version) | OmniScript | HIGH | Production PAR address screen; two new Text Blocks; optional fallback Validations. Another developer edits this form — coordinate. |
| `PRM/PractitionerParticipationForm/English` v118 | OmniScript | MEDIUM | Not edited; inherits the panel through the embedded form; Next behaviour on the address step changes for blocked rows. |
| `PRM/AddAdditionalGroups/English` v7 | OmniScript | MEDIUM | Not edited; inherits the panel at activation (same SubType). US-6 owns full evidence. |
| `PRM/PractitionerParticipationFormPOC/English` v1 | OmniScript (POC) | MEDIUM (safety) | Active, embeds the production address form, still writes records (CQ-21). Flag only. |
| `prmSimilarLocationsPanel`, `prmLocationRowUtils` | LWC | MEDIUM | Small hardening; shared with `prmLocationAddressTypeahead` (US-4) — run both Jest suites. |
| `PRM_LocationDuplicateMatchService` | Apex | LOW–MEDIUM | Possible `FacilityDetails` alignment after Gate 4; zero DML stays asserted. |
| `PRM_DuplicateAddCheck` / `Messaging1` | IP / Validation | LOW | Unchanged; coexistence evidence (Gate 7). |
| `prmAddressComparisonParForm`, Precisely IPs, `locationsToUpsert` | LWC / IP | LOW | Untouched; regression only. |
| `prmTextElementOverrideForGroupSelection` (+ `groupSelectionUtil.js`), `PRM_PrepareAddressScreenData` | LWC / IP | LOW | Round trip relied on for AC-14 (Gate 4). |
| Data | — | NONE | No records created or changed. |

---

## Estimated Effort

| Component | Change Type | Size | Points | Notes |
|---|---|---|---|---|
| Address form new version (designer) + two Text Blocks | OmniScript element | M | 2 | Placement copied from LocPOC v1; includes day-of-build version re-check |
| Gate 2 fallback Validations | OmniScript element | S | 1 | Conditional — only if `checkValidity()` fails Gate 2 |
| Panel hardening (CQ-3 input + reason, wording, Gate 1 findings) | LWC | M | 2 | Matching logic itself is US-1 |
| Hand-off parity alignment (Gate 4) | Apex + LWC | L | 3 | Missing `FacilityDetails` keys; primary mirror; or guidance fallback |
| Jest updates | LWC tests | S | 1 | Panel + shared row utils |
| Gate evidence 1, 2, 4, 5, 6, 7 | QA evidence | XL | 5 | Preview runs, JSON diffs, screenshots, fingerprints |
| Replay R1–R28 + CQ-3 row + regression + AAG smoke | QA | L | 3 | No submit from Preview |
| Old-check coexistence write-up and PO sign-off | Analysis | S | 1 | Gate 7 cases |

**Total Estimated Effort:** 18 points — XXL (AI-estimated — validate with team)

**Remaining dev days:** ~7 developer-days. The POC already built and deployed the panel, the service with View all / Compare / hand-off, the row utilities and their tests (credited); what is left is the designer-built production version, CQ-3 wiring, Gate 4 parity work, and the gate/replay evidence. Add ~1 day if the Gate 2 or Gate 4 fallback is needed.

---
---

# USER STORY 4: Address Line 1 typeahead on the PAR address form

**Persona:** Credentialing Specialist
**Priority:** P1
**OmniScript:** `PRM/PractitionerParticipationAddressForm/English` — the same new designer-built version as US-3 (from active **v61**; expected v63), embedded by `PRM/PractitionerParticipationForm/English` v118 and `PRM/AddAdditionalGroups/English` v7
**Integration Procedures:** N/A — no IP, Data Mapper or Integration Procedure is added or changed
**LWC:** `prmLocationAddressTypeahead` (built and deployed to QA in the POC), shared helper `prmLocationRowUtils`
**Apex (read-only):** `PRM_LocationDuplicateMatchService.searchGroupLocations` (built), `PRM_LocationCandidateSelector.selectGroupLocations` (built), `PRM_LocationDuplicateMatchService.buildLocationSelection` (built, shared with US-3), `PRM_AddressMatchNormalizer`, `PRM_DuplicateMatchNormalizer`
**Relevant Requirements:** `Practice_Location_Duplicate_Check_Solution_Design.md` BR-18…BR-26, §9.2 (option B), §10.3, §11.2 typeahead placement notes, §11.14, §11.15, §14.1 R29–R38, §15 Gate 8; `_stories/BRIEF.md` decisions of 2026-11-11. **Depends on US-3** (same address-form version, same hand-off and Gate 4 result).

---

## Story

**As a** Credentialing Specialist adding a practice location for a group I already chose on the PAR request,
**I want** Address Line 1 to list that group's existing locations for the row's NPI — whole locations, best match first as I type — and to let me pick one or say "None of these — add a new location",
**So that** I reuse the right existing location in one step instead of retyping its address and waiting for the duplicate check to catch me.

**Why it matters:** The duplicate panel (US-3) catches a retyped location only after the specialist has typed it, and retyping invites variations ("Avenue" vs "Ave", suite formats). The specialist usually already knows which of the group's locations they want; letting them pick it where they type removes the duplicate at its source and the round trip to the Group step.

**Limitation (stated plainly):** the finder is a convenience; the duplicate panel stays the safety net, and both are screen-level only. A fail-open error, another channel, the unchanged submit path, or two specialists at once can still create a duplicate.

---

## Scope

| Flow | OmniScript | Affected Step | Data Source |
|------|------------|--------------|-------------|
| PAR | `PRM/PractitionerParticipationAddressForm/English` new version | `PractitionerAddress` → `PrimaryOfficeAddressBlock` → Text `PrimaryOfficeAddressLine1` (`lwcComponentOverride: prmLocationAddressTypeahead`) | `searchGroupLocations` → `selectGroupLocations`; on pick `buildLocationSelection` |
| PAR | same | `PractitionerAddress` → `AdditionalAddress` → Text `AdditionalAddressLine1` (same override) | same |
| Add Additional Groups (side effect) | `PRM/AddAdditionalGroups/English` v7 | same embedded rows | Inherited on activation; full evidence in US-6 |

**In scope:** finishing the built typeahead against BR-18…BR-26; the two Line 1 overrides in the production version (keeping each element's label, max length, required and read-only rules); "None of these — add a new location"; "Already on this request"; the 2,000-location cap with its truncation note; Gate 8; replay R29–R38.

**Out of scope:** searching locations of other groups or of a brand-new group; selecting denied, delegated or facility-type locations; a "ZIP first" or Group-step-picker variant (§9.2 options C/D — revisit only if R37 fails); persisting "Clear selection" beyond the address screen (CQ-25); the duplicate panel itself (US-3); timing hardening of the shared service on very large pools (US-1).

---

## Current State (from codebase)

Verified 2026-11-11 against `force-app/main/default/` and QA (`[org-alias]`). **The brief's "being built" status is out of date: the typeahead is built, deployed to QA and placed in the POC copy.**

### `prmLocationAddressTypeahead` (LWC — deployed to QA 2026-11-10 23:27 UTC)

- Extends `OmniscriptBaseMixin(OmniscriptText)`, so it replaces the stock Text input and writes Line 1 through `applyCallResp` (on blur / "add new"), keeping the same JSON key.
- Reads `label`, `maxLength` (falls back to 255 when absent), `required`, `readOnly` from the element's property set; read-only also when the row already holds an existing location (`isExistingSelection` in `prmLocationRowUtils`).
- Combobox: `role="combobox"`, `aria-expanded`, `aria-controls`, `aria-activedescendant`, `role="listbox"` / `role="option"`, `aria-disabled` on not-selectable options; arrows, Enter, Escape implemented. Debounce 300 ms; timeout 8 s; stale replies dropped by `clientSequence`.
- Option shows practice name, Primary badge, status, "N% match" (only once typed), street + suite, city/state/ZIP, "Location <number>", and "Can't use: <reason>". Pinned last option "+ None of these — add a new location".
- Selection calls `buildLocationSelection`, snapshots the row (and, for a primary row, the group block and `GroupInformation|g`), applies `selectionPatches`, shows "Using existing location <number>" with **Clear selection**.
- **Gaps against BR-18…BR-26 found in source:**
  1. **Empty pool** (group has no locations for the NPI, or the NPI is not on file): the list still opens with "0 existing locations for this group" and the add-new option; BR-18 requires a plain text field with no list.
  2. **Truncation note:** header shows "… (first 2,000)"; BR-19's note ("This group has more than 2,000 locations for this NPI. Keep typing to narrow the list, or use the Group step.") is not shown.
  3. **Browse header:** "Showing 50 of N locations for this group — type to narrow" vs BR-21 "Showing 50 of N — start typing to search" (wording only).
  4. **Failure note:** "Couldn't load existing locations" vs BR-26 "Existing locations couldn't be loaded. You can type the address; the duplicate check still runs."
  5. **Selection failure:** shows the error but does **not** reload the list (BR-25 requires a refresh).
  6. **Count announcement:** the list header sits inside the listbox with `role="presentation"`; the only `aria-live` region is the help area, so "N locations found" is not announced (BR-26).
  7. **Blur-only write:** Line 1 is committed on blur, not per keystroke, so the duplicate panel re-checks a typed address only after the specialist leaves the field (record in Gate 1 / Gate 8e).
- Jest `prmLocationAddressTypeahead.test.js` (12 cases) passes: label/required/ARIA, debounce + row context, stale drop, Enter writes only the target row, Clear selection restore, add-new, disabled option, no-group plain field, error and timeout fail-open, required message, Escape. **Not covered:** empty pool, truncation note, primary-row write + `GroupInformation` mirror, existing-selection read-only, ArrowUp/Tab, selection-failure reload, multi-digit paths.

### `PRM_LocationDuplicateMatchService.searchGroupLocations` (Apex — deployed 2026-11-11 01:07 UTC; deployed body = source)

- Returns `GroupLocationSearchResponse { status, message, options, totalCount, matchCount, poolTruncated, clientSequence }` (design said `matchingCount`; built is `matchCount`). Status `IDLE_NO_GROUP` when no existing group or no 10-digit NPI (row NPI, else group NPI); `CLEAR` otherwise; `ERROR` on exception (logged with a fingerprint only).
- Constants: `MIN_QUERY_LENGTH = 2`, `MIN_TYPED_SCORE = 40`, `MAX_TYPED_OPTIONS = 20`, `MAX_BROWSE_OPTIONS = 50`, `HOUSE_MISMATCH_CAP = 50`.
- Score = max(street similarity incl. house/unit (and with city), token-prefix coverage over Line 1 + Line 2 + City); house cap 50 when the typed house differs (a house-only partial like "194" is treated as a prefix, not a mismatch). Sort: score, Active, Primary, location number, Id. Browse (fewer than 2 characters) has no score and sorts Active → Primary → location number (Pending and Denied share the "not active" rank).
- Selectability uses the same `reuseReason` as the panel, so "Already on this request", "Denied location — reapply from the Group step", "Facility NPI does not match the group NPI", "Delegated location…", "Facility classification…", "More than one current address on record…", "No current address" are identical in both components.

### `PRM_LocationCandidateSelector.selectGroupLocations` (Apex — deployed 2026-11-11 01:01 UTC)

- One group, one NPI Id (`PRM_NpiId__c`, resolved first), Practice Location record type, not error, active or inactive with no end date, user mode, `ORDER BY Id LIMIT 2001` (`GROUP_POOL_LIMIT`); the service keeps 2,000 and sets `poolTruncated`.

### Tests

- `PRM_LocationDuplicateMatchServiceTest` typeahead cases: browse lists every group location Primary first (0 DML), partial "1945 Corl" ranks Corlies first (`matchCount = 2`, 0 DML), different house capped, location on another row not selectable, no group stays idle with no SOQL, pool over 2,000 truncated, selector failure fails open. **Not covered:** denied listed with reason, the 40% floor and the 20-option cap with `matchCount`, delegated/Facility/NPI-mismatch reasons, SOQL ≤ 3. Service coverage was 83% on 2026-11-10 (US-1 owns raising it to ≥ 85%).

### OmniScript placement (QA)

- POC copy `PRM/PractitionerParticipationAddressFormLocPOC/English` v1 (active, modified 2026-11-11 01:09 UTC) already has `lwcComponentOverride: prmLocationAddressTypeahead` on `PrimaryOfficeAddressLine1` and `AdditionalAddressLine1`, so the primary approach (override on the Text element) is in place; the fallback Text Blocks `FindExistingPrimaryLocation` / `FindExistingAdditionalLocation` were not needed.
- Element rules to preserve (identical in v61 and the copy): `PrimaryOfficeAddressLine1` — label "Primary Office Address Line 1 (*)", `maxLength` 60, `required` false, conditional read-only rule on `GroupAddressBlock|n:ExistingGroupSelected = false` OR `IsDeniedPrimaryLocation = true`; `AdditionalAddressLine1` — label "Additional Address Line 1", `maxLength` 60, `required` true, rule on `IsAdditionalAddressSelected` = false / blank OR `IsDeniedAdditionalLocation = true`.
- Org dependency index: `prmLocationAddressTypeahead` is a caller of `PRM_LocationDuplicateMatchService`; the OmniScript override link is not indexed (verified via `OmniProcessElement`).
- Gate 8 has no recorded evidence.

---

## Acceptance Criteria

> Pattern A throughout. "Existing group" = the group chosen on the Group step. "Row" = the primary location or one additional location of one group on the PAR address screen.

**AC-1 — The finder appears for an existing group's open rows**

**Given** a Credentialing Specialist chose an existing group on the Group step
**When** they focus Address Line 1 on an additional location row, or on the primary location row while it is open for entry
**Then** a list of that group's existing locations for the row's NPI opens under the field (using the group's NPI when the row has no NPI yet)
**And** they can still type any new address freely

**AC-2 — Brand-new group: plain field**

**Given** a Credentialing Specialist is entering a brand-new group
**When** they focus Address Line 1
**Then** no list opens and the field behaves exactly as it does today

**AC-3 — Group with no locations for the NPI: plain field**

**Given** the chosen group has no existing locations for the row's NPI, or the NPI is not on file
**When** the Credentialing Specialist focuses Address Line 1
**Then** no list is shown and the field behaves as a plain text field

**AC-4 — The field keeps its existing rules**

**Given** the PAR address screen with the finder in place
**When** the Credentialing Specialist views the primary and additional Address Line 1 fields
**Then** each keeps today's label, the 60-character limit, its required marker (additional row required; primary row labelled with "(*)" as today)
**And** a row that already holds an existing location shows Address Line 1 read-only with no list, exactly as today

**AC-5 — Browse order before typing**

**Given** the finder is open and fewer than two characters are typed
**When** the list is shown
**Then** it shows up to 50 locations — active ones first, the group's Primary location first, then by location number
**And** when there are more it shows "Showing 50 of N — start typing to search"

**AC-6 — Each option shows the whole location**

**Given** the list is open
**When** a location is shown
**Then** it shows the practice name, street and suite, city, state and ZIP, location number, status (Active, Pending or Denied) and a Primary badge when it is the group's primary location
**And** after typing, it also shows the match percentage
**And** the address shown is always the location's current address, never older text from its record key

**AC-7 — Best match first while typing**

**Given** Meridian Surgical Associates (NPI [npi]) is the chosen group with four locations
**When** the Credentialing Specialist types "1945 Corl" and pauses
**Then** the two 1945 Corlies Ave locations are listed first, the Primary one before Ste 453
**And** 1944 Corlies Ave Ste 203 is shown at 50% or less and 2101 State Route 34 is not shown
**And** spelling differences such as "Avenue"/"Ave", punctuation and "Suite"/"Ste"/"#" do not change the ranking

**AC-8 — A different street number is never a strong match**

**Given** the same group
**When** the Credentialing Specialist types "1947 Corl"
**Then** every Corlies location is shown at 50% or less and none is presented as a strong match
**And** "None of these — add a new location" is still the last option

**AC-9 — Typed results are limited and counted**

**Given** more than 20 locations score at least 40% for the typed text
**When** the list is shown
**Then** the 20 best are listed with "Showing 20 of N — keep typing"
**And** locations scoring under 40% are not listed

**AC-10 — Locations that cannot be chosen are shown with the reason**

**Given** a listed location is already used on another row of this request, is denied, is delegated, is a facility-type location, has more than one current address on record, has no current address, or has an NPI different from the group NPI
**When** it appears in the list
**Then** it is dimmed with its reason (for example "Already on this request" or "Denied location — reapply from the Group step") and cannot be selected by mouse or keyboard
**And** the reason text is the same as the duplicate panel shows for that location

**AC-11 — "None of these — add a new location"**

**Given** the list is open
**When** the Credentialing Specialist chooses "None of these — add a new location", or keeps typing and leaves the field
**Then** the typed text stays in Address Line 1 as a new address
**And** the duplicate panel for that row checks it exactly as for any new address

**AC-12 — Selecting a location fills the row like Use this location**

**Given** a selectable location is listed for group 2, additional location 3
**When** the Credentialing Specialist selects it
**Then** the location is re-checked against current data before anything changes
**And** the row is filled exactly as "Use this location" or the Group-step picker fills it: address, phone and practice name filled in and read-only
**And** the duplicate panel for that row goes quiet and the message "Using existing location <number>" appears with a "Clear selection" action
**And** every other row and group is unchanged and no Salesforce record is created or changed

**AC-13 — Selecting on the primary row is remembered by the Group step**

**Given** the chosen group's primary row is open for entry (the Group-step picker was closed without a pick)
**When** the Credentialing Specialist selects the group's location from Address Line 1, then goes Previous to the Group step and Next back
**Then** the Group step shows that location as the selected primary location
**And** the address screen rebuilds the same read-only primary row
**And** the request carries the same information as a Use this location for the same location

**AC-14 — Clear selection restores the row**

**Given** a location was selected from Address Line 1 and the Credentialing Specialist is still on the address screen
**When** they select "Clear selection"
**Then** the row returns to exactly what it held before the selection, including the typed text
**And** the duplicate panel checks it again

**AC-15 — A location that changed meanwhile is refused and the list refreshed**

**Given** a listed location has since been ended, moved or otherwise made unusable
**When** the Credentialing Specialist selects it
**Then** the row is not changed
**And** the message reads "This location can no longer be used. The results were refreshed."
**And** the list is reloaded

**AC-16 — Very large groups: 2,000 cap with a note**

**Given** the chosen group has more than 2,000 locations for the NPI (for example AVR LAB SERVICES, 5,641 locations)
**When** the Credentialing Specialist focuses Address Line 1 and then types "187A Old"
**Then** the list covers the first 2,000 locations and shows "This group has more than 2,000 locations for this NPI. Keep typing to narrow the list, or use the Group step."
**And** typed results return at most 20 options within 2 seconds

**AC-17 — Keyboard and screen reader**

**Given** a Credentialing Specialist using only a keyboard or a screen reader
**When** the list is open
**Then** the arrow keys move through the selectable options, Enter selects, Escape closes the list and keeps the typed text, and Tab leaves the field with the typed text
**And** the number of locations found is announced
**And** the status, Primary badge and any "cannot be chosen" reason are stated in text, not only by colour

**AC-18 — The finder fails open**

**Given** the list fails to load or takes longer than 8 seconds
**When** the Credentialing Specialist uses Address Line 1
**Then** the field works as a plain text field with the note "Existing locations couldn't be loaded. You can type the address; the duplicate check still runs."
**And** the finder never blocks Next

**AC-19 — Downstream steps still see Address Line 1**

**Given** the Credentialing Specialist typed or selected an address in Address Line 1
**When** they continue to address standardization and the address confirmation screen
**Then** standardization, the existing duplicate message and the address comparison see the same Address Line 1 value they would see without the finder

**AC-20 — Locations the specialist cannot see are not listed**

**Given** a Credentialing Specialist without access to some of the group's locations
**When** the list loads
**Then** those locations are not listed
**And** no typed address or NPI appears in the error log

---

## Technical Implementation (high-level)

No record-creating outcomes exist in this story (screen guard, zero DML), so Pattern E field specifications are not needed.

| Component | Type | Change | AC ref |
|---|---|---|---|
| `PRM/PractitionerParticipationAddressForm/English` (US-3's new version) | OmniScript — designer only | Set `lwcComponentOverride: prmLocationAddressTypeahead` on Text elements `PrimaryOfficeAddressLine1` and `AdditionalAddressLine1`; change nothing else on them (label, `maxLength` 60, `required`, conditional read-only rule). Fallback only if Gate 8(a) fails: Text Blocks `FindExistingPrimaryLocation` / `FindExistingAdditionalLocation` immediately before Line 1. | AC-1, AC-4, AC-19 |
| `prmLocationAddressTypeahead` | LWC (existing, POC) | Close the seven source gaps: (1) keep a plain field when `totalCount = 0` (don't open the list before the first reply, or close it on an empty pool); (2) BR-19 truncation note; (3) BR-21 browse wording; (4) BR-26 failure note; (5) reload the list after a refused selection; (6) `aria-live="polite"` count announcement outside the listbox; (7) Tab key behaviour asserted. Keep `maxLength` fallback aligned with the element (60). | AC-3, AC-5, AC-15, AC-16, AC-17, AC-18 |
| `prmLocationAddressTypeahead/__tests__` | Jest | Add: empty pool, truncation note, primary-row write + `GroupInformation|g` mirror, existing-selection read-only, ArrowUp/Tab, selection-failure reload, multi-digit `|10`/`|12` paths, count announcement. | AC-3, AC-4, AC-13, AC-15, AC-16, AC-17 |
| `PRM_LocationDuplicateMatchService.searchGroupLocations` | Apex (existing) | No functional change expected. Optional: browse order rank Pending before Denied (today both rank as "not active", then Primary, then number) to match BR-21 literally — decide in CQ-3. Add tests: denied listed with reason, 40% floor, 20 cap + `matchCount`, delegated / Facility / NPI-mismatch reasons, SOQL ≤ 3, 0 DML. Coverage gate is US-1's. | AC-5, AC-9, AC-10, AC-20 |
| `PRM_LocationCandidateSelector.selectGroupLocations` | Apex (existing) | No change (`LIMIT 2001`, user mode, indexed `AccountId` + `PRM_NpiId__c`). | AC-16, AC-20 |
| `buildLocationSelection` + `prmLocationRowUtils.selectionPatches` | Apex + LWC (shared with US-3) | No separate change — whatever Gate 4 changes in US-3 applies here; Gate 8(c) diffs the typeahead output against US-3's R16/R20. | AC-12, AC-13 |
| Gate 8 + replay R29–R38 | QA Preview of the new version | (a) overrides keep label/length/required/read-only; (b) R29–R38 incl. R31 house cap, R33 "Already on this request", R35 plain field, R36 fail-open, R37 AVR LAB SERVICES timing, R38 denied; (c) JSON diff vs R16 and R20 is empty; (d) Clear selection restores; (e) Line 1 still feeds Precisely, `PRM_DuplicateAddCheck` and `prmAddressComparisonParForm`. Re-check R29–R38 records with SOQL archive 2026-11-10 Queries 1–2 first. | All |

Settings (unchanged from §11.14): minimum characters 2, minimum score 40, 20 typed / 50 browse options, pool cap 2,000, debounce 300 ms, timeout 8 s.

---

## Definition of done

- [ ] Line 1 overrides applied to the same designer-built address-form version as US-3 (no API cloning, no `OmniProcessCompilation` writes); one activation for US-3 + US-4.
- [ ] Gate 8 (a)–(e) recorded pass/fail with evidence; R29–R38 pass with screenshots.
- [ ] Typeahead selection and Use this location produce an identical row (and, for primary rows, identical `GroupInformation`) for the same location — empty diff against R16 and R20.
- [ ] The seven source gaps closed; Jest green with the added cases; both LWC suites (`prmLocationAddressTypeahead`, `prmSimilarLocationsPanel`) run together because they share `prmLocationRowUtils`.
- [ ] Added Apex typeahead tests green; 0 DML and SOQL ≤ 3 asserted; service coverage ≥ 85% (US-1 gate) before activation.
- [ ] R37 (AVR LAB SERVICES, 5,641) shows the truncation note and returns ≤ 20 options in < 2 s; CPU < 1,000 ms per call on the 2,000-row pool.
- [ ] Keyboard-only and screen-reader pass; restricted-user pass; no address or NPI in `PRM_ExceptionLog__c`.
- [ ] Brand-new group and empty-pool rows behave exactly like today's plain field.

---

## Clarification Questions (Before Implementation)

| # | Question | Recommendation | Default | Owner | Blocking? |
|---|---|---|---|---|---|
| 1 | Ship US-3 and US-4 in one new address-form version and one activation? | Yes (avoids two activations of a form another developer edits; Add Additional Groups inherits both at once). | One version | Dev lead | No |
| 2 | Is a 2,000-location list acceptable for very large groups, or should they get "ZIP first" (§9.2 option C)? (CQ-23) | Accept the cap with the note; revisit only if R37 is not usable. | 2,000 cap | Product Owner | No |
| 3 | Browse order: rank Pending before Denied (BR-21 literal), or keep today's built order (Active first, then Primary, then location number)? | Rank Pending before Denied — one-line comparator change. | As built | Product Owner | No |
| 4 | Should denied locations appear in the list (shown, not selectable)? (CQ-24) | Yes, with the reason. | Shown | Product Owner | No |
| 5 | Should "Clear selection" survive leaving the address screen or Save for Later? (CQ-25) | No; screen-only restore. | No | Product Owner | No |
| 6 | Should the typeahead also appear on the primary row of an existing group (after the picker is closed)? (CQ-22) | Yes — already built; depends on US-3 Gate 4 passing for primary rows. If Gate 4 falls back to guidance, disable selection on the primary row and keep browse/typing. | Both rows | Product Owner | Gate 4 |
| 7 | Line 1 is written on blur, so the duplicate panel re-checks after the specialist leaves the field rather than while typing. Acceptable? | Yes for production; the panel still blocks before Next. | Blur | Product Owner + Tech lead | No |
| 8 | "Already on this request" wording — add the row label ("…: Group g, additional location m")? (CQ-27) | Yes, in both the finder and the panel. | As built | Product Owner | No |

---

## Impact Analysis

| Component | Type | Impact Level | Description |
|---|---|---|---|
| `PRM/PractitionerParticipationAddressForm/English` (new version) | OmniScript | HIGH | Line 1 inputs on every PAR address row are replaced by the override; rules must be preserved (Gate 8a). |
| `PRM/AddAdditionalGroups/English` v7 | OmniScript | MEDIUM | Inherits the finder at activation; US-6 owns evidence. |
| `prmLocationAddressTypeahead` | LWC | MEDIUM | Gap fixes; sits on a required field (additional row), so validity behaviour must match the stock Text. |
| `prmLocationRowUtils` | LWC module | MEDIUM | Shared with the panel; any change affects both. |
| `PRM_LocationDuplicateMatchService`, `PRM_LocationCandidateSelector` | Apex | LOW | Read-only; tests added; optional comparator tweak. |
| Precisely standardization (`PreparePreciselyData` → `IPPreciselyAPICall`), `PRM_DuplicateAddCheck`, `prmAddressComparisonParForm` | IP / LWC | LOW | Read Line 1 from the same JSON key; regression only (Gate 8e). |
| `prmTextElementOverrideForGroupSelection`, `PRM_PrepareAddressScreenData` | LWC / IP | LOW | Primary-row round trip relied on (AC-13). |
| Data | — | NONE | No records created or changed. |

---

## Estimated Effort

| Component | Change Type | Size | Points | Notes |
|---|---|---|---|---|
| Typeahead LWC gap fixes (7 items) | LWC | L | 3 | Empty pool, notes, reload, aria-live, Tab |
| Jest additions | LWC tests | M | 2 | 8 new cases incl. primary mirror and multi-digit paths |
| Apex typeahead tests (+ optional comparator change) | Apex tests | S | 1 | Coverage gate itself is US-1 |
| Line 1 overrides in the designer-built version | OmniScript element | M | 2 | Two elements; rules preserved; no API cloning |
| Gate 8 + replay R29–R38 + diff vs R16/R20 | QA evidence | L | 3 | Preview only; no submit |
| R37 large-group UX + timing record | QA | S | 1 | Shared-service timing hardening is US-1 |

**Total Estimated Effort:** 12 points — XL (AI-estimated — validate with team)

**Remaining dev days:** ~4 developer-days. The POC already built and deployed the LWC, `searchGroupLocations`, `selectGroupLocations`, the shared row utilities, 12 Jest and 7 Apex typeahead tests, and placed the overrides in the POC copy (credited); what is left is the gap fixes, the added tests, the production overrides, and Gate 8 / R29–R38 evidence.

---
---

# USER STORY 5: Recheck locations after address standardization (Gate 3, conditional)

**Persona:** Credentialing Specialist
**Priority:** P2 — conditional. Part A (Gate 3 evidence) always runs; Part B (the recheck) is built **only if** Gate 3 shows that standardization changes the duplicate result in more than 2 of the 7 replay cases.
**OmniScript:** `PRM/PractitionerParticipationAddressForm/English` — active **v61** in QA. Part B adds one Text Block to step `AddressValidation` in the new address-form version that US-3 builds from v61 (or the next version after it), in the OmniStudio designer (Create Version → Activate) or by DataPack — never by writing `OmniProcessCompilation`.
**Integration Procedures:** None changed. `PreparePreciselyData`, `IPPreciselyAPICall` and `DuplicateAddressCheck` are read, not modified.
**LWC:** Part B — new `prmAcceptedLocationsRecheck` (Text Block override, read-only), reusing `prmLocationRowUtils`. `prmAddressComparisonParForm`, `prmAdressBlockForParForm`, `prmAdditionalAddressBlockForParForm` and `prmSimilarLocationsPanel` are unchanged.
**Vertical:** PNM (Provider Network Management)
**Epic:** Stop duplicate groups and practice locations at entry (screen guard, all five forms)
**Depends on:** US-3 (PAR location panel on the new address-form version) and, through it, US-1.
**Relevant Requirements:** `Practice_Location_Duplicate_Check_Solution_Design.md` §5 point 4, §8.1, §11.4, §14.1 (R1–R6, R25), §15 (Gate 3), §21 CQ-13

---

## Story

**As a** Credentialing Specialist,
**I want** the form to check each new practice location again after I accept the standardized address, and stop me
if the accepted address turns out to be a location the group already has,
**So that** a location that looked new only because of how I typed it is not created a second time.

**Why it matters:** the location panel (US-3) checks the address as typed, before Precisely standardizes it on
Next. The matching already handles common differences ("Avenue" vs "Ave", punctuation, suite markers), so the
design decision (CQ-13) is to classify on the entered address. Precisely can still correct things the matching
does not, such as a misspelt street, a wrong city for the ZIP, or "Saint" vs "St". Gate 3 measures how often that
changes the result. If it changes the result in more than 2 of the 7 replay cases, the gap is too large to accept
and this recheck is built.

**What this story does not do (stated plainly, per the epic decision):** it is a screen-level guard only. There
is no re-check at submit, no decision record and no database unique key. A duplicate can still be created if the
check fails open on a technical error, if the location is created through another channel, or if two
specialists enter the same new location at the same time. There is no override of a Confirmed block.

---

## Scope

| Flow | OmniScript | Affected Step / Block | Data Source |
|---|---|---|---|
| PAR address form — Part A (evidence) | `PRM/PractitionerParticipationAddressForm/English` v61 (unchanged) | Steps `PractitionerAddress` → `AddressValidation` | Entered row values, Precisely `StandardizedAddress`, `locationsToUpsert`; `PRM_LocationDuplicateMatchService.findSimilarLocations` (read-only) |
| PAR address form — Part B (recheck, conditional) | New version from v61 (built by US-3) | Step `AddressValidation`, one Text Block after the address comparison | `locationsToUpsert` (accepted address per row) → `PRM_LocationDuplicateMatchService.findSimilarLocations` |

**In scope:**

- **Part A:** run Gate 3 for R1–R6 and R25, record the class at each address stage, and decide whether Part B
  is built.
- **Part B (only if triggered):** one read-only panel on the `AddressValidation` step that checks every new
  practice location's accepted address and blocks Confirm only on a reusable Confirmed match.

**Out of scope:** any change to how Precisely is called or how the comparison screen works; a "Use this location"
action on the `AddressValidation` step (the Credentialing Specialist goes back to the address step to reuse it);
Mailing and Billing addresses; the group step; the other four forms; and everything in the "does not do"
paragraph above.

---

## Current State (from codebase)

Grounded on 2026-11-11 against `force-app/main/default/lwc`, the solution design and read-only QA queries
(alias `[org-alias]`).

| Item | What exists | Notes |
|---|---|---|
| Address flow (design §8.1) | `PractitionerAddress` step → `DuplicateAddressCheck` → `PreparePreciselyData` → `IPPreciselyAPICall` → `AddressValidation` step (`Messaging1`, `PreciselySkipMessage`, the comparison LWC) | All present in v61 (active, modified 2026-11-10 by Anil Kumar Thipireddy) |
| `prmAddressComparisonParForm` | On `AddressValidation`. Shows entered vs standardized per address; builds `locationsToUpsert` (per group: `VendorName`, `VendorRecordId`, `Locations[]`, each with `Addresses[]` carrying `Type`, `AddressLine1/2`, `City`, `State`, `Zip`, `Zip4`, `County`, `Standardized`, and `FacilityId` on the primary row / `Headerlabel` on additional rows). Sets `AllAddressConfirmed` when every address is confirmed or declined | `Standardized: false` means the specialist declined and the entered address is kept; `true` means the Precisely address is used (`prmAdressBlockForParForm/addressUtil.js`, `prmAdditionalAddressBlockForParForm.js`) |
| `PRM_LocationDuplicateMatchService.findSimilarLocations` | Classifies one address for one NPI and selected group; read-only; ≤5 SOQL | Same request shape can carry the accepted address; **no Apex change expected** |
| `prmSimilarLocationsPanel` + `prmLocationRowUtils` | Per-row panel on the address step (POC copy `…AddressFormLocPOC` v1 in QA; production placement by US-3) | Row-parsing and request helpers can be reused |
| Precisely skip | `PRM_Constant__mdt.PRM_SkipPrecisely` and the `PreciselySkipMessage` element | When skipped, the accepted address equals the entered address, so there is nothing new to check |
| Gate 3 evidence | **Not yet recorded** (design §15 row 3) | Part A of this story |
| `prmAcceptedLocationsRecheck` | **Does not exist** (new in Part B) | — |

**Not verified (to confirm in Part A):** which value in `locationsToUpsert` (or the address-step data) carries each
additional row's **own** NPI. The location entries carry `ExistingGroupNPI`; the panel on the address step reads
the row NPI from the row itself. Part A records the mapping before Part B is designed in detail (CQ-5.3).

**Safety flag (no action here):** QA shows `PRM/PractitionerParticipationFormPOC/English` **v1 active**, and v1
still has the three record-writing actions (CQ-21). Gate 3 Preview runs must use the POC v2 Preview, never v1.

---

## Acceptance Criteria

**Part A — evidence (always)**

**AC-1: Gate 3 is recorded and decides Part B**
**Given** the seven replay cases R1–R6 and R25 in QA
**When** each case is run through the address step and the standardization step in Preview
**Then** the entered address, the standardized address and the address the Credentialing Specialist accepts are recorded for each case
**And** the duplicate result is recorded for each of the three addresses
**And** Part B is built only if the result changes in more than 2 of the 7 cases; otherwise the story closes with the evidence and the accepted gap recorded.

**Part B — recheck (only if triggered)**

**AC-2: An accepted address that matches an existing location stops the specialist**
**Given** a Credentialing Specialist accepted a standardized address for a new practice location
**And** the group already has a location with that NPI and that accepted address, and it can be reused
**When** the standardization step shows the recheck
**Then** that location is shown as Confirmed with "This location already exists for this NPI and group. Go back to the address step and use the existing location."
**And** the Credentialing Specialist cannot confirm the addresses until the row is changed.

**AC-3: Close matches only warn**
**Given** the accepted address is a close match to an existing location, or matches one under a different practice name
**When** the recheck runs
**Then** the existing location is shown as Probable with its reason
**And** the Credentialing Specialist can confirm and continue.

**AC-4: Matches that cannot be reused only inform**
**Given** the accepted address matches a location that belongs to another group, or that cannot be reused for another reason
**When** the recheck runs
**Then** the location is shown with the reason it cannot be reused
**And** the Credentialing Specialist can confirm and continue.

**AC-5: Nothing new is checked twice**
**Given** a row reuses an existing location, or is a PO Box, or its accepted address is the same as the entered address once spacing, case and punctuation are ignored, or standardization was skipped
**When** the standardization step opens
**Then** no recheck is shown for that row.

**AC-6: The recheck follows the accept or decline choice**
**Given** the Credentialing Specialist first accepts and then declines the standardized address for a row
**When** the choice changes
**Then** the recheck runs again on the address that is now kept
**And** the result shown matches that address.

**AC-7: A failed recheck does not stop the specialist**
**Given** the recheck cannot run because of a technical error or takes longer than 8 seconds
**When** the standardization step is shown
**Then** "We couldn't check for existing locations. You can continue, but a duplicate may still be created." is shown
**And** the Credentialing Specialist can confirm and continue.

**AC-8: Going back resolves the block**
**Given** the recheck stopped the Credentialing Specialist on a row
**When** the Credentialing Specialist goes back, uses the existing location on that row (or changes the address), and returns
**Then** that row is no longer shown as a duplicate
**And** the other rows and their accept or decline choices are kept.

**AC-9: The recheck never changes data**
**Given** any recheck
**When** it runs
**Then** no record is created, changed or deleted, except an error entry in the exception log when the check fails.

---

## Technical Implementation (high-level)

This story creates and updates **no business records**; the recheck is read-only (0 DML, except
`PRM_ExceptionLogger.logException` on failure). Pattern E per-object field specs therefore do not apply.

| Component | Type | Change | AC ref |
|---|---|---|---|
| Gate 3 run | Evidence (read-only) | Preview (POC v2, not v1) for R1–R6, R25. Capture the row's entered values, `StandardizedAddress` and `locationsToUpsert` after accept. Run `findSimilarLocations` on each stage from Anonymous Apex (0 DML). Record class, match % and reason per stage in design §16 and §15 row 3, plus the row-NPI mapping (CQ-5.3) | AC-1 |
| `prmAcceptedLocationsRecheck` | LWC (new, Part B) | Text Block override (`OmniscriptBaseMixin`; a Custom LWC element did not receive live data in the group POC). Reads `locationsToUpsert`. For each `Locations[]` entry, takes the `Addresses[]` item of type `Primary Practice` / `Practice`; skips rows with `FacilityId`, `IsDeniedAdditionalLocation`, PO Box, or an accepted address whose canonical key equals the entered row's. Calls `findSimilarLocations` with the accepted line 1/2, city, state, ZIP, the row NPI, the selected group and the practice name (US-1). Shows one compact result per row (class, reason, existing location number). `checkValidity()` returns false only on a reusable Confirmed, or while a check is running. 400 ms debounce, 8 s timeout, fail-open message. No data-JSON writes | AC-2 – AC-7, AC-9 |
| `prmLocationRowUtils` | LWC module (existing) | Export a helper that builds the request from an accepted-address entry; no change to existing exports | AC-2, AC-5 |
| `PRM_LocationDuplicateMatchService` | Apex (existing) | No logic change expected. Add test cases with Precisely-formatted input (USPS suffix, ZIP+4, upper case) to prove the same class as the stored address | AC-2, AC-3 |
| PAR address form, step `AddressValidation` | OmniScript (new version, designer) | Add Text Block `AcceptedLocationsRecheck` after the comparison LWC, overridden with `prmAcceptedLocationsRecheck`; step validation on so `checkValidity()` stops Confirm. Regenerate the compiled definition through the designer | AC-2, AC-8 |
| `prmAcceptedLocationsRecheck/__tests__` | Jest (new) | Skip rules; accept → decline re-run; stale replies dropped; timeout; blocking only on reusable Confirmed; no data-JSON writes | AC-2 – AC-7 |
| QA replay | Evidence | R1–R6 and R25 at the accepted stage; coexistence with the comparison LWC, `Messaging1` and `PreciselySkipMessage`; Previous/Next keeps other rows (AC-8) | All |

---

## Definition of done

- [ ] Gate 3 table recorded for R1–R6 and R25 (entered, standardized, accepted; class at each stage) and signed off by the Tech Lead (AC-1).
- [ ] Decision recorded: Part B built (more than 2 of 7 changed) or story closed with the accepted gap.
- **If Part B is built:**
- [ ] `prmAcceptedLocationsRecheck` placed on `AddressValidation` in the new address-form version, built and activated through the designer or a DataPack.
- [ ] A reusable Confirmed stops Confirm; Probable and non-reusable matches do not (AC-2 – AC-4).
- [ ] Skip rules, accept/decline re-run and fail-open proven in Jest and in QA (AC-5 – AC-7).
- [ ] Previous → use existing → Next clears the block and keeps other rows (AC-8).
- [ ] 0 DML asserted in Apex tests; Jest, ESLint and Prettier pass.
- [ ] POC v1 (CQ-21) not used for any run.

---

## Clarification Questions (Before Implementation)

| # | Question | Recommendation | Default | Owner | Blocking? |
|---|---|---|---|---|---|
| CQ-5.1 | Is "more than 2 of 7 replay cases change class" the trigger, as in the design? | Yes; also build Part B if any **Confirmed** appears only at the accepted stage in a real-world sample | > 2 of 7 | Product Owner / Tech Lead | Yes (decides Part B) |
| CQ-5.2 | The `AddressValidation` step has no "Use this location" action. Is "go back and use the existing location" acceptable guidance? | Yes; a hand-off from this step would have to rewrite `locationsToUpsert` and is higher risk | Go back | Product Owner | Yes (Part B) |
| CQ-5.3 | Which value carries an additional row's own NPI at this step? | Read it from the address-step row matched by group index and `Headerlabel`; confirm in Part A | Row NPI from address-step data | Tech Lead | Yes (Part B) |
| CQ-5.4 | Does going back and returning rebuild `locationsToUpsert` and keep the other rows' accept/decline choices? | Verify in Part A Preview | Assume rebuilt | Tech Lead | Yes (Part B) |
| CQ-5.5 | Should a Probable at this step need an acknowledgement before Confirm? | No — advisory, as on the address step | Advisory | Product Owner | No |
| CQ-5.6 | Ship Part B in the same address-form version as US-3, or a later one? | Same version if Gate 3 completes before US-3's activation; otherwise the next version | Next version | Release Manager | No |

---

## Impact Analysis

| Area | Impact |
|---|---|
| OmniScript | Part B only: one Text Block on `AddressValidation` in a new address-form version. Embedded by the PAR form, so it goes live when that version is activated |
| Existing LWCs | None changed. The recheck only reads `locationsToUpsert`, so the comparison LWC and the submit payload are untouched |
| Apex | No logic change; tests only |
| Performance | One `findSimilarLocations` call per new row whose accepted address differs (at most 5 rows on PAR); each ≤5 SOQL, within the US-1 targets |
| Specialist experience | An extra stop is possible on the standardization step; it is rare by design (only rows that standardize onto an existing location) |
| Risk | If Part A is skipped, the gap stays unmeasured. If Part B is built, a block on this step is further from the row, so the message must say which row and how to fix it |
| Data | None. Read-only |

---

## Estimated Effort

| Component | Change Type | Size | Points | Notes |
|---|---|---|---|---|
| Part A — Gate 3 evidence run and decision | Evidence | M | 2 | Always done |
| Part B — `prmAcceptedLocationsRecheck` LWC | New LWC | XL | 5 | Multi-row, read-only, reuses row helpers |
| Part B — Jest tests | Tests | M | 2 | Skip rules, re-run, timeout |
| Part B — address-form version (Text Block + validation) via designer | OmniScript config | M | 2 | Coordinate with US-3's version |
| Part B — Apex tests with Precisely-formatted input | Tests | S | 1 | No service change expected |
| Part B — QA replay and coexistence checks | Evidence | M | 2 | R1–R6, R25; Previous/Next |

**Total Estimated Effort:** 14 points — XXL (AI-estimated — validate with team). **If Gate 3 does not trigger
Part B: 2 points — M.**

**Remaining dev days:** about **5 days** if Part B is built (1 day for Part A, 4 for Part B), or about **1 day** if
it is not. The POC already built the read-only location service, the row helpers and the per-row panel that the
recheck reuses, so no Apex is written.

---
---

# USER STORY 6: Add Additional Groups rollout — similar groups, similar locations and Address Line 1 typeahead

**Persona:** Credentialing Specialist
**Priority:** P0
**OmniScript:** `PRM/AddAdditionalGroups/English` — active **v7** in QA → new version built in the OmniStudio designer. Embeds `PRM/PractitionerParticipationAddressForm/English` (active **v61**; the new version from US-3/US-4 is inherited, not edited here)
**Integration Procedures:** None changed. Type-ahead IP `PRM_IPExtractGroupNameBasedOnTINNPI` (element `IPExtractGroupName`) unchanged; the Add Additional Groups submit chain is untouched.
**LWC:** `prmSimilarRecordsPanel` (placed here; code from US-2) · `prmTextElementOverrideForGroupSelection` (unchanged) · inherited through the address form: `prmSimilarLocationsPanel`, `prmLocationAddressTypeahead` (from US-3, US-4)
**Epic:** Stop duplicate groups and practice locations at entry (screen guard, all five forms)
**Depends on:** US-2 (PAR group panel + Gate 3 result), US-3 (location panel on the address form), US-4 (Address Line 1 typeahead)
**Relevant Requirements:** `Duplicate_Group_Check_Solution_Design.md` §3.2, §7.1, §7.8, §12 · `Duplicate_Group_Check_POC_Designer_Steps.md` Part B · `Practice_Location_Duplicate_Check_Solution_Design.md` §11.9, §11.14, §15 · old-epic US-6 host table (`Duplicate_Group_Prevention_User_Stories.md`), submit re-check and decision-log parts superseded

---

## Story

**As a** Credentialing Specialist,
**I want** Add Additional Groups to show me the same similar groups, similar practice locations and Address
Line 1 suggestions that I get on PAR,
**So that** I cannot create a duplicate group or location just because I added the group to an existing
practitioner instead of on the original PAR.

**Why it matters:** Add Additional Groups uses the same Group step and the same address form as PAR. If only
PAR is protected, duplicate creation simply moves to this form.

**Limitation (epic decision):** screen-level guard only — no submit re-check, no decision log, no database key.
A fail-open error, another channel, or two specialists entering the same group at once can still create a duplicate.

---

## Scope

| Flow | OmniScript | Affected Step / Block | Data Source |
|---|---|---|---|
| Add Additional Groups — group | `PRM/AddAdditionalGroups/English` v7 → new version | `PractionerGroup` → `GroupInformation` (repeat, `repeatLimit` 4) | `PRM_DuplicateMatchService` (read-only) |
| Add Additional Groups — locations | embedded `PRM/PractitionerParticipationAddressForm/English` (new version from US-3/US-4) | `PractitionerAddress` → `GroupAddressBlock` → `PrimaryOfficeAddressBlock` / `AdditionalAddress` | `PRM_LocationDuplicateMatchService` (read-only) |

**Built in this story:** the new Add Additional Groups version (group panel placed, `DuplicateAccountError`
retired), activated in the right order so it carries the new address form.
**Verified in this story, built elsewhere:** the location panel and typeahead on Add Additional Groups.
**Out of scope:** matching rules (US-1), any change to the address form itself (US-3/US-4/US-5), other forms,
accessibility and POC clean-up (US-10), submit re-check and decision log (epic decision).

---

## Current State (from codebase and QA, verified 2026-11-11)

### Add Additional Groups — QA active v7 (`[sf-id]`, last modified 2026-10-09)

Block `GroupInformation` (repeat, limit 4) carries the same group elements the panel needs, with the same names as PAR:

| Seq | Element | Type | Same as PAR v118? |
|---|---|---|---|
| 0 / 1 | `GroupNPI` / `GroupTaxId` | Text | Yes |
| 2 | `TextElemOverrideForGroupSelection` → `prmTextElementOverrideForGroupSelection` | Text Block override | Yes |
| 3, 4 | `pnc`, `NpiErrorBlock` | Formula, Text Block | Yes |
| 5 | `DelegatedGroupMessage` | Validation | Yes |
| 7 | `GroupTypeAhead` (child `IPExtractGroupName`) | Type Ahead Block | Yes — but its input is **`IsPNC = false` (hard-coded)**; PAR passes `%IsPNCGroup%` |
| 8 | `DuplicateAccountError` | Validation | Yes — same condition and message as PAR. **To retire.** |
| 9 | `TermedAccountError` | Validation | **AAG only.** Shows when `accountTermed = true`, no group selected, name typed: "You entered information for the terminated group. Please select a different group to proceed." |
| 12.4–34 | `GroupNPIType`, `SoloPractitionerValidation`, `UseAutoSelectedFacility`, formulas `SelectedAccountName`, `AccountSelected`, …, `CapitationSiteLogicLWC`, `RadiologyMessage`, `PhysicalNPIMessage`, `LabNPIMessage`, … | various | Mostly; several AAG-only elements (regression scope) |

Step `PractionerGroup` holds `GroupInformation`, `MultipleGroupNPIS`, `GroupsAssigned`, `RestrictionMessage`.
It has **no `IsPNCGroup` formula** — the panel's default PNC source reads `PractionerGroup:IsPNCGroup`, which is
blank here and so evaluates to "not PNC". That matches the type-ahead's hard-coded `IsPNC = false`, so no
attribute is needed.

The step at seq 7 embeds `PRM/PractitionerParticipationAddressForm/English` (Type `PRM`, Sub Type
`PractitionerParticipationAddressForm`, Language `English`) — the **same reference** PAR v118 uses at seq 36.

### Embedded address form — what Add Additional Groups gets today

| Address form | Active? | Location panel | Address Line 1 typeahead |
|---|---|---|---|
| `PractitionerParticipationAddressForm` **v61** (modified 2026-11-10 by Anil Kumar Thipireddy) | **Yes** — embedded by PAR v118, AAG v7 and the POC copy v1 | **No** | **No** |
| `PractitionerParticipationAddressFormLocPOC` v1 | Yes (POC copy, embedded by no live form) | `SimilarPrimaryLocations`, `SimilarAdditionalLocations` (Text Block overrides → `prmSimilarLocationsPanel`) | `PrimaryOfficeAddressLine1`, `AdditionalAddressLine1` (override → `prmLocationAddressTypeahead`) |

**So "inherited" is only true after US-3 and US-4 ship a new address-form version.** Today Add Additional Groups
shows neither location feature. Only three active OmniScripts embed the address form: PAR v118, Add Additional
Groups v7 and `PractitionerParticipationFormPOC` v1 — activating the new address form affects exactly these.

The location LWCs (via `prmLocationRowUtils`) read `PractionerGroup.GroupInformation[n]` (group NPI, selected
group) and `PractitionerAddress.GroupAddressBlock[n]` — node names Add Additional Groups shares with PAR, so the
components should resolve their row and group context unchanged. This is a source-level conclusion; it has not
been run on Add Additional Groups.

### In-flight work on the same OmniScript

Two other requirements also plan "Add Additional Groups v8" from v7:
`PAR_AddAdditionalGroups_PerSubmissionGroupCap_UserStory.md` (banner + `RestrictionMessage`) and
`PAR_OffCycle_SoloPractitioner_GroupJoin_Restriction_UserStory.md` (adds `PRM_ValidateTermedGroupAndPL` call).
Only one version can be active; these must be sequenced or combined.

---

## Acceptance Criteria

**AC-1 — Similar groups appear on each Add Additional Groups row**

**Given** a Credentialing Specialist is adding a group on Add Additional Groups and has entered a 9-digit Tax ID, a 10-digit NPI and is typing a group name without picking from the drop-down,
**When** they pause typing for about half a second,
**Then** a "Similar groups" section appears directly below Group Name for that row, with the same match cards, labels and reasons as on PAR.

**AC-2 — An exact match blocks Next until the existing group is used**

**Given** a Credentialing Specialist enters Tax ID [tax-id-C], NPI [npi] and "union general surgery." in a group row,
**When** they press Next without using the existing group,
**Then** they stay on the Group step with the message "This group already exists. Select "Use this group" to continue with the existing group.",
**And** no override is offered.

**AC-3 — "Use this group" behaves exactly like a manual pick on this form**

**Given** the panel shows a reusable existing group on Add Additional Groups,
**When** the Credentialing Specialist presses "Use this group",
**Then** Group Name shows the existing group, and the Group Selection window, automatic single-location selection or new-location path follows exactly as after picking that group from the drop-down,
**And** the information held for the row is identical to a manual pick of the same group.

**AC-4 — A close match warns but does not block**

**Given** a group row has only Probable matches,
**When** the Credentialing Specialist presses Next,
**Then** Next stays blocked for that row until they use one of the shown groups or mark the group "Not a duplicate" with a reason,
**And** after that they move on, and the reviewed warning stays visible on the row if they return to the Group step.

**AC-5 — A terminated exact match blocks with no Use button**

**Given** a Credentialing Specialist enters Tax ID [tax-id-B], NPI [npi] and "PCN Medical Group LLC",
**When** the panel finishes checking,
**Then** the group is shown as Confirmed and Terminated with no "Use this group" button,
**And** Next stays blocked for that row.

**AC-6 — The old exact-match warning no longer appears**

**Given** the new Add Additional Groups version is active,
**When** a Credentialing Specialist types a name that exactly matches an existing group under the same Tax ID,
**Then** the message "An existing Vendor Account with the same Tax ID exists, please select from the drop-down." never appears.

**AC-7 — Each of the five rows is checked on its own**

**Given** a Credentialing Specialist has filled all five group rows and only row 4 is a Confirmed duplicate,
**When** they press Next,
**Then** they are held on the Group step with the message on row 4 only,
**And** the other rows keep their own results.

**AC-8 — Similar locations appear on the address rows**

**Given** the new address form is live and a Credentialing Specialist on Add Additional Groups selected Meridian Surgical Associates (Tax ID [tax-id-F], NPI [npi]) and closed the location picker without choosing,
**When** they type "1945 Corlies Avenue", Neptune, New Jersey, 07753 on an additional address row,
**Then** location [vendor/location-no] (1945 Corlies Ave) is shown as a Confirmed match and Next is blocked with "This location already exists for this NPI and group. Use the existing location or change the address.",
**And** 1945 Corlies Ave Ste 453 is shown as a Probable match that does not block.

**AC-9 — "Use this location" fills the row with the existing location**

**Given** a Confirmed location match is shown on an Add Additional Groups address row,
**When** the Credentialing Specialist presses "Use this location",
**Then** the row becomes the existing location, read-only, and the block on Next is released,
**And** the information held for the row is the same as when that location is chosen in the Group Selection window.

**AC-10 — Address Line 1 suggests the group's existing locations**

**Given** the same Meridian set-up on Add Additional Groups,
**When** the Credentialing Specialist clicks into an additional row's Address Line 1 without typing,
**Then** all four Meridian locations are listed with the primary location first and "None of these — add a new location" last,
**And** a location already used on another row of this request is shown as "Already on this request" and cannot be chosen.

**AC-11 — Both checks fail open on this form**

**Given** the group check or the location check cannot complete within 8 seconds or returns an error on Add Additional Groups,
**When** the result is shown,
**Then** the specialist sees that the check could not run and that a duplicate may still be created,
**And** Next is not blocked by that check.

**AC-12 — Add Additional Groups otherwise works exactly as before**

**Given** the new Add Additional Groups version is active,
**When** a Credentialing Specialist adds an existing group picked from the drop-down, a genuinely new group, a delegated group, a terminated group, a solo-practitioner case and a radiology, lab or capitation group, and submits,
**Then** the Group Selection window, Change Group, the delegated, terminated, solo-practitioner, radiology, lab, physical-NPI, capitation and group-limit messages, and the records created at submit behave exactly as on v7.

---

## Technical Implementation (high-level)

No records are created or updated by this story (screen guard, zero DML; both panels' Apex is read-only), so
Pattern E field specifications are not needed.

| Component | Type | Change | AC ref |
|---|---|---|---|
| `PRM/AddAdditionalGroups/English` | New OmniScript version from **v7** via the OmniStudio designer (Create Version → Activate); never by writing `OmniProcessCompilation` | Step `PractionerGroup` → Block `GroupInformation`: add Text Block `SimilarGroups` directly below `GroupTypeAhead` (seq 7), block level, Text empty, **LWC Component Override** = `prmSimilarRecordsPanel`, no attributes. Set `DuplicateAccountError` (seq 8) inactive. Keep `TermedAccountError` (see CQ-2). Everything else unchanged. Cut from whatever AAG version is active at build time (CQ-1). | AC-1, AC-2, AC-6, AC-7 |
| Activation order | Release step | Activate the new address-form version (US-3/US-4) **first**, then activate this AAG version, then confirm in Preview that the address step shows the location panel and typeahead. LWC OmniScripts are believed to compile embedded reusable OmniScripts into the parent at activation, so an AAG version activated before the address form would not carry it; if the address form ships later, reactivate AAG (CQ-4). | AC-8, AC-10 |
| `prmSimilarRecordsPanel` | Existing LWC (US-2 version) | No code change. PNC defaults to "not PNC" here (no `IsPNCGroup` on this step), matching the type-ahead's hard-coded `IsPNC = false`. The panel's `sourceflow` default is the PAR name and Text Block overrides may not accept custom attributes, so its error-log entries from AAG would be labelled PAR (CQ-3). | AC-1–AC-5 |
| `prmSimilarLocationsPanel`, `prmLocationAddressTypeahead`, `prmLocationRowUtils` | Existing LWCs (US-3/US-4) | No change. Read `PractionerGroup.GroupInformation` and `PractitionerAddress.GroupAddressBlock`, which AAG shares. | AC-8–AC-11 |
| Group Gate 3 on AAG | QA proof | Repeat the US-2 Gate 3 diff on AAG (non-PNC only; AAG never passes PNC): panel "Use this group" vs drop-down pick, 1 / many / 0 locations, delegated group. Compare created records on one submit pair. | AC-3 |
| Location checks on AAG | QA proof | Run the location replay subset on AAG: L1–L4 and L6 (Confirmed block, Use this location, Clear after one-digit change, suite rules, denied location advisory) and T1–T6 (typeahead). Then the location hand-off parity diff (location design Gate 4) for one primary and one additional row. | AC-8–AC-10 |
| AAG regression | QA | AC-12 list, including `TermedAccountError`, `RestrictionMessage` / `GroupsAssigned`, `CapitationSiteLogicLWC`, `RadiologyMessage`, `LabNPIMessage`, `PhysicalNPIMessage`, `SoloPractitionerValidation`. Rollback = reactivate v7 (and the previous address form if needed). | AC-12 |

### What still needs testing on Add Additional Groups (beyond what PAR proves)

1. **Inheritance itself:** that the activated AAG version actually renders the new address form's location panel and typeahead (embedded-compile behaviour, CQ-4).
2. **Row alignment:** `GroupAddressBlock|n` lines up with `GroupInformation|n` when a specialist adds or removes group rows on AAG, so each location panel uses its own group's NPI.
3. **Group context on AAG:** the location panel and typeahead get the selected group and NPI when the group was chosen with "Use this group" (not only from the drop-down).
4. **Hand-off parity on AAG:** group (Gate 3) and location (location Gate 4) diffs, because AAG's downstream submit differs from PAR's.
5. **AAG-only elements** that react to the group NPI or terminated flag: `TermedAccountError`, `CapitationSiteLogicLWC`, the radiology / lab / physical-NPI messages, and `RestrictionMessage`.
6. **Five-row stress:** all five rows, mixed outcomes, per-row Next blocking for both panels.
7. **Previous / return navigation:** going back from the address step to the Group step and changing a group re-checks both the group row and its locations.

---

## Definition of done

- [ ] New AAG version (from the active version at build time) built in the designer with `SimilarGroups` after `GroupTypeAhead` and `DuplicateAccountError` inactive; activated in QA after the new address form; previous version kept for rollback.
- [ ] Preview of the activated AAG version shows the location panel and typeahead on primary and additional address rows (screenshot).
- [ ] Group Gate 3 diff on AAG and one submit-pair record comparison show no difference.
- [ ] Location replay L1–L4, L6 and T1–T6 pass on AAG; location hand-off diff passes for one primary and one additional row.
- [ ] All seven "still needs testing" items above are recorded as passed (or raised as defects).
- [ ] AAG regression (AC-12) passes; no new `PRM_ExceptionLog__c` entries from either matching service during the run.

---

## Clarification Questions (Before Implementation)

| # | Question | Recommendation | Default | Owner | Blocking? |
|---|---|---|---|---|---|
| 1 | Two other stories also plan AAG v8 from v7 (per-submission group cap; solo-practitioner/termed validation). Which ships first, or are they combined into one version? | Combine into one AAG version if they land in the same release; otherwise cut each from the latest active | Sequence | Release manager | Yes |
| 2 | AAG has `TermedAccountError` (exact-name terminated group) in addition to the panel's terminated card. Keep both, or retire it like `DuplicateAccountError`? | Keep for now — same outcome (blocked), different wording; review in the PO walkthrough (US-10) | Keep | Product Owner | No |
| 3 | The panel labels its error-log entries with the PAR form name; Text Block overrides may not take attributes. Accept, or derive the form name at runtime (small LWC change)? | Accept for this release — the label is used only in exception logs | Accept | Tech lead | No |
| 4 | Confirm in QA that an LWC OmniScript only picks up a new embedded address-form version after the parent is reactivated. | Verify on the first activation; if true, add "reactivate PAR and AAG after any address-form release" to the runbook | Assume reactivation needed | Developer | Yes (for release order) |
| 5 | Does AAG ever need the PNC path (the type-ahead hard-codes not-PNC)? | No — keep parity with the type-ahead | Not PNC | Product Owner | No |
| 6 | AAG's submit chain differs from PAR's. Is one created-record comparison per path (group, location) enough, or a full submit matrix? | One pair per path, since the panels change only JSON the existing pickers already write | One pair each | QA lead | No |

---

## Impact Analysis

| Component | Type | Impact Level | Description |
|---|---|---|---|
| `PRM/AddAdditionalGroups/English` | OmniScript | HIGH | New version; group panel added; one validation retired; must carry the new address form |
| `PRM/PractitionerParticipationAddressForm/English` | OmniScript | MEDIUM | Not edited here; its new version (US-3/US-4) reaches AAG through the embed |
| `prmTextElementOverrideForGroupSelection` | LWC | MEDIUM | Unchanged; triggered by the panel hand-off on AAG |
| `prmSimilarRecordsPanel`, `prmSimilarLocationsPanel`, `prmLocationAddressTypeahead` | LWC | LOW | Unchanged; configuration and verification only |
| AAG v8 stories (group cap, solo-practitioner) | Requirements | MEDIUM | Same OmniScript version slot |

---

## Estimated Effort

| Component | Change Type | Size | Points | Notes |
|---|---|---|---|---|
| AAG new version (place panel, retire validation) | OmniScript element | M | 2 | Same steps as PAR |
| Activation order and embed verification | Release / QA | S | 1 | CQ-4 |
| Group Gate 3 and group replay on AAG | QA proof | L | 3 | Non-PNC only |
| Location replay + typeahead + location hand-off diff on AAG | QA proof | L | 3 | Inherited features, AAG context |
| AAG regression incl. AAG-only elements | QA | L | 3 | AC-12 |
| Version coordination with the other AAG v8 stories | Release | S | 1 | CQ-1 |

**Total Estimated Effort:** 13 points — XXL (AI-estimated — validate with team)

**Remaining dev days:** about **3.5 developer-days** (OmniScript version and activation 0.75, group checks 0.75,
location checks 1.0, regression 0.75, coordination 0.25). No LWC or Apex build is counted: the group panel comes
from the POC and US-2, the location panel and typeahead from US-3/US-4. Add time if CQ-1 merges the other AAG
stories into this version.

---
---

# USER STORY 7: Off-Cycle Credentialing rollout — similar groups, similar locations and Address Line 1 typeahead

**Persona:** Credentialing Specialist
**Priority:** P1
**OmniScript:** `PRM/OffCycleCredentialing/English` — active **v64** in QA (`[sf-id]`, last modified 2026-10-08, 342 elements) → new version built in the OmniStudio designer. The group step and the address step are both **inline** in this OmniScript (no embedded address form).
**Integration Procedures:** None changed. Existing IPs on the touched steps stay as they are: `PRM_DuplicateAccountCheck` v4, `PRM_ValidateTermedGroupAndPL` v1, `PRM_PrepareOffCycleAddressScreen` v1, `PRM_DuplicateAddCheck` v4; the save IP `PRM_OffCycleRecordCreation` v22 is untouched.
**LWC:** `prmSimilarRecordsPanel` (placed here; small change, see Technical Implementation) · `prmSimilarLocationsPanel`, `prmLocationAddressTypeahead`, `prmLocationRowUtils` (from US-3/US-4; small change) · `prmGroupSelectionOffCycle` (unchanged picker)
**Apex:** None changed. `PRM_DuplicateMatchService`, `PRM_LocationDuplicateMatchService` are reused read-only.
**Epic:** Stop duplicate groups and practice locations at entry (screen guard, all five forms)
**Depends on:** US-2 (group panel + group Gate 3 result), US-3 (location panel), US-4 (Address Line 1 typeahead)
**Relevant Requirements:** `Duplicate_Group_Check_Solution_Design.md` §3.2, §7.1, §7.8, §12 · `Practice_Location_Duplicate_Check_Solution_Design.md` §8.5, §11.9, §11.10, §15 · old-epic US-6 host table (`Duplicate_Group_Prevention_User_Stories.md`), whose submit re-check and decision-log parts are superseded

---

## Story

**As a** Credentialing Specialist,
**I want** Off-Cycle Credentialing to show me similar groups, similar practice locations and Address Line 1
suggestions when I set up a new region or new state,
**So that** I reuse the group and locations that already exist instead of creating a second copy outside the
PAR cycle.

**Why it matters:** Off-Cycle is the second way to bring a practitioner into a new group or location. If only
PAR is guarded, duplicate creation moves to Off-Cycle. Off-Cycle already has an old exact-name Tax ID check and
an old address check; this story replaces the gap between them (near-miss names, near-miss addresses) with the
same panels PAR uses.

**Limitation (epic decision):** screen-level guard only — no submit re-check, no decision log, no database key.
A fail-open error, another channel, or two specialists entering the same group at once can still create a duplicate.

---

## Scope

| Flow | OmniScript | Affected Step / Block | Data Source |
|---|---|---|---|
| Off-Cycle — group | `PRM/OffCycleCredentialing/English` v64 → new version | Step `PractitionerGroup` ("New Region/New State") → Block `GroupInformation` (**single, not a repeat**) | `PRM_DuplicateMatchService` (read-only) |
| Off-Cycle — locations | same OmniScript, inline step | Step `PractitionerAddress` ("Add/Select Addresses") → `GroupAddressBlock` (**single**) → primary address elements; `AdditionalAddress` (**repeat**) | `PRM_LocationDuplicateMatchService` (read-only) |

**Built in this story:** the new Off-Cycle version (group panel, two location panels, two Address Line 1
typeaheads), plus the small LWC changes that let the panels read Off-Cycle's group node.
**Out of scope:** matching rules and threshold (US-1), the panels' own behaviour (US-2/US-3/US-4), Off-Cycle
request types other than New Region / New State (they never show the group or address step), the address
validation step and Precisely, submit re-check and decision log (epic decision).

---

## Current State (from codebase and QA, verified 2026-11-11)

### Group step — `PractitionerGroup` → `GroupInformation` (v64)

The step only shows when `HideInformationCollection <> true` **and** the request is `NewRegion = 'New Region'`
or `NewState = 'New State'`. So the guard only ever runs for those two Off-Cycle request types.

| Order | Element | Type | Note |
|---|---|---|---|
| 1 | `NewGroup` | Radio "New Group?" Yes / No, required | **Off-Cycle only.** Only drives `SetErrorsNoGroupSelected` and two address-step validations; the type-ahead is shown either way |
| 2–3 | `TextBlock10`, `LineBreak2` | display | |
| 4 / 5 | `GroupNPI` ("Group NPI") / `GroupTaxId` ("Group Tax ID") | Text | Same names as PAR |
| 6 | `TextElemOverrideForGroupSelection` → **`prmGroupSelectionOffCycle`** | Text Block override | Off-Cycle picker (not PAR's) |
| 7 | `GroupTypeAhead` ("Group Name", key `AccountName`) | Type Ahead Block | Child Remote Action `GetUniqueGroupsForTaxId` → `PRM_OmniUtils.getGroupDataForTaxId`, input **Tax ID only** |
| 8–9 | `TextBlock14` (inactive), `TextBlock15` | display | PNC message |
| 10 | `TBDelegatedMessage` | Text Block | Shows when `IsGroupDelegated = true` |
| 11+ | `AutoSelectedAddress`, `SoloPractitionerValidation`, `UseAutoSelectedFacility`, formulas `FormulaExistingGroupSelected`, `AccountSelected` (`%GroupInformation\|n:GroupTypeAhead-Block:ExistingGroupId%`), `Group`, …, `PrimaryGroupSpecialty`, `GroupTelehealthQuestion`, `PracticeType`, `AuthorizedSignerForGroupContact`, `PrmGenericErrorScreen` | various | Regression scope |

Actions after the step, in order (all active):

| Action | What it does today | Relationship to the new panel |
|---|---|---|
| `SetErrorsDelegatedGroup` | Blocks Next when `IsGroupDelegated = true` | Keep — same as PAR's delegated handling (group design AC-20) |
| `IPValidateTermedGroup` → `PRM_ValidateTermedGroupAndPL`, `SetErrorsTermedGroup` | Terminated group check | Keep |
| `ValidateDuplicateAccount` → IP `PRM_DuplicateAccountCheck` v4 | Returns **two** flags: `DupAccError` (existing account with this name and Tax ID) and `DupPPLError` (practitioner already at the selected location) | Keep the IP — `DupPPLError` still needed |
| `SetErrorsDuplicateAccount` | On `DupAccError`, error on `GroupTaxId`: "An existing Vendor Account with the same Tax ID exists, please select from the drop-down." | **Off-Cycle's version of PAR's `DuplicateAccountError` → retire (CQ-1)** |
| `SetErrorsDuplicatePPL` | On `DupPPLError`, error on `GroupNPI`: "Practitioner is already associated at the selected practice location" | Keep — different rule |
| `SetErrorsNoGroupSelected` | "New Group?" = No, Tax ID entered, no group picked, not terminated → same Vendor Account message | Keep — forces a pick when the specialist says the group exists |
| `SetErrorsWhenPracTrueandAccFalse`, `ValidateGroupNPI`/`SetErrorsGroupNPI`, `SVRunAddressIP` | PNC mismatch, NPI validation | Keep |
| `PRM_PrepareAddressScreenData` → IP `PRM_PrepareOffCycleAddressScreen` v1 | Builds the address screen (sends `PractitionerGroup`, received as node `PractionerGroup` inside the IP) | Keep |

### Address step — `PractitionerAddress` (v64, inline)

Shows when `PractitionerGroup <> null`. `GroupAddressBlock` is **not** a repeat (one object); only
`AdditionalAddress` repeats.

- Primary elements: `PrimaryPracticeName`, `PrimaryPrimaryPractice` (Radio), `ConceirgePracticeQuestionOffcycle`,
  `PrimaryAddressTelehealthOnly`, `PrimaryOfficeAddressLine1/2`, `PrimaryOfficeAddressCity`, `PrimaryOfficeAddressState`,
  `PrimaryOfficeAddressCountry` (Select "Primary Office County"), `PrimaryOfficeZip`, `PrimaryOfficeZipFour`,
  `PrimaryOfficePhone`, `PrimaryPhoneExtension`, `PrimaryOfficeFax`, `VendorTypeOffCycle`, …
- Additional row: `AdditionalAddressPracticeName`, `AdditionalPrimaryPractice`, `AdditionalConceirgeQuestion`,
  `AdditionalAddTelehealthOnly`, `AdditionalAddressLine1/2`, `…City/State/County/Zip/ZipPlusFour/Phone/PhoneExtension/Fax`, …
- **No `PrimaryOfficeAddressNPI` and no `AdditionalAddressNPI`.** Every row's NPI is the group NPI.
- After the step: `IntegrationProcedureAction1` (label "DuplicateAddressCheck") → `PRM_DuplicateAddCheck` v4 — **active
  on Off-Cycle** (it is inactive on the Delegated form); then `PRM_OffCyclePreciselyAPI`, `SetAddZip`, step
  `AddressValidation` (its `AdditionalAddressblock` is inactive), `SetAddresses1–6`, `IPValidateTermedAddress`/`SetErrorTermedPL`.

### The pickers and type-ahead (source)

- `prmGroupSelectionOffCycle` reads `PractitionerGroup.GroupInformation` as a single object. When NPI, Tax ID and
  `GroupTypeAhead-Block.ExistingGroupId` are all set and one of them changed, it calls
  `PRM_OffCycleProviderSearch.getOffcycleProviderSearch(NPI, TaxID, GroupId)` and writes `IsGroupDelegated`,
  `SingleMatchFound`, `PrimaryFacilityDetails`, `AdditionalFacilityDetails`, `ExistingGroupSelected`, `newPracLoc`,
  `GroupPracticeType`, specialties, `AccountId`, `ExistingGroupData`, mailing and billing addresses. Maximum 10
  additional locations. It clears `GroupTypeAhead-Block` when Tax ID or NPI changes.
- `PRM_OmniUtils.getGroupDataForTaxId` returns `ExistingGroupId`, `PNC`, `CaseManagerNumber`, `TINID`,
  `CaseManagerId`, `Pending`, `AccountName`, `ExistingGroupIsActive`, `ExistingGroupEffFrom`, `IsActive` —
  **the same keys** the panel's "Use this group" payload writes (`PRM_DuplicateMatchService.buildSelectionPayload`). The
  group hand-off is therefore expected to need no new keys.

### Off-Cycle vs PAR — what drives the effort

| Aspect | PAR v118 (+ address form v61) | Off-Cycle v64 | Consequence |
|---|---|---|---|
| Group step node | `PractionerGroup` | **`PractitionerGroup`** | The group panel defaults to `PractionerGroup`, and `prmLocationRowUtils` **hard-codes** `PractionerGroup` (group NPI, selected group, group-info writes). On Off-Cycle, as built, the location panel and typeahead would find no group and stay idle, and "Use this location" would write group details to a node Off-Cycle does not read. **Code change needed** |
| Group block | Repeat, limit 4 (5 rows) | Single | Panel already handles object or array; one row only |
| "Is this new?" signal | None | "New Group?" Yes / No | Show the panel only for Yes (CQ-2) |
| Picker | `prmTextElementOverrideForGroupSelection` | `prmGroupSelectionOffCycle` (own Apex, max 10) | Group Gate 3 must be re-proved against this picker |
| Type-ahead source | IP, Tax ID + NPI + PNC | Remote Action, Tax ID only | Same payload keys as the panel |
| PNC | Step formula `IsPNCGroup` | No `IsPNCGroup`; PNC is practitioner level and the type-ahead passes none | Panel defaults to "not PNC", matching the type-ahead |
| Old exact-name check | Validation `DuplicateAccountError` | Set Errors `SetErrorsDuplicateAccount` after IP `PRM_DuplicateAccountCheck` | Retire only the Set Errors; the IP also feeds `DupPPLError` |
| Address form | Embedded reusable form | **Inline** step | Built here, not inherited; no embed-activation order |
| Address primary block | Repeat (one per group row) | Single object | Row utils already read object or array |
| Row NPI | `PrimaryOfficeAddressNPI` / `AdditionalAddressNPI`, fallback group NPI | None — always group NPI | Utils' fallback covers it |
| County key | `PrimaryOfficeAddressCountry` / `AdditionalAddressCounty` | Same | No hand-off change |
| Old address check | `PRM_DuplicateAddCheck` | `PRM_DuplicateAddCheck` active after the step | Overlap with the new location panel (CQ-3) |

`sf_deps.py callers` shows `prmLocationRowUtils` is used only by `prmSimilarLocationsPanel` and
`prmLocationAddressTypeahead`; the org index cannot see OmniScript LWC overrides, so placement was confirmed
from `OmniProcessElement` (SOQL archive Query 16–17).

---

## Acceptance Criteria

**AC-1 — Similar groups appear when the specialist says the group is new**

**Given** a Credentialing Specialist is on the New Region / New State group step, answers "New Group?" with Yes, enters a 9-digit Tax ID and a 10-digit NPI and is typing a group name,
**When** they pause typing for about half a second,
**Then** a "Similar groups" section appears directly below Group Name, with the same match cards, labels and reasons as on PAR.

**AC-2 — The section does not appear when the specialist says the group exists**

**Given** a Credentialing Specialist answers "New Group?" with No,
**When** they enter the Tax ID and NPI,
**Then** no "Similar groups" section is shown,
**And** they must still pick the existing group from the drop-down before moving on, as today.

**AC-3 — An exact match blocks Next until the existing group is used**

**Given** a Credentialing Specialist answered Yes and typed a name, Tax ID and NPI that exactly match an existing group,
**When** they press Next without using the existing group,
**Then** they stay on the group step with the message "This group already exists. Select "Use this group" to continue with the existing group.",
**And** no override is offered.

**AC-4 — "Use this group" behaves exactly like a manual pick on Off-Cycle**

**Given** the panel shows a reusable existing group,
**When** the Credentialing Specialist presses "Use this group",
**Then** Group Name shows the existing group, and the Off-Cycle group selection window, automatic single-location selection or new-location path follows exactly as after picking that group from the drop-down,
**And** the information held for the request is identical to a manual pick of the same group.

**AC-5 — A close match warns but does not block**

**Given** the group has only Probable matches (80% name similarity or more, or the same group, NPI and address under a different practice name),
**When** the Credentialing Specialist presses Next,
**Then** Next stays blocked until they use one of the shown groups or mark the group "Not a duplicate" with a reason,
**And** after that they move on, the reviewed warning stays visible if they return to the group step, and the "Not a duplicate" choice is remembered only for this request.

**AC-6 — The old Tax ID warning no longer appears for a new group**

**Given** the new Off-Cycle version is active and the specialist answered Yes,
**When** they type a name that exactly matches an existing group under the same Tax ID and press Next,
**Then** the message "An existing Vendor Account with the same Tax ID exists, please select from the drop-down." does not appear, and the "Similar groups" block from AC-3 applies instead.

**AC-7 — Existing Off-Cycle group rules still apply**

**Given** the new Off-Cycle version is active,
**When** the specialist picks or uses a delegated group, a terminated group, a group where the practitioner is already at the selected location, or a group whose PNC setting conflicts with the practitioner,
**Then** the same Off-Cycle messages as today appear and stop them as today.

**AC-8 — Similar locations appear on the primary address and on each additional address**

**Given** a Credentialing Specialist selected an existing group on the group step and closed the location picker without choosing a location,
**When** they enter on the address step an address that matches one of that group's current locations for the group NPI,
**Then** the location is shown as a Confirmed match under that address, and Next is blocked with "This location already exists for this NPI and group. Use the existing location or change the address.",
**And** a near-miss address (for example, the same street with a different suite) is shown as a Probable match that does not block.

**AC-9 — "Use this location" fills the address with the existing location**

**Given** a Confirmed location match is shown on the primary or an additional address,
**When** the Credentialing Specialist presses "Use this location",
**Then** that address becomes the existing location, read-only, and the block on Next is released,
**And** the information held for that address is the same as when the location is chosen in the Off-Cycle group selection window.

**AC-10 — Address Line 1 suggests the selected group's existing locations**

**Given** a Credentialing Specialist selected an existing group,
**When** they click into Address Line 1 on the primary or an additional address without typing,
**Then** the group's current locations are listed with the primary location first and "None of these — add a new location" last,
**And** a location already used on another address of this request is shown as "Already on this request" and cannot be chosen.

**AC-11 — A brand-new group gets no location suggestions**

**Given** the specialist is creating a genuinely new group (no existing group selected),
**When** they reach the address step,
**Then** no similar-location section and no Address Line 1 suggestions are shown, and they type the address as today.

**AC-12 — Both checks fail open**

**Given** the group check or the location check cannot complete within 8 seconds or returns an error on Off-Cycle,
**When** the result is shown,
**Then** the specialist sees that the check could not run and that a duplicate may still be created,
**And** Next is not blocked by that check.

**AC-13 — Off-Cycle otherwise works exactly as before**

**Given** the new Off-Cycle version is active,
**When** a Credentialing Specialist runs New Region and New State requests with an existing group picked from the drop-down, a genuinely new group, a delegated group, a terminated group and location, a solo-practitioner case and a PNC practitioner, and submits,
**Then** the group selection window, the existing Off-Cycle messages, address validation and the records created at submit behave exactly as on v64,
**And** Off-Cycle request types that never show the group step are unaffected.

---

## Technical Implementation (high-level)

No records are created or updated by this story (screen guard, zero DML; both matching services are read-only),
so Pattern E field specifications are not needed.

| Component | Type | Change | AC ref |
|---|---|---|---|
| `prmSimilarRecordsPanel` | Existing LWC (US-2 version) — small change | Resolve the step and block from the element's own JSON path (`PractitionerGroup:GroupInformation:…`) when no attribute is given, falling back to today's `PractionerGroup` default. Needed because Text Block overrides may not accept custom attributes (US-6 CQ-3). No matching or payload change. Jest for both node names. | AC-1, AC-3, AC-4 |
| `prmLocationRowUtils` (+ `prmSimilarLocationsPanel`, `prmLocationAddressTypeahead` callers) | Existing LWC module (US-3/US-4) — small change | Read and write the group node as whichever of `PractionerGroup` / `PractitionerGroup` exists in the data (`readGroupInfo`, `buildOtherRows`, `groupInfoPatch`). Address node `PractitionerAddress.GroupAddressBlock` and single-object handling already work. Jest: Off-Cycle shape (single group, single primary block, no row NPI → group NPI). | AC-8–AC-11 |
| `PRM/OffCycleCredentialing/English` — group step | New OmniScript version from **v64** via the OmniStudio designer (Create Version → Activate); never by writing `OmniProcessCompilation` | Block `GroupInformation`: add Text Block `SimilarGroups` directly below `GroupTypeAhead`, Text empty, **LWC Component Override** = `prmSimilarRecordsPanel`, conditional view `NewGroup = 'Yes'`. Set `SetErrorsDuplicateAccount` inactive (keep `ValidateDuplicateAccount`, `SetErrorsDuplicatePPL`, `SetErrorsNoGroupSelected`, delegated, termed, PNC actions). | AC-1–AC-7 |
| `PRM/OffCycleCredentialing/English` — address step | Same new version | `GroupAddressBlock`: Text Block `SimilarPrimaryLocations` → `prmSimilarLocationsPanel` after the primary address elements; `PrimaryOfficeAddressLine1` gets LWC override `prmLocationAddressTypeahead`. `AdditionalAddress`: `SimilarAdditionalLocations` → `prmSimilarLocationsPanel`; `AdditionalAddressLine1` → `prmLocationAddressTypeahead`. Same placement as the US-3/US-4 address-form version. Keep `IntegrationProcedureAction1` (`PRM_DuplicateAddCheck`) per CQ-3. | AC-8–AC-11 |
| `prmGroupSelectionOffCycle`, `PRM_OffCycleProviderSearch`, `PRM_OmniUtils.getGroupDataForTaxId` | Existing | No change. | AC-4, AC-9 |
| Group Gate 3 on Off-Cycle | QA proof | Panel "Use this group" vs drop-down pick on the Off-Cycle picker: 1 / many / 0 locations, delegated group, PNC practitioner. Diff the request data, then one submit pair through `PRM_OffCycleRecordCreation`. | AC-4, AC-7 |
| Location Gate 4 on Off-Cycle | QA proof | "Use this location" vs choosing the same location in the Off-Cycle picker, for the primary and one additional address. Expected gap to check: the Off-Cycle picker writes the same `GroupInformation` flags (`ExistingGroupSelected`, `newPracLoc`, `IsPrimaryPracticeSelected`, `PrimaryFacilityDetails`) the location service writes; confirm nothing Off-Cycle-only (concierge, telehealth, vendor type, primary-practice radio) is left blank. Then location replay L1–L4, L6 and T1–T6. | AC-8–AC-10 |
| Off-Cycle regression | QA | AC-13 list. Rollback = reactivate v64. | AC-13 |

### What still needs testing on Off-Cycle (beyond what PAR proves)

1. **Node name:** both location LWCs see the selected group and NPI on `PractitionerGroup`, and "Use this location" updates the group step data Off-Cycle reads.
2. **Single blocks:** the panels read and write a single `GroupInformation` object and a single `GroupAddressBlock` object without turning them into lists the save IP does not expect.
3. **"New Group?" interplay:** Yes + "Use this group" leaves a request with "New Group?" = Yes and an existing group selected. Confirm the two address-step validations that read "New Group?" and the save IP treat it like a drop-down pick under Yes today.
4. **Old checks alongside new ones:** `SetErrorsDuplicatePPL`, `SetErrorsNoGroupSelected` and `PRM_DuplicateAddCheck` do not contradict the panels' result on the same entry.
5. **Return navigation:** going back from the address step and changing the group or "New Group?" answer re-checks the group and clears stale location results (`prmGroupSelectionOffCycle` empties `PractitionerAddress` on a group change).

---

## Definition of done

- [ ] `prmSimilarRecordsPanel` and `prmLocationRowUtils` changes merged with Jest covering both group node names; existing PAR/AAG Jest still green.
- [ ] New Off-Cycle version (from the active version at build time) built in the designer with the group panel (Yes only), two location panels, two Address Line 1 typeaheads, `SetErrorsDuplicateAccount` inactive; activated in QA; v64 kept for rollback.
- [ ] Group Gate 3 and location Gate 4 diffs on Off-Cycle show no difference; one submit pair per path compared.
- [ ] Location replay L1–L4, L6 and T1–T6 pass on Off-Cycle.
- [ ] All five "still needs testing" items recorded as passed (or raised as defects).
- [ ] Off-Cycle regression (AC-13) passes; no new `PRM_ExceptionLog__c` entries from either matching service during the run.

---

## Clarification Questions (Before Implementation)

| # | Question | Recommendation | Default | Owner | Blocking? |
|---|---|---|---|---|---|
| 1 | Retire `SetErrorsDuplicateAccount` (Off-Cycle's exact-name Tax ID message) as PAR retires `DuplicateAccountError`? The IP behind it must stay because it also drives `SetErrorsDuplicatePPL`. | Yes — retire the Set Errors only; keep the IP and the PPL message | Retire Set Errors | Product Owner | Yes |
| 2 | Show the group panel only when "New Group?" = Yes? (With No, `SetErrorsNoGroupSelected` already forces a pick.) | Yes only | Yes only | Product Owner | No |
| 3 | `PRM_DuplicateAddCheck` runs after the Off-Cycle address step today. Keep it next to the new location panel, or retire it? Its matching rule is not the same as the panel's. | Keep for this release; compare both on the replay set and decide in the PO walkthrough (US-10) | Keep | Product Owner | No |
| 4 | Is changing the two shared LWCs (step from JSON path; group node either spelling) acceptable, or should Off-Cycle get its own wrapper components? | Change the shared code — two small, Jest-covered fallbacks; PAR behaviour unchanged | Shared change | Tech lead | Yes |
| 5 | Other in-flight stories also cut new Off-Cycle versions (for example `PAR_OffCycle_SoloPractitioner_GroupJoin_Restriction_UserStory.md`). Which ships first, or combine? | Combine if same release; otherwise cut from the latest active | Sequence | Release manager | Yes |
| 6 | Should the guard also run on Off-Cycle request types that never show the group step? | No — they never create a group or location | No | Product Owner | No |
| 7 | The panel labels exception-log entries with the PAR form name. Derive it from the OmniScript at runtime? | Accept for this release (same as US-6 CQ-3) | Accept | Tech lead | No |

---

## Impact Analysis

| Component | Type | Impact Level | Description |
|---|---|---|---|
| `PRM/OffCycleCredentialing/English` | OmniScript | HIGH | New version; three panels and two typeaheads added; one Set Errors retired |
| `prmLocationRowUtils` | LWC module | MEDIUM | Shared with PAR / AAG; fallback for the second group node name |
| `prmSimilarRecordsPanel` | LWC | MEDIUM | Shared with PAR / AAG; step derived from JSON path |
| `prmGroupSelectionOffCycle` | LWC | MEDIUM | Unchanged; triggered by the panel hand-off |
| `PRM_DuplicateAccountCheck`, `PRM_DuplicateAddCheck` | IP | LOW | Unchanged; one consumer action retired |
| `PRM_OffCycleRecordCreation` | IP | LOW | Unchanged; covered by the submit-pair comparison |

---

## Estimated Effort

| Component | Change Type | Size | Points | Notes |
|---|---|---|---|---|
| Row utils + location LWCs: group node fallback, Jest | LWC | L | 3 | Hard-coded `PractionerGroup` today |
| Group panel: step from JSON path, Jest | LWC | S | 1 | Attribute-free |
| Off-Cycle group step: panel (Yes only), retire Set Errors | OmniScript element | M | 2 | CQ-1, CQ-2 |
| Off-Cycle address step: 2 location panels, 2 typeaheads | OmniScript element | L | 3 | Inline, not inherited |
| Group Gate 3 + location Gate 4 on Off-Cycle picker | QA proof | L | 3 | Own picker and save IP |
| Coexistence with existing Off-Cycle checks | QA | M | 2 | Delegated, termed, PPL, PNC, old address check |
| Off-Cycle regression + replay | QA | L | 3 | AC-13 |

**Total Estimated Effort:** 17 points — XXL (AI-estimated — validate with team)

**Remaining dev days:** about **4.5 developer-days** (LWC fallbacks + Jest 1.0, OmniScript version 1.0, Gate 3/4
proofs 1.25, coexistence and regression 1.25). The matching services, the three panels' behaviour and the
location hand-off come from the POC, US-2, US-3 and US-4 and are not rebuilt; only the Off-Cycle node name and
inline placement are new.

---
---

# USER STORY 8: Delegated Practitioner Creation rollout — similar groups, similar locations and Address Line 1 typeahead

**Persona:** Credentialing Specialist
**Priority:** P1
**OmniScript:** `PRM/PractitionerCreation/English` — active **v27** in QA (`[sf-id]`, last modified 2026-08-11, 225 elements), **Delegated Credentialing branch only** → new version. Embeds `PRM/DelegatedPractitionerAddressForm/English` — active **v12** (`[sf-id]`, last modified 2026-09-11, 126 elements) → new version. v27 is the **only** active OmniScript that embeds the Delegated address form.
**Integration Procedures:** None changed. Type-ahead Remote Action `PRM_PractitionerCreationUtility.getGroupData` unchanged; save IP `PRM_DelegatedPractitionerCreation` v8 untouched.
**LWC:** `prmSimilarRecordsPanel` (placed here) · `prmSimilarLocationsPanel`, `prmLocationAddressTypeahead`, `prmLocationRowUtils` (from US-3/US-4; pass the Delegated mode) · `prmTextElementOverrideForDelegatedCred` (unchanged picker)
**Apex:** `PRM_LocationDuplicateMatchService` (Delegated reuse rule and hand-off), `PRM_DuplicateMatchService` (Delegated "Use this group" payload) — both stay read-only
**Epic:** Stop duplicate groups and practice locations at entry (screen guard, all five forms)
**Depends on:** US-2 (group panel + group Gate 3 result), US-3 (location panel), US-4 (Address Line 1 typeahead)
**Relevant Requirements:** `Duplicate_Group_Check_Solution_Design.md` P-3 (line 868), §7.8 · `Duplicate_Group_Check_POC_Developer_Spec.md` rule 12, AC-20 · `Practice_Location_Duplicate_Check_Solution_Design.md` §8.5, §11.9, §11.10, §15, CQ-11 · old-epic US-6 host table (`Duplicate_Group_Prevention_User_Stories.md`), whose submit re-check and decision-log parts are superseded

---

## Story

**As a** Credentialing Specialist working delegated credentialing,
**I want** the Delegated Practitioner Creation form to show me similar groups, similar delegated practice
locations and Address Line 1 suggestions,
**So that** I attach the practitioner to the delegated group and location that already exist instead of creating
a second copy.

**Why it matters:** the Delegated branch has **no duplicate check of any kind** on its group step today, and the
old address check on its address form is switched off. It is the least protected entry point in the epic.

**Limitation (epic decision):** screen-level guard only — no submit re-check, no decision log, no database key.
A fail-open error, another channel, or two specialists entering the same group at once can still create a duplicate.

---

## Scope

| Flow | OmniScript | Affected Step / Block | Data Source |
|---|---|---|---|
| Delegated — group | `PRM/PractitionerCreation/English` v27 → new version | Step `PractionerGroup` ("Group", shown for Delegated Credentialing) → Block `GroupInformation` (**single**) | `PRM_DuplicateMatchService` (read-only) |
| Delegated — locations | embedded `PRM/DelegatedPractitionerAddressForm/English` v12 → new version | Step `PractitionerAddress` → `GroupAddressBlock` (**repeat**, one row in practice) → primary address elements; `AdditionalAddress` (**repeat**) | `PRM_LocationDuplicateMatchService` (read-only, Delegated mode) |

**Built in this story:** the P-3 decision for this host (below), the Delegated reuse rule and hand-off in the
location service, the Delegated "Use this group" payload, and new versions of both OmniScripts.
**Out of scope:** the IBC Professional Staff branch (step `Group`, type-ahead `PracticeLocationName`) — it links
existing facilities only and is not touched; matching rules and threshold (US-1); submit re-check and decision
log (epic decision); the async intake cutover itself (CQ-6).

---

## P-3 resolved for the Delegated host

The brief states that today's matching excludes delegated groups and delegated or Facility locations. The code
says something narrower:

| Question | What the code does today (verified) | Decision for the Delegated host |
|---|---|---|
| Are delegated-only groups candidates? | **Yes, already.** `PRM_DuplicateCandidateSelector` excludes only Administrative, error and NCPDP accounts; there is no delegated filter in the group selector or service. This follows Developer Spec rule 12 ("never filter a Confirmed or Probable candidate because it is delegated") and contradicts Solution Design P-3. | Keep as is. Delegated groups are exactly what this host needs. On PAR / AAG / Off-Cycle the existing delegated-group messages still stop the specialist after the pick (group AC-20). |
| Are delegated / Facility locations candidates? | **Shown but never reusable.** `PRM_LocationCandidateSelector` does not exclude them; `PRM_LocationDuplicateMatchService.reuseReason()` marks a delegated location "Delegated location — not available for this request" and a Facility-classification location "Facility classification — select it from the Group step". | **Invert on this host.** The Delegated picker (`PRM_PractitionerCreationHelper.getPracticeLocation`) offers **only** locations with an active Delegated info code, including Facility-classification locations billed on the professional claim form. The location guard must offer the same set as reusable here, and show every other match with a reason. This needs an Apex change, not configuration. |
| What does a matching location that is **not** delegated do on this host? | Not offered by the Delegated picker today. | Shown as a Confirmed match with the reason "Not a delegated location — not available for delegated credentialing", no "Use this location", **advisory (does not block)**, the same way other not-reusable matches behave. Product Owner to confirm (CQ-1). |
| Which "delegated" signal? | Picker reads the live info code; the location service reads the `PRM_IsDelegated__c` flag. QA drift: 101,349 active locations flagged vs 101,257 with an active Delegated info code — 19 have the code without the flag, 111 have the flag without the code. | Use the **live active Delegated info code** on this host so the guard and the picker always agree. |

---

## Current State (from codebase and QA, verified 2026-11-11)

### Group step — `PractionerGroup` → `GroupInformation` (PractitionerCreation v27)

Shown when `PractitionerCreation = 'Delegated Credentialing'`. Block `GroupInformation` is **not** a repeat
(a leftover `repeatLimit` 4 and a step formula `MultipleGroupNPIS` that references row 2 remain from an older design).

| Element | Type | Note |
|---|---|---|
| `IgnoreText` | display | |
| `GroupNPI` ("Practice Location NPI") / `GroupTaxId` ("Tax ID") | Text | Same names as PAR, different labels |
| `TextBlock1` | Text Block | Invalid NPI message |
| `prmTextElementOverrideForDelegatedCred` | Text Block override → `prmTextElementOverrideForDelegatedCred` | Element is active; its property set carries `"active": false` (CQ-5) |
| `pnc` | Formula | |
| `GroupTypeAhead` ("Account Name", key **`GroupName`**, edit mode on) | Type Ahead Block | Child Remote Action `GetUniqueGroupsForNPITaxId` → `PRM_PractitionerCreationUtility.getGroupData(NPI, TaxId)` → `PRM_PractitionerCreationHelper.getUniqueAccountForNPITaxId` |
| `FormulaExistingGroupSelected`, `FormulaExistingaccountselected`, `SelectedAccountName` (`GroupTypeAhead-Block:GroupTypeAhead`), `FormulaAdditionalLocationsSelected`, `AccountSelected` (`…ExistingGroupId`), `FormulaIsPrimaryPracticeSelected` | Formulas | |
| `PrimaryGroupSpecialty`, `AdditionalSpecialityTextBlock`, `FormulaGroupSpecialtyValdiation1` | various | |
| `ExistingGroupNPIId` | Formula | `%GroupTypeAhead-Block:ExistingGroupNPIId\|n%` — **a type-ahead key the panel does not write today** |

After the step: `SE_InvalidNPI` (inactive), `SetErrorsNoDelegated` (inactive — "None of the practice locations
associated with the provided NPI and Tax ID are delegated."), `SetValues1`, `SetErrorsGroupSpecialty`,
`PRMGetNPIDetails` (`PRM_GetMultipleNPIDetails`), `SetErrorsGroupStep`, then the embedded
`DelegatedPractitionerAddressForm`, `AssignPayerNetworksToHCF`, …, `IP_RecordCreation`. **No duplicate-account
check exists on this step.**

The type-ahead lists a group only if it has an active Employer Identification Number matching the Tax ID **and**
an active practice location on the entered NPI (not NCPDP; Professional not billed UB, or Facility billed on
the professional claim form). It returns `GroupId`, `ExistingGroupId`, `TINID`, `ExistingGroupNPIId`,
`GroupName`, `NpiType`.

### Delegated picker — `prmTextElementOverrideForDelegatedCred`

Reads `PractionerGroup.GroupInformation` (handles a single block). When NPI, Tax ID and `ExistingGroupId` are set
and changed it calls `PRM_PractitionerCreationHelper.getPracticeLocation(accountId, npi)`, which returns **only**
locations with an active Delegated info code (plus the group's primary location for its address), sets
`InfoCodeType = 'Delegated'`, and adds assistive-aid data per location (`SelectedCapabilities`,
`CapabilitiesAtLocationAPI`, `OldCapabilities`, `AssistiveAidsId`, `ShowInDirectory`). Maximum 15 additional
locations. No group-level delegated block — on this host a delegated group is the expected case.

### Address form — `DelegatedPractitionerAddressForm` v12

`SV_ComingFromGroupScreen`, `PRM_PrepareAddressScreenData` (FlowType `DelegatedPractitioner`), then step
`PractitionerAddress`:

- `GroupAddressBlock` (repeat; one row because the group block is single). Primary elements:
  `existingroupselected`, `existingAccountSelectedFrml`, `PrimaryOfficeAddressNPI` (default the group NPI; shown
  only for an existing group whose location was not selected), `Npierror`, `primaryNPIValid`, `isNPIValidated`,
  `PrimaryPracticeName`, `DoingBusinessAsName`, `PrimaryOfficeAddressLine1/2`, `PrimaryOfficeAddressCity`,
  `PrimaryOfficeAddressState`, `PrimaryOfficeZip`, `PrimaryOfficeZipFour`, `PrimaryOfficePhone`,
  `PrimaryPhoneExtension`, `PrimaryOfficeEmail`, `PrimaryOfficeFax`, patient ages, and LWC overrides
  `prmPrimarySpecialtyLogicForAddressScreen`, `prmTextElementOverrideForPrimaryAddress`, `prmAssisstiveAids`,
  `prmAddNetworks`, `prmAddInfoCodes`.
- `AdditionalAddress` (repeat): `AdditionalGroup`, `AdditionalAddressNPI`, `GroupNPIAdditional`,
  `additionalNPIValid`, `AdditionalAddressLine1/2`, `…City/State/Zip/ZipPlusFour/Phone/PhoneExtension/Fax`,
  `AdditionalOfficeEmail`, ages, plus taxonomy, assistive-aid, network and info-code overrides and
  `CheckClosedNetworkLogicForAddAddress`.
- **No county elements.** **`DuplicateAddressCheck` (`PRM_DuplicateAddCheck`) is inactive.** Then
  `PRM_GetMultiplePrimaryAdditionalNPIDetails`, Precisely, step `AddressValidation`
  (`prmAddressComparisonParForm`), `countyValidationError`, `PRMDRAddrTransform`, `PRMDRPriAddrTransform`.

### Delegated vs PAR — what drives the effort

| Aspect | PAR v118 (+ address form v61) | Delegated (v27 + v12) | Consequence |
|---|---|---|---|
| Group step node | `PractionerGroup` | `PractionerGroup` (same spelling) | Panels resolve their group context unchanged |
| Group block | Repeat, limit 4 | Single | One row |
| Address block | Repeat | Repeat (one row) | Same paths `GroupAddressBlock\|1`, `AdditionalAddress\|n` |
| Type-ahead keys | `AccountName`, `ExistingGroupId`, `TINID`, `PNC`, `CaseManager*`, `Pending`, `IsActive`, … | `GroupName`, `GroupId`, `ExistingGroupId`, `TINID`, `ExistingGroupNPIId`, `NpiType` | **"Use this group" needs a Delegated payload**, or Account Name stays blank and `ExistingGroupNPIId` is never set |
| Type-ahead pool | Tax ID (+ NPI) | Tax ID **and** a qualifying location on this NPI | A Confirmed match may be a group the type-ahead cannot offer (CQ-2) |
| Reusable locations | Not delegated, not Facility | **Only** delegated (Facility allowed if professional claim form) | P-3 inversion — Apex change |
| Location hand-off | Address keys + `GroupInformation` flags | Same **plus** `InfoCodeType`, assistive-aid keys, networks and info codes per row | Delegated hand-off variant |
| Old exact-name check | `DuplicateAccountError` (retire) | None | Net-new protection, nothing to retire |
| Old address check | Active | Inactive | Leave inactive |
| County | Present | Absent | Location service's county value is ignored here; confirm the transforms do not trip on it |
| Branching | — | IBC branch shares the OmniScript | IBC must be proved untouched |

`sf_deps.py callers` resolves `PRM_LocationDuplicateMatchService` → its test, `prmSimilarLocationsPanel`,
`prmLocationAddressTypeahead`; the org index cannot see OmniScript LWC overrides, so placement was confirmed from
`OmniProcessElement` (SOQL archive Queries 16–18).

---

## Acceptance Criteria

**AC-1 — Similar groups appear on the Delegated group step**

**Given** a Credentialing Specialist chose Delegated Credentialing, entered a 9-digit Tax ID and a 10-digit practice location NPI and is typing an account name without picking from the drop-down,
**When** they pause typing for about half a second,
**Then** a "Similar groups" section appears directly below Account Name, with the same match cards, labels and reasons as on PAR.

**AC-2 — A delegated group is offered, not hidden**

**Given** the typed name matches a group whose locations are all delegated,
**When** the panel finishes checking,
**Then** that group is shown as a match with "Use this group" available.

**AC-3 — An exact match blocks Next until the existing group is used**

**Given** the typed name, Tax ID and NPI exactly match an existing group that the drop-down can offer,
**When** the Credentialing Specialist presses Next without using it,
**Then** they stay on the Group step with the message "This group already exists. Select "Use this group" to continue with the existing group.",
**And** no override is offered.

**AC-4 — "Use this group" behaves exactly like a manual pick on the Delegated form**

**Given** the panel shows a reusable existing group,
**When** the Credentialing Specialist presses "Use this group",
**Then** Account Name shows the existing group, and the delegated Group Selection window opens with the same delegated locations as after picking that group from the drop-down,
**And** the information held for the request is identical to a manual pick of the same group.

**AC-5 — A close match warns but does not block**

**Given** the group has only Probable matches,
**When** the Credentialing Specialist presses Next,
**Then** Next stays blocked until they use one of the shown groups or mark the group "Not a duplicate" with a reason,
**And** after that they move on, the reviewed warning stays visible if they return, and the "Not a duplicate" choice is remembered only for this request.

**AC-6 — A matching delegated location can be reused**

**Given** a Credentialing Specialist selected an existing group and closed the delegated Group Selection window without choosing,
**When** they enter on the address step an address that matches one of the group's delegated locations for that NPI,
**Then** the location is shown as a Confirmed match with "Use this location", and Next is blocked with "This location already exists for this NPI and group. Use the existing location or change the address."

**AC-7 — A matching location that is not delegated is shown but cannot be used**

**Given** the entered address matches one of the group's locations that is not delegated,
**When** the panel finishes checking,
**Then** the location is shown with the reason "Not a delegated location — not available for delegated credentialing" and no "Use this location",
**And** Next is not blocked by that match.

**AC-8 — The guard offers exactly the locations the Group Selection window offers**

**Given** a group has delegated locations of both professional and facility type on the entered NPI,
**When** the Credentialing Specialist opens Address Line 1 suggestions or sees similar locations,
**Then** every location the delegated Group Selection window would offer can be chosen, and no other location can.

**AC-9 — "Use this location" fills the address exactly as the Group Selection window would**

**Given** a reusable delegated location is shown on the primary or an additional address,
**When** the Credentialing Specialist presses "Use this location" or picks it from the Address Line 1 suggestions,
**Then** the address becomes the existing location, read-only, with its assistive aids, networks and information codes shown as when the location is chosen in the Group Selection window,
**And** the block on Next is released.

**AC-10 — Address Line 1 suggests the selected group's delegated locations**

**Given** a Credentialing Specialist selected an existing group,
**When** they click into Address Line 1 without typing,
**Then** the group's delegated locations are listed with the primary location first and "None of these — add a new location" last,
**And** a location already used on another address of this request is shown as "Already on this request" and cannot be chosen.

**AC-11 — Both checks fail open**

**Given** the group check or the location check cannot complete within 8 seconds or returns an error on the Delegated form,
**When** the result is shown,
**Then** the specialist sees that the check could not run and that a duplicate may still be created,
**And** Next is not blocked by that check.

**AC-12 — The IBC branch and the other forms are unchanged**

**Given** the new versions are active,
**When** a Credentialing Specialist runs an IBC Professional Staff creation, and a PAR request that matches a delegated location,
**Then** the IBC branch shows no new section and behaves as on v27,
**And** on PAR the delegated location is still shown as not available for that request.

**AC-13 — Delegated creation otherwise works exactly as before**

**Given** the new versions are active,
**When** a Credentialing Specialist creates delegated practitioners with an existing group picked from the drop-down, a new location under an existing group, a genuinely new group, and additional addresses, and submits,
**Then** NPI checks, group specialty checks, address validation, county validation and the records created at submit behave exactly as on v27 / v12.

---

## Technical Implementation (high-level)

No records are created or updated by this story (screen guard, zero DML; both matching services are read-only),
so Pattern E field specifications are not needed.

| Component | Type | Change | AC ref |
|---|---|---|---|
| `PRM_LocationDuplicateMatchService` + `PRM_LocationCandidateSelector` | Apex — change, tests ≥85% | Add a Delegated mode to `findSimilarLocations`, `viewAllLocations`, `searchGroupLocations`, `buildLocationSelection`. In Delegated mode, `reuseReason()` treats a location as reusable only when it has an active Delegated info code (one bulk read of info-code assignments for the candidate set, through the selector), allows Facility classification billed on the professional claim form, and gives non-delegated matches the reason in AC-7. Default mode is unchanged, so PAR / AAG / Off-Cycle behave as today. | AC-6–AC-8, AC-12 |
| Delegated location hand-off | Apex — part of the same change | In Delegated mode `buildLocationSelection` returns the same per-location map the Delegated picker uses (built from `PRM_PractitionerCreationHelper.getPracticeLocation` for the chosen facility, so values match byte for byte): `InfoCodeType`, assistive-aid keys, plus the existing address and `GroupInformation` keys. Networks and info codes on the row come from the existing row overrides; confirm they load for a "used" location (Gate 4). | AC-9 |
| `PRM_DuplicateMatchService.buildSelectionPayload` | Apex — change, tests | Delegated variant that writes the Delegated type-ahead keys (`GroupName`, `GroupId`, `ExistingGroupId`, `TINID`, `ExistingGroupNPIId`, `NpiType`), taken from `getUniqueAccountForNPITaxId` for the chosen account so they equal a drop-down pick. If the account is not in that result, "Use this group" is not offered (CQ-2). | AC-3, AC-4 |
| `prmSimilarRecordsPanel`, `prmSimilarLocationsPanel`, `prmLocationAddressTypeahead` | Existing LWCs — small change | Detect the Delegated host from the request data (the Delegated Credentialing answer), not from an attribute (Text Block overrides may not accept attributes, US-6 CQ-3), and pass the mode to Apex. Jest for both modes. | AC-1, AC-6–AC-10 |
| `PRM/DelegatedPractitionerAddressForm/English` | New OmniScript version from **v12** via the designer (Create Version → Activate) | `GroupAddressBlock`: Text Block `SimilarPrimaryLocations` → `prmSimilarLocationsPanel` after the primary address elements; `PrimaryOfficeAddressLine1` → `prmLocationAddressTypeahead`. `AdditionalAddress`: `SimilarAdditionalLocations` → `prmSimilarLocationsPanel`; `AdditionalAddressLine1` → `prmLocationAddressTypeahead`. Leave `DuplicateAddressCheck` inactive. | AC-6–AC-10 |
| `PRM/PractitionerCreation/English` | New OmniScript version from **v27** via the designer | Delegated `GroupInformation`: Text Block `SimilarGroups` → `prmSimilarRecordsPanel` directly below `GroupTypeAhead`, no attributes. No IBC change. **Activate after** the new address-form version so the embed is compiled in (US-6 CQ-4). | AC-1–AC-5, AC-12 |
| Group Gate 3 / location Gate 4 on Delegated | QA proof | Panel "Use this group" vs drop-down pick (1 / many / 0 delegated locations); "Use this location" vs picking the same location in the delegated window, primary and one additional. One submit pair per path through `PRM_DelegatedPractitionerCreation`. Replay data: delegated groups and locations, including one facility-type delegated location and one flag/info-code drift case. | AC-4, AC-8, AC-9 |
| Regression | QA | AC-12 and AC-13, including IBC branch. Rollback = reactivate v12 then v27. | AC-12, AC-13 |

### What still needs testing on the Delegated form (beyond what PAR proves)

1. **Mode detection:** the LWCs pick Delegated mode inside the embedded form and never on PAR / AAG / Off-Cycle.
2. **Inverted reuse:** delegated = reusable, non-delegated = shown not reusable, Facility on the professional claim form = reusable; drift cases follow the live info code.
3. **Group payload:** after "Use this group", Account Name, `ExistingGroupNPIId` and the group-specialty and NPI checks behave as after a drop-down pick.
4. **Row overrides:** assistive aids, networks and info codes populate for a location filled by "Use this location".
5. **Embed compile:** the activated PractitionerCreation version shows the new address-form panels.

---

## Definition of done

- [ ] P-3 decision for the Delegated host (table above) confirmed by the Product Owner, including CQ-1.
- [ ] Apex changes merged with tests ≥85% covering both modes, bulk (200 candidates), drift cases and the not-in-type-ahead case; existing PAR tests still green.
- [ ] LWC Jest covers Delegated and default modes.
- [ ] New DelegatedPractitionerAddressForm version (from v12) and PractitionerCreation version (from v27) built in the designer and activated in that order; previous versions kept for rollback.
- [ ] Group Gate 3 and location Gate 4 diffs on the Delegated form show no difference; one submit pair per path compared.
- [ ] All five "still needs testing" items recorded as passed (or raised as defects).
- [ ] Regression (AC-12, AC-13) passes, IBC branch included; no new `PRM_ExceptionLog__c` entries from either matching service.

---

## Clarification Questions (Before Implementation)

| # | Question | Recommendation | Default | Owner | Blocking? |
|---|---|---|---|---|---|
| 1 | On the Delegated form, does an exact match to an existing **non-delegated** location block or only warn? It is the same physical location, but the Delegated flow cannot reuse it. | Warn only, with the reason shown (same as other not-reusable matches); the specialist cannot fix it inside this flow | Warn | Product Owner | Yes |
| 2 | The panel matches across the whole Tax ID, but the Delegated drop-down only lists groups with a qualifying location on the entered NPI. When a Confirmed match is not in the drop-down, what happens? | Show it without "Use this group" and without blocking, with the reason "No delegated location on this NPI" | Advisory | Product Owner | Yes |
| 3 | Confirm "delegated" means a live active Delegated info code (the picker's rule), not the stored flag. | Live info code — the guard must match the picker | Live info code | Tech lead | No |
| 4 | Building the Delegated hand-off from the existing helper reuses its queries per selection. Acceptable? | Yes — one selection at a time, well inside limits, guarantees parity | Reuse helper | Tech lead | No |
| 5 | The Delegated picker element's property set says `"active": false` while the element is active. Confirm in Preview that it runs today before the panel relies on it. | Verify in QA before build | Assume it runs | Developer | Yes |
| 6 | CLAUDE.md plans a hard cutover of Practitioner Creation intake to `PRM_RecordCreationIPWrapper` (async). If that lands first, the hand-off keys this story writes must reach the new payload unchanged. | Sequence this story's activation with the cutover; add the new keys to that payload check | Coordinate | Release manager | Yes |
| 7 | The Delegated form has no county elements; the location hand-off writes a county value. Confirm the address transforms ignore it. | Check in Gate 4 | Ignore | Developer | No |

---

## Impact Analysis

| Component | Type | Impact Level | Description |
|---|---|---|---|
| `PRM_LocationDuplicateMatchService`, `PRM_LocationCandidateSelector` | Apex | HIGH | New Delegated mode for reuse rule and hand-off; default mode must stay identical for PAR / AAG / Off-Cycle |
| `PRM_DuplicateMatchService` | Apex | MEDIUM | Delegated selection payload |
| `PRM/PractitionerCreation/English` | OmniScript | HIGH | New version; IBC branch shares it |
| `PRM/DelegatedPractitionerAddressForm/English` | OmniScript | HIGH | New version; only embedded by PractitionerCreation |
| `prmSimilarRecordsPanel`, `prmSimilarLocationsPanel`, `prmLocationAddressTypeahead` | LWC | MEDIUM | Mode detection; shared with other hosts |
| `prmTextElementOverrideForDelegatedCred`, `PRM_PractitionerCreationHelper` | LWC / Apex | LOW | Unchanged; helper reused read-only |
| Async intake cutover (`PRM_RecordCreationIPWrapper`) | Programme | MEDIUM | Payload keys must carry through (CQ-6) |

---

## Estimated Effort

| Component | Change Type | Size | Points | Notes |
|---|---|---|---|---|
| Delegated reuse rule (P-3) in location service + selector, tests | Apex | XL | 5 | Inversion of `reuseReason`, live info code, drift |
| Delegated location hand-off (reuse helper), tests | Apex | L | 3 | Assistive aids, `InfoCodeType` |
| Delegated "Use this group" payload, tests | Apex | L | 3 | Different type-ahead keys, CQ-2 |
| LWC mode detection, Jest | LWC | M | 2 | Three components |
| DelegatedPractitionerAddressForm new version | OmniScript element | L | 3 | Two panels, two typeaheads |
| PractitionerCreation new version + activation order | OmniScript element | S | 1 | One panel, Delegated branch only |
| Gate 3 / Gate 4 + delegated replay data | QA proof | L | 3 | Own picker and save IP |
| Regression incl. IBC + cutover coordination | QA | L | 3 | AC-12, AC-13, CQ-6 |
| P-3 Product Owner decision | Analysis | S | 1 | CQ-1, CQ-2 |

**Total Estimated Effort:** 24 points — XXL (AI-estimated — validate with team)

**Remaining dev days:** about **6.5 developer-days** (Apex reuse rule, hand-off and payload with tests 3.0, LWC
mode 0.5, two OmniScript versions 1.0, Gate 3/4 and replay 1.0, regression and coordination 1.0). The panels,
matching rules and default hand-off come from the POC, US-2, US-3 and US-4; what is new is the Delegated reuse
rule, the Delegated payloads and the two OmniScript versions.

---
---

# USER STORY 9: Ancillary rollout — "Similar providers" panel on the Provider step

**Persona:** Ancillary Cred Specialist
**Priority:** P0
**OmniScript:** `PRM/AncillaryProviderForm/English` (QA active **v44**, `[sf-id]`, verified 2026-11-11) — new version from v44
**Integration Procedures:** N/A (no IP change). Read but unchanged: `PRM_PrepareAncillaryAddressScreenData` (active v2), `PRM_AncillaryFormRecordsCreationParent` (active v2)
**LWC:** `prmSimilarRecordsPanel` (existing, POC-built — extended), `prmGroupSelectionAncillaryProvider` (existing picker — regression and hand-off parity only)
**Relevant Requirements:** Epic "Stop duplicate groups and practice locations at entry (screen guard, all five forms)"; `Duplicate_Group_Check_Solution_Design.md` §7.1, §7.9, §12 (Gate 3), §17; old epic `Duplicate_Group_Prevention_User_Stories.md` host table (Ancillary row); depends on **US-1** (shared matching hardening) and **US-2** (panel proven on PAR, Gate 3 pattern)

---

## Story

**As an** Ancillary Cred Specialist,
**I want** the Ancillary form's Provider step to show me existing providers that look like the one I am entering — blocking me when it is clearly the same provider and advising me when it is only probably the same —
**So that** I reuse the existing ancillary provider instead of creating a second vendor account for the same Tax ID and name.

**Why it matters:** the Ancillary form creates the vendor account, Case and Case Manager in one submission. A provider entered by hand with a slightly different spelling ("Lodi Pharmacy Inc" vs "LODI PHARMACY, INC.") creates a duplicate vendor that then carries its own locations, licences and network rows. The PAR form gets the same guard in US-2; without this story the Ancillary form stays the open door.

**Limitation (stated plainly):** this is a screen-level guard only. If the check errors and fails open, if a provider is created through another channel, or if two specialists enter the same new provider at the same moment, a duplicate can still be created. There is no submit-time re-check, no decision log and no database unique key in this epic.

---

## Scope

| Flow | OmniScript | Affected Step | Data Source |
|------|------------|---------------|-------------|
| Ancillary provider credentialing | `PRM/AncillaryProviderForm/English` (new version from v44) | `Provider` (Provider Information) — flat step, no block | `PRM_DuplicateMatchService.findSimilar` (read-only, user mode) via `prmSimilarRecordsPanel` |
| Ancillary provider credentialing | same | `Addresses` (practice location entry) | **Out of scope for this epic — see "Location panel and typeahead: not applicable" below** |

**In scope**
- "Similar providers" panel on the Provider step, after the Provider Name type-ahead.
- Same matching rules as every other host (from US-1): Confirmed blocks Next; Probable at or above the tunable line (80%, Custom Metadata) shows the score and must be reviewed (Use, or "Not a duplicate") before Next, as on PAR; same group + same NPI + same address but a different practice name is Probable (CQ-3); terminated providers are shown but cannot be reused; "Not a duplicate" is remembered for this form only.
- "Use this provider" hands off exactly as a manual type-ahead pick does, including the existing-provider address prefill on the next step.
- Apex access for Ancillary Cred Specialists through their own permission set.

**Out of scope**
- Duplicate practice-location panel and Address Line 1 typeahead on the Ancillary `Addresses` step (not applicable — reasons below; recommended as a follow-on).
- Submit-time re-check, decision audit object, steward override, clean-up of existing duplicate vendors.

### Location panel and typeahead: not applicable to the Ancillary form (decided from the v44 elements)

Queried `OmniProcessElement` for v44 on 2026-11-11 (SOQL archive `2026-11-11_DuplicatePreventionScreenGuardEpic.md`, "US-9: Ancillary form v44 element tree"). The location panel (`prmSimilarLocationsPanel`) and typeahead (`prmLocationAddressTypeahead`) do **not** apply, for four reasons:

1. **Nothing is inherited.** The Ancillary form does not embed `PRM/PractitionerParticipationAddressForm/English`. Its only embedded OmniScripts are `AncillarySubcontractorQMInfoScreen`, `AncillaryTypesAndServices` and `AncillaryproviderFormDocumentation`. Add Additional Groups gets the location guard for free through address form v61; Ancillary does not.
2. **Different data contract.** Ancillary address entry lives on its own step `Addresses`: block `Physical_Address` (`paAddressLine1`, `paAddressLine2`, `paCity`, `paState`, `paZip`, `paZip4`, `paPhone`…) and the repeat block `additionalOfficeLocation` (limit 9: `additionalLocationName`, `additionaladdressLine1`, `additionalCity`, `additionalState`, `additionalZip`…). The location panel resolves rows under `PractitionerAddress:GroupAddressBlock|g` and `AdditionalAddressesBlock:AdditionalAddress|n`, and its "Use this location" writes `FacilityId`, `IsAdditionalAddressSelected`, `AdditionalAddress*`, `PrimaryOfficeAddressBlock` and the `GroupInformation` mirror. None of those keys exist on the Ancillary form, and `PRM_AncillaryFormRecordsCreationParent` receives only `%Addresses:Physical_Address%` and `%Addresses:additionalOfficeLocation%`. A "Use this location" button would write keys nothing reads, so the specialist would believe a location was reused when a new one is still created. The typeahead replaces `PrimaryOfficeAddressLine1` / `AdditionalAddressLine1`, which also do not exist here.
3. **Existing locations are already loaded for an existing provider.** When the selected provider, Tax ID or NPI changes, `SV_AddressPrefillKey` → `PRM_PrepareAncillaryAddressScreenData` (active v2) returns the provider's `PrimaryFacilityDetails` and `ExistingAdditionalAddresses`, and `prmAdditionalAddressValidation` on `AddressValidation` receives `isExistingAccount` / `isExistingNPI`. The screen already presents the existing provider's locations.
4. **The elements named in the host table are review-only.** `AddAddressZip` sits in `ReviewAdditionalOfficeLocations` and `ReviewAddresses` is a block of Formula elements, both on the `Review` step. They display entered data; there is nothing to guard there.

**Residual risk:** on an existing provider, a specialist can still type a *new* additional office that is the same as one already on record. Closing it needs an Ancillary adapter for the location service (row paths for `Physical_Address` / `additionalOfficeLocation`, a hand-off into the prefill structure, and parity with the records IP). That is a separate story (Clarification Question 1), not a configuration of the PAR components.

---

## Current State (from codebase)

### `PRM/AncillaryProviderForm/English` v44 — `Provider` step (QA, 2026-11-11)

- **Flat step, no block.** Inputs are direct children of `Provider`: `npi` (Text, seq 6), `taxId` (Text, seq 7), `TermedAccountError` (Validation, seq 8), `TextElemOverrideForGroupSelection` (Text Block, seq 9, `lwcComponentOverride = prmGroupSelectionAncillaryProvider`), `GroupTypeAhead` (Type Ahead Block, seq 10, label "Provider Name", `typeAheadKey = AccountName`, child DataRaptor `PRMDRExtractGroupNameBasedOnTINNPI` on `taxId`), `providerDBAName` (seq 11), `providerName` (Formula, seq 12).
- **Step validation:** `validationRequired = true`, `allowSaveForLater = true` — a custom LWC's `checkValidity()` is honoured on Next.
- **After the step:** `TaxonomyNotFilledSE`, `ValidateNPI` (`PRM_ValidateNPIContainer`, NPI-2), `SV_AddressPrefillKey` (`'GRP:' + Provider:GroupTypeAhead-Block:ExistingGroupId + '|TIN:' + Provider:taxId + '|NPI:' + Provider:npi + '|SEL:' + Provider:GroupSelectionStamp`), `PRM_PrepareAncillaryAddressScreenData` (runs only when the key changed), `SV_AddressPrefillApplied`.
- **Terminated provider:** `TermedAccountError` blocks with "You entered information for the terminated group…" when `Provider:accountTermed = true`.

### `prmGroupSelectionAncillaryProvider` (picker, `force-app/main/default/lwc/prmGroupSelectionAncillaryProvider/`)

- Reads `jsonData.Provider` directly (no block): `npi`, `taxId`, `GroupTypeAhead-Block.ExistingGroupId` / `GroupTypeAhead` / `AccountName` / `AccountDBAName`.
- Calls `PRM_ExistingAccountService.extractExistingAccount` to set `accountTermed`; runs `PRMDRCheckExistingGroupNPI`; on a new account Id calls `fetchGroupData`, which writes `ExistingGroupData`, `ExistingAdditionalAddresses`, `PrimaryFacilityDetails`, `AdditionalFacilityDetails` into `Provider` via `omniApplyCallResp`.
- `Provider:GroupSelectionStamp` (used in the prefill key) is **not written by any file in source** — it is either set by a QA-only change or always blank. Must be confirmed for hand-off parity (Clarification Question 3).

### `prmSimilarRecordsPanel` (POC-built, `force-app/main/default/lwc/prmSimilarRecordsPanel/`)

- `@api` properties: `stepname` (default `PractionerGroup`), `blockname` (default `GroupInformation`), `taxidfield`, `npifield`, `namefield`, `selectedidfield`, `ispnc`, `sourceflow`, `maxprobableresults`.
- **Does not support a step without a block today.** `readRow()` reads `dataJson[stepname][blockname]`; with an empty `blockname` it returns `{}` so the panel stays idle. `applyRowValues()` returns early for the same reason, so `SimilarGroups` would never be saved. The old epic's assumption of "configuration only, `blockname` empty" does not hold.
- **Wording is group-specific.** "group(s)" is hard-coded in the JS messages and the HTML (17 and 13 occurrences); there is no label/noun property, so "Similar providers" and "Use this provider" need a code change.
- Writes its state under the row key `SimilarGroups` (hard-coded); hand-off writes `GroupTypeAhead-Block` with the payload from `PRM_DuplicateMatchService.buildSelectionPayload` (`GroupTypeAhead`, `AccountName`, `ExistingGroupId`, `TINID`, `CaseManagerId`, `CaseManagerNumber`, `PNC`, `Pending`, `IsActive`, …). No `AccountDBAName` — the picker falls back to the name.

### `PRM_DuplicateMatchService` / `PRM_DuplicateCandidateSelector`

- Candidates are Accounts with the Vendor record type (`PRM_GlobalConstant.RECTYPEID_VENDOR`) and participation status not Administrative — the same record type the Ancillary type-ahead returns. PAR groups and ancillary vendors share it, so a PAR group under the same Tax ID can appear as a "similar provider" (Clarification Question 2).
- Errors are logged through `PRM_ExceptionLogger` as `PRM_DuplicateMatchService.findSimilar` with `{rowNumber, sourceFlow}` only.

### Permission sets (`force-app/main/default/permissionsets/`, QA 2026-11-11)

- `PRM_CredentialingUser` grants `PRM_DuplicateMatchService`, `PRM_LocationDuplicateMatchService`, `PRM_ExistingAccountService`.
- `PRM_AncillaryCredSpecialist` grants **none** of them (it has `PRM_OmniUtils`). In QA all 3 non-admin Ancillary Cred Specialists also hold `PRM_CredentialingUser` (4 of 8 assignees overall), which is the only reason the Ancillary picker's Apex works for them today.

---

## Acceptance Criteria

**AC-1 — Clearly the same provider blocks the Provider step**

**Given** an Ancillary Cred Specialist is on the Provider Information step and has not picked a provider from the Provider Name list,
**When** they enter a Tax ID and a provider name that matches an existing active provider under that Tax ID after ignoring case, punctuation, spacing and legal suffix spelling (for example "LODI PHARMACY, INC." against "Lodi Pharmacy Inc"),
**Then** a "Similar providers" panel appears below Provider Name showing the existing provider marked "Confirmed match",
**And** Next is blocked with a message telling them to use the existing provider,
**And** the message and class are stated in text, not only by colour.

**AC-2 — Use this provider behaves exactly like picking from the list**

**Given** the panel shows a Confirmed or Probable provider that can be reused,
**When** the Ancillary Cred Specialist selects "Use this provider",
**Then** the Provider Name shows that provider and the existing-provider details load just as they do when the same provider is picked from the Provider Name list,
**And** the Addresses step opens pre-filled with that provider's existing locations, identical to a manual pick of the same provider,
**And** the panel shows that an existing provider is in use and Next is no longer blocked by the panel.

**AC-3 — A probable match must be reviewed before Next**

**Given** an Ancillary Cred Specialist enters a Tax ID and a provider name that is close to, but not the same as, an existing provider under that Tax ID, at or above the agreed similarity line,
**When** the panel finishes checking,
**Then** the existing provider is shown as "Probable match" with its similarity score,
**And** Next stays blocked until they either use the provider or mark it "Not a duplicate".

**AC-4 — Same provider details but a different practice name is Probable, not Confirmed**

**Given** an existing provider has the same Tax ID, the same NPI and the same address as the one being entered, but a different practice name,
**When** the panel finishes checking,
**Then** the existing provider is shown as "Probable match", not "Confirmed match",
**And** the Ancillary Cred Specialist may continue after reviewing it.

**AC-5 — "Not a duplicate" is remembered for this form only**

**Given** the panel shows one or more Probable providers,
**When** the Ancillary Cred Specialist marks them "Not a duplicate",
**Then** they may continue to the Addresses step,
**And** after Save for Later and resume of the same form the choice is still applied while the entered details are unchanged,
**And** the choice is not visible on any other form or to any other specialist.

**AC-6 — Terminated providers are shown but cannot be reused**

**Given** the only Confirmed provider under the entered Tax ID and name is terminated,
**When** the panel finishes checking,
**Then** it is listed with its terminated status and no "Use this provider" action,
**And** Next stays blocked with the agreed message for terminated providers,
**And** the existing terminated-provider message on the step does not contradict the panel's message.

**AC-7 — Picking from the Provider Name list needs no further review**

**Given** the Ancillary Cred Specialist picked an existing provider from the Provider Name list,
**When** the Provider step is shown,
**Then** the panel is idle and does not block Next,
**And** if they change the Tax ID or clear the selection, the panel checks again.

**AC-8 — A failed check never stops the specialist**

**Given** the check fails or takes longer than 8 seconds,
**When** the panel reports the problem,
**Then** the entered values are kept, Next is allowed, and the message says the check could not run and a duplicate may still be created, with a Retry action,
**And** the failure is recorded for support follow-up.

**AC-9 — Ancillary Cred Specialist access** *(Pattern C)*

- **PRM_AncillaryCredSpecialist:**
  - Apex class access: `PRM_DuplicateMatchService` (enabled)
  - Apex class access: `PRM_ExistingAccountService` (enabled — the existing Ancillary picker already calls it; today it works only for users who also hold `PRM_CredentialingUser`)
  - Object level / Field level: no change (the panel reads only Account, Identifier, HealthcareProviderNpi and HealthcareFacility fields the Provider Name list already shows; user mode)
- **PRM_CredentialingUser:** no change (already grants both classes).

**AC-10 — Existing Ancillary submission is unchanged**

**Given** an Ancillary Cred Specialist completes the Ancillary form for an existing provider (picked from the list or via "Use this provider") and, separately, for a genuinely new provider,
**When** they submit,
**Then** the provider, Case, Case Manager, locations, licences and identifiers created are the same as on the current live form for the same input,
**And** the panel's own saved state causes no error and no extra record.

---

## Technical Implementation (high-level)

No record-creating outcomes exist in this story (screen guard, zero DML), so Pattern E field specifications are not needed.

| Component | Type | Change | AC ref |
|---|---|---|---|
| `prmSimilarRecordsPanel` | Existing LWC (POC-built) | **Step-level mode:** when `blockname` is blank, `readRow()` reads `dataJson[stepname]` and `applyRowValues()` writes `{ [stepname]: {...stepNode, ...rowValues} }`; `rowNumber` fixed at 1. Jest for both the blank and the repeat paths (PAR unchanged). | AC-1, AC-5, AC-7 |
| `prmSimilarRecordsPanel` | Existing LWC | **Noun properties:** new `@api recordnoun` / `recordnounplural` (default "group" / "groups") used by every message, the title ("Similar providers"), "Use this provider" and the View-all header. No PAR copy change with the defaults. Jest. | AC-1–AC-6 |
| `PRM/AncillaryProviderForm/English` | New OmniScript version from v44 (**OmniStudio designer** Create Version → Activate, or DataPack — never `OmniProcessCompilation`) | Custom LWC element `SimilarGroups` (keeps the panel's state key) in `Provider` after `GroupTypeAhead` (between seq 10 and 11). Properties: `stepname = Provider`, `blockname` blank, `taxidfield = taxId`, `npifield = npi`, `namefield = GroupTypeAhead-Block:GroupTypeAhead`, `selectedidfield = GroupTypeAhead-Block:ExistingGroupId`, `ispnc = false`, `sourceflow = PRM/AncillaryProviderForm/English`, `recordnoun = provider`, `recordnounplural = providers`. Nothing else changes. | AC-1–AC-8 |
| `prmGroupSelectionAncillaryProvider` | Existing LWC | No change expected. **Gate 3 (Ancillary):** prove that the panel's `GroupTypeAhead-Block` write triggers this picker's `fetchGroupData` and changes `SV_AddressPrefillKey` so `PRM_PrepareAncillaryAddressScreenData` runs. If `GroupSelectionStamp` is required, the panel must set it as the picker's modal does (CQ-3). | AC-2 |
| `TermedAccountError` (Validation, v44) | OmniScript element | Unchanged; verify its message and the panel's terminated message agree (P-2 wording). | AC-6 |
| `PRM_DuplicateMatchService` / `PRM_DuplicateMatchNormalizer` / `PRM_DuplicateCandidateSelector` | Existing Apex | No Ancillary-specific change. Consumes US-1 (80% line in Custom Metadata, CQ-3 Probable rule, coverage, large-pool timing). | AC-1, AC-3, AC-4 |
| `PRM_AncillaryCredSpecialist` | Modified permission set | Class access per AC-9. | AC-9 |
| Ancillary location duplicate check | — | **Not built** (see Scope). Follow-on story proposed. | — |

Deep design: `Duplicate_Group_Check_Solution_Design.md` §7.1 (panel), §7.9 (existing-account fix), §12 Gate 3.

---

## Definition of done

- [ ] AC-1, AC-3, AC-4, AC-6 replayed on the new Ancillary version in QA with real vendor records (group replay R1–R9 adapted to an ancillary vendor Tax ID; cases recorded with screenshots in the US-10 evidence pack).
- [ ] Gate 3 (Ancillary) passed: "Use this provider" vs a Provider Name list pick of the same provider gives an empty field-by-field diff of the `Provider` node and the Addresses step prefill.
- [ ] AC-5 verified across Save for Later and resume; AC-7 verified for a list pick and for clearing it.
- [ ] AC-8 verified by removing class access from a test user (panel fails open; error recorded).
- [ ] A user holding only `PRM_AncillaryCredSpecialist` (no `PRM_CredentialingUser`) sees the panel and the picker working (AC-9).
- [ ] Jest for `prmSimilarRecordsPanel` passes for step-level and repeat modes and both nouns; PAR copy unchanged with defaults.
- [ ] AC-10: one existing-provider and one new-provider Ancillary submission in QA create the same records as v44 for the same input.
- [ ] New version built through the OmniStudio designer or a DataPack; v44 kept as the rollback version.
- [ ] Location-panel "not applicable" decision accepted by the Product Owner and the follow-on story logged.

---

## Clarification Questions (Before Implementation)

| # | Question | Recommendation | Default | Owner | Blocking? |
|---|---|---|---|---|---|
| 1 | The location panel and typeahead do not fit the Ancillary address step (different elements, different hand-off, records IP reads other nodes). Accept "not applicable in this epic" and log a follow-on Ancillary location-check story? This narrows the ratified "all five forms" scope for locations. | Yes — log the follow-on with an Ancillary adapter (row paths, prefill-shaped hand-off, records-IP parity) | Group panel only on Ancillary | Product Owner | **Yes** (scope) |
| 2 | Candidates are all Vendor-record-type accounts, so a PAR medical group under the same Tax ID can show as a "similar provider" on the Ancillary form (and vice versa). Keep, or restrict to ancillary vendors? | Keep — the Provider Name list returns the same pool, so the panel and the list stay consistent; revisit if the walkthrough finds noise | Keep | Product Owner + Tech lead | No |
| 3 | `SV_AddressPrefillKey` includes `Provider:GroupSelectionStamp`, which no file in source writes. Is it set in QA by an undeployed change, or always blank? | Confirm in QA Preview on day 1; if the picker sets it on modal selection, the panel's hand-off must set it too | Assume blank | Developer | Yes (Gate 3) |
| 4 | Is "Similar providers" / "Use this provider" the agreed wording? | Yes, as in the host table | "Similar providers" | Product Owner | No |
| 5 | Terminated provider message: keep the existing "terminated group" text, or align both to the P-2 wording ("Contact Provider Data Management to reactivate")? | Align both to P-2 and say "provider" | P-2 wording | Product Owner + PDM | No |
| 6 | Grant class access through `PRM_AncillaryCredSpecialist` even though today's Ancillary users also hold `PRM_CredentialingUser`? | Yes — do not depend on a second permission set; check production assignments in US-10 | Grant | Tech lead | No |

---

## Impact Analysis

| Component | Type | Impact Level | Description |
|---|---|---|---|
| `PRM/AncillaryProviderForm/English` | OmniScript | HIGH | New active version; Provider step gains a blocking panel |
| `prmSimilarRecordsPanel` | LWC | MEDIUM | Step-level mode and noun properties; shared with PAR, AAG, Off-Cycle, Delegated — defaults keep their behaviour; Jest guards it |
| `prmGroupSelectionAncillaryProvider` | LWC | MEDIUM | Receives the hand-off; no code change expected |
| `PRM_PrepareAncillaryAddressScreenData` | IP | MEDIUM | Must run after "Use this provider" exactly as after a list pick |
| `PRM_AncillaryFormRecordsCreationParent` | IP | LOW | Unchanged; receives an extra `Provider:SimilarGroups` node it ignores |
| `PRM_AncillaryCredSpecialist` | Permission set | LOW | Two class accesses added |
| `TermedAccountError` | OmniScript element | LOW | Message alignment only |

---

## Estimated Effort

| Component | Change Type | Size | Points | Notes |
|---|---|---|---|---|
| `prmSimilarRecordsPanel` step-level mode + Jest | LWC | M | 2 | Two methods plus tests; PAR path regression in Jest |
| `prmSimilarRecordsPanel` noun properties + Jest | LWC | M | 2 | About 30 strings move behind two properties |
| `PRM/AncillaryProviderForm/English` new version | OmniScript element (designer) | M | 2 | One element, properties per Technical Implementation |
| Gate 3 (Ancillary) hand-off parity + prefill | Verification / possible LWC fix | L | 3 | Includes CQ-3 (`GroupSelectionStamp`) |
| `TermedAccountError` / panel message alignment | OmniScript / copy | S | 1 | |
| `PRM_AncillaryCredSpecialist` class access | Config | S | 1 | |
| QA replay (R1–R9 on an ancillary vendor) + submit regression (AC-10) | QA | L | 3 | |
| Location "not applicable" decision + follow-on story | Analysis | S | 1 | Analysis already done in this story |

**Total Estimated Effort:** 15 points — XXL (AI-estimated — validate with team)

**Remaining dev days:** about 4.5 developer-days. The POC already built the panel, the matching Apex and its tests, so the remaining work is the two panel extensions (1.5 days), the new Ancillary version and hand-off parity (1.5 days), access and copy (0.5 day) and QA replay with submit regression (1 day).

---
---

# USER STORY 10: Release readiness — accessibility, restricted users, replay evidence, production build, rollback, POC clean-up and fail-open monitoring

**Persona:** Credentialing Specialist (Ancillary Cred Specialist on the Ancillary form)
**Priority:** P0
**OmniScript:** every live version created by US-2 to US-9 — new versions of `PRM/PractitionerParticipationForm/English` (QA v118), `PRM/PractitionerParticipationAddressForm/English` (v61), `PRM/AddAdditionalGroups/English` (v7), `PRM/OffCycleCredentialing/English` (v64), `PRM/PractitionerCreation/English` (v27) with `PRM/DelegatedPractitionerAddressForm/English` (v12), `PRM/AncillaryProviderForm/English` (v44). POC copies to remove: `PRM/PractitionerParticipationFormPOC/English` v1 and v2, `PRM/PractitionerParticipationAddressFormLocPOC/English` v1
**Integration Procedures:** N/A (no IP change in this epic)
**LWC:** `prmSimilarRecordsPanel`, `prmSimilarLocationsPanel`, `prmLocationAddressTypeahead`
**Relevant Requirements:** `Duplicate_Group_Check_Solution_Design.md` §9, §10.2–10.3, §11.3, §13–§15; `Practice_Location_Duplicate_Check_Solution_Design.md` BR-16, BR-17, BR-26, §11.15, §14, §14.1, §15, §17, CQ-21; depends on **all** of US-1 to US-9

---

## Story

**As a** Credentialing Specialist,
**I want** the duplicate group and location checks to reach production only after they have been proven on the live forms with real records, work for keyboard and screen-reader users and for specialists with ordinary access, can be switched back in minutes, and report every time they could not run,
**So that** I can trust the "Confirmed" and "Probable" messages on every form, and the team knows when a duplicate may have slipped through.

**Why it matters:** the guard blocks Next on five production forms. A false block stops credentialing work; a silent failure lets duplicates through without anyone knowing. Today the POC evidence is not recorded (location Gates 0–8 have no evidence), the copies were built by API in a way that is not allowed in production, a POC copy that still writes records is **active in QA**, and an 8-second timeout leaves no trace in any log.

**Limitation (stated plainly):** this epic is a screen-level guard only. A check that fails open, a provider or location created through another channel, or two specialists entering the same new record at the same moment can still create a duplicate. Monitoring (AC-12) makes the first case visible; it does not prevent it.

---

## Scope

| Area | What | Where |
|---|---|---|
| Accessibility | Keyboard-only and screen-reader pass of the group panel, location panel and Address Line 1 typeahead | Every live host |
| Restricted users | A Credentialing Specialist and an Ancillary Cred Specialist with ordinary access, no View All | PAR, Ancillary (+ one smoke run per other host) |
| Replay evidence | Group R1–R9; location R1–R38 | Live versions in QA (not the POC copies) |
| Business sign-off | Credentialing Specialist and Product Owner walkthrough | QA |
| Production build | New versions through the OmniStudio designer or DataPack; Apex/LWC by deploy | Production |
| Access | Class access on `PRM_CredentialingUser` and `PRM_AncillaryCredSpecialist` | Production |
| Rollback | Re-activate prior versions | Production |
| POC clean-up | Deactivate and delete the three POC versions; resolve CQ-21 | QA (and confirm absent in production) |
| Monitoring | Fail-open errors in `PRM_ExceptionLog__c` | Production |

**Out of scope:** submit-time re-check (`PRM_DuplicateSubmitGuard` stays unwired), decision log object, database unique key, clean-up of existing duplicates, non-OmniScript channels. Group replay R10 and R11 test the submit re-check and are therefore not run.

---

## Current State (from codebase and QA, 2026-11-11)

### POC copies (QA `[org-alias]`, SOQL archive `2026-11-11_DuplicatePreventionScreenGuardEpic.md`, "US-9: Active Ancillary form version and POC copy activation state")

| OmniScript | Version | Id | Active | Note |
|---|---|---|---|---|
| `PRM/PractitionerParticipationFormPOC/English` | v1 | `[sf-id]` | **true** | Still has the three record-writing actions (CQ-21). Modified 2026-11-11 14:06 UTC |
| `PRM/PractitionerParticipationFormPOC/English` | v2 | `[sf-id]` | false | Record-writing actions removed; embeds the LocPOC copy |
| `PRM/PractitionerParticipationAddressFormLocPOC/English` | v1 | `[sf-id]` | true | Copy of address form v61 with the two location panels |

The design documents recorded the opposite state on 2026-11-10 (v2 active, v1 inactive). The activation flipped on 2026-11-11, so anyone launching the Group POC in QA now runs the version that writes records.

### Built by API, not by the designer

The POC copies were created by copying `OmniProcess` / `OmniProcessElement` rows and regenerating `OmniProcessCompilation` directly (location design §11.15 items 2–4). Salesforce documents that object as internal-only. The host's compiled definition also inlines the embedded address form, so a host must be re-activated after its embedded form changes.

### Permission sets (`force-app/main/default/permissionsets/`)

- `PRM_CredentialingUser` (source and QA): grants `PRM_DuplicateMatchService`, `PRM_LocationDuplicateMatchService`, `PRM_ExistingAccountService`.
- `PRM_AncillaryCredSpecialist` (the Ancillary equivalent — verified name): grants none of them today; US-9 adds `PRM_DuplicateMatchService` and `PRM_ExistingAccountService`. In QA all 3 non-admin Ancillary Cred Specialists also hold `PRM_CredentialingUser`; production assignments are unknown.
- `PRM_DuplicateMatchService` references `PRM_DuplicateSubmitGuard` (line 296), so the guard class must deploy with it even though it is not wired.

### Logging (`force-app/main/default/classes/`, `lwc/`)

- Group: `PRM_DuplicateMatchService.logError` → `PRM_ExceptionLogger.logException`, `PRM_ProcessName__c = 'PRM_DuplicateMatchService.findSimilar'`, payload `{rowNumber, sourceFlow}` (no OmniScript data).
- Location: `PRM_LocationDuplicateMatchService` logs `PRM_ProcessName__c = 'PRM_LocationDuplicateMatchService'` with only a request fingerprint — **no source flow**, so a location failure cannot be tied to a form.
- Client side: `prmSimilarRecordsPanel`, `prmSimilarLocationsPanel` and `prmLocationAddressTypeahead` do **not** import `PrmExceptionLoggerUtil` and log nothing. An 8-second timeout (`TIMEOUT_MS = 8000`) or a network failure — the most likely fail-open on large Tax IDs (6,284 groups) and large groups (AVR LAB SERVICES, 5,641 locations) — leaves no row anywhere.
- QA, last 30 days: 0 screen-guard rows in `PRM_ExceptionLog__c`.

### Evidence status

- Group: Gates 3 and 4 not proven (host-specific Gate 3 runs in US-2 and US-6 to US-9).
- Location: Gates 0–8 have no recorded evidence; Gate 3 (standardized address) and Gate 4 (hand-off parity) are the known gaps; CQ-26 county key fixed 2026-11-10, Gate 4 to re-run.
- Service coverage: `PRM_LocationDuplicateMatchService` 83% (raised to 85% in US-1).

---

## Acceptance Criteria

**AC-1 — Keyboard-only use of every panel**

**Given** a Credentialing Specialist who uses only the keyboard is on a Group step or an address step of any live form,
**When** similar groups or locations appear and they work through them with Tab, Shift+Tab, Enter, Space, the arrow keys and Escape,
**Then** every card, Compare, View all, Load more, "Use this …", "Not a duplicate", Retry and each typeahead option can be reached and operated in a logical order,
**And** the View-all window keeps focus inside it while open and returns focus to the button that opened it when closed,
**And** focus is never lost to the page body.

**AC-2 — Screen-reader announcements**

**Given** a Credentialing Specialist uses a screen reader on any live form,
**When** the check starts, finishes, blocks Next, fails, or a typeahead list opens,
**Then** each change is announced once in plain words, including the match class ("Confirmed match", "Probable match") and the score,
**And** a blocking message is announced as an alert,
**And** no meaning depends on colour alone and text meets the colour-contrast standard.

**AC-3 — Specialists with ordinary access see only what they may see**

**Given** a Credentialing Specialist and an Ancillary Cred Specialist who each hold only their standard credentialing access,
**When** they run the group and location replay cases that involve records they cannot see,
**Then** no group, provider or location they cannot see is shown or used to block them,
**And** everything they can see behaves exactly as it does for an administrator,
**And** no form data appears in the exception log.

**AC-4 — Group replay on the live forms**

**Given** the live versions of all five forms are active in QA,
**When** the group replay cases R1 to R9 are run on the live PAR form, and R1, R5, R7 and R9 on each of the other four forms,
**Then** every case gives its expected result,
**And** no genuinely different group among the 20 sampled under shared Tax IDs is shown as "Confirmed",
**And** the large Tax ID case completes within the agreed time.

**AC-5 — Location replay on the live forms**

**Given** the live address-form versions are active in QA,
**When** the location replay cases R1 to R38 are run on the live PAR form, and the cases agreed in US-7 and US-8 on Off-Cycle and Delegated,
**Then** every case gives its expected result with a screenshot and a recorded response,
**And** location Gates 0 to 8 each have recorded evidence,
**And** no case shows a false "Confirmed" block.

**AC-6 — Business walkthrough sign-off**

**Given** the replay evidence is complete,
**When** a Credentialing Specialist, an Ancillary Cred Specialist and the Product Owner walk through the agreed cases on each form,
**Then** they accept the wording, the block and advisory behaviour, and the reuse flow,
**And** any change they request is either fixed and re-run or recorded as a follow-on before release.

**AC-7 — Production versions are built the supported way**

**Given** the screen guard is being released to production,
**When** each new form version is created and activated in production,
**Then** it is created through the OmniStudio designer or a DataPack deployment, never by writing the compiled form definition directly,
**And** every form that embeds a changed address form is re-activated after it so the change is visible,
**And** each production version opens in the designer and previews without error.

**AC-8 — Access for both specialist roles** *(Pattern C)*

- **PRM_CredentialingUser** (production):
  - Apex class access: `PRM_DuplicateMatchService`, `PRM_LocationDuplicateMatchService`, `PRM_ExistingAccountService` (enabled)
  - Object level / Field level: no change (read-only, user mode; fields already visible in the existing pickers)
- **PRM_AncillaryCredSpecialist** (production):
  - Apex class access: `PRM_DuplicateMatchService`, `PRM_ExistingAccountService` (enabled — from US-9)
  - Object level / Field level: no change
- **Verification:** a user holding only `PRM_AncillaryCredSpecialist` (no `PRM_CredentialingUser`) runs the Ancillary panel without an access error.

**AC-9 — Rollback in minutes**

**Given** the screen guard is live in production and a serious defect is reported,
**When** the release lead follows the rollback runbook,
**Then** the prior version of each changed form is active again within 30 minutes,
**And** the forms behave exactly as before the release, with no data clean-up needed,
**And** the Apex and components may stay deployed unused.

**AC-10 — POC copies removed and the record-writing copy can no longer run**

**Given** the live versions have passed AC-4 to AC-6,
**When** the POC copies are retired,
**Then** neither POC form name has an active version and all three POC versions are deleted,
**And** nothing in QA or production still launches or embeds them,
**And** any records created while the record-writing POC version was active have been identified and reported to the Product Owner.

**AC-11 — The POC copy that writes records is made safe before anyone uses it again (CQ-21)**

**Given** the Group POC copy that still writes records is active in QA,
**When** the dev lead resolves CQ-21,
**Then** that version is deactivated, or its three record-writing actions are removed, before any further POC session,
**And** the decision and date are recorded in the location design's CQ-21 row.

**AC-12 — Every fail-open is recorded and reviewed**

**Given** a group check, location check or typeahead on any live form errors or times out and lets the specialist continue,
**When** support reviews the exception log,
**Then** the failure appears with the form it came from, the kind of failure (error or timeout) and the time, and without any form data,
**And** a saved view lists all screen-guard failures for the last 7 days,
**And** a named owner reviews it on an agreed schedule and raises a defect when failures exceed the agreed threshold.

---

## Technical Implementation (high-level)

No record-creating outcomes exist in this story (screen guard, zero DML), so Pattern E field specifications are not needed.

| Component | Type | Change | AC ref |
|---|---|---|---|
| `prmSimilarRecordsPanel`, `prmSimilarLocationsPanel`, `prmLocationAddressTypeahead` | Existing LWCs | Accessibility fixes from the audit (focus order, `aria-live="polite"` results, `role="alert"` block, combobox `aria-expanded`/`aria-activedescendant`, modal focus trap/restore, contrast). Jest assertions for each attribute. | AC-1, AC-2 |
| Same three LWCs | Existing LWCs | Client-side fail-open logging through `PrmExceptionLoggerUtil` on error and on the 8 s timeout: process name = component name, payload = `{sourceFlow, kind: error|timeout, elapsedMs}` only. Throttle to one log per element per form session. | AC-12 |
| `PRM_LocationDuplicateMatchService` | Existing Apex (read-only) | Add `sourceFlow` (passed by the panel/typeahead) to the log payload next to the fingerprint. Test asserts no OmniScript payload is logged. | AC-3, AC-12 |
| `PRM_ExceptionLog__c` | New list view (or report) "Duplicate screen guard failures — last 7 days" | Filter per SOQL archive "US-10: Fail-open monitoring" (process names `PRM_DuplicateMatchService%`, `PRM_LocationDuplicateMatchService%`, `prmSimilar%`, `prmLocationAddressTypeahead%`). | AC-12 |
| Restricted-user test users (QA) | Test set-up | One user with `PRM_CredentialingUser` only; one with `PRM_AncillaryCredSpecialist` only; no View All / Modify All. Plus the existing `System.runAs` Apex tests. | AC-3, AC-8 |
| Evidence pack `requirements/DuplicatePrevention/evidence/` (new) | Document | Group R1–R9 (R10/R11 excluded — submit re-check out of scope), location R1–R38, Gates 0–8, Gate 3 per host, accessibility and restricted-user results, screenshots, response fingerprints. Records re-checked first with the 2026-11-09 SOQL archive Query 9. | AC-4, AC-5, AC-6 |
| Production OmniScript versions | OmniStudio designer (Create Version → Activate) or DataPack | Rebuild each US-2–US-9 version in the target org; activate embedded address forms first (`PractitionerParticipationAddressForm`, `DelegatedPractitionerAddressForm`), then re-activate their hosts (PAR, Add Additional Groups, Delegated) so the inlined definition refreshes. **Never** write `OmniProcessCompilation`. | AC-7 |
| Production deploy manifest | Metadata deploy | Apex: `PRM_DuplicateMatchNormalizer`, `PRM_DuplicateCandidateSelector`, `PRM_DuplicateMatchService`, `PRM_DuplicateSubmitGuard` (dependency, not wired), `PRM_ExistingAccountService` fix, `PRM_AddressMatchNormalizer`, `PRM_LocationCandidateSelector`, `PRM_LocationDuplicateMatchService` + tests (`RunSpecifiedTests`); US-1 Custom Metadata; the three LWCs; permission sets. Validate first (`sf project deploy validate`). | AC-7, AC-8 |
| `PRM_CredentialingUser`, `PRM_AncillaryCredSpecialist` | Permission sets | Deploy the class access; verify with SOQL archive "US-9 / US-10: Duplicate-check Apex access…" and "…Ancillary Cred Specialists who also hold PRM_CredentialingUser" in production. | AC-8 |
| Rollback runbook | Document | Capture each form's **production** active version number before release (QA today: PAR v118, address form v61, AAG v7, Off-Cycle v64, Delegated v27 + Delegated address form v12, Ancillary v44); rollback = re-activate those in the designer (address forms first, then hosts). Optional destructive change for the class access. | AC-9 |
| POC copies | OmniStudio designer | CQ-21 first (deactivate v1 or remove its three record-writing actions), then deactivate `…FormPOC` and `…AddressFormLocPOC`, delete all three versions; search FlexiPages, quick actions and custom tabs for the two SubTypes; confirm neither exists in production. | AC-10, AC-11 |

---

## Definition of done

- [ ] Keyboard-only and screen-reader passes recorded for all three components on every live host (screen reader + browser pair agreed in CQ-4); all defects fixed or logged with an owner.
- [ ] Restricted-user runs pass for both roles; no OmniScript data in `PRM_ExceptionLog__c`.
- [ ] Group R1–R9 and location R1–R38 evidence recorded on the live QA versions; location Gates 0–8 and each host's Gate 3 have evidence; 0 false Confirmed in the 20-group sample.
- [ ] Walkthrough sign-off from a Credentialing Specialist, an Ancillary Cred Specialist and the Product Owner recorded.
- [ ] Production versions created through the designer or a DataPack; each opens in the designer and previews; hosts re-activated after their embedded address forms.
- [ ] Class access verified in production for both permission sets, including a user with only `PRM_AncillaryCredSpecialist`.
- [ ] Rollback runbook with production prior-version numbers written and rehearsed once in QA (re-activate, check, re-activate the new versions).
- [ ] CQ-21 resolved and recorded; the three POC versions deleted; no launcher references remain; records created by POC v1 identified and reported.
- [ ] Client-side and location-service logging deployed; the 7-day failure view exists; owner and threshold agreed; a forced timeout in QA produces exactly one log row with the source form.
- [ ] Jest and Apex tests pass (≥ 85% on changed Apex).

---

## Clarification Questions (Before Implementation)

| # | Question | Recommendation | Default | Owner | Blocking? |
|---|---|---|---|---|---|
| 1 | **CQ-21.** `PractitionerParticipationFormPOC` v1 (record-writing) is active in QA today and v2 is inactive — the reverse of 2026-11-10. Deactivate v1 now, or remove its three actions? | Deactivate v1 immediately (no one needs it; v2 covers every POC case) and delete all POC versions once the live versions pass replay | Flag only until the dev lead decides | Dev lead | **Yes** (data safety) |
| 2 | Were any Case Managers, groups or locations created from POC v1 while it was active? Who decides whether they are kept? | Query records created by the POC testers between the activation times and list them for the Product Owner | Report, do not delete | Dev lead + Product Owner | No |
| 3 | Production release path for OmniScripts: designer rebuild in production, or DataPack from QA? | DataPack from QA (repeatable, reviewable) with activation in production; designer rebuild only as a fallback | DataPack | Release manager | Yes |
| 4 | Which screen reader and browser pairs must pass (e.g. NVDA + Chrome, JAWS + Edge)? Is there a formal accessibility standard to cite? | NVDA + Chrome and JAWS + Edge, to WCAG 2.1 AA | NVDA + Chrome | Product Owner / Accessibility lead | No |
| 5 | Who owns the fail-open review, how often, and what threshold raises a defect? | Provider Data Management support lead, weekly; more than 5 failures in a week or any day with more than 2 on one form raises a defect | Weekly, 5 per week | Product Owner + Support | No |
| 6 | Do production Ancillary Cred Specialists also hold `PRM_CredentialingUser` (as all non-admins do in QA)? | Check with the archived query before release; the US-9 grant removes the dependency either way | Grant on both | Tech lead | No |
| 7 | Which Off-Cycle and Delegated location replay cases apply after US-7/US-8 (inline address step; Delegated address form)? | Take the subset US-7 and US-8 define; at minimum R1, R5, R14, R16, R26 equivalents | Subset from US-7/US-8 | QA lead | No |
| 8 | Rollback window: is 30 minutes acceptable for re-activating up to eight form versions? | Yes, with the runbook ordered address forms first | 30 min | Release manager | No |

---

## Impact Analysis

| Component | Type | Impact Level | Description |
|---|---|---|---|
| All US-2–US-9 OmniScript versions | OmniScript | HIGH | Production activation path, re-activation of hosts after embedded forms, rollback |
| `PRM/PractitionerParticipationFormPOC/English` v1/v2, `PRM/PractitionerParticipationAddressFormLocPOC/English` v1 | OmniScript (POC) | HIGH | Deactivated and deleted; v1 currently active and writes records |
| `prmSimilarRecordsPanel`, `prmSimilarLocationsPanel`, `prmLocationAddressTypeahead` | LWC | MEDIUM | Accessibility fixes and client-side logging; shared by every host |
| `PRM_LocationDuplicateMatchService` | Apex | LOW | Source flow added to the log payload |
| `PRM_CredentialingUser`, `PRM_AncillaryCredSpecialist` | Permission set | MEDIUM | Production class access |
| `PRM_ExceptionLog__c` | Object | LOW | New list view/report; more rows from client-side logging |
| `PRM_DuplicateSubmitGuard` | Apex | LOW | Deployed as a compile dependency only; not wired |

---

## Estimated Effort

| Component | Change Type | Size | Points | Notes |
|---|---|---|---|---|
| Accessibility audit (3 components × hosts) | QA | L | 3 | Keyboard + two screen-reader pairs |
| Accessibility fixes + Jest | LWC | M | 2 | Most ARIA is already in the panels; typeahead combobox is the main risk |
| Restricted-user set-up and runs | QA / config | M | 2 | Two QA users plus existing `runAs` tests |
| Replay evidence: group R1–R9 + location R1–R38 + Gates 0–8 on live versions | QA | XL | 5 | Location Gates 3 and 4 are the known gaps |
| Credentialing / Ancillary / Product Owner walkthrough + fixes | Business review | M | 2 | |
| Production OmniScript build (designer/DataPack), re-activation order | Release | L | 3 | Up to eight versions |
| Permission set verification in production | Config | S | 1 | Grants themselves come from US-2–US-9 |
| Rollback runbook + QA rehearsal | Release | S | 1 | |
| POC clean-up + CQ-21 + POC record audit | OmniStudio / analysis | M | 2 | |
| Fail-open logging (3 LWCs + location service) + 7-day view | LWC / Apex / config | L | 3 | |

**Total Estimated Effort:** 24 points — XXL (AI-estimated — validate with team)

**Remaining dev days:** about 7.5 developer-days (plus business time for the walkthrough). The POC already built the Apex, the panels, their ARIA basics and the replay matrices, so nothing is credited for design; what remains is evidence on the live versions (2.5 days), accessibility and restricted-user work (2 days), logging and monitoring (1 day), production build and rollback runbook (1.5 days) and POC clean-up (0.5 day).

---
---
