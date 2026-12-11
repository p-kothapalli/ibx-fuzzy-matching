# USER STORY 7: Off-Cycle Credentialing rollout — similar groups, similar locations and Address Line 1 typeahead

> **Backlog ID:** US-07 · **Epic:** [EPIC-01](../epics/EPIC-01_Duplicate_Prevention_Screen_Guard.md) · **Feature:** [F-04 Rollout to the other four forms](../features/F-04_Rollout_To_Other_Forms.md)
> **Priority:** P1 · **Points:** 17 (XXL) · **Remaining dev days:** 4.5 · **Depends on:** US-02, US-03, US-04 · **Blocks:** US-10
> **Build status (checked against this repository, 11 Dec 2026):** **Not started.** Known blocker confirmed in the code: `prmLocationRowUtils` reads the group data under PAR's spelling `PractionerGroup`, while Off-Cycle uses `PractitionerGroup`, so the panels would find no group there until the helper is made configurable.
> **Authoring note:** the story below is the refined 11 Nov 2026 draft, unchanged. Identifiers in it were masked when it was published here. Where it disagrees with the build status above, the status line is the current fact.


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
