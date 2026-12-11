# POC BUILD SPECIFICATION: PAR Duplicate Group Check

**Persona:** Credentialing Specialist  
**Priority:** P0  
**Target org:** QA sandbox (`[org-alias]`) only  
**OmniScript:** `PRM_PractitionerParticipationForm_English` — retrieve the active QA version before editing (v118 at design time)  
**Integration Procedures:** `PRM_CreateParFormRecords` — retrieve the active QA version before editing (v31 at design time); `PRM_CreateParFormRecordsContainer` v1 remains unchanged unless POC Gate 5 requires the documented fallback  
**Relevant Requirements:** `Duplicate_Group_Check_Solution_Design.md`; `Duplicate_Group_Prevention_User_Stories.md`; `Duplicate_Prevention_UX_Prototype.html`; `PAR_DeniedTerminated_RecordReuse_User_Stories.md`  
**Status:** Developer-ready POC specification  
**Supersedes for this POC:** Any conflicting POC guidance in `Duplicate_Group_Check_Solution_Design.md`, especially the proposed decision object, Custom Metadata weights, SOSL discussion, and the `LIKE` prefix candidate query  
**Audit revision (2026-11-04):** Terminated groups use the interim "shown, not reusable" rule; delegated groups are never filtered from matching; exact matching also covers the Source System ID name; selector, payload, Remote Action and governor contracts were tightened.

---

## Claude execution contract

This file is the implementation contract for the QA POC.

1. Build only the scope in this document.
2. Do not create `PRM_DuplicateDecision__c`.
3. Do not create `PRM_DuplicateMatchWeight__mdt`.
4. Do not use SOSL for candidate retrieval or duplicate classification.
5. Do not persist review decisions as Salesforce records. Persist them only in the current OmniScript JSON and revalidate them at submit.
6. Do not change the existing DataRaptor record-creation field mappings except where an approved POC gate explicitly requires it.
7. Retrieve the active QA OmniScript and Integration Procedure before creating new versions. Do not build from the stale repository version if QA is newer.
8. Deploy only to `[org-alias]`.
9. Do not activate the new PAR or submit-IP version until Apex/Jest tests and POC Gates 1–5 pass.
10. Do not commit unless explicitly asked.
11. Never hand off a terminated group. PAR v118 blocks terminated groups twice: at Next through `IPValidateTermedGroup` → `PRM_ValidateTermedGroupAndPL` → `SetErrorsTermedGroup`, and through the `accountTermed` flag that `prmTextElementOverrideForGroupSelection` reads from `PRM_ExistingAccountService`. Do not change either check in this POC. Terminated reuse belongs to the terminated-record reuse story.
12. Never filter a Confirmed or Probable candidate because it is delegated. The existing override already runs `PRMDRCheckIfGroupIsDelegated` whenever `ExistingGroupId` is set, and `DelegatedGroupMessage` blocks. Hiding a delegated exact match would remove the duplicate block.

---

## Story

**As a** Credentialing Specialist,  
**I want** the PAR Group step to distinguish exact group duplicates, similar group names, and other groups sharing the entered Tax ID and NPI,  
**So that** I reuse an existing group when appropriate and do not create a duplicate Account.

**Why it matters:** QA contains confirmed duplicate vendor Accounts created because spacing, punctuation, case, legal-suffix, and similar-name differences were not recognized by the current exact-name check. The check must prevent an exact normalized duplicate, require review of a fuzzy match, and still let the specialist inspect genuinely different groups under the same Tax ID and NPI.

---

## Scope

| Flow | OmniScript | Affected Step | Data Source |
|---|---|---|---|
| PAR | `PRM_PractitionerParticipationForm_English` | `PractionerGroup` → repeated block `GroupInformation` | New Apex matching service using `Identifier`, `HealthcareFacility`, and `Account` |

### In scope

- One reusable Custom LWC OmniScript element in each PAR Group row.
- NPI is mandatory before any duplicate search runs.
- Exact normalized-name classification and blocking.
- Fuzzy name classification using Sørensen–Dice bigram similarity.
- A hard-coded POC similarity threshold of 85%.
- Probable-match review with either “Use this group” or “Not a duplicate.”
- A lazy “View all” link for different-name Accounts sharing both Tax ID and NPI.
- Existing-group hand-off with the same payload used by the current type-ahead.
- Terminated groups shown and labeled "Terminated – not available for new requests," with no reuse action (interim rule).
- Authoritative submit-time recheck before any record-creation step.
- Fix to `PRM_ExistingAccountService` so a no-match result does not throw.
- Apex and Jest tests, QA deployment, replay tests, and governor measurements.

### Out of scope

- `PRM_DuplicateDecision__c` or any other new audit object.
- Custom Metadata configuration for thresholds or weights.
- SOSL.
- Terminated-group reuse, and any change to PAR's existing terminated-group or delegated-group checks.
- Cross-Tax-ID name discovery.
- NPI-only matches when Tax ID differs.
- Practice Location duplicate prevention.
- Rollout to Add Additional Groups, Off-Cycle, Delegated, or Ancillary.
- Historical duplicate cleanup or Account merging.
- A normalized unique database field.
- Production deployment.

---

## Locked POC decisions

| Decision | POC rule |
|---|---|
| Exact match | Same Tax ID and the exact normalized legal name equals either the Account Name or the name part of the Account's Source System ID. Legal suffix is retained. |
| Exact-match action | Confirmed duplicate; block Next until an existing group is used. No override. |
| Similar match | Same Tax ID and either the names match after removing a trailing legal suffix or fuzzy similarity is at least 85%. |
| Similar-match action | Probable duplicate; require “Use this group” or “Not a duplicate” with a reason. |
| Different names | If Tax ID and NPI both match but name similarity is below 85%, show a “View all” link rather than individual cards. |
| Missing NPI | Do not run the check. The component is invalid until a valid NPI is entered. |
| Decision persistence | OmniScript JSON only. No Salesforce decision record. |
| Threshold | Hard-coded at 85% for the POC. |
| Terminated exact/probable match | **Interim rule:** show it labeled "Terminated – not available for new requests," with no "Use this group" action. A terminated exact match still blocks creating a new group, consistent with PAR's current terminated-group rule. Reuse is deferred to the terminated-record reuse story. |
| Delegated match | Never filtered from matching. Selecting it triggers PAR's existing delegated-group check and message. |
| NPI role | Required input and supporting signal; it does not downgrade an exact normalized-name match when NPI differs. |
| Search technology | Indexed SOQL candidate retrieval followed by Apex normalization and fuzzy classification. |

---

## Current State (from codebase and QA)

### PAR Group step

- Active QA OmniScript at design time: `PRM_PractitionerParticipationForm_English` v118.
- Step: `PractionerGroup`.
- Repeat block: `GroupInformation`, limit 4.
- Existing elements:
  - `GroupNPI`
  - `GroupTaxId`
  - `TextElemOverrideForGroupSelection`
  - `GroupTypeAhead`
  - `DuplicateAccountError`
- The type-ahead invokes `PRM_IPExtractGroupNameBasedOnTINNPI` with NPI, Tax ID, and PNC.
- `GroupNPI` is already required in v118 (pattern `^\d{10}$`), and `GroupTaxId` is required (pattern `^\d{9}$`). The "NPI required" decision therefore adds no new burden on the specialist.
- Formulas `SelectedAccountName` (`GroupTypeAhead-Block:GroupTypeAhead`) and `AccountSelected` (`GroupTypeAhead-Block:ExistingGroupId`) feed the override's `PRM_ExistingAccountService` call. A correct `GroupTypeAhead-Block` hand-off therefore drives the existing checks automatically.

### Existing terminated-group and delegated-group checks

These stay unchanged. The panel must align with them.

| Check | Where | Effect today |
|---|---|---|
| Terminated group at Next | `IPValidateTermedGroup` → IP `PRM_ValidateTermedGroupAndPL` (`IsGroupCheck: true`) → `SetErrorsTermedGroup` on `TerminatedAccError` | Blocks a terminated group |
| Terminated/duplicate name | `prmTextElementOverrideForGroupSelection` → `PRM_ExistingAccountService` → `accountTermed` / `accountDuplicate` | `accountTermed` is true when the Account is not Active, not Pending, and not an error record |
| Delegated group | `prmTextElementOverrideForGroupSelection` → `PRMDRCheckIfGroupIsDelegated` (Tax ID + NPI) when `ExistingGroupId` is set → `DelegatedGroupMessage` | Blocks continuing with a delegated group |

### Existing type-ahead selection payload

The active type-ahead returns these keys:

- `AccountName`
- `ExistingGroupId`
- `TINID`
- `CaseManagerId`
- `CaseManagerNumber`
- `PNC`
- `Pending`
- `ExistingGroupIsActive`
- `ExistingGroupEffFrom`
- `IsActive`

The type-ahead display writes the selected name to `GroupTypeAhead`.

### Existing candidate retrieval

There are two type-ahead back ends, selected by PNC:

| Flow | Apex | Candidate rule | Payload `PNC` |
|---|---|---|---|
| Non-PNC | `PRM_OmniUtils.getGroupDataForTaxId` | Tax ID only (NPI is passed but not used to filter) | `Account.PRM_PNC__c` |
| PNC | `PRM_RecordQueryServiceUtils.getGroupDataForTaxIdNPI` | Tax ID/NPI intersection, falling back to Tax ID | Derived from qualifying `HealthcareFacility` records |

`PRM_RecordQueryServiceUtils` currently:

- Finds EIN `Identifier` records by Tax ID.
- Finds Account IDs for NPI through qualifying `HealthcareFacility` records whose NPI relationship matches the entered NPI.
- Uses the Tax-ID/NPI intersection when one exists and otherwise falls back to Tax ID.
- Excludes Administrative, error, NCPDP, and fully delegated results according to existing rules.
- Derives PNC from qualifying HealthcareFacility records.

The POC must not reuse the current fallback behavior for the “View all” link. “View all” is displayed only for the strict Tax-ID/NPI intersection.

### Existing duplicate check defect

`PRM_ExistingAccountService.extractExistingAccount`:

- Uses an exact Account Name comparison.
- Assigns a single-row query directly.
- Throws when the Tax ID exists but the typed name does not match a row.
- Uses `LIMIT 1` without deterministic ordering when multiple same-name Accounts exist.

### Existing submit flow

The active `PRM_CreateParFormRecords` version at design time executes:

1. Feature/config retrieval.
2. Practitioner record creation or existing-practitioner update.
3. Group-screen record creation.
4. Remaining practitioner address/provider/contact work.

The POC recheck must execute after the initial non-DML configuration lookup and before either practitioner record-creation branch.

---

## Acceptance Criteria

### AC-1 — NPI and Tax ID are required before checking

**Given** a Credentialing Specialist is entering a group and the NPI or Tax ID is incomplete,  
**When** they enter or change the group name,  
**Then** the Similar groups panel does not run a duplicate search,  
**And** the panel explains which required value must be completed,  
**And** the Group step cannot advance while the NPI or Tax ID remains incomplete.

### AC-2 — Exact normalized-name match is blocked

**Given** an existing group has the same Tax ID and the same legal name after spacing, case, and punctuation are normalized — either its current name or the name it was originally registered under,  
**When** the Credentialing Specialist enters that group,  
**Then** the group is displayed as a Confirmed duplicate,  
**And** the reason explains that the Tax ID and normalized legal name match,  
**And** the Group step cannot advance until an existing group is selected.

### AC-3 — NPI difference does not hide an exact duplicate

**Given** an existing group has the same Tax ID and exact normalized legal name but its stored NPI differs from the entered NPI,  
**When** the Credentialing Specialist enters the group,  
**Then** the group is still displayed as a Confirmed duplicate,  
**And** the NPI difference is clearly shown as supporting information,  
**And** the Group step remains blocked until an existing group is selected.

### AC-4 — Similar legal names are Probable duplicates

**Given** an existing group has the same Tax ID and its name either differs only by a trailing legal suffix or is at least 85% similar,  
**When** the Credentialing Specialist enters the group name,  
**Then** the existing group is displayed as a Probable duplicate,  
**And** the panel shows the similarity percentage and matching reasons,  
**And** the Group step cannot advance until the specialist uses the existing group or confirms that it is not a duplicate.

### AC-5 — Probable match can be reviewed as not a duplicate

**Given** the Similar groups panel displays one or more Probable duplicates and no Confirmed duplicate,  
**When** the Credentialing Specialist selects “Not a duplicate,” chooses a reason, and confirms the review,  
**Then** the Group step can advance,  
**And** the review remains associated with that group row while its Tax ID, NPI, name, and probable-candidate set remain unchanged,  
**And** no Salesforce audit record is created by the POC.

### AC-6 — Changing reviewed input requires a new review

**Given** a Credentialing Specialist reviewed a Probable match as not a duplicate,  
**When** they change the Tax ID, NPI, or group name,  
**Then** the prior review is cleared,  
**And** the matching check runs again when all required values are valid,  
**And** any new Probable result must be reviewed again.

### AC-7 — Different-name Accounts are available through View all

**Given** one or more existing Accounts have the same Tax ID and NPI but their names are below the 85% similarity threshold,  
**When** the Similar groups panel displays its results,  
**Then** those Accounts are not displayed as Confirmed or Probable cards,  
**And** the panel shows “View all {count} groups with this Tax ID and NPI,”  
**And** selecting the link opens a paginated list of those different-name Accounts.

### AC-8 — View-all list supports existing-group selection

**Given** the Credentialing Specialist opened the list of different-name Accounts sharing the Tax ID and NPI,  
**When** they choose an eligible group from the list,  
**Then** the form uses that existing group exactly as if it had been selected from the current group type-ahead,  
**And** the existing Group Selection modal and downstream behavior remain unchanged.

### AC-9 — No View-all result when the Tax-ID/NPI intersection is empty

**Given** Accounts exist under the entered Tax ID but none also match the entered NPI,  
**When** the Similar groups panel completes its check,  
**Then** no “View all groups with this Tax ID and NPI” link is shown,  
**And** exact or similar names under the Tax ID are still shown according to their classification.

### AC-10 — Terminated group is shown but not reusable (interim)

**Given** a Confirmed or Probable match is a terminated group,  
**When** the Similar groups panel displays it,  
**Then** it is labeled “Terminated – not available for new requests,”  
**And** no “Use this group” action is offered for it,  
**And** a terminated Confirmed match still prevents creating a new group with that name,  
**And** the panel shows the same guidance PAR shows today for terminated groups.

*Interim rule until the terminated-record reuse story ships. When reuse ships, this AC is replaced, not extended.*

### AC-11 — Multiple Confirmed candidates remain blocked

**Given** historical duplicates cause more than one existing Account to qualify as a Confirmed duplicate,  
**When** the Similar groups panel displays the result,  
**Then** every Confirmed candidate is shown,  
**And** the Group step remains blocked until the Credentialing Specialist selects one reusable group,  
**And** the panel does not silently choose a candidate.

### AC-12 — No matches allows the specialist to continue

**Given** no existing group is Confirmed or Probable and no different-name Account shares both the Tax ID and NPI,  
**When** the duplicate check completes,  
**Then** the panel shows that no similar groups were found,  
**And** the Credentialing Specialist can continue.

### AC-13 — Save and resume always rechecks

**Given** a Credentialing Specialist saved a form after reviewing the Similar groups panel,  
**When** they resume the form,  
**Then** the system checks the current group information against current Salesforce data again,  
**And** a prior “Not a duplicate” review is retained only when the entered values and probable-candidate set are unchanged,  
**And** a new Confirmed or Probable candidate requires action before continuing.

### AC-14 — Submit-time recheck prevents stale exact duplicates

**Given** no existing group was selected for a new group row,  
**When** the Credentialing Specialist submits the PAR form,  
**Then** the system checks the group again before creating any submission records,  
**And** submission stops if a Confirmed duplicate now exists,  
**And** the message identifies the affected group row and directs the specialist back to use the existing group.

### AC-15 — Submit-time recheck validates a Probable review

**Given** a Credentialing Specialist marked a Probable result as not a duplicate,  
**When** they submit the PAR form,  
**Then** the system recalculates the current candidate set and similarity results,  
**And** submission continues only when the reviewed input and current probable-candidate set still match,  
**And** submission stops when the match became Confirmed or the probable-candidate set changed.

### AC-16 — Duplicate new rows in one submission are stopped

**Given** two new Group rows have the same Tax ID and exact normalized legal name,  
**When** the Credentialing Specialist submits the PAR form,  
**Then** submission stops before any records are created,  
**And** the message identifies both conflicting rows.

### AC-17 — Screen-search failure does not lose entered work

**Given** the Similar groups panel cannot complete its screen-time check because of a technical error,  
**When** the error occurs,  
**Then** the specialist’s entered group information remains unchanged,  
**And** the panel explains that the group will be checked again at submit,  
**And** the technical failure is logged for support.

### AC-18 — Submit-check failure stops submission

**Given** the system cannot complete the authoritative duplicate check,  
**When** the Credentialing Specialist submits the PAR form,  
**Then** no submission records are created,  
**And** the specialist sees a retry message,  
**And** the technical failure is logged for support.

### AC-19 — Keyboard and screen-reader operation

**Given** a Credentialing Specialist uses keyboard navigation or assistive technology,  
**When** Similar groups results are displayed,  
**Then** the result status is announced,  
**And** every action identifies the group it affects,  
**And** classification is communicated with text rather than color alone.

### AC-20 — Delegated groups follow the existing delegated handling

**Given** a Confirmed or Probable match is a delegated group,  
**When** the Similar groups panel displays its results,  
**Then** the delegated group is not hidden,  
**And** when the Credentialing Specialist uses it, PAR shows its existing delegated-group message exactly as it does after a type-ahead selection.

### AC-21 — Previously selected group is not re-checked

**Given** the Credentialing Specialist already selected an existing group for the row,  
**When** the Similar groups panel evaluates the row,  
**Then** it does not run a duplicate search,  
**And** it does not block the Group step.

---

## Technical Implementation (high-level)

| Component | Type | Change | Notes |
|---|---|---|---|
| `prmSimilarRecordsPanel` | New LWC | Repeated-row panel, result cards, review, View all, existing-group hand-off, Next gate | Drives AC-1–AC-13, AC-19, AC-20 and AC-21 |
| `PRM_DuplicateMatchNormalizer` | New Apex class | Exact normalization, legal-suffix core, Dice similarity, request/candidate fingerprints | Pure logic; no SOQL/DML |
| `PRM_DuplicateCandidateSelector` | New Apex selector | Bulk Tax ID, NPI/facility, Account-detail, display, and lazy-page retrieval | Separate user-mode and authoritative methods |
| `PRM_DuplicateMatchService` | New Apex class, `with sharing`, `@AuraEnabled`, `Callable` | Screen matching, View-all pagination, submit recheck dispatch | No decision-record DML |
| `PRM_ExistingAccountService` | Modified Apex | Fix no-row exception and deterministic result precedence | Preserve response contract |
| `PRM_PractitionerParticipationForm` | New OmniScript version | Add panel after `GroupTypeAhead`; disable `DuplicateAccountError` | Retrieve active QA version first |
| `PRM_CreateParFormRecords` | New IP version | Add authoritative duplicate Remote Action before first DML | Fail On Step Error = true |
| `PRM_CreateParFormRecordsContainer` | Existing IP | No change unless Gate 5 fallback is needed | v1 at design time |
| `IPValidateTermedGroup` / `PRM_ValidateTermedGroupAndPL` | Existing OmniScript action / IP | No change | Panel never hands off a terminated group (AC-10 interim) |
| `PRMDRCheckIfGroupIsDelegated` | Existing DataRaptor, called by the override | No change | Fires on hand-off (AC-20) |
| `PRM_ExceptionLogger` | Existing Apex | Reuse for all Apex failures | No new logger |
| `PRM_CredentialingUser` + any other permission set held by PAR users | Existing permission sets | Add Apex class access for the new service class | Confirm the holder list in Phase 0; no new object/FLS |

### Components deliberately not created

- `PRM_DuplicateDecision__c`
- `PRM_DuplicateMatchWeight__mdt`
- Any normalized Account field
- Any trigger or trigger-handler change
- Any SOSL search service

---

### 1. Target architecture

```mermaid
flowchart LR
    OS["PAR Group row"] --> LWC["prmSimilarRecordsPanel"]
    LWC --> SVC["PRM_DuplicateMatchService"]
    SVC --> SEL["PRM_DuplicateCandidateSelector"]
    SVC --> NORM["PRM_DuplicateMatchNormalizer"]
    SEL --> EIN["Identifier — exact EIN"]
    SEL --> NPI["HealthcareFacility — exact NPI"]
    SEL --> ACC["Account — Vendor details"]
    LWC --> JSON["OmniScript row JSON"]
    LWC --> PICK["Existing Group hand-off"]
    SUBMIT["PRM_CreateParFormRecords"] --> GUARD["checkDuplicateGroups"]
    GUARD --> SVC
    GUARD -->|clear| EXISTING["Existing record-creation chain"]
    GUARD -->|blocked/error| STOP["Stop before DML"]
```

Search is two-stage:

1. Indexed structured candidate retrieval.
2. Deterministic normalization and fuzzy classification in Apex.

SOSL is not used because the prevention check must evaluate the complete Tax-ID candidate set, while SOSL is relevance-ranked and result-limited.

---

### 2. Matching rules

#### 2.1 Required inputs

Evaluate in this order:

1. **Existing group already selected.** If `GroupTypeAhead-Block:ExistingGroupId` is populated, set status `usedExisting` and stop. Do not validate inputs or call Apex (AC-21). The record-creation DataRaptor does not create an Account when `ExistingGroupId` is set, so no duplicate can result.
2. **Input validation**, as below.

- Tax ID: exactly 9 digits after non-digits are removed.
- NPI: exactly 10 digits after non-digits are removed.
- Group name: at least 3 normalized characters.

If any requirement is not met:

- Do not invoke Apex.
- Set row status to `incomplete`.
- `checkValidity()` returns false.

#### 2.2 Exact-name normalization

Implement `normalizeExactName(String value)`:

1. Return an empty string for null.
2. Convert non-breaking spaces, tabs, carriage returns, and line feeds to ordinary spaces.
3. Convert to lower case.
4. Replace `&` with the token `and`.
5. Delete periods, commas, straight apostrophes, and curly apostrophes.
6. Replace every other punctuation/separator run, including hyphens, slashes, parentheses, and underscores, with one space. Implement this with the Unicode pattern `[^\p{L}\p{N}]+` (in Apex source: `'[^\\p{L}\\p{N}]+'`). Never use `[^a-z0-9]`; it would delete accented letters.
7. Preserve letters and digits, including accented letters. Do not strip diacritics.
8. Collapse all whitespace runs to one space.
9. Trim.
10. Keep legal suffixes.

Required exact-normalization equivalences:

| Input A | Input B | Exact result |
|---|---|---|
| `[individual-provider] LLC` | ` JOHN TRZESNIOWSKI, LLC ` | Equal |
| `[individual-provider] L.L.C.` | `[individual-provider] LLC` | Equal |
| `Johnson & Johnson` | `Johnson and Johnson` | Equal |
| `O'Brien Medical` | `OBrien Medical` | Equal |
| `A-WARD COUNSELING` | `A - WARD COUNSELING` | Equal |
| `[individual-provider]` | `[individual-provider] LLC` | Not equal |

#### 2.3 Fuzzy core

Implement `normalizeCoreName(String value)`:

1. Start with `normalizeExactName`.
2. Remove trailing legal-suffix tokens, repeatedly, from this POC list:
   - `llc`
   - `inc`
   - `incorporated`
   - `pc`
   - `pllc`
   - `corp`
   - `corporation`
   - `co`
   - `company`
   - `ltd`
   - `lp`
   - `llp`
   - `pa`
3. Remove suffixes only at the end. Do not remove an embedded `pa`, `co`, or other suffix token.
4. Never remove the last remaining token. `PA LLC` becomes `pa`, not an empty string.
5. Collapse and trim again.
6. An empty core never equals anything, including another empty core.

#### 2.4 Fuzzy similarity

Implement Sørensen–Dice character-bigram similarity:

1. Use the fuzzy cores.
2. Remove spaces before forming bigrams.
3. Use multiset bigram counts: `similarity = 2 × |A ∩ B| / (|A| + |B|)`.
4. Length pre-filter: skip the bigram comparison and treat the pair as below threshold when `2 × min(|A|, |B|) / (|A| + |B|) < 0.85`. This is an upper bound on the similarity, so it never drops a real match. It avoids building bigrams for most of a 6,000+ name pool.
5. Return an integer percentage from 0 through 100, using floor, so 84.9 becomes 84.
6. Two equal non-empty cores return 100.
7. Empty values return 0.
8. The POC threshold is the Apex constant `NAME_SIMILARITY_THRESHOLD = 85`.

No score aggregation or signal weights are needed. Return the similarity percentage for display and ordering.

#### 2.5 Classification order

Evaluate candidates in this order:

| Priority | Classification | Rule | Blocking |
|---|---|---|---|
| 1 | `Confirmed` | Same Tax ID and the exact normalized entered name equals the exact normalized Account Name **or** the exact normalized Source System ID name part | Blocks; no override |
| 2 | `Probable` | Same Tax ID and equal fuzzy core | Requires Use Existing or Not a Duplicate |
| 3 | `Probable` | Same Tax ID and Dice similarity ≥ 85 | Requires Use Existing or Not a Duplicate |
| 4 | `Different` | Same Tax ID and same NPI, and not Confirmed/Probable | Non-blocking; lazy View-all list |
| 5 | Not returned | Everything else | None |

Source System ID name part:

- `HealthCloudGA__SourceSystemId__c` is a unique, case-insensitive External ID, created as `{TaxId}-{Name}`.
- When the value's first 10 characters are the 9-digit Tax ID followed by `-`, the name part is everything after them. Otherwise there is no name part.
- This catches renamed Accounts. Their Name changed, but the unique key still holds the original name, and a new insert with that name fails with `DUPLICATE_VALUE`.

Terminated:

- An Account is terminated when it is not Active, not Pending, and not an error record. This is the same rule `PRM_ExistingAccountService` uses for `accountTermed`.
- Terminated Accounts are still classified; terminated does not change Confirmed/Probable/Different.

NPI behavior:

- NPI is required before search.
- Same NPI is a display reason and is used to build the `Different` set.
- Different NPI does not suppress a Confirmed or Probable result under the same Tax ID.
- Same NPI with a different Tax ID is outside this POC.

#### 2.6 Ordering

- Confirmed first.
- Probable second.
- Within each class:
  1. Same NPI first.
  2. Higher similarity first.
  3. Active before pending before terminated.
  4. Earlier effective-from date.
  5. Account Id as the stable final tie-breaker.

Display every Confirmed candidate.

Display at most five Probable candidates in the main panel. Return `probableTotalCount` when more exist.

---

### 3. Candidate retrieval contract

All SOQL belongs in `PRM_DuplicateCandidateSelector`. Do not put SOQL in the service, normalizer, LWC controller, or loops.

Access mode: every selector method takes `System.AccessLevel accessLevel` (`AccessLevel.USER_MODE` for screen calls, `AccessLevel.SYSTEM_MODE` for the submit guard). Execute with `Database.queryWithBinds(soql, binds, accessLevel)`. There is no Apex type called `AccessMode`.

#### 3.1 Tax-ID candidate set

Selector method contract:

`findAccountIdsByTaxIds(Set<String> taxIds, System.AccessLevel accessLevel) : Map<String, Set<Id>>`

Criteria:

- `Identifier.PRM_Type__c` is EIN.
- `Identifier.IdValue` exactly matches a requested 9-digit Tax ID.
- Parent Account is populated.
- Identifier is not an error record.
- Include active and historical EIN rows needed to detect an existing Account; do not limit the prevention pool to the current type-ahead's reusable rows.

Return:

- Tax ID → distinct parent Account IDs.
- A separate Account → hand-off `TINID` map, containing only EIN rows that meet the type-ahead rule in `PRM_OmniUtils.getIdentifierMap`:
  - Active with a populated Effective From, **or**
  - Not active, Effective To blank, and not an error record.
- If an Account has no qualifying row, it gets no `TINID`. Its candidate is `canUseExisting = false` with reason "No current Tax ID record." It is still classified and can still block.

Recall check (Gate 4): this pool is EIN-only, like the type-ahead. The earlier design also used the Source System ID Tax-ID prefix. Before Gate 4 passes, measure how many vendor Accounts have a Source System ID Tax-ID prefix but no EIN Identifier. If the count is not trivially small, add a second probe on `HealthCloudGA__SourceSystemId__c LIKE '{taxId}-%'` (the field is an indexed External ID) and merge the IDs.

#### 3.2 NPI candidate set

Selector method contract:

`findAccountIdsByNpis(Set<String> npis, System.AccessLevel accessLevel) : Map<String, Set<Id>>`

Use the same relationship as the active type-ahead, but query it in two indexed steps rather than as a relationship filter:

1. `HealthcareProviderNpi` where `Npi IN :npis` → NPI record IDs.
2. `HealthcareFacility` where `PRM_NpiId__c IN :npiRecordIds` (a lookup to `HealthcareProviderNpi`, therefore indexed) → `AccountId`.
   - Exclude `PRM_NCPDP`.
   - Exclude error facilities.
   - Include the facility states used by `PRM_RecordQueryServiceUtils.getAccountForNPI`.

Confirm both query plans in Gate 4. Do not replace this with an assumed direct Account relationship on `HealthcareProviderNpi`.

Return NPI → Account IDs **and** Account → matched NPI, so cards can show "Same NPI" without another query.

#### 3.3 Account details for classification

Selector method contract:

Two methods, to keep large pools light:

- `findAccountsForClassification(Set<Id> accountIds, System.AccessLevel accessLevel) : List<Account>` — only Id, Name, `HealthCloudGA__SourceSystemId__c`, Active, Pending, Is Error Record, Record Type. Use this for the whole Tax-ID pool.
- `findVendorAccountsByIds(Set<Id> accountIds, System.AccessLevel accessLevel) : List<Account>` — the display fields below. Use it only for displayed candidates and the current View-all page.

Display fields:

- Id
- Name
- Source System ID
- Active
- Pending
- Is Error Record
- Participation Status
- Effective From
- Effective To
- `PRM_PNC__c` (non-PNC payload)
- Case Manager
- Case Manager Name
- Doing Business As Name
- Vendor Number lookup Name
- Created By Name
- Created Date

Base rules:

- Vendor record type resolved by DeveloperName.
- Exclude Administrative.
- Exclude Account error records.
- Do not remove terminated Accounts from the prevention candidate set.
- Do not remove delegated Accounts from the prevention candidate set.

#### 3.3a Raw Source System ID collision (submit guard only)

`findAccountIdsBySourceSystemIds(Set<String> sourceSystemIds) : Map<String, Id>` (system mode)

- Build the key for each new row exactly as the DataRaptor will write it: the raw, untrimmed `GroupTaxId + "-" + GroupTypeAhead-Block:GroupTypeAhead`. That is the formula in `PRMCreateGroupRecordsForOffCycle` (`IF(ISBLANK(ExistingGroupId), CONCAT(GroupTaxId, "-", GroupTypeAhead), NULL)`). Confirm that the PAR `PRMCreateGroupRecords` uses the same formula in Phase 0.
- Query `Account WHERE HealthCloudGA__SourceSystemId__c IN :keys` across **all** record types, including Administrative and error records.
- Any hit blocks the row. Administrative and error Accounts are excluded from the candidates, but they still hold the unique key, so the insert would fail with `DUPLICATE_VALUE` mid-submit.

#### 3.4 Candidate-set construction

For each request:

- `taxIds = account IDs from exact Tax ID`.
- `npiIds = account IDs from exact NPI`.
- `sameCombinationIds = intersection(taxIds, npiIds)`.
- Classify every Account in `taxIds` for Confirmed/Probable.
- `differentIds = sameCombinationIds - confirmedIds - probableIds`.

This preserves duplicate detection when NPI data is stale or differs, while keeping “View all” limited to the exact Tax-ID/NPI combination.

#### 3.5 Reuse eligibility

Delegation is **not** evaluated here. Do not call `getAccountsWhereAllFacilitiesDelegated` or query `PRM_InfoCodeAssignment__c`. The existing override's delegated check runs on hand-off (AC-20).

Compute eligibility only for:

- Confirmed candidates.
- The maximum five main Probable candidates.
- The current View-all page.

A candidate is **not** reusable when any of these is true; return the first matching reason:

| Rule | `notReusableReason` |
|---|---|
| Terminated (§2.5) | `Terminated – not available for new requests` |
| No qualifying `TINID` (§3.1) | `No current Tax ID record` |
| PNC flow and the facility-derived PNC is false | `Not available for PNC requests` — confirm against `PRM_RecordQueryServiceUtils` eligibility in Phase 0 |

For each displayed candidate return:

- `canUseExisting`
- `reuseType`: `Standard` or `Unavailable`
- `isTerminated`
- `notReusableReason`
- Full `selectionPayload` only when reusable

An unreusable candidate keeps its classification. A terminated Confirmed match still blocks.

#### 3.6 View-all pagination

`viewDifferentAccounts(RelatedRequest request) : RelatedPage`

Inputs:

- Tax ID
- NPI
- Entered name (used to recompute Confirmed/Probable server-side)
- Page size, default 25, maximum 50
- Last Account Name
- Last Account Id

Behavior:

- Recompute the strict Tax-ID/NPI intersection server-side.
- Recompute and remove Confirmed and Probable candidates server-side from the entered name. Accept no excluded-ID list from the client.
- Keyset query:

```sql
SELECT ... FROM Account
WHERE Id IN :differentIds
  AND (Name > :afterName OR (Name = :afterName AND Id > :afterId))
ORDER BY Name, Id
LIMIT :pageSizePlusOne
```

- Omit the keyset clause on the first page.
- SOQL string comparison and `ORDER BY Name` are both case-insensitive, so they agree. `Id` breaks ties between equal names.
- `hasMore` = the query returned `pageSize + 1` rows. Drop the extra row.
- `differentCount` and the View-all list come from the same `differentIds` set with no further filtering, so the count always matches the list. Unreusable rows are shown with their reason, not removed.

Do not use OFFSET pagination.

---

### 4. Apex DTO contract

#### 4.1 `MatchRequest`

```apex
public class MatchRequest {
    @AuraEnabled public String taxId;
    @AuraEnabled public String npi;
    @AuraEnabled public String name;
    @AuraEnabled public Boolean isPnc;
    @AuraEnabled public Integer rowNumber;
    @AuraEnabled public String sourceFlow;
}
```

#### 4.2 `MatchResponse`

```apex
public class MatchResponse {
    @AuraEnabled public String status;
    @AuraEnabled public List<Candidate> confirmed;
    @AuraEnabled public List<Candidate> probable;
    @AuraEnabled public Integer probableTotalCount;
    @AuraEnabled public Integer differentCount;
    @AuraEnabled public String requestFingerprint;
    @AuraEnabled public String probableFingerprint;
}
```

#### 4.3 `Candidate`

```apex
public class Candidate {
    @AuraEnabled public Id recordId;
    @AuraEnabled public String name;
    @AuraEnabled public String classification;
    @AuraEnabled public Integer similarityPercent;
    @AuraEnabled public Boolean sameNpi;
    @AuraEnabled public List<String> reasons;
    @AuraEnabled public Map<String, Object> display;
    @AuraEnabled public Boolean canUseExisting;
    @AuraEnabled public String reuseType;
    @AuraEnabled public Boolean isTerminated;
    @AuraEnabled public String notReusableReason;
    @AuraEnabled public Map<String, Object> selectionPayload;
}
```

#### 4.4 `RelatedRequest` and `RelatedPage`

```apex
public class RelatedRequest {
    @AuraEnabled public String taxId;
    @AuraEnabled public String npi;
    @AuraEnabled public String name;
    @AuraEnabled public Integer pageSize;
    @AuraEnabled public String afterName;
    @AuraEnabled public Id afterId;
}

public class RelatedPage {
    @AuraEnabled public List<Candidate> records;
    @AuraEnabled public Boolean hasMore;
    @AuraEnabled public String nextAfterName;
    @AuraEnabled public Id nextAfterId;
}
```

#### 4.5 Fingerprints

Fingerprints detect stale UI state; they are not authorization tokens.

`requestFingerprint`:

- SHA-256 of normalized Tax ID + NPI + exact normalized entered name.

`probableFingerprint`:

- SHA-256 of the sorted strings `{AccountId}:{similarityPercent}` for the current Probable candidates.

The submit recheck recomputes both fingerprints. It never trusts the classification or score stored by the client.

---

### 5. `PRM_DuplicateMatchService`

Declaration:

`public with sharing class PRM_DuplicateMatchService implements Callable`

Methods:

| Method | Purpose |
|---|---|
| `@AuraEnabled(cacheable=false) static MatchResponse findSimilar(MatchRequest request)` | Screen-time user-mode match |
| `@AuraEnabled(cacheable=false) static RelatedPage viewDifferentAccounts(RelatedRequest request)` | Lazy View-all page |
| `Object call(String action, Map<String,Object> args)` | OmniStudio Remote Action dispatcher |
| `checkDuplicateGroups(...)` through `call` | Authoritative bulk submit recheck |

Rules:

- Validate and normalize all inputs server-side.
- Never accept a classification from the LWC.
- Never accept `differentCount` from the LWC.
- No DML.
- Use `PRM_ExceptionLogger`.
- Return user-safe messages; do not return stack traces.
- Screen calls use user-mode selector paths.
- Submit recheck uses the authoritative selector path. The reason for system-level visibility must be documented. Account OWD is Public Read/Write in QA, but the submit guarantee must not depend on a future sharing change.

Remote Action response contract for `checkDuplicateGroups`:

| Outcome | Apex behavior | Output |
|---|---|---|
| All rows clear | Return normally | `{ "success": true, "blocked": false }` |
| Business block (Confirmed, stale/missing review, in-submission duplicate, Source System ID collision) | Return normally; do **not** throw | `{ "success": false, "blocked": true, "errorMessage": "<one message listing every blocked row>", "blockedRows": [2, 3] }` |
| Technical failure | Log with `PRM_ExceptionLogger`, then throw | IP stops via Fail On Step Error |

A business block must not depend on Fail On Step Error. The IP stops it explicitly (§7.1).

---

### 6. LWC contract — `prmSimilarRecordsPanel`

#### 6.1 Placement

- Add one element named `SimilarGroups` directly after `GroupTypeAhead` in each `GroupInformation` row.
- Disable `DuplicateAccountError` in the new PAR version.
- Keep `TextElemOverrideForGroupSelection`.
- Runtime namespace: `omnistudio`.
- Extend `OmniscriptBaseMixin(LightningElement)`.

#### 6.2 Custom attributes

| Property | PAR value |
|---|---|
| `stepname` | `PractionerGroup` |
| `blockname` | `GroupInformation` |
| `taxidfield` | `GroupTaxId` |
| `npifield` | `GroupNPI` |
| `namefield` | `GroupTypeAhead-Block:GroupTypeAhead` |
| `selectedidfield` | `GroupTypeAhead-Block:ExistingGroupId` |
| `ispnc` | `%IsPNCGroup%` — affects only reuse eligibility and the hand-off payload shape (§6.8); never the classification |
| `sourceflow` | `PRM/PractitionerParticipationForm/English` |
| `maxprobableresults` | `5` |

Do not add configurable threshold or score-weight properties. The POC threshold is fixed in Apex.

#### 6.3 Row resolution

Resolve the 1-based repeat-row number from `jsonDef.JSONPath` using substring parsing between the last `|` and `:`.

Support both OmniScript data shapes:

- One row stored as an object.
- Multiple rows stored as an array.

Do not use the single-character row parser from `prmTextElementOverrideForGroupSelection`.

#### 6.4 Search trigger

- Observe the current row values through an `@api jsonData` setter, following `prmTextElementOverrideForGroupSelection`.
- Apply the §2.1 order: an existing selection first, then input validation.
- Debounce 400 ms.
- Cache responses in the component, keyed by Tax ID + NPI + exact normalized name. Do not call Apex again for a key already answered in this session, except on resume (AC-13) and when "Retry" is selected.
- Assign a monotonic request sequence.
- Ignore responses whose sequence is older than the current request.
- Timeout: if no response arrives within 8 seconds, set `error` (fail-open; the submit guard remains authoritative) and ignore the late response.
- Clear prior review immediately when Tax ID, NPI, or name changes.
- Gate 1 must record whether the type-ahead writes `GroupTypeAhead` to the data JSON on each keystroke or only on blur/selection. The debounce applies in either case.

#### 6.5 UI state model

| Status | Meaning | `checkValidity()` |
|---|---|---|
| `usedExisting` | `ExistingGroupId` populated — evaluated first | true |
| `incomplete` | NPI, Tax ID, or name invalid | false |
| `searching` | Request in flight (8-second timeout) | false |
| `clear` | No Confirmed/Probable | true |
| `confirmedOpen` | Confirmed candidates exist; no group selected. Includes the case where every Confirmed candidate is unreusable (for example, terminated) | false |
| `probableOpen` | Probable candidates exist; not reviewed | false |
| `probableReviewed` | Not-a-duplicate review matches current request/candidate fingerprints | true |
| `error` | Screen search failed or timed out | true; submit guard remains authoritative |

When `confirmedOpen` has no reusable candidate, the message says the group already exists and cannot be used for a new request. Reuse PAR's existing terminated-group wording for terminated matches; retrieve it from the active version.

`@api checkValidity()` must:

- Set an inline message.
- Return the state result.
- Not mutate unrelated row data.

#### 6.6 Main panel

Confirmed and Probable cards show:

- Classification text.
- Group Name.
- Vendor Number.
- Tax ID.
- Group NPI or “NPI differs.”
- Active/Pending/Terminated status. Terminated cards read "Terminated – not available for new requests."
- Participation status.
- Effective-from date.
- Created by and date.
- Source System ID.
- Similarity percentage for Probable.
- Reason list.
- “Use this group” only when `canUseExisting` is true; otherwise the `notReusableReason` text.
- “Compare” as an inline expansion.

Probable-only action:

- “Not a duplicate.”
- Required reason.
- Required comment only when reason is `Other`.

POC reason values:

- `Different legal entity under the same Tax ID`
- `Name is similar but represents a different organization`
- `Other`

#### 6.7 View-all link and modal

Show only when `differentCount > 0`.

Label:

`View all {differentCount} groups with this Tax ID and NPI`

Behavior:

- Load the first page only when the link is opened.
- Page size 25.
- “Load more” uses the returned cursor.
- Each row shows the same concise identity/status fields.
- Each eligible row has “Use this group.”
- Close returns focus to the View-all link.

#### 6.8 Existing-group hand-off

When “Use this group” is selected, replace the row's `GroupTypeAhead-Block`. The server builds `selectionPayload` by mirroring the wrapper for the current flow, key for key. Do not merge the two shapes.

Non-PNC flow — mirror `PRM_OmniUtils.getAccountWrapperData`:

```json
{
  "GroupTypeAhead": "{Account Name}",
  "AccountName": "{Account Name}",
  "ExistingGroupId": "{Account Id}",
  "TINID": "{qualifying EIN Identifier Id, §3.1}",
  "CaseManagerId": "{Account PRM_CaseManager__c}",
  "CaseManagerNumber": "{Account PRM_CaseManager__r.Name}",
  "PNC": "{Account PRM_PNC__c}",
  "Pending": "{Account PRM_Pending__c}",
  "ExistingGroupIsActive": "{Account IsActive}",
  "ExistingGroupEffFrom": "{Account Effective From}",
  "IsActive": "{Account IsActive}"
}
```

PNC flow — mirror `PRM_RecordQueryServiceUtils.getAccountWrapperData`:

```json
{
  "GroupTypeAhead": "{Account Name}",
  "AccountName": "{Account Name}",
  "ExistingGroupId": "{Account Id}",
  "TINID": "{qualifying EIN Identifier Id, §3.1}",
  "CaseManagerId": "{Account PRM_CaseManager__c}",
  "CaseManagerNumber": "{Account PRM_CaseManager__r.Name}",
  "PNC": "{facility-derived PNC, true/false}",
  "Pending": "{Account PRM_Pending__c}",
  "IsActive": "{Account IsActive}"
}
```

`GroupTypeAhead` is the display key that the type-ahead writes; it is not part of either Apex wrapper. Phase 0 must compare both shapes against a captured real selection payload for each flow.

Then:

- Set SimilarGroups status to `usedExisting`.
- Preserve the rest of the Group row.
- Write the step through `omniApplyCallResp`, following the current Text Block override pattern. Write `SimilarGroups` row state the same way.
- Verify the downstream chain, which runs because the formulas read `GroupTypeAhead-Block`:
  - `SelectedAccountName` / `AccountSelected` update, and the override calls `PRM_ExistingAccountService`.
  - The override runs `PRMDRCheckIfGroupIsDelegated`. A delegated group shows `DelegatedGroupMessage` (AC-20).
  - Otherwise, the Group Selection modal opens.

#### 6.9 OmniScript row-state contract

```json
{
  "SimilarGroups": {
    "status": "probableReviewed",
    "requestFingerprint": "{server fingerprint}",
    "probableFingerprint": "{server fingerprint}",
    "review": {
      "decision": "Not a Duplicate",
      "reason": "Different legal entity under the same Tax ID",
      "comment": "",
      "reviewedCandidateIds": ["001..."]
    }
  }
}
```

This JSON:

- Supports navigation and Save for later.
- Is always revalidated at resume and submit.
- Is not an audit record.
- Is not trusted as proof that the server classification is unchanged.

#### 6.10 Accessibility

- Results container: `aria-live="polite"`.
- Confirmed banner: `role="alert"`.
- Buttons include Account name in accessible labels.
- Modal traps focus and restores focus on close.
- Classification and state use text, not color alone.
- Loading state has assistive text.

---

### 7. Submit-time guard

#### 7.1 IP placement

Create a new active-candidate version of `PRM_CreateParFormRecords`.

Add `RA_CheckDuplicateGroups`:

- After `GetFeatureConfigSetting`.
- Before either practitioner creation/update step.
- Fail On Step Error = true (technical failures).
- Input:
  - Entire `%PractionerGroup%` node.
  - `%IsPNCGroup%`.
  - Source flow.

Immediately after it, add `RES_DuplicateGroupsBlocked`:

- Response Action.
- Execution condition: `RA_CheckDuplicateGroups:blocked == true`.
- Returns `errorMessage` and `blockedRows`, and ends the IP before any DML.

No `RA_ApplyDuplicateDecisions` is created because the POC has no decision object.

#### 7.2 Bulk guard algorithm

1. Parse all Group rows, supporting the one-row object and multi-row array shapes.
2. Skip rows with `ExistingGroupId`; they reuse an Account and cannot create a new duplicate Account.
3. Validate required Tax ID, NPI, and name for each new row.
4. Detect duplicate new rows in memory using Tax ID + exact normalized name.
5. Run the raw Source System ID collision check (§3.3a) for every new row.
6. Collect distinct Tax IDs and NPIs across remaining rows. Query each distinct Tax ID once even if several rows share it.
7. Query candidate data once per object type, using `findAccountsForClassification` (lean fields) for the pool. Query display fields only for blocked rows' messages if needed.
8. Classify all rows using the same normalizer and classification functions as screen time.
9. For each row:
   - Any Confirmed result, including a terminated or delegated one: block.
   - Probable result: require a Not-a-Duplicate review.
   - Recompute request and probable fingerprints.
   - Require exact equality with the row's stored fingerprints.
   - Require an allowed reason and a comment when reason is `Other`.
10. If any row is blocked, return the business-block output (§5) with one message containing every blocked row.
11. If the check itself fails, log and throw so the IP stops before DML.

The guard must ignore:

- Client-provided classification.
- Client-provided similarity percentage.
- Client-provided different count.
- Client-provided candidate display data.

#### 7.3 Error response

Confirmed example:

`Group 2, "[individual-provider] LLC," already exists. Go back and use the existing group.`

Changed probable example:

`Group 2 has new or changed similar groups. Go back and review the Similar groups section.`

Source System ID collision example (the matching Account is not a selectable candidate):

`Group 2, "[individual-provider] LLC," matches an existing record that can't be used for this request. No records were created. Contact your administrator before submitting.`

Technical example:

`We couldn't verify the groups. No records were created. Try again.`

#### 7.4 Container fallback

POC Gate 5 must verify that the active container returns the specific business message from `RES_DuplicateGroupsBlocked` and the existing Go Back behavior. It must also verify that a thrown technical failure stops the IP before DML.

If the container's Try/Catch replaces the business message with a generic one, or the container treats the Response Action output as success:

- Create a new container version.
- Place the Remote Action before the Try/Catch block.
- Return the guard's message from the container response.

Do not use this fallback unless Gate 5 proves it is required.

---

### 8. `PRM_ExistingAccountService` fix

Preserve the public response contract:

- `accountExist`
- `accountTermed`
- `accountDuplicate`
- `message`

Change:

1. Query into `List<Account>`.
2. Empty list returns all three flags false without an exception.
3. Apply deterministic ordering:
   - Active first.
   - Pending second.
   - Terminated third.
   - Oldest Created Date first within the same state.
4. Preserve terminated warning behavior used by existing callers.
5. Trim the input name for this legacy check, but do not duplicate the new fuzzy algorithm here.
6. Keep logging for genuine exceptions.

Verified deployed callers:

- `PRM_ExistingAccountServiceTest`
- `prmGroupSelectionAncillaryProvider`
- `prmTextElementOverrideForGroupSelection`

Regression-test all three response states because this service is shared outside the PAR POC.

---

### 9. Security

- `PRM_DuplicateMatchService`: `with sharing`.
- Screen-time queries: user mode.
- Submit-time guard: authoritative access path, with the reason documented.
- Account OWD is Public Read/Write in QA.
- Enforce object/field access for data returned to the LWC.
- Do not return fields not displayed or needed for hand-off.
- Do not trust the client to determine classification, candidate membership, or review freshness.
- Add Apex class access for `PRM_DuplicateMatchService` to `PRM_CredentialingUser`. In Phase 0, list the permission sets actually held by QA users who submit PAR, for example `PRM_ReCredentialingUser`, and add the same access to each. Otherwise the panel fails with a class-access error for those users.
- No new object permissions or FLS because the POC creates no custom object/field.

---

### 10. Error handling and logging

| Failure | Screen behavior | Submit behavior |
|---|---|---|
| Invalid input | Inline validation; no Apex call | Stop before DML |
| Apex screen search fails or times out (8 s) | Keep entered data; set `error`; allow navigation | Recheck still runs. If it finds a Probable match, the specialist is stopped at submit with a message naming the row, and must go back and review it (AC-17, R12) |
| View-all page fails | Keep main panel; show retry inside modal | No effect unless user needs selection |
| Submit classification fails | N/A | Throw; no DML |
| Source System ID collision with a non-candidate Account | N/A | Business block with the §7.3 collision message; no DML |
| Existing-group hand-off fails | Keep panel open; log; do not set `usedExisting` | Existing row remains unresolved |

Reuse `PRM_ExceptionLogger.logException(...)`.

Log context:

- Class/method.
- Source flow.
- Group row number.
- Tax ID and NPI only as allowed by current logging policy.
- Exception type, message, line and stack.
- Do not log the full OmniScript payload.

---

### 11. Performance and governor targets

#### Screen call

| Resource | POC target |
|---|---|
| SOQL | ≤ 8 |
| DML | 0 |
| Typical server time | < 500 ms |
| Largest measured Tax-ID pool | < 3 seconds |
| Query rows | < 20,000 for the known largest QA Tax ID |

#### Submit guard for four rows

| Resource | POC target |
|---|---|
| SOQL | ≤ 10 total, not per row |
| DML before guard succeeds | 0 |
| DML in guard | 0 |
| Server time | < 3 seconds on the largest QA replay case |
| Query rows | Measure the worst case: 4 rows with 4 **distinct** large Tax IDs. Each large pool costs about 2× its size (Identifier + Account), so 4 × the 6,284-group Tax ID is about 50,000 — the transaction limit, before the create IP's own queries. The guard must leave headroom for the rest of `PRM_CreateParFormRecords` |

If the worst case exceeds about 25,000 rows, stop and report the measured numbers before optimizing. Do not cap or sample the pool; that would silently miss duplicates.

Important:

- A SOQL-for loop reduces transient heap but does not reduce query-row governor usage.
- Do not call delegated eligibility at all (§3.5).
- Do not issue queries inside request, Account, or candidate loops.
- Deduplicate Tax IDs, NPIs, Account IDs, and Identifier IDs before querying.

---

### 12. File-level implementation plan

#### New Apex

- `force-app/main/default/classes/PRM_DuplicateMatchNormalizer.cls`
- `force-app/main/default/classes/PRM_DuplicateMatchNormalizer.cls-meta.xml`
- `force-app/main/default/classes/PRM_DuplicateMatchNormalizerTest.cls`
- `force-app/main/default/classes/PRM_DuplicateMatchNormalizerTest.cls-meta.xml`
- `force-app/main/default/classes/PRM_DuplicateCandidateSelector.cls`
- `force-app/main/default/classes/PRM_DuplicateCandidateSelector.cls-meta.xml`
- `force-app/main/default/classes/PRM_DuplicateMatchService.cls`
- `force-app/main/default/classes/PRM_DuplicateMatchService.cls-meta.xml`
- `force-app/main/default/classes/PRM_DuplicateMatchServiceTest.cls`
- `force-app/main/default/classes/PRM_DuplicateMatchServiceTest.cls-meta.xml`

#### Modified Apex

- `force-app/main/default/classes/PRM_ExistingAccountService.cls`
- `force-app/main/default/classes/PRM_ExistingAccountServiceTest.cls`

#### New LWC

- `force-app/main/default/lwc/prmSimilarRecordsPanel/prmSimilarRecordsPanel.js`
- `force-app/main/default/lwc/prmSimilarRecordsPanel/prmSimilarRecordsPanel.html`
- `force-app/main/default/lwc/prmSimilarRecordsPanel/prmSimilarRecordsPanel.css`
- `force-app/main/default/lwc/prmSimilarRecordsPanel/prmSimilarRecordsPanel.js-meta.xml`
- `force-app/main/default/lwc/prmSimilarRecordsPanel/__tests__/prmSimilarRecordsPanel.test.js`

#### Modified metadata

- New QA-derived version of `PRM_PractitionerParticipationForm_English`.
- New QA-derived version of `PRM_CreateParFormRecords`.
- New container version only if Gate 5 requires it.
- `PRM_CredentialingUser` Apex class access.
- Custom Labels for user-facing messages if the org's deployment convention requires labels for POC text.

---

### 13. Build sequence for Claude

#### Phase 0 — Retrieve and baseline

1. Retrieve active PAR and submit IP from `[org-alias]`.
2. Confirm their active versions and save new inactive versions.
3. Run the current `PRM_ExistingAccountServiceTest`.
4. Capture one successful existing-group PAR JSON payload per flow (non-PNC and PNC) for hand-off parity.
5. Confirm the PAR `PRMCreateGroupRecords` Source System ID formula (§3.3a).
6. Retrieve PAR's existing terminated-group message text (AC-10).
7. List the permission sets held by QA PAR submitters (§9).
8. Confirm the PNC-flow eligibility rule in `PRM_RecordQueryServiceUtils` (§3.5).

Exit criterion:

- Active source is locally available.
- Baseline tests and payload are recorded.

#### Phase 1 — Pure normalizer

1. Build `PRM_DuplicateMatchNormalizer`.
2. Build tests before selector/service integration.
3. Cover every normalization pair and threshold boundary.

Exit criterion:

- Pure tests pass.
- 84% is not Probable; 85% is Probable.

#### Phase 2 — Selector and matching service

1. Build bulk selector methods.
2. Build `findSimilar`.
3. Build lazy View-all pagination.
4. Apply reuse eligibility (terminated, `TINID`, PNC) only after classification. No delegated queries.
5. Add typed DTOs and fingerprints.

Exit criterion:

- Apex tests pass.
- Largest QA Tax-ID replay stays within targets.

#### Phase 3 — LWC spike and POC Gates 1–3

1. Add an inactive PAR version with the panel.
2. Prove row-state write.
3. Prove per-row `checkValidity`.
4. Prove “Use this group” hand-off and existing modal behavior.

Exit criterion:

- Gates 1–3 pass before completing visual polish.

#### Phase 4 — Complete LWC

1. Build Confirmed/Probable cards.
2. Build Not-a-Duplicate review.
3. Build View-all modal and pagination.
4. Build resume recheck.
5. Complete Jest and accessibility behavior.

Exit criterion:

- Jest passes.
- AC-1–AC-13 and AC-19–AC-21 pass in the inactive PAR version.

#### Phase 5 — Submit guard

1. Add the Remote Action to the new submit IP version.
2. Prove it executes before DML.
3. Prove candidate/fingerprint revalidation.
4. Prove error propagation.
5. Use container fallback only if required.

Exit criterion:

- Gates 4–5 and AC-14–AC-18 pass.

#### Phase 6 — Shared-service regression and QA activation

1. Fix `PRM_ExistingAccountService`.
2. Run its tests and caller regressions.
3. Run all POC tests.
4. Activate submit IP first, then PAR.
5. Execute the QA replay matrix.

---

### 14. POC gates

| Gate | Proof | Pass criterion | Fallback |
|---|---|---|---|
| 1 | Repeated-row state | Rows 1 and 3 retain independent panel state, including after Save for later. Record when `GroupTypeAhead` is written to the data JSON (keystroke or blur) | Rewrite the full step node with `omniApplyCallResp` |
| 2 | Per-row Next gate | A blocked row prevents Next; a clear row does not mask it | Hidden per-row Validation driven by panel status |
| 3 | Existing-group hand-off | Programmatic selection produces the same JSON as type-ahead selection for both flows. `SelectedAccountName`/`AccountSelected` update; the delegated check and Group Selection modal behave as after a type-ahead pick | Invoke the same data-change/fetch path; do not create a second selection implementation |
| 4 | Matching correctness/performance | QA replay cases pass; largest pool within targets; NPI two-step query plans selective; EIN-only recall gap measured (§3.1); 4-distinct-Tax-ID guard query rows measured (§11) | Optimize classification and late eligibility; do not switch to SOSL; do not cap the pool |
| 5 | Submit message/rollback | `RES_DuplicateGroupsBlocked` message reaches the specialist; a thrown failure stops the IP; no records are created in either case | Move guard into a new container version before Try/Catch |

---

### 15. Test plan

#### 15.1 Normalizer unit tests

- Null and blank.
- Spaces, tabs, newlines, non-breaking spaces.
- Case.
- Comma and periods.
- Straight and curly apostrophes.
- Ampersand/and.
- Hyphen and slash.
- Parentheses.
- Accented letters retained (`Clínica Médica` keeps `í` and `é`).
- Exact suffix retained.
- Trailing suffix removed for fuzzy core.
- Embedded suffix token retained.
- Suffix-only names keep their last token (`PA LLC` → `pa`); empty cores never match.
- Source System ID name part: valid prefix, missing hyphen, non-matching Tax ID prefix.
- Dice 0, 84, 85, 100 boundaries; floor rounding.
- Length pre-filter never rejects a pair whose full Dice score is ≥ 85.

#### 15.2 Service unit tests

- Exact normalized match → Confirmed.
- Exact name with different NPI → Confirmed.
- Suffix-only difference → Probable.
- Similarity 85 → Probable.
- Similarity 84 → Different only when same NPI.
- Same Tax ID but different NPI and dissimilar name → not returned.
- Same Tax ID/NPI, different name → View-all count.
- Different Tax ID, same NPI → not returned.
- Multiple Confirmed candidates.
- More than five Probable candidates.
- Renamed Account: Source System ID name matches, Account Name differs → Confirmed.
- Terminated Confirmed candidate → shown, `canUseExisting = false`, still blocks.
- Terminated Probable candidate → shown, not reusable, review still required.
- Delegated candidate → not filtered; Confirmed delegated still blocks.
- Candidate with no qualifying `TINID` → shown, not reusable.
- Non-PNC and PNC `selectionPayload` shapes match §6.8 exactly.
- Administrative and error Accounts excluded from candidates.
- Submit guard: raw Source System ID collision with an error or Administrative Account → blocked.
- Submit guard business block returns `blocked: true` and does not throw; technical failure throws.
- `differentCount` equals the total rows across all View-all pages.
- Lazy page ordering and cursor.
- Empty page.
- Bulk four-row request with repeated Tax IDs/NPIs.
- User-mode restricted-user test.
- Submit guard: Confirmed, reviewed Probable, changed Probable set, duplicate request rows, technical failure.
- No DML in all matching methods.

#### 15.3 `PRM_ExistingAccountServiceTest`

- Tax ID exists, different name → no exception and no false flags.
- Multiple same-name rows → deterministic active/pending/terminated precedence.
- Terminated regression.
- Existing active duplicate regression.
- No Identifier regression.

#### 15.4 Jest

- Existing group already selected → `usedExisting`, no Apex call, even with blank NPI.
- Incomplete Tax ID.
- Incomplete NPI.
- Debounce.
- Cached key → no second Apex call.
- 8-second timeout → `error`; late response ignored.
- Stale response ignored.
- Unreusable candidate shows its reason and no "Use this group" button.
- Confirmed state blocks.
- Probable state blocks until reviewed.
- Input change clears review.
- Error state fail-open.
- Row 1 and multi-digit row parsing.
- One-row object and multi-row array.
- View-all opens lazily.
- Load more cursor.
- Hand-off payload includes every required key.
- Save/resume recheck.
- Accessible labels and alert/live-region behavior.

#### 15.5 QA replay

| Case | Input | Expected |
|---|---|---|
| R1 | `[tax-id]` / valid NPI / leading-space `[individual-provider] LLC` | Confirmed |
| R2 | Same Tax ID/NPI / punctuation-only variation | Confirmed |
| R3 | Same Tax ID / different NPI / exact normalized name | Confirmed with NPI difference |
| R4 | Same Tax ID / name without trailing `LLC` | Probable |
| R5 | Same Tax ID / ≥85% similar name | Probable |
| R6 | Same Tax ID/NPI / <85% name | View-all link |
| R7 | Same Tax ID / different NPI / <85% name | Hidden from View all |
| R8 | Largest QA Tax-ID pool / valid NPI | Within targets |
| R9 | Terminated exact match | Confirmed, labeled terminated, not reusable; Next blocked |
| R10 | Two new rows with same normalized key | Submit stopped before DML |
| R11 | Candidate created after screen review | Submit recheck stops or requires review |
| R12 | Screen Apex error followed by submit | Screen preserves work; submit guard authoritative |
| R13 | Renamed Account (Source System ID holds the old name) / enter the old name | Confirmed |
| R14 | Name whose `{TaxId}-{name}` key is held by an error or Administrative Account | Not a screen candidate; submit stopped with the collision message before DML |
| R15 | Delegated group as Confirmed match / Use this group | Existing delegated-group message shown |
| R16 | Four rows with four distinct large Tax IDs | Guard query rows measured and within §11 budget |

---

### 16. Deployment and rollback

#### Deployment order

1. Apex normalizer + tests.
2. Apex selector/service + tests.
3. `PRM_ExistingAccountService` fix + test.
4. Permission-set Apex access.
5. LWC + Jest.
6. New inactive submit IP version.
7. New inactive PAR version.
8. Execute POC gates and replay tests.
9. Activate submit IP.
10. Activate PAR.

#### Rollback

- Reactivate PAR v118 or the version active immediately before the POC.
- Reactivate `PRM_CreateParFormRecords` v31 or the version active immediately before the POC.
- Reactivate the prior container only if a new container was required.
- New Apex/LWC may remain deployed but unused.
- No data cleanup is required because the POC creates no decision records or new metadata-backed business records.

---

## Definition of done

- [ ] Active QA source was retrieved before new versions were created.
- [ ] No `PRM_DuplicateDecision__c`, weight CMDT, normalized Account field, or SOSL was introduced.
- [ ] Exact normalized matches block and cannot be marked Not a Duplicate.
- [ ] Fuzzy matches at 85% or above require review.
- [ ] The View-all link contains only different-name Accounts sharing both Tax ID and NPI.
- [ ] Missing NPI prevents search and Next.
- [ ] Terminated matches are shown as not available, are never handed off, and a terminated exact match still blocks.
- [ ] Delegated matches are never hidden; using one shows PAR's existing delegated message.
- [ ] Exact matching covers the Source System ID name part, and the submit guard rejects raw Source System ID collisions.
- [ ] “Use this group” writes the same payload as the existing type-ahead and preserves downstream behavior.
- [ ] Save/resume rechecks current Salesforce data.
- [ ] Submit recheck runs before DML and rejects stale/missing reviews.
- [ ] Duplicate new rows in one submission are rejected.
- [ ] `PRM_ExistingAccountService` no longer logs a no-row exception.
- [ ] Apex tests cover single, four-row bulk, negative, security, and governor cases with ≥85% coverage.
- [ ] Jest tests pass.
- [ ] POC Gates 1–5 pass in `[org-alias]`.
- [ ] QA replay R1–R16 passes.
- [ ] No regression to existing type-ahead selection, Group Selection modal, PNC behavior, or shared `PRM_ExistingAccountService` callers.

---

## Clarification Questions (Before Implementation)

These do not change the locked matching model. Resolve them during Phase 0/POC gate work; do not silently guess.

| # | Question | POC default if unanswered | Impact | Owner |
|---|---|---|---|---|
| 1 | When terminated-group reuse ships, which of PAR's two terminated checks will it change, and what hand-off flag will it expect? | Interim rule (AC-10): show, not reusable, exact match blocks | Terminated reuse | Technical / Product |
| 2 | Should fully delegated groups appear in the View-all list for PAR? | Show them; the existing delegated check applies when one is used (AC-20) | Candidate visibility | Product |
| 3 | Are the three Not-a-Duplicate reasons final? | Use the values in §6.6 for the POC | UI wording | Product |
| 4 | Should more than five Probable matches be visible through a second link? | Show five main cards and a count only | UI scope | Product |
| 5 | Does the existing submit container preserve a Remote Action's business message? | Gate 5 decides; use the documented container fallback if not | Error UX | Technical |
| 6 | Which permission sets do QA PAR submitters hold besides `PRM_CredentialingUser`? | Phase 0 lists them; add class access to each | Access | Technical |
| 7 | Who should a specialist contact when the name collides with an error or Administrative record (§7.3)? | "Contact your administrator" | Error UX | Product |

---

## Impact Analysis

| Component | Type | Impact Level | Description |
|---|---|---|---|
| `PRM_PractitionerParticipationForm_English` | OmniScript | HIGH | Adds repeated-row Custom LWC and changes duplicate gating |
| `PRM_CreateParFormRecords` | Integration Procedure | HIGH | Adds pre-DML authoritative guard |
| `prmSimilarRecordsPanel` | LWC | HIGH | New user-facing matching/review/selection component |
| `PRM_DuplicateMatchService` | Apex | HIGH | Matching and submit guard contract |
| `PRM_DuplicateCandidateSelector` | Apex | HIGH | Bulk candidate retrieval and lazy paging |
| `PRM_DuplicateMatchNormalizer` | Apex | HIGH | Exact/fuzzy duplicate definition |
| `PRM_ExistingAccountService` | Apex | MEDIUM | Shared bug fix with three deployed callers |
| `PRM_IPExtractGroupNameBasedOnTINNPI` | Integration Procedure | LOW | No change; payload and behavior parity source |
| `PRMCreateGroupRecords` | DataRaptor Load | LOW | No planned change; regression target |
| `IPValidateTermedGroup` / `PRM_ValidateTermedGroupAndPL` | OmniScript action / IP | LOW | No change; panel aligns with its terminated rule |
| `PRMDRCheckIfGroupIsDelegated` | DataRaptor | LOW | No change; regression target on hand-off |
| `PRM_CredentialingUser` | Permission Set | LOW | Apex class access only |

---

## Estimated Effort

| Component | Change Type | Effort | Notes |
|---|---|---|---|
| Active metadata retrieval and POC Gates 1–3 spike | Analysis / OmniScript spike | XL (2 days) | Prove repeated-row, validation, and hand-off before polish |
| `PRM_DuplicateMatchNormalizer` + tests | Apex | L (1 day) | Exact/fuzzy rules and boundary tests |
| `PRM_DuplicateCandidateSelector` | Apex | XL (1.5 days) | Bulk Tax ID/NPI retrieval, display fields, paging |
| `PRM_DuplicateMatchService` + tests | Apex | XXL (3 days) | Classification, eligibility, fingerprints, View all, submit dispatch, Source System ID collision, two payload shapes |
| `prmSimilarRecordsPanel` + Jest | LWC | XXL (3.5 days) | Cards, review, modal, row state, accessibility |
| Submit guard + IP version + Gate 5 | OmniStudio / Apex | XL (2 days) | Bulk recheck and message/rollback |
| `PRM_ExistingAccountService` fix + regression | Apex | L (1 day) | Shared callers |
| QA replay, limits, activation and rollback proof | QA / deployment | XL (2 days) | R1–R16 |
| **Total** |  | **~16 engineer-days — XXL** | Terminated reuse is out of scope (interim rule) |

**AI-estimated — validate with the team.**
