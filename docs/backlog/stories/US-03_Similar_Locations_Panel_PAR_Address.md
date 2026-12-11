# USER STORY 3: Similar locations panel on the PAR address form

> **Backlog ID:** US-03 · **Epic:** [EPIC-01](../epics/EPIC-01_Duplicate_Prevention_Screen_Guard.md) · **Feature:** [F-03 Similar locations and address typeahead on the PAR address form](../features/F-03_Similar_Locations_On_PAR_Address.md)
> **Priority:** P1 · **Points:** 18 (XXL) · **Remaining dev days:** 7.0 · **Depends on:** US-01 · **Blocks:** US-04, US-05, US-06, US-10
> **Build status (checked against this repository, 11 Dec 2026):** **Component built, not live.** `prmSimilarLocationsPanel` (7 Jest tests), `findSimilarLocations`, `viewAllLocations`, `buildLocationSelection` (16 Apex tests) are deployed to QA on the POC copy only. Open: designer-built address-form version, CQ-3 rule, Gate 4 hand-off parity diff, Gates 1, 2, 5, 6, 7 evidence.
> **Authoring note:** the story below is the refined 11 Nov 2026 draft, unchanged. Identifiers in it were masked when it was published here. Where it disagrees with the build status above, the status line is the current fact.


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
