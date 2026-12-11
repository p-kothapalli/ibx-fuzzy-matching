# Duplicate Group Prevention — Reusable Similar Groups Panel (Epic, 6 stories)

> **Superseded in part (2026-11-11).** The screen-guard delivery is now
> [`Duplicate_Prevention_Screen_Guard_Epic.md`](./Duplicate_Prevention_Screen_Guard_Epic.md), which reflects the
> built POC: 80% Probable line in Custom Metadata, "Use this group" hand-off, all five forms, plus the location checks.
> Stories US-2, US-4 and US-6 below are replaced by that epic. US-1 is carried into its US-1. **US-3 (decision log) and
> US-5 (submit re-check) are not superseded**; they move to a future submit-time enforcement epic.

**Date:** 2026-10-28
**Vertical:** Provider Network Management (PNM)
**Status:** Draft for refinement — AI-generated, validate with the team
**Design source:** [`Duplicate_Prevention_UX_Design_Prompt.md`](./Duplicate_Prevention_UX_Design_Prompt.md) (v2) · [`Duplicate_Prevention_UX_Prototype.html`](./Duplicate_Prevention_UX_Prototype.html) (Tab 1 "Group step" and Tab 4 "Build spec")
**Evidence:** [`../SOQL/2026-10-21_DuplicateAccountAndPracticeLocation.md`](../SOQL/2026-10-21_DuplicateAccountAndPracticeLocation.md) · [`../SOQL/2026-10-28_DuplicateGroupReplayCheck.md`](../SOQL/2026-10-28_DuplicateGroupReplayCheck.md) · [`../SOQL/2026-10-28_DuplicateGroupPrevention.md`](../SOQL/2026-10-28_DuplicateGroupPrevention.md)

---

## Epic summary

Specialists can create a second group (vendor Account) for a group that already exists, because today's
check only recognises an exact name match. In QA, `[sf-id]` "[individual-provider] LLC" was created
on 2025-10-21 alongside the original `[sf-id]` because the typed name differed by **one space**.
Both have the same active Tax ID (EIN identifier `[tax-id]`).

This epic adds a **reusable "Similar groups" section** to the OmniScript Group step. It shows existing groups
that look like the one being typed and lets the specialist reuse one in a single click. It also blocks
confirmed duplicates and records every decision. A **server-side re-check** at submit guarantees that a
confirmed duplicate cannot be created even if the screen check is skipped.

### Decisions captured for this epic (2026-10-28)

| Topic | Decision |
|---|---|
| Scope | Group step only (Practice Location duplicates are a later epic) |
| Persona | Credentialing Specialist (Ancillary Cred Specialist on the Ancillary form) |
| Priority | P0 |
| Rollout | PAR first (pilot), then the other four Group-step OmniScripts |
| Confirmed duplicate override | **Nobody** — a confirmed duplicate can never be created. *(This differs from the prototype, which still shows a "Steward override" button; that button is out of scope.)* |
| Decision log | In scope (new object) |
| Existing-account-check bug | In scope (own bug-fix story) |
| Server re-check at submit | In scope |

### Stories and dependency order

| # | Story | Depends on | Size | Points |
|---|---|---|---|---|
| US-1 | Existing-group check no longer errors when the Tax ID belongs to a differently named group | — | M | 4 |
| US-2 | Similar-group matching service | — | XXL | 18 |
| US-3 | Duplicate decision log | US-2 | XL | 10 |
| US-4 | Reusable Similar Groups panel — PAR pilot | US-2, US-3 | XXL | 19 |
| US-5 | Server re-check before the group is saved — PAR and Add Additional Groups | US-2, US-3 | XXL | 16 |
| US-6 | Roll out the panel and the submit re-check to the other Group-step OmniScripts | US-4, US-5 | XXL | 22 |

```mermaid
flowchart LR
  US1[US-1 Bug fix] 
  US2[US-2 Matching service] --> US3[US-3 Decision log]
  US2 --> US4[US-4 Panel - PAR pilot]
  US3 --> US4
  US2 --> US5[US-5 Submit re-check]
  US3 --> US5
  US4 --> US6[US-6 Rollout to 4 OmniScripts]
  US5 --> US6
```

US-1 is independent and can ship first as a hotfix.

### Out of scope (follow-up epics)

- **Practice Location / Location Address duplicates** (prototype Tab 2).
- **Quick win**: trimming the typed group name in the `PRMCreateGroupRecords` Source System ID formula.
- **Database-level unique key** (`Account` normalized group key) and **clean-up of existing duplicates** (required before a unique key can be enforced).
- **Non-OmniScript creation paths**: the standalone Add Location LWC (`PRM_AddNewLocationUtilityHelper.ensureGroupAccount`), MuleSoft upserts and data loads.
- **Cross-form pair suppression** (a "not a duplicate" decision suppressing the same pair on future forms).
- Data-steward override of confirmed duplicates (decided: no override).

### Overlap with existing requirements

| Document | Overlap | Handling |
|---|---|---|
| [`../PAR_DeniedTerminated_RecordReuse_User_Stories.md`](../PAR_DeniedTerminated_RecordReuse_User_Stories.md) US-1 and US-2 | Both change the PAR `PractionerGroup` step (a "Previously Denied/Terminated" label on the `GroupTypeAhead` results). | No functional conflict: that epic changes the type-ahead results; this epic adds a new element after the type-ahead. Both create new PAR versions, so **merge them into one PAR version** if they are built in the same sprint. A terminated group found by this panel is offered for reuse, which is consistent with those stories. |
| [`../PARFormRedesign/`](../PARFormRedesign/) 01/02 and `prmAddressGroupManager` (source only) | The redesigned Group/Address manager also calls the existing-account check. | US-1 fixes the shared service, so the redesign benefits automatically. If the redesign replaces the Group step, place the US-4 panel inside it (see US-4 Clarification Question 6). |

---
---

# USER STORY 1: Group step existing-group check no longer errors when the Tax ID belongs to a differently named group

**Persona:** Credentialing Specialist
**Priority:** P0
**OmniScript:** `PRM_PractitionerParticipationForm_English` (active v118), `PRM_AddAdditionalGroups_English` (active v7), `PRM_AncillaryProviderForm_English` (active v44) — through their group-selection LWCs; no OmniScript change
**Integration Procedures:** N/A
**Relevant Requirements:** Duplicate Prevention epic (this file); QA evidence `[sf-id]` / `[sf-id]`

---

## Story

**As a** Credentialing Specialist,
**I want** the Group step's existing-group check to finish cleanly when the Tax ID I enter belongs to a group with a different name,
**So that** the terminated-group and duplicate warnings I rely on appear consistently, and false errors don't build up in the exception log.

**Why it matters:** Today a Tax ID that is on file under a differently named group makes the check fail
internally. It logs an error and silently returns "no warning", so the warning is skipped for reasons
nobody can see. This is the only safeguard on the Group step until US-4 ships.

---

## Current State (from codebase)

### `PRM_ExistingAccountService.extractExistingAccount(taxId, accName, accId)`

- **Location:** `force-app/main/default/classes/PRM_ExistingAccountService.cls` lines 47–52.
- Finds Accounts whose EIN identifier equals the Tax ID, then reads **one** Account into a single-record variable (`Account accs = [... Name = :accName ... LIMIT 1]`).
- When no Account under that Tax ID has the exact typed name, the query returns no rows and Apex throws `System.QueryException: List has no rows for assignment to SObject`. The `if (accs == NULL)` branch is unreachable.
- The catch block logs an **Error** through `PRM_ExceptionLogger.logException` (process name `PRM_ExistingAccountService.extractExistingAccount`) and returns `message = 'Unhandled exception'` with all flags false.
- With two or more same-name Accounts under the Tax ID (the QA pair), `LIMIT 1` picks one at random, so the duplicate/terminated flags depend on which row comes back.
- **Callers:**
  - From the org dependency index: `prmTextElementOverrideForGroupSelection` (PAR, Add Additional Groups), `prmGroupSelectionAncillaryProvider` (Ancillary), and `PRM_ExistingAccountServiceTest`.
  - In source but not yet deployed: `prmAddressGroupManager`.

---

## Acceptance Criteria

**AC-1 — Tax ID on file under a different group name: no warning, no error**

**Given** a Credentialing Specialist is on the Group step and Tax ID [tax-id] belongs only to groups named "[individual-provider] LLC",
**When** they enter Tax ID [tax-id] and type the group name "Riverside Family Practice",
**Then** no duplicate or terminated-group warning is shown,
**And** no error is recorded in the exception log for this check.

**AC-2 — Same Tax ID and same name, active group: duplicate warning still shown (regression)**

**Given** an active, participating group "Oakmont Pediatrics LLC" exists with Tax ID 112233445,
**When** the Credentialing Specialist enters Tax ID [tax-id] and types "Oakmont Pediatrics LLC" without selecting it from the drop-down,
**Then** the existing message "An existing Vendor Account with the same Tax ID exists, please select from the drop-down." is shown exactly as today.

**AC-3 — Same Tax ID and same name, terminated group: terminated warning still shown (regression)**

**Given** a terminated (inactive, not pending) group "Lakeside Ortho PC" exists with Tax ID 556677889,
**When** the Credentialing Specialist enters that Tax ID and name,
**Then** the terminated-group behaviour is unchanged from today.

**AC-4 — Several same-name groups under one Tax ID: consistent result**

**Given** two groups named "[individual-provider] LLC" share Tax ID [tax-id] and at least one of them is active,
**When** the Credentialing Specialist enters that Tax ID and name,
**Then** the duplicate warning is shown every time (the active group always takes precedence over pending, and pending over terminated),
**And** repeating the same entry always gives the same result.

**AC-5 — Tax ID not on file (regression)**

**Given** no group has Tax ID 998877665,
**When** the Credentialing Specialist enters that Tax ID and any name,
**Then** no warning is shown and no error is logged.

---

## Technical Implementation (high-level)

| Component | Type | Change | Notes |
|---|---|---|---|
| `PRM_ExistingAccountService` | Modified Apex class | Query into `List<Account>`. When empty, return the not-found response with no exception. Order the rows `IsActive DESC, PRM_Pending__c DESC, CreatedDate ASC` and evaluate the first. Keep the response contract (`accountExist`, `accountTermed`, `accountDuplicate`, `message`) unchanged. | AC-1, AC-4, AC-5. Sharing and `SYSTEM_MODE` stay as they are; the bug fix doesn't change them (see Clarification Question 1). |
| `PRM_ExistingAccountServiceTest` | Modified Apex test | Add tests: different name under a known Tax ID (asserts no `PRM_ExceptionLog__c` row), two same-name rows with mixed status, plus the existing happy paths. | AC-1 to AC-5 |
| `prmTextElementOverrideForGroupSelection`, `prmGroupSelectionAncillaryProvider` | Existing LWCs | No change; regression-test only. | AC-2, AC-3 |

---

## Definition of done

- [ ] AC-1 verified in QA: Tax ID [tax-id] with a different name shows no warning, and no new exception log row appears (the [QA query](../SOQL/2026-10-28_DuplicateGroupPrevention.md) returns no new rows after the test).
- [ ] AC-2 and AC-3 regressions pass on PAR, Add Additional Groups and Ancillary.
- [ ] AC-4 gives the same result on 5 repeated entries.
- [ ] At least 85% Apex coverage on `PRM_ExistingAccountService`, including the empty-result and multi-row paths.

---

## Clarification Questions (Before Implementation)

| # | Question | Impact | Owner |
|---|---|---|---|
| 1 | Should this check keep running in system mode (`without sharing`), or move to `with sharing` in a later hardening story? | Security review; doesn't change this fix | Technical |
| 2 | Is the unused `accId` parameter safe to keep as-is? (All three callers send it.) | API contract | Technical |

---

## Impact Analysis

| Component | Type | Impact Level | Description |
|---|---|---|---|
| `PRM_ExistingAccountService` | Apex | MEDIUM | Behaviour fix with no contract change |
| `prmTextElementOverrideForGroupSelection` | LWC | LOW | Receives correct flags instead of the error fallback |
| `prmGroupSelectionAncillaryProvider` | LWC | LOW | Same as above |
| `prmAddressGroupManager` (source only) | LWC | LOW | Same as above |

---

## Estimated Effort

| Component | Change Type | Effort | Notes |
|---|---|---|---|
| `PRM_ExistingAccountService` | Apex | M (2) | List query, ordering, empty handling |
| `PRM_ExistingAccountServiceTest` | Apex test | M (2) | 3 new tests |

**Total Estimated Effort:** 4 points — **M** (AI-estimated — validate with team)

---
---

# USER STORY 2: Similar-group matching service

**Persona:** Credentialing Specialist
**Priority:** P0
**OmniScript:** N/A (consumed by US-4, US-5 and US-6)
**Integration Procedures:** N/A
**Relevant Requirements:** Design prompt v2 §5 "Matching and normalization"; prototype `WEIGHTS` and `scoreAccount`; Product Owner (PO) open decisions 1–3

---

## Story

**As a** Credentialing Specialist,
**I want** the system to find existing groups that match what I typed, even when spacing, punctuation, letter case or a legal suffix differs, and to tell me why each one matched,
**So that** I can recognise an existing group before I create a second record for it.

**Why it matters:** Every duplicate in the QA evidence differs from its original only by formatting. An
exact-name check cannot catch them; a normalized, explained match can.

---

## Scope

| Input | Source on the Group step | Required |
|---|---|---|
| Tax ID | Group Tax ID (9 digits) | Yes |
| Group name | Group Name type-ahead text | Yes |
| Group NPI | Group NPI (10 digits) | No (supporting evidence only) |
| ZIP | Not on any of the five Group steps today | No (supporting only) |
| Already selected group | The group chosen from the drop-down, if any | No |
| Source flow | The OmniScript running the check | Yes (for the decision log) |

---

## Current State (from codebase)

- **`PRM_ExistingAccountService`**: matches by exact name under a Tax ID only (see US-1).
- **`PRMCreateGroupRecords`** (DataRaptor): when no existing group is selected, builds Source System ID as `CONCAT(GroupTaxId, "-", <typed name>)` without trimming. The Apex path in `PRM_AddNewLocationUtilityHelper` builds `TaxId-NPI`, so the two formats cannot recognise each other.
- **Standard Account Duplicate Rule**: Alert/Allow only, using standard name and address matching; it doesn't compare Tax ID or Source System ID.
- **Tax ID storage**: the Tax ID is held on an `Identifier` record (`PRM_Type__c = 'EIN'`, `IdValue`, `ParentRecordId` = the Account). `HealthCloudGA__TaxId__c` is null in QA.
- **Precedent for configurable weights**: `PRM_CAQHMatchWeight__mdt` (fields `PRM_FieldKey__c`, `PRM_FieldWeight__c`, `PRM_IsActive__c`, …).

---

## Acceptance Criteria

**AC-1 — Name differs only by spacing: Confirmed duplicate**

**Given** an active, participating group "[individual-provider] LLC" exists with Tax ID [tax-id-A],
**When** the system checks the entry Tax ID [tax-id] and group name " [individual-provider] LLC" (leading space),
**Then** the existing group is returned as **Confirmed duplicate**,
**And** the reason shown is "Same Tax ID and same legal name (differs only by spacing, case or punctuation)".

**AC-2 — Name differs by punctuation and case: Confirmed duplicate**

**Given** the same existing group,
**When** the system checks Tax ID [tax-id] with "john trzesniowski, l.l.c.",
**Then** the existing group is returned as **Confirmed duplicate**.

**AC-3 — Name differs only by legal suffix: Probable duplicate**

**Given** the same existing group,
**When** the system checks Tax ID [tax-id] with "[individual-provider]",
**Then** the existing group is returned as **Probable duplicate** with the reason "Same Tax ID; same name ignoring the legal suffix".

**AC-4 — Name is a close misspelling: Probable duplicate**

**Given** the same existing group,
**When** the system checks Tax ID [tax-id] with "[individual-provider] LLC",
**Then** the existing group is returned as **Probable duplicate** with the reason "Same Tax ID; similar name (NN% match)", where NN is at least the configured similarity threshold.

**AC-5 — Same Tax ID, unrelated name: Related, never blocking**

**Given** a group "Northside Imaging Associates" also exists under Tax ID [tax-id-A],
**When** the system checks Tax ID [tax-id] with "[individual-provider] LLC",
**Then** "Northside Imaging Associates" is returned as **Related (different group under the same Tax ID)**,
**And** it is never treated as a duplicate.

**AC-6 — Same NPI only: never Confirmed or Probable**

**Given** a group "Valley Wellness Group" has a different Tax ID but the same group NPI 1649692500,
**When** the system checks Tax ID [tax-id-A], "[individual-provider] LLC" and NPI 1649692500,
**Then** "Valley Wellness Group" is never classified as a Confirmed or Probable duplicate,
**And** if it is shown at all, its reasons include "Different Tax ID" as a negative signal and "Same NPI (supporting only)".

**AC-7 — Records that must never be returned**

**Given** groups exist that are marked as error records, have participation status "Administrative", have only delegated facilities, or are not visible to the Credentialing Specialist under sharing,
**When** the system checks a Tax ID and name that would otherwise match them,
**Then** none of those groups are returned.

**AC-8 — Terminated group still found**

**Given** a terminated group "Lakeside Ortho PC" exists with Tax ID 556677889,
**When** the system checks Tax ID [tax-id] with "Lakeside Ortho, P.C.",
**Then** the terminated group is returned as **Confirmed duplicate** with its status shown as "Terminated",
**And** it is offered for reuse like any other match (consistent with the PAR Denied/Terminated reuse stories).

**AC-9 — Not enough information: no search**

**Given** the Tax ID has fewer than 9 digits or the group name is blank,
**When** the system is asked to check the entry,
**Then** no search runs and the result is "Not enough information to check".

**AC-10 — Ranking and result limit**

**Given** a check produces more matches than the configured maximum (default 5),
**When** the results are returned,
**Then** they are ordered Confirmed, then Probable, then Related, then Insufficient evidence, and by score within each class,
**And** only the configured maximum is returned as main results, with the total count also reported.

**AC-11 — Each match explains itself**

**Given** any match is returned,
**When** the specialist views it,
**Then** every signal that contributed is listed with its point value, including negative signals,
**And** the match shows group name, Tax ID, group NPI, Source System ID, status (Active / Pending / Terminated), participation status, effective-from date, and who created it and when.

**AC-12 — Classification rules** *(Pattern D)*

**Given** a candidate group has been scored,
**When** its class is decided,
**Then** the class is set by the first rule that applies:

- **Confirmed duplicate =**
  - Same Tax ID **and** same legal name after normalization (spacing, case, punctuation; legal suffix **kept**), **or**
  - Same normalized Source System ID
- **Probable duplicate =**
  - Same Tax ID **and** (same name ignoring legal suffix **or** name similarity ≥ the configured threshold, default 85%), **or**
  - Total score ≥ the configured probable threshold (default 60)
- **Related (different group, same Tax ID) =** Same Tax ID, name not similar
- **Insufficient evidence =** Name similar but no Tax ID match, **or** total score ≥ the configured insufficient threshold (default 25)
- **Not returned =** Everything else

Normalization rules:

- **Name, exact comparison:** trim; collapse internal whitespace; case-fold; "&" → "and"; remove all characters except letters, digits and spaces.
- **Name, similarity only:** additionally strip legal suffixes (LLC, Inc, PC, PLLC, Corp, Co, Ltd, LP, LLP, PA), then use a character-pair (bigram) similarity.
- **Tax ID and NPI:** digits only.
- **Source System ID:** trim; case-fold; remove "." and ","; remove spaces around "-"; collapse whitespace.

**AC-13 — Configurable weights and thresholds** *(Pattern B — new Custom Metadata Type)*

- **API Name:** `PRM_DuplicateMatchWeight__mdt`
- **Label / Plural:** Duplicate Match Weight / Duplicate Match Weights
- **Visibility:** Public
- **Fields:**
  - `PRM_ObjectType__c` — Picklist (restricted): `Account` — Label "Object Type" — Required
  - `PRM_Category__c` — Picklist (restricted): `Signal`, `Threshold` — Label "Category" — Required
  - `PRM_Label__c` — Text(255) — Label "Display Label" (shown to the specialist as the reason text)
  - `PRM_Points__c` — Number(5,0) — Label "Points / Value" — Required (negative allowed)
  - `PRM_IsActive__c` — Checkbox — Label "Active" — Default true
  - `PRM_Description__c` — Text Area(255) — Label "Description" (admin rationale)
- **Seed rows (12):**

| DeveloperName | Category | Display Label | Points / Value |
|---|---|---|---|
| `Account_SameSourceSystemId` | Signal | Same Source System ID | 100 |
| `Account_SameTaxId` | Signal | Same Tax ID | 30 |
| `Account_DifferentTaxId` | Signal | Different Tax ID | -40 |
| `Account_SameLegalName` | Signal | Same legal name | 30 |
| `Account_SameNameIgnoringSuffix` | Signal | Same name ignoring the legal suffix | 20 |
| `Account_SimilarName` | Signal | Similar name | 15 |
| `Account_SameNpi` | Signal | Same NPI (supporting only) | 10 |
| `Account_SameZip` | Signal | Same ZIP (supporting only) | 5 |
| `Account_NameSimilarityPct` | Threshold | Name similarity threshold (%) | 85 |
| `Account_ProbableScore` | Threshold | Probable score threshold | 60 |
| `Account_InsufficientScore` | Threshold | Insufficient-evidence score threshold | 25 |
| `Account_MaxResults` | Threshold | Maximum main results | 5 |

---

## Technical Implementation (high-level)

| Component | Type | Change | Notes |
|---|---|---|---|
| `PRM_DuplicateMatchService` | New Apex class (`with sharing`) | `@AuraEnabled findSimilar(MatchRequest)` returns `MatchResponse { status, results[], totalCount }`. Also a bulk entry point `findSimilarBulk(List<MatchRequest>)` for US-5. Typed request/response inner classes. | AC-1 to AC-11 |
| `PRM_DuplicateMatchNormalizer` | New Apex class | Pure functions: `normalizeName`, `nameCore`, `bigramSimilarity`, `digits`, `normalizeSourceSystemId`. No SOQL. | AC-12. Port the prototype's `collapse`/`normName`/`nameCore`/`dice`/`ssidKey` 1:1 so the prototype test cases stay valid. |
| `PRM_DuplicateCandidateSelector` | New Apex selector | (1) `Identifier` where `PRM_Type__c = 'EIN'` and `IdValue IN :taxIds` and `PRM_IsErrorRecord__c = false`. (2) `HealthcareProviderNpi` where `Npi IN :npis`. (3) `Account` by Id with the display fields, excluding Administrative participation and error records, filtered to record type `PRM_Vendor` resolved by describe. All `WITH USER_MODE`. | AC-7. At most 3 SOQL per call, bulk-safe. |
| `PRM_RecordQueryServiceUtils.getAccountsWhereAllFacilitiesDelegated` | Existing Apex (reuse) | Exclude delegated-only groups, the same rule as today's check | AC-7 |
| `PRM_DuplicateMatchWeight__mdt` + 12 records | New CMDT + seed | Weights and thresholds | AC-13; mirrors `PRM_CAQHMatchWeight__mdt` |
| Display-field mapping | — | Source System ID = `HealthCloudGA__SourceSystemId__c`; status from `IsActive` + `PRM_Pending__c`; participation = `PRM_ParticipationStatus__c`; effective from = `PRM_EffectiveFrom__c`; Tax ID = EIN `Identifier.IdValue` | AC-11 |
| `PRM_DuplicateMatchServiceTest`, `PRM_DuplicateMatchNormalizerTest` | New Apex tests | One test per AC, plus the prototype's 10 regression cases, a bulk test (200 requests) and a sharing test (`System.runAs` with a restricted user) | ≥85% coverage |

---

## Definition of done

- [ ] All prototype regression cases pass in Apex: leading space → Confirmed; punctuation → Confirmed; suffix → Probable; same NPI only → never above Insufficient.
- [ ] AC-7 exclusions verified, including a `System.runAs` sharing test.
- [ ] CMDT deployed with 12 seed rows, and changing a weight changes the score without a deploy.
- [ ] `findSimilarBulk` with 200 requests stays within 3 SOQL and well under the CPU limit.
- [ ] At least 85% coverage on both new classes.

---

## Clarification Questions (Before Implementation)

| # | Question | Impact | Owner |
|---|---|---|---|
| 1 | **PO decision 3:** confirm that "same Tax ID + same normalized legal name" is a **Confirmed** duplicate. Because there is no override, a false positive would block a legitimate group. | Blocking rule | Product |
| 2 | **PO decision 1:** should the Source System ID rule also block, given that the Apex path writes `TaxId-NPI` and the DataRaptor writes `TaxId-Name`? | Blocking rule | Product / Technical |
| 3 | Should groups that only share the NPI (different Tax ID) be shown at all, or hidden? | Noise vs. visibility | Product |
| 4 | Is "PA" safe to treat as a legal suffix, given that some group names end in the state "PA"? | Similarity accuracy | BA |
| 5 | Should Tax ID matching include ended EIN identifiers (historical Tax IDs), or active only? Today's check includes some inactive ones. | Recall | BA |

---

## Impact Analysis

| Component | Type | Impact Level | Description |
|---|---|---|---|
| `PRM_DuplicateMatchService` (new) | Apex | HIGH | Core of the epic; used by US-4, US-5 and US-6 |
| `Identifier`, `HealthcareProviderNpi`, `Account` | Object | LOW | Read only |
| `PRM_RecordQueryServiceUtils` | Apex | LOW | Reused, no change |

---

## Estimated Effort

| Component | Change Type | Effort | Notes |
|---|---|---|---|
| `PRM_DuplicateMatchService` | Apex | XL (5) | Scoring, classification, DTOs, bulk entry |
| `PRM_DuplicateMatchNormalizer` | Apex | L (3) | Port of the prototype functions |
| `PRM_DuplicateCandidateSelector` | Apex | M (2) | 3 queries, user mode |
| `PRM_DuplicateMatchWeight__mdt` + seed rows | Config | L (3) | 6 fields, 12 rows |
| Tests | Apex test | XL (5) | 2 classes, prototype cases, bulk, sharing |

**Total Estimated Effort:** 18 points — **XXL** (AI-estimated — validate with team)

---
---

# USER STORY 3: Duplicate decision log

**Persona:** Credentialing Specialist
**Priority:** P0
**OmniScript:** N/A (written by the panel in US-4/US-6 and updated at submit in US-5)
**Integration Procedures:** N/A
**Relevant Requirements:** Design prompt v2 §6 E/F and output item 12 "Audit and reporting"

---

## Story

**As a** Credentialing Specialist,
**I want** each "use the existing group" or "not a duplicate" decision I make on the Group step to be saved with my reason,
**So that** my decision is kept when I resume a saved form, and reviewers can see why I reused or created a group.

**Why it matters:** Without a record, nobody can measure how often the warning is overridden or audit a
duplicate that slipped through. The server re-check (US-5) also needs this record to tell a reviewed
probable match from an unreviewed one.

---

## Acceptance Criteria

**AC-1 — Create the Duplicate Decision object** *(Pattern B)*

- **API Name:** `PRM_DuplicateDecision__c`
- **Label / Plural:** Duplicate Decision / Duplicate Decisions
- **Record Name:** Auto Number `DD-{0000000}`, label "Decision Number"
- **Sharing model (OWD):** Private
- **Allow Reports:** true · **Track Field History:** false · **Search:** false
- **Fields:**
  - `PRM_MatchedObject__c` — Picklist (restricted): `Account` — Label "Matched Object" — Required — Default `Account`
  - `PRM_ExistingRecord__c` — Lookup(Account) — Label "Existing Group" — Delete constraint: Clear value
  - `PRM_Decision__c` — Picklist (restricted): `Used Existing Group`, `Not a Duplicate` — Label "Decision" — Required
  - `PRM_MatchClass__c` — Picklist (restricted): `Confirmed`, `Probable`, `Related`, `Insufficient Evidence` — Label "Match Class"
  - `PRM_MatchScore__c` — Number(5,0) — Label "Match Score"
  - `PRM_MatchReasons__c` — Long Text Area(5000) — Label "Match Reasons"
  - `PRM_Reason__c` — Picklist (restricted): `Different legal entity under the same Tax ID`, `Existing record is in error and will be retired`, `Other` — Label "Reason"
  - `PRM_Comment__c` — Long Text Area(2000) — Label "Comment"
  - `PRM_EnteredGroupName__c` — Text(255) — Label "Entered Group Name"
  - `PRM_EnteredTaxId__c` — Text(9) — Label "Entered Tax ID"
  - `PRM_EnteredNpi__c` — Text(10) — Label "Entered NPI"
  - `PRM_SourceFlow__c` — Text(120) — Label "Source Flow"
  - `PRM_RowNumber__c` — Number(2,0) — Label "Group Row Number"
  - `PRM_Status__c` — Picklist (restricted): `Pending` (default), `Applied`, `Withdrawn` — Label "Status" — Required
  - `PRM_CaseManager__c` — Lookup(IndividualApplication) — Label "Case Manager" — Delete constraint: Clear value
  - `PRM_CreatedRecord__c` — Lookup(Account) — Label "Created Group" — Delete constraint: Clear value
- **Validation rule:** `PRM_CommentRequiredForOther` — a Comment is required when Reason = `Other`.
- **List view / report:** "All Duplicate Decisions" list view; report type "Duplicate Decisions with Existing Group".

**AC-2 — Field Access & Permission Sets** *(Pattern C)*

- **PRM_CredentialingUser:**
  - Object level: Read, Create
  - Field level:
    - Read and Edit on all fields **except** Status, Case Manager and Created Group.
    - Read on Status, Case Manager and Created Group.
  - Apex class access: `PRM_DuplicateMatchService`
- **PRM_DataModifyAll:**
  - Object level: Read, Create, Edit, View All Records
  - Field level: Read and Edit on all fields
- **PRM_DataViewAll, PRM_NetworkManagementQC:**
  - Object level: Read, View All Records
  - Field level: Read on all fields
- No permission set grants Delete.

**AC-3 — "Not a duplicate" decision is recorded**

**Given** the Similar groups section shows "[individual-provider]" (typed) as a Probable duplicate of the existing "[individual-provider] LLC",
**When** the Credentialing Specialist confirms "Not a duplicate" with the reason "Different legal entity under the same Tax ID",
**Then** a decision is saved showing the existing group, the decision, the reason, what was typed, and the match details,
**And** the decision stays Pending until the form is submitted.

**AC-4 — Records created on "Not a duplicate"** *(Pattern E)*

**Given** AC-3,
**When** the Credentialing Specialist confirms the decision,
**Then** the following record is created exactly as specified:

**Duplicate Decision — Create**

| Field | Value | Notes |
|---|---|---|
| Decision Number | {Auto Number DD-0000001} | system |
| Matched Object | Account | |
| Existing Group | {the candidate group} | lookup |
| Decision | Not a Duplicate | |
| Match Class | {class recalculated by the system at save time, e.g. Probable} | never taken from the screen |
| Match Score | {score recalculated by the system} | |
| Match Reasons | {one line per signal: label and points, e.g. "Same Tax ID (+30)"} | |
| Reason | {selected reason} | |
| Comment | {comment as entered; required when Reason = Other} | |
| Entered Group Name | {Group Name exactly as typed, untrimmed} | keeps the evidence |
| Entered Tax ID | {Group Tax ID, digits only} | |
| Entered NPI | {Group NPI, digits only; blank if not entered} | |
| Source Flow | {OmniScript Type/SubType/Language, e.g. PRM/PractitionerParticipationForm/English} | |
| Group Row Number | {1–4; 1 when the step has no repeat} | |
| Status | Pending | |
| Case Manager | {blank} | set at submit (US-5) |
| Created Group | {blank} | set at submit (US-5) |
| Owner | {the Credentialing Specialist} | |

**AC-5 — Records created on "Use this group"** *(Pattern E)*

**Given** the Similar groups section shows an existing group as a match of any class,
**When** the Credentialing Specialist clicks "Use this group",
**Then** the following record is created exactly as specified:

**Duplicate Decision — Create**

| Field | Value | Notes |
|---|---|---|
| Decision Number | {Auto Number} | |
| Matched Object | Account | |
| Existing Group | {the chosen group} | |
| Decision | Used Existing Group | |
| Match Class | {recalculated class} | |
| Match Score | {recalculated score} | |
| Match Reasons | {signals with points} | |
| Reason | {blank} | not asked |
| Comment | {blank} | |
| Entered Group Name | {Group Name as typed before the reuse} | |
| Entered Tax ID | {digits} | |
| Entered NPI | {digits or blank} | |
| Source Flow | {OmniScript Type/SubType/Language} | |
| Group Row Number | {1–4} | |
| Status | Pending | |
| Case Manager | {blank} | |
| Created Group | {blank} | |
| Owner | {the Credentialing Specialist} | |

**AC-6 — A confirmed duplicate can never be marked "Not a duplicate"**

**Given** an existing group is a Confirmed duplicate of what was typed,
**When** anyone tries to record "Not a duplicate" for it, from the screen or any other channel,
**Then** the attempt is refused with "This group already exists and cannot be created again. Use the existing group.",
**And** no decision is saved.

**AC-7 — "Other" needs a comment**

**Given** the Credentialing Specialist selects the reason "Other",
**When** they confirm without a comment,
**Then** the decision is not saved and they are asked to add a comment.

**AC-8 — Decision withdrawn when the specialist changes their mind** *(Pattern A + E)*

**Given** a Pending "Used Existing Group" or "Not a Duplicate" decision exists for a group row,
**When** the Credentialing Specialist clicks "Change Group", or changes that row's Tax ID or group name,
**Then** the earlier decision is withdrawn and the row is checked again.

**Duplicate Decision — Update**

| Field | Value | Notes |
|---|---|---|
| Status | Withdrawn | |

---

## Technical Implementation (high-level)

| Component | Type | Change | Notes |
|---|---|---|---|
| `PRM_DuplicateDecision__c` + 16 fields, validation rule, list view, report type | New custom object | As in AC-1 | AC-1 |
| `PRM_CredentialingUser`, `PRM_DataModifyAll`, `PRM_DataViewAll`, `PRM_NetworkManagementQC` | Modified permission sets | Object/FLS/class access as in AC-2 | AC-2. `PRM_AncillaryCredSpecialist` is added in US-6. |
| `PRM_DuplicateMatchService.recordDecision(DecisionRequest)` | New `@AuraEnabled` method | Re-runs the match for the one candidate on the server, rejects `Not a Duplicate` when the class is Confirmed, then inserts `WITH USER_MODE` (`AccessLevel.USER_MODE`). Returns the decision Id. | AC-3 to AC-7. The class is never trusted from the client. |
| `PRM_DuplicateMatchService.withdrawDecisions(List<Id>)` | New `@AuraEnabled` method | Sets Status = Withdrawn on the caller's own Pending decisions. | AC-8. A system-mode update of the owner's records only, with the reason documented in the code. |
| Tests | Apex test | Insert/withdraw happy path, Confirmed rejection, Other-without-comment, FLS test as a `PRM_CredentialingUser` user | ≥85% |

---

## Definition of done

- [ ] Object, fields, validation rule and permission sets deployed to QA. A `PRM_CredentialingUser` user can create but not edit Status, Case Manager or Created Group.
- [ ] AC-4 and AC-5 records match the Pattern E tables field by field (verify with the [QA query](../SOQL/2026-10-28_DuplicateGroupPrevention.md)).
- [ ] AC-6 rejection verified through the UI and through a direct Apex/API call.
- [ ] At least 85% coverage on the new methods.

---

## Clarification Questions (Before Implementation)

| # | Question | Impact | Owner |
|---|---|---|---|
| 1 | Which permission sets do PAR, Add Additional Groups and Off-Cycle users actually hold? Is `PRM_CredentialingUser` enough, or is `PRM_ReCredentialingUser` also needed? | Access | Technical |
| 2 | How long are Pending decisions from abandoned (never submitted) forms kept? | Data volume | Product |
| 3 | Are the account reasons final? Prototype values: "Different legal entity under the same Tax ID", "Existing record is in error and will be retired", "Other". | Picklist | Product |

---

## Impact Analysis

| Component | Type | Impact Level | Description |
|---|---|---|---|
| `PRM_DuplicateDecision__c` (new) | Object | MEDIUM | New audit object |
| 4 permission sets | Config | LOW | Additive access only |

---

## Estimated Effort

| Component | Change Type | Effort | Notes |
|---|---|---|---|
| `PRM_DuplicateDecision__c` + fields, validation rule, list view, report type | Object | L (3) | 16 fields |
| Permission sets (4) | Config | M (2) | |
| `recordDecision`, `withdrawDecisions` | Apex | L (3) | Server-side reclassification |
| Tests | Apex test | M (2) | |

**Total Estimated Effort:** 10 points — **XL** (AI-estimated — validate with team)

---
---

# USER STORY 4: Reusable Similar Groups panel — PAR pilot

**Persona:** Credentialing Specialist
**Priority:** P0
**OmniScript:** `PRM_PractitionerParticipationForm_English` (active v118 → new version)
**Integration Procedures:** None new. The existing type-ahead IP `PRM_IPExtractGroupNameBasedOnTINNPI` (active v4) is unchanged.
**Relevant Requirements:** Prototype Tab 1 (Group step) and Tab 4 ("Build spec: reusable prmSimilarRecordsPanel OmniScript element"); US-2; US-3

---

## Story

**As a** Credentialing Specialist,
**I want** to see existing groups that look like the one I'm entering while I'm still on the Group step, and reuse one with a single click,
**So that** I never create a second record for a group that already exists.

**Why it matters:** The right moment to stop a duplicate is before the specialist moves past the Group step.
After submit, the specialist has already entered addresses and locations against the wrong group.

---

## Scope

| Flow | OmniScript | Affected Step | Data Source |
|---|---|---|---|
| PAR (Practitioner Participation) | `PRM_PractitionerParticipationForm_English` | `PractionerGroup` ("Group"), Block `GroupInformation` (repeat, limit 4) | New `PRM_DuplicateMatchService` (US-2/US-3) |

---

## Current State (from codebase — active v118)

### `PractionerGroup` step, Block `GroupInformation`

Elements in order:

1. `GroupNPI` — "Group NPI" (required, 10 digits) and `GroupTaxId` — "Group Tax ID" (required, 9 digits), side by side.
2. Text Block override `prmTextElementOverrideForGroupSelection` (opens the Group Selection modal when an existing group is chosen; has a "Change Group" button).
3. `NpiErrorBlock`, then `DelegatedGroupMessage`.
4. `GroupTypeAhead` — "Group Name" (child IP action `PRM_IPExtractGroupNameBasedOnTINNPI`).
5. Validation `DuplicateAccountError`.
6. `AutoSelectedAddress`, then `UseAutoSelectedFacility`.
7. `PrimaryGroupSpecialty`, then the remaining group fields.

### Validation `DuplicateAccountError`

- **Shows when:** `accountDuplicate = true`, AND no existing group is selected, AND a name was typed.
- **Message:** "An existing Vendor Account with the same Tax ID exists, please select from the drop-down."
- **Gap:** it depends on the exact-name check in US-1, so it misses names that differ by spacing, case, punctuation or suffix.

### Formulas

- `AccountSelected = %GroupInformation|n:GroupTypeAhead-Block:ExistingGroupId%`
- `SelectedAccountName = %GroupInformation|n:GroupTypeAhead-Block:GroupTypeAhead%`

---

## Acceptance Criteria

**AC-1 — Similar groups appear while typing**

**Given** a Credentialing Specialist is on the Group step, has entered Group Tax ID [tax-id-A], and types " [individual-provider] LLC" without picking from the drop-down,
**When** they stop typing the group name,
**Then** a "Similar groups" section appears directly below Group Name showing "[individual-provider] LLC" labelled "Confirmed duplicate",
**And** the card shows why it matched, plus the group's Tax ID, NPI, status, participation status, effective-from date, and who created it and when.

**AC-2 — No similar groups**

**Given** the entered Tax ID and name match no existing group,
**When** the check finishes,
**Then** the section shows "No similar groups found" in a compact form,
**And** Next is not blocked.

**AC-3 — Reuse the existing group in one click**

**Given** the Similar groups section shows an existing group,
**When** the Credentialing Specialist clicks "Use this group",
**Then** the form behaves exactly as if they had picked that group from the Group Name drop-down: the group name is filled in and the usual Group Selection window opens,
**And** the decision is recorded (US-3 AC-5).

**AC-4 — A confirmed duplicate blocks Next, with no override**

**Given** a row has a Confirmed duplicate that has not been reused,
**When** the Credentialing Specialist clicks Next,
**Then** they stay on the Group step with the message "This group already exists. Select the existing group to continue.",
**And** no option to override or create the group anyway is offered to anyone.

**AC-5 — A probable duplicate needs a decision before Next**

**Given** a row has a Probable duplicate with no decision,
**When** the Credentialing Specialist clicks Next,
**Then** they stay on the Group step with the message "Review 1 probable match: use the existing group, or record why it is a different group."

**AC-6 — Record "Not a duplicate" for a probable match**

**Given** a Probable duplicate is shown,
**When** the Credentialing Specialist chooses "Not a duplicate…", picks a reason and confirms,
**Then** the card shows "Reviewed — not a duplicate" with the reason,
**And** that match no longer blocks Next,
**And** the decision is recorded (US-3 AC-4).

**AC-7 — Related and weak matches inform but never block**

**Given** the only matches are Related (different group, same Tax ID) or Insufficient evidence,
**When** the section displays them,
**Then** they appear in a collapsed "Other groups under this Tax ID" list,
**And** Next is not blocked.

**AC-8 — Group already picked from the drop-down**

**Given** the Credentialing Specialist picked an existing group from the Group Name drop-down,
**When** the section refreshes,
**Then** it shows "Existing group selected" and does not search or block.

**AC-9 — Each group row is checked separately**

**Given** the Credentialing Specialist has added three group rows and only row 2 has a Confirmed duplicate,
**When** they click Next,
**Then** Next is blocked with a message naming row 2,
**And** rows 1 and 3 show their own results unaffected.

**AC-10 — Changing the entry re-checks the row**

**Given** a row has a recorded decision,
**When** the Credentialing Specialist changes that row's Tax ID or group name, or clicks "Change Group",
**Then** the earlier decision is withdrawn (US-3 AC-8) and the row is checked again.

**AC-11 — Save for later and resume**

**Given** the Credentialing Specialist recorded decisions and clicked Save for later,
**When** they resume the form,
**Then** each row shows the same matches and the same decisions,
**And** they are not asked to decide again.

**AC-12 — Previous and Save for later are never blocked**

**Given** a row has an unresolved Confirmed or Probable duplicate,
**When** the Credentialing Specialist clicks Previous or Save for later,
**Then** the action proceeds normally.

**AC-13 — Check unavailable**

**Given** the similar-groups check cannot run (for example a timeout),
**When** the section loads,
**Then** it shows "Similar groups could not be checked right now. They will be checked again when you submit.",
**And** Next is not blocked (the submit re-check in US-5 still applies).

**AC-14 — The old exact-match message is retired**

**Given** the new section is live on the PAR Group step,
**When** a Credentialing Specialist types a name that matches an existing group under the same Tax ID,
**Then** the message "An existing Vendor Account with the same Tax ID exists, please select from the drop-down." no longer appears,
**And** the Similar groups section handles the case instead.

**AC-15 — Accessible and consistent with the Group step**

**Given** a Credentialing Specialist uses only a keyboard or a screen reader,
**When** results appear,
**Then** the number of results and any blocking message are announced,
**And** every button can be reached and used with the keyboard,
**And** each match class is shown with text and an icon, not colour alone,
**And** the section uses the same fonts, spacing and full-width layout as the other Group-step fields.

---

## Technical Implementation (high-level)

| Component | Type | Change | Notes |
|---|---|---|---|
| `prmSimilarRecordsPanel` | New LWC (Custom LWC OmniScript element) | `OmniscriptBaseMixin(LightningElement)`, `runtimeNamespace` `omnistudio`. Configured by `customAttributes` (lowercase): `objecttype`, `stepname`, `blockname`, `taxidfield`, `npifield`, `namefield`, `selectedidfield`, `outputnode`, `sourceflow`, `maxresults`, `blockonconfirmed`, `requirereviewonprobable`, `showscore`. Debounce 400 ms; calls `findSimilar`, `recordDecision`, `withdrawDecisions`. | AC-1 to AC-13, AC-15. Spec in prototype Tab 4. |
| Row awareness | LWC logic | Read the row index from `jsonDef.JSONPath` (`Step:Block\|N:Element`) with a substring parse, as `prmPractitionerSelector` does, **not** the `charAt(lastIndexOf(':')-1)` parse, which breaks at row 10 or above. | AC-9 |
| Next gate | LWC `@api checkValidity()` | Returns false while a Confirmed match is unreused (`blockonconfirmed`) or a Probable match has no decision (`requirereviewonprobable`). | AC-4, AC-5, AC-12 |
| Output node | OmniScript JSON | Writes `SimilarGroups` on the row: `{ status: clear \| usedExisting \| confirmedOpen \| probableOpen \| reviewed \| unavailable, candidateIds, decisionIds }`, using `omniUpdateDataJson` scoped to the row. | AC-10, AC-11; read by US-5 |
| "Use this group" hand-off | LWC → host | Writes `GroupTypeAhead-Block:ExistingGroupId` and `GroupTypeAhead-Block:GroupTypeAhead` on the row so that the existing `prmTextElementOverrideForGroupSelection` watcher opens the Group Selection modal. | AC-3 |
| `PRM_PractitionerParticipationForm_English` | New OmniScript version (from v118) | Add Custom LWC element `SimilarGroupsPanel` (width 12) directly after `GroupTypeAhead` in `GroupInformation`. Set `isActive=false` on Validation `DuplicateAccountError`. | AC-14. Merge with any PAR denied/terminated version in flight. |
| `prmSimilarRecordsPanel/__tests__` | Jest | Mock `omnistudio/omniscriptBaseMixin` inline (pattern from `prmSubmitGuardIPAction/__tests__`). Cover each class, the gate, row parsing (rows 1 and 10), resume, and the unavailable state. | |

**POC gates** (prove these before full build; each is already flagged in prototype Tab 4):

1. The row index resolves correctly inside the repeat block, including after rows are added or removed.
2. OmniStudio calls `checkValidity()` on **every** repeated instance when Next is clicked.
3. Writing `ExistingGroupId` from the panel opens the host's Group Selection modal.
4. Deactivating `DuplicateAccountError` doesn't break the `accountDuplicate`/`accountTermed` writes the selection override still makes.

---

## Definition of done

- [ ] AC-1 to AC-12 verified in QA on PAR using the [individual-provider] LLC replay (leading space → Confirmed, blocked; "Use this group" → existing group selected).
- [ ] All 4 POC gates documented as passed, with screenshots.
- [ ] AC-15 checked with keyboard-only navigation and VoiceOver.
- [ ] Jest tests pass (`npm run test:unit`), with ESLint and Prettier clean.
- [ ] PAR regression: group selection, Change Group, Save for later, and repeat add/remove all unchanged.

---

## Clarification Questions (Before Implementation)

| # | Question | Impact | Owner |
|---|---|---|---|
| 1 | Should the score be shown to specialists (`showscore`), or only the reasons? The prototype default is reasons only. | UI | Product |
| 2 | If "Use this group" picks a **terminated** group, should the panel hand off to the reuse path from the PAR Denied/Terminated stories? | Flow | Product |
| 3 | Confirm the exact blocking and review message wording. | Copy | Product |
| 4 | If POC gate 2 fails (OmniStudio calls `checkValidity` once per step, not per row), is a single step-level panel acceptable? | Design fallback | Technical |
| 5 | If POC gate 3 fails, should "Use this group" open the Group Selection modal itself? | Design fallback | Technical |
| 6 | If the PAR redesign (`prmAddressGroupManager`) replaces this step first, should the panel be embedded inside it instead? | Placement | Product / Technical |

---

## Impact Analysis

| Component | Type | Impact Level | Description |
|---|---|---|---|
| `PRM_PractitionerParticipationForm_English` | OmniScript | HIGH | New element; validation retired |
| `prmTextElementOverrideForGroupSelection` | LWC | MEDIUM | Receives the hand-off; unchanged code, regression risk |
| `PRM_IPExtractGroupNameBasedOnTINNPI` | IP | LOW | Unchanged |

---

## Estimated Effort

| Component | Change Type | Effort | Notes |
|---|---|---|---|
| `prmSimilarRecordsPanel` | LWC | XXL (8) | Cards, dialog, gate, row awareness, resume |
| Jest tests | LWC test | L (3) | |
| PAR OmniScript version | OmniScript element | L (3) | Add element, retire validation, regression |
| POC gates 1–4 | Spike | L (3) | |
| Accessibility pass | LWC | M (2) | |

**Total Estimated Effort:** 19 points — **XXL** (AI-estimated — validate with team)

---
---

# USER STORY 5: Server re-check before the group is saved — PAR and Add Additional Groups

**Persona:** Credentialing Specialist
**Priority:** P0
**OmniScript:** `PRM_PractitionerParticipationForm_English` (v118), `PRM_AddAdditionalGroups_English` (v7) — no OmniScript change expected
**Integration Procedures:** `PRM_CreateParFormRecords` (active v31 → new version), `PRM_CreateAdditionalGroups` (active v3 → new version); `PRM_CreateGroupScreenRecord` (active v8) unchanged
**Relevant Requirements:** Design prompt v2 §7 "Enforcement (UI alone is insufficient)"; US-2; US-3

---

## Story

**As a** Credentialing Specialist,
**I want** the system to check again for an existing group at the moment I submit,
**So that** a confirmed duplicate group can never be created, even if the screen check was skipped, failed, or another specialist created the same group a moment earlier.

**Why it matters:** The screen can be bypassed: the check might be unavailable (US-4 AC-13), a saved form
might be resumed after another specialist creates the group, or a future channel might skip the panel.
Without this re-check, "can never be created" would not hold.

---

## Current State (from codebase)

### `PRM_CreateParFormRecords` v31 (PAR submit)

Steps in order:

1. `GetFeatureConfigSetting`
2. `IP_PractitionerScreenRecordCreation`
3. `IP_PractitionerScreenExistingNPIRecordsUpdate`
4. `IP_CreateGroupScreenRecord`
5. `IP_CreatePractitionerAddress`
6. `IP_CreateProviderScreenRecords`
7. `IP_CreateContactScreenRecords`
8. `SV_PractitionerIds`
8.5. `RA_CreateCaseManagerAssociations`
9. `ResponseAction`

**Practitioner records are written at step 2, before the group at step 4.** A check placed inside the group step would leave a half-saved submission when it blocks.

### `PRM_CreateAdditionalGroups` v3

Steps in order:

1. `SV_PractitionerScreenRecordIds`
2. `IP_CreateGroupScreenRecord`
3. `IP_CreatePractitionerAddress`
4. `ResponseAction`

### `PRM_CreateGroupScreenRecord` v8

- A single DataRaptor Post `DRCreateGroupScreenRecords` (bundle `PRMCreateGroupRecords`) over `%PractionerGroup:GroupInformation%`.
- Also called by `PRM_CreateProviderScreenRecords` v8, so it is **not** modified here.

---

## Acceptance Criteria

**AC-1 — Clean submission: unchanged**

**Given** every group row either uses an existing group or has no Confirmed or unreviewed Probable match,
**When** the Credentialing Specialist submits the PAR form,
**Then** the submission completes and the group, Tax ID and NPI records are created exactly as today.

**AC-2 — Confirmed duplicate at submit: nothing is saved**

**Given** a group row would create a new group that is a Confirmed duplicate of an existing group (for example, another specialist created it after this form was saved for later),
**When** the Credentialing Specialist submits,
**Then** the submission stops before any record is created or changed,
**And** the message reads "Group row 2: '[individual-provider] LLC' already exists. Go back to the Group step and select the existing group.",
**And** their entries are kept so they can go back and fix the row.

**AC-3 — Unreviewed probable duplicate at submit: nothing is saved**

**Given** a group row would create a new group that is a Probable duplicate and there is no "Not a duplicate" decision for that pair,
**When** the Credentialing Specialist submits,
**Then** the submission stops before any record is created,
**And** the message asks them to review the probable match on the Group step.

**AC-4 — Reviewed probable duplicate at submit: allowed**

**Given** a group row has a Pending "Not a duplicate" decision for the Probable match,
**When** the Credentialing Specialist submits,
**Then** the new group is created,
**And** the decision is linked to the submission (AC-6).

**AC-5 — Same group typed in two rows of one submission**

**Given** rows 1 and 2 both type a new group "Harbor Point Dental LLC" with the same Tax ID,
**When** the Credentialing Specialist submits,
**Then** the submission stops with a message that the same group is entered twice.

**AC-6 — Decisions are linked on a successful submit** *(Pattern E)*

**Given** a submission completes and the form has Pending decisions,
**When** the group records have been saved,
**Then** each Pending decision is updated exactly as specified:

**Duplicate Decision — Update (Decision = Not a Duplicate)**

| Field | Value | Notes |
|---|---|---|
| Status | Applied | |
| Case Manager | {Case Manager of this submission} | |
| Created Group | {the new group created for that row} | matched by row, or by Tax ID + entered name under this Case Manager |

**Duplicate Decision — Update (Decision = Used Existing Group)**

| Field | Value | Notes |
|---|---|---|
| Status | Applied | |
| Case Manager | {Case Manager of this submission} | |
| Created Group | {blank} | no group created |

No other records are created or changed by this story. The group, Tax ID identifier and NPI records keep their current field mapping.

**AC-7 — Add Additional Groups has the same protection**

**Given** a Credentialing Specialist submits Add Additional Groups with a row that is a Confirmed duplicate,
**When** they submit,
**Then** the submission stops before any record is created, with the same message as AC-2.

---

## Technical Implementation (high-level)

| Component | Type | Change | Notes |
|---|---|---|---|
| `PRM_DuplicateMatchService` | Apex (implements `System.Callable`, the org convention for 46 Remote Action classes) | `call('assertNoConfirmedDuplicates', …)`: for each `GroupInformation` row with a blank `ExistingGroupId`, build a `MatchRequest`, run `findSimilarBulk` in **system mode** (so another user's group still blocks), and check within the batch for duplicates. Returns `{ ok, rowErrors[] }`. `call('applyDecisions', …)` sets Status, Case Manager and Created Group. | AC-2 to AC-6. System mode is documented: it enforces data integrity, not visibility. |
| `PRM_CreateParFormRecords` | New IP version (from v31) | New Remote Action `RA_CheckDuplicateGroups` **before step 2** (before any DML); Fail On Step Error = true; error response mapped to the user message. New Remote Action `RA_ApplyDuplicateDecisions` after `IP_CreateGroupScreenRecord`. | AC-1 to AC-6 |
| `PRM_CreateAdditionalGroups` | New IP version (from v3) | Same two steps around `IP_CreateGroupScreenRecord` | AC-7 |
| `PRM_CreateGroupScreenRecord` v8 | Existing IP | **No change** (shared with `PRM_CreateProviderScreenRecords`) | |
| Tests | Apex test | Callable contract: clean, Confirmed, unreviewed Probable, reviewed Probable, intra-batch duplicate, 4 rows bulk | ≥85% |

---

## Definition of done

- [ ] AC-2 verified in QA by replaying a saved PAR form after creating the same group from a second user: nothing is saved, and the message names the row.
- [ ] AC-1 regression: PAR and Add Additional Groups submissions without duplicates produce exactly the same records as before (compare the record counts in the IP debug log before and after).
- [ ] AC-6 decision fields verified with the [QA query](../SOQL/2026-10-28_DuplicateGroupPrevention.md).
- [ ] At least 85% coverage on the Callable methods.

---

## Clarification Questions (Before Implementation)

| # | Question | Impact | Owner |
|---|---|---|---|
| 1 | How does PAR show an IP error on submit today? Does the message reach the specialist verbatim, and do the form data stay intact? | AC-2 user experience | Technical |
| 2 | Does `PRM_CreateParFormRecordsContainer` run `PRM_CreateParFormRecords` synchronously or chained? If chained, the error path differs. | Error handling | Technical |
| 3 | Is the Case Manager already created before `PRM_CreateParFormRecords` runs (it is an input to the group DataRaptor)? | AC-6 linkage | Technical |
| 4 | Does `PRMCreateGroupRecords` return the new Account Id per row, or should the Tax ID + entered name fallback be used? | AC-6 linkage | Technical |

---

## Impact Analysis

| Component | Type | Impact Level | Description |
|---|---|---|---|
| `PRM_CreateParFormRecords` | IP | HIGH | Main PAR submit; new guard step |
| `PRM_CreateAdditionalGroups` | IP | MEDIUM | Same guard |
| `PRM_CreateGroupScreenRecord` / `PRMCreateGroupRecords` | IP / DR | LOW | Unchanged; regression only |
| `PRM_CreateProviderScreenRecords` | IP | LOW | Unaffected (doesn't get the guard; see Clarification Question 5 in US-6) |

---

## Estimated Effort

| Component | Change Type | Effort | Notes |
|---|---|---|---|
| `assertNoConfirmedDuplicates`, `applyDecisions` (Callable) | Apex | XL (5) | Row mapping, batch duplicates, system mode |
| `PRM_CreateParFormRecords` new version | IP | L (3) | 2 steps, error mapping |
| `PRM_CreateAdditionalGroups` new version | IP | M (2) | |
| Tests | Apex test | L (3) | |
| Regression (PAR + Add Additional Groups) | QA | L (3) | |

**Total Estimated Effort:** 16 points — **XXL** (AI-estimated — validate with team)

---
---

# USER STORY 6: Roll out the Similar Groups panel and submit re-check to the other Group-step OmniScripts

**Persona:** Credentialing Specialist (Ancillary Cred Specialist on the Ancillary form)
**Priority:** P0
**OmniScript:**
- `PRM_AddAdditionalGroups_English` (active v7)
- `PRM_OffCycleCredentialing_English` (active v64)
- `PRM_PractitionerCreation_English` (active v27, Delegated branch)
- `PRM_AncillaryProviderForm_English` (active v44)

**Integration Procedures:**
- `PRM_OffCycleRecordCreation` (active v22)
- `PRM_AncillaryFormRecordsCreationParent` (active v2) / `PRM_AncillaryFormRecordsCreation` (active v18)
- `PRM_DelegatedPractitionerCreation` (active v8)

**Relevant Requirements:** Prototype Tab 1 host picker (5 hosts) and Tab 4 reuse table; US-4; US-5

---

## Story

**As a** Credentialing Specialist,
**I want** the same Similar groups section and submit protection on every form where I enter a group,
**So that** a duplicate group can't be created just because I used a different form.

**Why it matters:** The group type-ahead and the untrimmed Source System ID formula exist on all five forms.
Fixing PAR alone would move duplicate creation to the other four.

---

## Scope

| Flow | OmniScript | Affected Step / Block | Element labels (NPI / Tax ID / Name) | Existing selection LWC | Save procedure |
|---|---|---|---|---|---|
| Add Additional Groups | `PRM_AddAdditionalGroups_English` v7 | `PractionerGroup` / `GroupInformation` (repeat, limit 4) | Group NPI / Group Tax ID / Group Name | `prmTextElementOverrideForGroupSelection` | `PRM_CreateAdditionalGroups` (guard added in US-5) |
| Off-Cycle | `PRM_OffCycleCredentialing_English` v64 | `PractitionerGroup` / `GroupInformation` (no repeat) | Group NPI / Group Tax ID / Group Name | `prmGroupSelectionOffCycle` | `PRM_OffCycleRecordCreation` v22 (`PRMCreateGroupRecordsForOffCycle`) |
| Delegated Practitioner Creation | `PRM_PractitionerCreation_English` v27 | `PractionerGroup` / `GroupInformation` (no repeat) | Practice Location NPI / Tax ID / Account Name | `prmTextElementOverrideForDelegatedCred` | `PRM_DelegatedPractitionerCreation` v8 |
| Ancillary | `PRM_AncillaryProviderForm_English` v44 | `Provider` (no block) | NPI / Tax ID / Provider Name | `prmGroupSelectionAncillaryProvider` | `PRM_AncillaryFormRecordsCreation` v18 (`PRMDRCreateAncillaryCaseCaseMgrAndAccount`) |

---

## Acceptance Criteria

**AC-1 — Same behaviour on every form**

**Given** a Credentialing Specialist is on the Group step of Add Additional Groups, Off-Cycle or Delegated Practitioner Creation,
**When** they enter a Tax ID and type a group name that matches an existing group,
**Then** the Similar groups section behaves exactly as on PAR (US-4 AC-1 to AC-15), using that form's own field labels.

**AC-2 — Ancillary form**

**Given** an Ancillary Cred Specialist is on the Provider Information step of the Ancillary form,
**When** they enter a Tax ID and type a provider name that matches an existing vendor,
**Then** the section titled "Similar providers" shows the matches,
**And** Confirmed and Probable matches gate Next exactly as on PAR.

**AC-3 — Off-Cycle "New Group?" answer**

**Given** an Off-Cycle Credentialing Specialist answered "Yes" to "New Group?" and typed a name that is a Confirmed duplicate,
**When** they click Next,
**Then** they are blocked and asked to use the existing group, as on PAR.

**AC-4 — Submit re-check on every form**

**Given** a submission from Off-Cycle, Delegated Practitioner Creation or Ancillary contains a new group that is a Confirmed duplicate, or an unreviewed Probable duplicate,
**When** the specialist submits,
**Then** the submission stops before any record is created, with the US-5 message,
**And** clean submissions create records exactly as today.

**AC-5 — Decisions on every form are logged and linked**

**Given** a specialist records decisions on any of the four forms,
**When** the form is submitted successfully,
**Then** the decisions are linked to the submission exactly as in US-5 AC-6,
**And** each decision's Source Flow names the form it came from.

**AC-6 — Ancillary Cred Specialist access** *(Pattern C)*

- **PRM_AncillaryCredSpecialist:**
  - Object level (Duplicate Decision): Read, Create
  - Field level:
    - Read and Edit on all fields except Status, Case Manager and Created Group.
    - Read on Status, Case Manager and Created Group.
  - Apex class access: `PRM_DuplicateMatchService`

---

## Technical Implementation (high-level)

| Component | Type | Change | Notes |
|---|---|---|---|
| `PRM_AddAdditionalGroups_English` | New OS version (from v7) | Add `SimilarGroupsPanel` after `GroupTypeAhead`; deactivate `DuplicateAccountError` | AC-1. Same `customAttributes` as PAR. |
| `PRM_OffCycleCredentialing_English` | New OS version (from **v64**, the active version; the repo has v63) | Add the panel after `GroupTypeAhead`, set `blockname` = `GroupInformation`, step `PractitionerGroup`, shown only when New Group? = Yes | AC-1, AC-3. Retrieve v64 first. |
| `PRM_PractitionerCreation_English` | New OS version (from v27) | Add the panel on the Delegated `PractionerGroup` step with the "Practice Location NPI / Tax ID / Account Name" fields | AC-1 |
| `PRM_AncillaryProviderForm_English` | New OS version (from v44) | Add the panel on step `Provider`, `blockname` empty, `npifield` = `npi`, `taxidfield` = `taxId`, `objecttype` label "providers" | AC-2 |
| `PRM_OffCycleRecordCreation` | New IP version (from v22) | `RA_CheckDuplicateGroups` before the first DML step; `RA_ApplyDuplicateDecisions` after group creation | AC-4, AC-5 |
| `PRM_AncillaryFormRecordsCreation` | New IP version (from v18) | Same two steps around `PRMDRCreateAncillaryCaseCaseMgrAndAccount` | AC-4, AC-5 |
| `PRM_DelegatedPractitionerCreation` | New IP version (from v8) | Same two steps | AC-4, AC-5. See Clarification Question 1. |
| `PRM_AncillaryCredSpecialist` | Modified permission set | AC-6 access | AC-6 |
| `prmSimilarRecordsPanel` | Existing LWC (US-4) | No code change expected: configuration only. Confirm the no-block (`blockname` empty) path. | |

---

## Definition of done

- [ ] For each of the four forms: the replay (leading space → Confirmed → blocked; "Use this group" → existing group selected) passes in QA.
- [ ] For each of the four save procedures: a Confirmed duplicate submission saves nothing, and a clean submission is unchanged.
- [ ] An Ancillary Cred Specialist can record decisions (AC-6).
- [ ] Regression on each form's existing group selection and Change Group.

---

## Clarification Questions (Before Implementation)

| # | Question | Impact | Owner |
|---|---|---|---|
| 1 | Delegated Practitioner Creation is being moved to the async Apex intake (`PRM_RecordCreationIPWrapper`, CLAUDE.md §4.2). If that cutover lands first, should the re-check go into the intake validator instead of `PRM_DelegatedPractitionerCreation`? | Placement | Technical |
| 2 | Off-Cycle has its own duplicate IP, `PRM_DuplicateAccountCheck` (active v4). Should the panel replace it or run alongside it? | Overlap | Technical / Product |
| 3 | Is "Similar providers" the right wording for the Ancillary form? | Copy | Product |
| 4 | Is the Ancillary vendor created in the same DataRaptor as the Case and Case Manager? If so, the guard must run before that DataRaptor to avoid creating a Case without a group. | Ordering | Technical |
| 5 | Should Provider Change (`PRM_CreateProviderScreenRecords`, which also calls `PRM_CreateGroupScreenRecord`) get the panel and the guard too? | Scope | Product |

---

## Impact Analysis

| Component | Type | Impact Level | Description |
|---|---|---|---|
| 4 OmniScripts | OmniScript | HIGH | New element on each Group step |
| 3 save IPs | IP | HIGH | New guard step before DML |
| `prmGroupSelectionOffCycle`, `prmTextElementOverrideForDelegatedCred`, `prmGroupSelectionAncillaryProvider` | LWC | MEDIUM | Receive the "Use this group" hand-off; regression only |
| `PRM_DuplicateAccountCheck` | IP | MEDIUM | Possible overlap on Off-Cycle |

---

## Estimated Effort

| Component | Change Type | Effort | Notes |
|---|---|---|---|
| `PRM_AddAdditionalGroups_English` version | OmniScript element | M (2) | Same as PAR |
| `PRM_OffCycleCredentialing_English` version | OmniScript element | M (2) | Retrieve v64; conditional show |
| `PRM_PractitionerCreation_English` version | OmniScript element | M (2) | |
| `PRM_AncillaryProviderForm_English` version | OmniScript element | L (3) | No block; different labels |
| `PRM_OffCycleRecordCreation` version | IP | L (3) | |
| `PRM_AncillaryFormRecordsCreation` version | IP | L (3) | |
| `PRM_DelegatedPractitionerCreation` version | IP | L (3) | Subject to Clarification Question 1 |
| `PRM_AncillaryCredSpecialist` | Config | S (1) | |
| Cross-form regression | QA | L (3) | |

**Total Estimated Effort:** 22 points — **XXL** (AI-estimated — validate with team)

---
---

## Epic effort roll-up

| Story | Points | Size |
|---|---|---|
| US-1 Existing-group check bug fix | 4 | M |
| US-2 Matching service | 18 | XXL |
| US-3 Decision log | 10 | XL |
| US-4 Panel — PAR pilot | 19 | XXL |
| US-5 Submit re-check — PAR + Add Additional Groups | 16 | XXL |
| US-6 Rollout to 4 OmniScripts | 22 | XXL |
| **Total** | **89** | AI-estimated — validate with team |
