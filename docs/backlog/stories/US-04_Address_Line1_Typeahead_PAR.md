# USER STORY 4: Address Line 1 typeahead on the PAR address form

> **Backlog ID:** US-04 · **Epic:** [EPIC-01](../epics/EPIC-01_Duplicate_Prevention_Screen_Guard.md) · **Feature:** [F-03 Similar locations and address typeahead on the PAR address form](../features/F-03_Similar_Locations_On_PAR_Address.md)
> **Priority:** P1 · **Points:** 12 (XL) · **Remaining dev days:** 4.0 · **Depends on:** US-03 · **Blocks:** US-06, US-07, US-08, US-10
> **Build status (checked against this repository, 11 Dec 2026):** **Component built, not live.** `prmLocationAddressTypeahead` (12 Jest tests) and `searchGroupLocations` (2,000-location cap with `poolTruncated`, typed results capped at 20, browse at 50) exist. Open: placement on the production address-form version, Gate 8, the gap fixes listed in the story.
> **Authoring note:** the story below is the refined 11 Nov 2026 draft, unchanged. Identifiers in it were masked when it was published here. Where it disagrees with the build status above, the status line is the current fact.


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
