# USER STORY 6: Add Additional Groups rollout — similar groups, similar locations and Address Line 1 typeahead

> **Backlog ID:** US-06 · **Epic:** [EPIC-01](../epics/EPIC-01_Duplicate_Prevention_Screen_Guard.md) · **Feature:** [F-04 Rollout to the other four forms](../features/F-04_Rollout_To_Other_Forms.md)
> **Priority:** P0 · **Points:** 13 (XXL) · **Remaining dev days:** 3.5 · **Depends on:** US-02, US-03, US-04 · **Blocks:** US-10
> **Build status (checked against this repository, 11 Dec 2026):** **Not started.** Needs US-02 to US-04. Inherits the location panel and typeahead through the shared address form.
> **Authoring note:** the story below is the refined 11 Nov 2026 draft, unchanged. Identifiers in it were masked when it was published here. Where it disagrees with the build status above, the status line is the current fact.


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
