# USER STORY 5: Recheck locations after address standardization (Gate 3, conditional)

> **Backlog ID:** US-05 · **Epic:** [EPIC-01](../epics/EPIC-01_Duplicate_Prevention_Screen_Guard.md) · **Feature:** [F-03 Similar locations and address typeahead on the PAR address form](../features/F-03_Similar_Locations_On_PAR_Address.md)
> **Priority:** P2 · **Points:** 14 (XXL; 2, size M, if Gate 3 does not trigger Part B) · **Remaining dev days:** 5.0 (1.0 if Part B is not built) · **Depends on:** US-03 · **Blocks:** US-10
> **Build status (checked against this repository, 11 Dec 2026):** **Not built.** Part A (record Gate 3) always runs. The Part B component `prmAcceptedLocationsRecheck` does not exist. Remaining days are 1.0 if Gate 3 does not trigger Part B.
> **Authoring note:** the story below is the refined 11 Nov 2026 draft, unchanged. Identifiers in it were masked when it was published here. Where it disagrees with the build status above, the status line is the current fact.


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
