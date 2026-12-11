# USER STORY 8: Delegated Practitioner Creation rollout — similar groups, similar locations and Address Line 1 typeahead

> **Backlog ID:** US-08 · **Epic:** [EPIC-01](../epics/EPIC-01_Duplicate_Prevention_Screen_Guard.md) · **Feature:** [F-04 Rollout to the other four forms](../features/F-04_Rollout_To_Other_Forms.md)
> **Priority:** P1 · **Points:** 24 (XXL) · **Remaining dev days:** 6.5 · **Depends on:** US-02, US-03, US-04 · **Blocks:** US-10
> **Build status (checked against this repository, 11 Dec 2026):** **Not started.** Confirmed in the code: the location service has no Delegated mode (a delegated facility is rejected as "Delegated location — not available for this request"), and the group service has no Delegated "Use this group" payload. Both are part of this story.
> **Authoring note:** the story below is the refined 11 Nov 2026 draft, unchanged. Identifiers in it were masked when it was published here. Where it disagrees with the build status above, the status line is the current fact.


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
