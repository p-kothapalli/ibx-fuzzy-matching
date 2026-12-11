# PAR Practice Location Duplicate Check POC — Solution Design

## 1. Document Control

| Item | Value |
| --- | --- |
| Date | 2026-11-09 (revised 2026-11-10) |
| Status | **POC partly built in QA; draft for Product Owner review.** The duplicate panel (Apex, LWC, POC OmniScript copies) is built and deployed to QA (§11.1). The Address Line 1 typeahead (§7 BR-18 to BR-26, §11.14) is being built. Nothing in production PAR is changed. |
| Target org | QA (`[org-alias]`, `[qa-org-host]`) |
| Host | PAR Practitioner Participation Form only, address screen (embedded address form) |
| Persona | Credentialing Specialist |
| Business vertical | Provider Network Management |
| Companion | `Practice_Location_Duplicate_Check_POC_Designer_Steps.md` |
| SOQL evidence | `requirements/SOQL/2026-11-09_PracticeLocationDuplicateCheck.md`; typeahead pool and POC copy checks in `requirements/SOQL/2026-11-10_PracticeLocationAddressTypeahead.md` |
| Design prompt | `Practice_Location_Duplicate_Check_Solution_Design_Prompt.md` v1.1 |

**Revision history**

| Date | Change |
| --- | --- |
| 2026-11-09 | First draft (source only). |
| 2026-11-10 | Duplicate panel marked **Built (POC, QA)**. OmniScript set-up corrected to what was built: the address-form copy `…AddressFormLocPOC` v1 is embedded by the Group POC host **v2** (no separate `…FormLocPOC` host). Hand-off corrected (§11.9). New feature: Address Line 1 typeahead that lists the group's whole locations sorted by score (§3.4, §7 BR-18 to BR-26, §9.2, §10.3, §11.14, R29 to R38, Gate 8). Lessons learned added (§11.15). |

**Source documents read**

- Group POC as built: `prmSimilarRecordsPanel` (LWC), `PRM_DuplicateMatchService`, `PRM_DuplicateMatchNormalizer`,
  `PRM_DuplicateCandidateSelector`, and `Duplicate_Group_Check_POC_Designer_Steps.md`.
- `PARFormRedesign/01_PAR_Group_Address_Current_State_Analysis.md` (finding H5, the whole-subtree client rewrite).
- `PracticeLocation_StaleExternalId_DuplicateBlock_RootCause.md`, plus the SOQL archives of 2026-06-19 and 2026-10-21.
- `PAR_DeniedTerminated_RecordReuse_User_Stories.md` and `PAR_NewPrimaryPracticeLocation_ExistingActivePrimary_UserStories.md`.
- Existing-location path: `prmTextElementOverrideForGroupSelection` + `groupSelectionUtil.js`,
  `PRM_PARProviderSearch`, `PRM_ProviderSearchHelper`, and `prmAddressComparisonParForm`.

**Verified active QA versions (2026-11-09)**

| Asset | Active version | Id | Note |
| --- | --- | --- | --- |
| `PRM/PractitionerParticipationForm/English` (host) | v118 | `[sf-id]` | 248 elements |
| `PRM/PractitionerParticipationAddressForm/English` (embedded) | v61 | `[sf-id]` | Edited **2026-11-09 10:37** by Anil Kumar Thipireddy. v62 and v63 exist but are inactive. |
| `PRM/PractitionerParticipationFormPOC/English` (Group POC host copy) | v1 | `[sf-id]` | Still contains all three record-writing actions (see §19). Active on 2026-11-09; **inactive on 2026-11-10** (see the next row) |
| `PRM/PractitionerParticipationFormPOC/English` (POC host used by this POC) | v2 | `[sf-id]` | Cloned from v1 on 2026-11-10; 246 elements; embeds `…AddressFormLocPOC`; record-writing actions removed; keeps the group panel `SimilarGroups`. Intended as Preview only, but **QA showed it active on 2026-11-10** (CQ-21) |
| `PRM/PractitionerParticipationAddressFormLocPOC/English` (address-form copy) | v1 | `[sf-id]` | **Active.** Copy of address form v61 made 2026-11-10 13:47 UTC (after the 10:16 edit below); 139 elements = 137 + the two duplicate panels |
| `PRM_DuplicateAddCheck` | v4 | `[sf-id]` | The existing Boolean check |
| `PRM_PrepareAddressScreenData` | v9 | `[sf-id]` | Rebuilds address rows when the step is entered |
| `PRM_DuplicatePracticeLocationCheck` | v1 | `[sf-id]` | Not used by PAR (Account Creation and PDM Manual Update Vendor only) |
| Group POC Apex and LWC | deployed | — | `PRM_DuplicateMatchService`, `PRM_DuplicateMatchNormalizer`, `prmSimilarRecordsPanel` last deployed 2026-11-09 22:20 UTC; `PRM_DuplicateCandidateSelector` 2026-11-04. Deployed Apex bodies equal the local source. |
| Location POC Apex and LWC | deployed 2026-11-10 | — | `PRM_LocationDuplicateMatchService`, `PRM_LocationCandidateSelector`, `PRM_AddressMatchNormalizer` and tests (11 tests passing; service coverage 83%), `prmSimilarLocationsPanel`; class access on `PRM_CredentialingUser` |

Re-run SOQL archive Query 1 (2026-11-09) and Query 3 (2026-11-10) before any Designer work. The production address
form v61 was edited again on **2026-11-10 at 10:16 UTC by Anil Kumar Thipireddy** (not by this POC); it is still v61
and still active.

---

## 2. Executive Summary

**Problem.** A Credentialing Specialist entering a PAR request can type a practice location that already exists
for the same facility NPI. The only protection today is a Boolean, exact-text check that has two limits:

- It runs only after the specialist leaves the address screen.
- It compares Line 1, Line 2, City, State, ZIP and **Phone** character-for-character.

So `1945 Corlies Avenue` against a stored `1945 Corlies Ave` passes, and a duplicate Practice Location is created.
Separately, stale External IDs and stale active Address rows produce false duplicate errors at submit.

**Proposed experience.** Each primary and additional address row on the address screen gets a duplicate panel:

- It checks the row's facility NPI and address against existing current Practice Locations as the specialist types.
- It shows **Confirmed (100%)** and **Probable (≥ 80%)** matches with a percentage and plain reasons, plus **View all**
  for every other location under that NPI.
- An eligible Confirmed match **blocks Next for that row only**. The block is released by **Use this location**,
  which turns the row into an existing-location selection exactly as the Group-step picker would, or by changing
  the NPI or address.
- Probable matches are advisory and never block.

**Find an existing location from Address Line 1 (new, 2026-11-10).** The duplicate panel catches a retyped location,
but the specialist still has to retype it first. When the row belongs to an existing group, Address Line 1 becomes a
search box that lists that group's whole locations (practice name, full address, location number, status, Primary
badge), best match first as the specialist types. Choosing one fills the row exactly as "Use this location" does. A
pinned last option, "None of these — add a new location", keeps the typed text as a new address, and the duplicate
panel then checks it as before. The finder is for convenience; the duplicate panel remains the safety net (§9.2).

**POC purpose.** Prove five things on the screen, with no submit and no record creation:

- the matching can be explained;
- Next can be blocked per row;
- "Use this location" hands over the same row payload as the established path;
- completeness and speed hold on the largest QA NPI pools; and
- a specialist can find and reuse an existing group location from Address Line 1 without retyping it.

**Key findings that shape the design**

1. **Reuse can only be offered for a location of the group the specialist already selected.** The established
   picker lists only facilities of the selected group with the same NPI, excluding delegated and
   `Facility`-classified ones. So the panel can hand back only those.
   - Confirmed matches under another group are shown with a reason but **do not block**, following the prompt's
     recommendation for "every Confirmed candidate is ineligible".
   - For a brand-new group, nothing is reusable, so nothing blocks.
2. **Same NPI and same address is common across groups.** Among active QA locations:
   - 12,987 exact NPI+address clusters span more than one group.
   - 4,266 clusters (9,057 rows) sit inside a single group. AtlantiCare, for example, has 6 active locations at
     `106 Court House South Dennis Rd Ste 200` under one NPI, with different practice names.
   - The locked anchor ignores practice name and phone, so it will block cases the business may consider
     legitimate. **This needs Product Owner confirmation before the demo (CQ-3).**
3. **The current address must be resolved, not read from text.**
   - The facility's main-address lookup is trustworthy for 401,695 of 407,748 candidates.
   - A single active child Address covers another 1,132.
   - 3 are ambiguous and 4,918 have no usable current address; neither group can produce a block.
4. **Classification happens on the entered address.** Precisely runs only after Next. Gate 3 measures whether the
   accepted address would classify differently.
5. **Primary-row reuse is the riskiest hand-off.** It must also update the Group-step state so that Previous/Next
   does not rebuild a contradictory row (§11.9). Additional rows round-trip safely through the existing
   reverse field map.

**Major limitations (stated plainly).** This is a screen-level guard only:

- A fail-open error, another channel, the unchanged submit path, or two specialists working at once can still
  create a duplicate.
- Submit-time enforcement is a production follow-on.

**Estimated effort (AI estimate):** about **23 person-days** for the duplicate panel, plus about **6 person-days**
for the Address Line 1 typeahead (§23).

---

## 3. Problem and Root Cause

### 3.1 Current failure flow

```mermaid
sequenceDiagram
    actor CS as Credentialing Specialist
    participant G as Group step
    participant A as Address step (embedded form)
    participant D as PRM_DuplicateAddCheck (after Next)
    participant V as AddressValidation step
    participant S as Submit (CreateParFormRecords)
    CS->>G: Selects existing group, closes location picker
    CS->>A: Types "1945 Corlies Avenue" as a NEW location
    A->>D: Next (RunAddCheck = true)
    D->>D: Exact = on Line1, Line2, City, State, ZIP, Phone,<br/>facilities of selected group with GROUP NPI
    D-->>V: ShowValidationMsg = false ("Avenue" ≠ "Ave")
    V->>S: Confirm → Review → Submit
    S->>S: Upsert new HealthcareFacility/Location/Address
    Note over S: Duplicate Practice Location created
```

### 3.2 Why the current check misses and over-fires

| Defect | Mechanism | Direction |
| --- | --- | --- |
| Exact text | `PRMDRGetAddressDataForDupCheck` / `…DupLine` use `=` on every address field | Misses abbreviations, punctuation, suite formats (false negative) |
| Phone in the key | Phone must also match exactly | Misses a duplicate when the phone was re-typed or changed (false negative) |
| Group NPI, not row NPI | `PRMDRGetHcfIdByAccNpi` filters `PRM_NpiId__r.Name = GroupNPI` | Misses rows whose facility NPI differs from the group NPI |
| Late | Runs after Next. The message on `AddressValidation` blocks **Confirm for the whole submission** | No per-row guidance and no reuse action |
| Stale External ID | External ID `{TIN}-{Name}-{NPI}-P-{Line1}-{Zip}-{Phone}` is not refreshed on relocation (1,299 QA candidates) | Upsert collision at submit: false "duplicate" (Root Cause A) |
| Stale active Address | Old Address stays `PRM_Active__c = true` after a move (19 QA facilities with two *different* active Primary/Practice addresses) | An address-text check against all active children would match the old address (Root Cause B) |

### 3.3 False negatives vs false positives

- A **false negative** (a missed duplicate) loses a block. The duplicate is created, as it is today.
- A **false positive Confirmed** stops a specialist with no override. That is worse for the POC, because the
  locked rule offers no "Not a duplicate".

Every rule below states which way it errs. The design intentionally errs toward false negatives wherever the
evidence is ambiguous.

### 3.4 Retyping a location the group already has

On the address screen, Address Line 1 is a blank text field. By then the Credentialing Specialist has already chosen
the group (Tax ID and NPI) on the Group step, and often wants to reuse one of that group's existing locations for an
additional row, or for the primary row after closing the Group-step location picker. Today the only ways to do that
are to go back to the Group step, or to retype the address and rely on the duplicate panel to recognize it.

Retyping is slow, invites typing variations (`Avenue` vs `Ave`, suite formats) and depends on the duplicate panel to
catch the result after the fact. The specialist already knows *which* location they want; they need a way to pick it
where they are typing. §9.2 records the options considered and §7 BR-18 to BR-26 the decided behavior.

---

## 4. Evidence and Current-State Measurements

All counts are from QA on 2026-11-09. The queries are in the SOQL archive; data analysis used read-only extracts
of `HealthcareFacility` (412,407 Practice Location rows) and `Address` (857,519 rows).

### 4.1 Population

| Measure | Count |
| --- | --- |
| `HealthcareFacility`, all record types | 499,280 |
| Practice Location record type (`PRM_PracticeLocation`) | 412,407 (403,871 active, 8,536 inactive) |
| NCPDP record type (excluded) | 86,873 |
| **Candidates** (Practice Location, not error, active or inactive with no end date) | **407,748** |
| …selectable in the established picker (not delegated, not `Facility`) | 289,343 |
| …delegated `Professional` (never selectable) | 101,326 |
| …`Facility` classification (never selectable) | 17,079 |
| …denied (inactive, not pending, no end date) | 343 |
| …inactive and pending | 3,545 |
| `Address` rows | 857,519 (783,968 active) |
| `HealthcareProviderNpi` rows | 558,022 |
| PAR Case Managers created in 180 days | 6,148 (profiles: PRM Credentialing 4,379; PRM Business Admin 1,601; System Administrator 168) |

### 4.2 Current address

| Measure | Count |
| --- | --- |
| Main address is an active, effective-today Primary/Practice child of the facility's Location | 401,695 |
| Main address unusable, but exactly one valid active Primary/Practice child | 1,132 |
| Main address unusable and more than one valid child (ambiguous) | 3 (`[sf-id]`, `[sf-id]`, `[sf-id]`) |
| No valid current address at all | 4,918 |
| Main address inactive / null / points to another Location / not Primary or Practice | 5,555 / 398 / 4 / 5 |
| Main address active but ended (78) or future-dated (5) | 83 |
| Candidates with 2 or 3 active Primary/Practice children | 37; only 19 have *different* normalized addresses |
| Locations shared by two facilities | 10 (max 2) |
| Current address is a PO Box / has no parseable house number | 5,576 / 8,710 |
| External ID address differs from the current address | 1,299 of 390,455 with an address segment |

### 4.3 Candidate-pool sizes (per facility NPI)

| Measure | Value |
| --- | --- |
| Distinct NPIs | 232,425 |
| Median / p99 pool | 1 / 6 |
| Pools > 5 / > 25 / > 100 / > 500 | 2,419 / 413 / 84 / 17 |
| Largest pool | `[npi]`: **47,890** rows, all `B C OKLAND PC`, `738 Pulaski Hwy` 19701, one account each, created 2026-10-20…26. **Synthetic load-test data.** |
| Next two | `[npi]`: 24,999 (same synthetic pattern); `[npi]`: 5,642 (`AVR LAB SERVICES`, 5,636 at `187A Old Churchmans Rd`) |
| Largest organic pool | `[npi]`: 2,136 rows, 23 accounts (LVPG Express Care) |

### 4.4 Duplicate patterns (prototype normalizer, §11.4)

| Pattern | Count |
| --- | --- |
| Exact NPI + house + street + city + state + ZIP5 + unit clusters (all candidates) | 17,185 clusters, 125,678 rows |
| …among active, non-synthetic rows, inside **one group** | **4,266 clusters, 9,057 rows** |
| …among active, non-synthetic rows, across **groups** | **12,987 clusters** |
| Same base address, one side has a suite | 3,536 |
| Same base address, different suites | 2,058 |
| Same base, city name differs within the same ZIP | 469 |
| Same NPI and street, different house number | 3,318 |
| Same NPI + house + state + ZIP5, different streets, score band 70–79 / 80–89 / 90–99 | 317 / 750 / 203 |
| Terminated (end-dated) rows exactly matching a current candidate | 860 of 4,313 |

### 4.5 Query plans

| Query | Plan | Relative cost |
| --- | --- | --- |
| `HealthcareProviderNpi WHERE Npi = :npi` | Index `Npi` | 0.0000119 |
| `HealthcareFacility WHERE PRM_NpiId__c = :id …` | Index `PRM_NpiId__c` | 0.0000134 |
| `Address WHERE ParentId IN :locIds` | Index `ParentId` | 0.0000039 |
| `HealthcareFacility WHERE PRM_MainAddress__r.PRM_Zip__c = … AND …Line1 LIKE …` (no NPI) | TableScan | 1.16 (non-selective) |

**Conclusion:** every screen query must start from the NPI. A "same address, any NPI" search is not selective and is
not part of the POC (R11).

### 4.6 Access

The screen Apex classes used by PAR today (`PRM_PARProviderSearch`) and the Group POC (`PRM_DuplicateMatchService`)
are granted through:

- the permission set `PRM_CredentialingUser`, which is also a component of `PRM_BusinessAdminPSG`; and
- the System Administrator profile.

The `PRM Credentialing` profile itself grants neither class.

---

## 5. Scope

**In scope**

- A per-row duplicate panel on the PAR address screen (primary row and every additional row, in every group), built
  in POC copies of the address form and host. The production PAR form is not changed.
- Matching on facility NPI plus the current normalized physical address, with Confirmed/Probable/View all, a
  percentage, reasons and Compare.
- **Next blocked on an eligible Confirmed match only.**
- "Use this location", which updates only the OmniScript row state.
- **Address Line 1 typeahead** (added 2026-11-10): on rows of an existing group, Address Line 1 lists that group's
  whole practice locations for the row's NPI, sorted by score as the specialist types, with a pinned "add a new
  location" option. Selecting a location reuses the same hand-off as "Use this location" (§7 BR-18 to BR-26, §11.14).
- Screen-level Apex (read-only, zero DML), LWCs, tests, QA replay and gates.

**Out of scope (not quietly added)**

- Submit-time duplicate enforcement, or any change to `PRM_CreateParFormRecords` or the submit path.
- Blocking on Probable; a "Not a duplicate" dismissal, reason or comment; any override of a Confirmed block.
- Creating or modifying `HealthcareFacility`, `Location`, `Address` or `HealthcarePractitionerFacility`. **The POC
  creates no records.**
- An audit/decision object, match-weight Custom Metadata, or a database unique-key backstop.
- Duplicate cleanup, merge, or External ID remediation.
- Other hosts (PDM Manual Update, Off Cycle, Add Additional Groups, Initial Credentialing, PSV, Ancillary).
- Replacing Precisely, or redesigning primary-location demotion (`prmPrimaryPracticeLogic`).
- Activating the production PAR host or address form, or any production deployment.
- For the typeahead: any Integration Procedure, Data Mapper or production OmniScript change; searching locations of
  other groups or of a brand-new group; selecting a denied, delegated or `Facility`-classified location; and a
  "ZIP first" or Group-step-picker variant (§9.2, options C and D).

---

## 6. Locked Decisions

| Topic | Decision (as locked) | How this design applies it |
| --- | --- | --- |
| Anchor | Same **facility NPI** + same **current normalized physical address** | Row NPI (`PrimaryOfficeAddressNPI` / `AdditionalAddressNPI`), not the group NPI. Current address per §11.5. |
| House number | Exact gate | Different or missing house number is never Confirmed or Probable |
| Threshold | **80%**, normalized street only, after the house gate | Floored Sørensen-Dice on the compact street (same algorithm and threshold as the Group POC) |
| Confirmed | 100%, **blocks Next** for that row; no override, no "Not a duplicate" | Blocks only if at least one Confirmed candidate is **reusable** (CQ-2) |
| Probable | Advisory only | Never blocks; no dismissal captured |
| Score display | Percentage on every matched candidate; Confirmed shows 100% | Non-Confirmed scores are capped at 99% (§11.6) |
| Ordering | Class, then score descending, then deterministic tie-breakers | §11.6 |
| View-all scope | Every other current Practice Location with the same facility NPI | Across all groups; a "This group only" filter is CQ-17 |
| Suite/unit | Parsed and evaluated separately | Missing or different suite → Probable, never a block |
| Reuse | Updates only the OmniScript row as if selected through the established path | Same keys and values as the Group-step picker (§11.9) |
| Historical data | Current active physical address, never stale External ID text | External ID is never read for matching |

**Superseded:** `Duplicate_Prevention_UX_Prototype.html` treated NPI as a low-weight signal. Here NPI is part of
the anchor and is a gate.

---

## 7. Behavioral Requirements

Scenarios use business language. "Row" means one practice location entry (the primary location or one additional
location) inside one group on the address screen.

### BR-1 — Wait for enough information

**Given** a Credentialing Specialist is entering a new practice location,
**When** the location's NPI is not 10 digits, the street address has no street number, the state is not chosen, or
the ZIP code is not 5 digits,
**Then** the duplicate panel shows no results and a short hint ("Enter the NPI, street number and street, state and
ZIP to check for existing locations"),
**And** Next is not blocked by the panel.

**Given** the street address is a PO Box or rural route,
**When** the panel evaluates the row,
**Then** it shows "PO Box addresses are not checked for duplicates" and does not block.

Rules:

- City is not required to start a search, but a blank city can never be Confirmed.
- ZIP+4 is never required.
- The street must have at least two characters after the street number.

### BR-2 — Recheck after meaningful changes

**Given** the panel has shown a result for a row,
**When** the specialist changes the NPI, street number, street, suite, city, state or ZIP and pauses typing,
**Then** the previous result is cleared and a new check runs,
**And** a reply to an earlier version of the address is ignored,
**And** if the change removes the Confirmed match, Next is no longer blocked.

**Given** the specialist changes only the phone, fax or practice name,
**When** the panel evaluates the row,
**Then** no new check runs.

### BR-3 — Confirmed duplicate blocks Next

**Given** the specialist chose an existing group and is entering a new location for it,
**And** that group already has a current location with the same NPI and the same address (same street number,
street, suite, city, state and ZIP after standardizing spelling),
**When** the check completes,
**Then** the location is shown as **Confirmed — 100%** with its location number, practice name and address,
**And** the message reads "This location already exists for this NPI and group. Use the existing location or change
the address.",
**And** Next is blocked for this row until the specialist selects **Use this location** or changes the NPI or
address.

**Given** every Confirmed location belongs to another group, or cannot be reused for another reason,
**When** the check completes,
**Then** each one is shown as Confirmed with the reason it cannot be reused,
**And** Next is **not** blocked (CQ-2).

There is no "Not a duplicate" or override action.

### BR-4 — Probable duplicate at 80% is advisory

**Given** an existing location has the same NPI, street number, state and ZIP, and a street at least 80% similar, or
the same street with a different or missing suite, or a different city name in the same ZIP,
**When** the check completes,
**Then** it is shown as **Probable** with its percentage and the reasons (for example "Street 88% similar",
"Suite missing on the existing location"),
**And** Next is not blocked,
**And** the specialist is not asked to dismiss it.

### BR-5 — Street number and suite handled separately

**Given** an existing location has the same street but a different street number,
**When** the check completes,
**Then** it is not Confirmed or Probable; it appears only in View all.

| Situation | Class | Blocks? | Reason shown |
| --- | --- | --- | --- |
| Same suite (including "Suite 203" vs "Ste 203" vs "#203", in either address line) | Confirmed | Yes, if reusable | "Same address" |
| Suite on one side only | Probable | No | "Suite missing on the entered/existing address" |
| Different suites | Probable | No | "Different suite (Ste 102 vs Ste 303)" |
| Suite text that is not a recognizable unit | Probable | No | "Second address line differs" |

### BR-6 — Ranking and deterministic sorting

**Given** several existing locations match,
**When** results are shown,
**Then** Confirmed locations appear first, then Probable, each ordered by percentage from highest to lowest,
**And** equal percentages always appear in the same order on every repeat search and on every page.

### BR-7 — Main panel limit and all matches

**Given** a row has matches,
**When** the panel shows results,
**Then** every Confirmed location is always shown,
**And** up to five Probable locations are shown, with "and N more similar" when there are more,
**And** a **View all** link shows the number of other locations under this NPI.

Five is a display limit; the search always considers the complete pool (or reports that it was limited, §11.11).

### BR-8 — View-all window

**Given** the specialist selects View all,
**When** the window opens,
**Then** it lists all other current locations for this NPI, with the percentage shown where the street number,
state and ZIP match, highest first,
**And** it loads 25 at a time with "Load more" that never repeats or skips a location,
**And** the count shown matches the rows that can be loaded (shown as "2,000+" above 2,000),
**And** reusable locations offer Use this location,
**And** closing the window returns keyboard focus to View all.

### BR-9 — Compare

**Given** a result is shown,
**When** the specialist expands Compare,
**Then** the entered address and the existing location's current address are shown side by side, field by field,
with differences marked in text (not only by color),
**And** the NPI, location number, practice name, group, status and effective dates are shown,
**And** the address shown is always the existing location's current address, never text from its record key.

### BR-10 — Use this location

**Given** a reusable location is shown in the panel or View all,
**When** the specialist selects Use this location,
**Then** the row becomes the existing location, exactly as if it had been chosen in the Group step picker (location,
address, phone and practice name filled in and read-only),
**And** the row keeps its role (primary or additional),
**And** any Next block on the row is released,
**And** no Salesforce record is created or changed.

### BR-11 — Location cannot be reused

**Given** a matching location belongs to another group, is delegated, is a facility-type location, is denied, has
more than one current address on record, has an NPI different from the group NPI used in the Group step, or is
already used in another row,
**When** it is shown,
**Then** it carries the reason and has no Use this location action,
**And** it never blocks Next on its own.

Terminated (end-dated) locations are not shown in the POC, which matches the Group-step picker (CQ-12). A location
whose stored record key contains the entered address, but whose current address differs, is never matched on that
basis.

### BR-12 — Existing selection

**Given** a row already holds an existing location (chosen in the Group step or by Use this location),
**When** the address screen is shown,
**Then** the panel does not search, show results or block,
**And** if the location was a denied location being re-entered, the panel also stays idle.

### BR-13 — Multiple groups and rows

**Given** a submission with several groups, each with a primary and additional locations,
**When** the specialist works on any row,
**Then** that row's search, results, selection and block are independent of every other row,
**And** a Confirmed match in group 2, additional location 3 blocks only that row.

### BR-14 — Same new address in two rows

**Given** two new rows in the same submission have the same NPI and address,
**When** the second row is checked,
**Then** it shows the notice "The same location is also entered in Group 1, additional location 2",
**And** Next is not blocked by that notice (CQ-15).

### BR-15 — Save, back and resume

**Given** a row was blocked by a Confirmed match,
**When** the specialist goes back and returns, or saves for later and resumes,
**Then** the row is checked again against current data, and the block is re-established only if the match still
applies.

### BR-16 — Screen error

**Given** the check fails or takes longer than 8 seconds,
**When** the panel reports the problem,
**Then** the entered values are kept, Next is not blocked, and the message reads "We couldn't check for existing
locations. You can continue, but a duplicate may still be created. Retry.",
**And** selecting Retry runs the check again.

### BR-17 — Accessibility

**Given** a specialist using a keyboard or screen reader,
**When** results, the block message, Compare, View all or an error appear,
**Then** each is reachable and announced, the class (Confirmed/Probable) is stated in text, the View-all window traps
and restores focus, and no meaning relies on color alone.

### Address Line 1 typeahead (BR-18 to BR-26, added 2026-11-10)

These rules describe the finder chosen in §9.2 (option B). It helps the specialist *reuse* a location of the group
they already chose. It does not replace the duplicate panel, which still checks anything typed as a new address.

### BR-18 — Where the finder appears

**Given** a Credentialing Specialist chose an existing group on the Group step,
**When** they work on an additional location row, or on the primary location row while it is open for entry,
**Then** Address Line 1 offers a searchable list of that group's existing locations for the row's NPI,
**And** the specialist can still type any new address freely.

**Given** the specialist is entering a brand-new group (no existing group chosen),
**When** the address screen is shown,
**Then** Address Line 1 is a plain text field, exactly as today.

**Given** the chosen group has no existing locations for the row's NPI,
**When** the specialist focuses Address Line 1,
**Then** no list is shown and the field behaves as a plain text field.

Rules:

- The list uses the row's NPI. If the row has no NPI yet, it uses the group NPI from the Group step.
- A row that already holds an existing location is read-only as today; the finder does not open on it.

### BR-19 — Which locations are listed

**Given** the finder is available on a row,
**When** the list is loaded,
**Then** it contains the group's current locations for that NPI, plus denied locations (shown with their reason),
**And** terminated (end-dated) locations are not listed, matching the Group-step picker,
**And** if the group has more than 2,000 locations for that NPI, the list covers the first 2,000 and shows the note
"This group has more than 2,000 locations for this NPI. Keep typing to narrow the list, or use the Group step."

### BR-20 — What each option shows

**Given** the list is open,
**When** a location is shown,
**Then** it shows the practice name; the street and suite; the city, state and ZIP; the location number; the status
(Active, Pending or Denied); and a Primary badge when it is the group's primary location,
**And** once the specialist has typed, it also shows the match percentage,
**And** the address shown is always the location's current address, never older text from its record key.

Showing the whole location (not just the street) is deliberate: two suites in one building, or two locations with
the same street in different cities, must look different (§9.2).

### BR-21 — Order before typing

**Given** the specialist has focused Address Line 1 and typed fewer than two characters,
**When** the list opens,
**Then** it shows up to 50 locations: Active before Pending and Denied, the Primary location first within each
status, then by location number,
**And** when there are more, it shows "Showing 50 of N — start typing to search".

### BR-22 — Order while typing

**Given** the specialist has typed at least two characters in Address Line 1,
**When** they pause typing,
**Then** every listed location is scored against the typed text, ignoring the same spelling differences the duplicate
check ignores (for example `Avenue` and `Ave`, punctuation, and `Suite`, `Ste` or `#`),
**And** locations scoring at least 40% are shown, best match first, then Active, then Primary, then location number,
**And** at most 20 are shown, with "Showing 20 of N — keep typing" when more qualify.

Rules:

- The score is the higher of two measures: how similar the typed street is to the location's street (the same measure
  the duplicate check uses), and how many of the typed words match the start of the location's address words.
- If the specialist typed a street number and it differs from the location's street number, that location scores at
  most 50%. This keeps `1947 Corlies` from ranking `1945 Corlies Ave` as a near-perfect match.

| Typed (Meridian Surgical Associates, NPI `[npi]`) | Expected top of the list |
| --- | --- |
| `1945 Corl` | The two `1945 Corlies Ave` locations (Primary first), then `1944 Corlies Ave Ste 203` at 50% or less |
| `1947 Corl` | Every Corlies location capped at 50% or less; none presented as a strong match |
| `2101` | `2101 State Route 34, Wall Township` |
| `Corlies` | All three Corlies Ave locations |

### BR-23 — Locations that cannot be chosen

**Given** a listed location is already used in another row of this request, is denied, has more than one current
address on record, is delegated, is a facility-type location, has an NPI different from the group NPI, or has no
current address,
**When** it is shown in the list,
**Then** it is shown dimmed with the reason (for example "Already on this request") and cannot be selected,
**And** the reasons are the same as the duplicate panel gives for a location it cannot reuse (BR-11).

### BR-24 — Add a new location instead

**Given** the list is open,
**When** the specialist looks at the bottom of the list,
**Then** the last option is always "None of these — add a new location",
**And** choosing it (or simply continuing to type and leaving the field) keeps the typed text as a new address,
**And** the duplicate panel then checks that address exactly as BR-1 to BR-16 describe.

### BR-25 — Selecting a location

**Given** a selectable location is shown in the list,
**When** the specialist selects it,
**Then** the location is checked again against current data before anything changes,
**And** the row is filled exactly as "Use this location" (BR-10) or the Group-step picker fills it, with the address,
phone and practice name read-only,
**And** the duplicate panel for that row becomes idle,
**And** no Salesforce record is created or changed,
**And** a "Clear selection" action restores what the row held before the selection.

**Given** the location can no longer be used when it is checked again (for example it was ended or moved meanwhile),
**When** the specialist selects it,
**Then** the row is not changed, the message reads "This location can no longer be used. The results were
refreshed.", and the list is reloaded.

"Clear selection" is a POC convenience: it restores the row only while the specialist stays on the address screen.

### BR-26 — Keyboard, screen reader and failures

**Given** a specialist using a keyboard or screen reader,
**When** the list is open,
**Then** the arrow keys move through the options, Enter selects, Escape closes the list and keeps the typed text,
**And** the number of options shown is announced, and the status, Primary badge and any "cannot be chosen" reason are
stated in text, not only by color.

**Given** the list fails to load, or takes longer than 8 seconds,
**When** the specialist uses Address Line 1,
**Then** the field works as a plain text field with the small note "Existing locations couldn't be loaded. You can
type the address; the duplicate check still runs.",
**And** the finder never blocks Next.

---

## 8. Current-State Architecture

### 8.1 Flow (host v118 → address form v61)

| Order | Element | What it does |
| --- | --- | --- |
| Host seq 29 | `SVAccIdForDupAddCheck` (Set Values) | `AccountIdsAddCheck = %SelAccountIds%` |
| Host seq 35 | `SVRunAddressCheck` (Set Values) | `RunAddCheck = true` |
| Host seq 36 | `PractitionerParticipationAddressForm` (embedded OmniScript) | Embeds `PRM/PractitionerParticipationAddressForm/English`, resolved to the **active** version |
| Form, pre-step | `SV_ComingFromGroupScreen`, then `PRM_PrepareAddressScreenData` (sendJSONPath `PractionerGroup`) | Builds `PractitionerAddress:GroupAddressBlock` rows from `PractionerGroup:GroupInformation` (via `PRMDRTransformDataForAddressScreen`) **every time the step is entered** |
| Form Step `PractitionerAddress` | Label "Address", `validationRequired: false` | Data entry. **Duplicate panel goes here.** |
| Form, after step | `DuplicateAddressCheck` (IP `PRM_DuplicateAddCheck`, when `RunAddCheck = true`) | Existing Boolean check |
| Form, after step | `PreparePreciselyData` → `IPPreciselyAPICall` → `SVResetValues` | Precisely standardization (`StandardizedAddress`, `AddressVariablesList`) |
| Form Step `AddressValidation` | Next = "Confirm", Previous = "Edit", `validationRequired: true` | `Messaging1` (old duplicate message), `PreciselySkipMessage`, `AddressComparisonLWC` (`prmAddressComparisonParForm`), `PrmGenericErrorScreen` |
| Form, after step | `SVResetData`, `IntegrationProcedureAction1` (termed-address check with `LocationsToUpsert`), `SetErrorTermedPL` | |
| Host seq 37 | `RANpiTypeForLocationAddress` (`PRM_OmniUtils.SetNpiTypeLocationAddress`) | JSON transform only, no DML |
| Host seq 47 / 48 / 48.5 | `CreateParFormRecords`, `ExistingPrimaryAddressLogic`, `RA_CreateCaseManagerAssociationsFinal` | **Write records.** Removed in the POC host `PractitionerParticipationFormPOC` v2. |

### 8.2 Existing Boolean check (`PRM_DuplicateAddCheck` v4)

```mermaid
flowchart LR
    T[TransformAddress<br/>PRMDRTransformAddData] --> N[SVNewAddress<br/>rows where IsAdditionalAddressSelected != true]
    N --> L[DRExtractLocIdByAccountId<br/>PRMDRGetHcfIdByAccNpi:<br/>Active, AccountId = selected group,<br/>PRM_NpiId__r.Name = GROUP NPI]
    L --> A1[DRGetAddressData<br/>exact Line1/Line2/City/State/ZIP/Phone,<br/>Active, type INCLUDES Primary]
    L --> A2[DRGetAddressData2<br/>same, Line2 = '', type INCLUDES Practice]
    A1 --> R[RAToShowError → ShowValidationMsg]
    A2 --> R
```

`Messaging1` (Validation on `AddressValidation`, shown when `RunAddCheck = true` and `ShowValidationMsg = true`)
blocks Confirm for the whole submission. Its message: "A Practice Location with the same Address, Phone & NPI exists
for the Vendor Account, please navigate to Group screen to select the existing Practice Location."

### 8.3 Nested repeat structure and JSON paths

| Row | JSON path (OmniScript `|n` is 1-based) | Repeat |
| --- | --- | --- |
| Group address block | `PractitionerAddress:GroupAddressBlock|g` | Repeat, no limit (mirrors `GroupInformation`, repeat limit 4) |
| Primary row | `PractitionerAddress:GroupAddressBlock|g:PrimaryOfficeAddressBlock:<field>` | Not a repeat (one per group) |
| Additional row | `PractitionerAddress:GroupAddressBlock|g:AdditionalAddressesBlock:AdditionalAddress|m:<field>` | Repeat, `repeatLimit` 9, shown when `AddButton = 'Add'` |

Both `GroupAddressBlock` and `AdditionalAddress` can be a single **object** (one instance) or an **array**.
`prmAddressComparisonParForm` already handles both, and the panel must too.

**Editability (row is "new entry")**

| Row | New-entry condition (from the field `show` rules, `Readonly if False`) |
| --- | --- |
| Primary | `GroupAddressBlock|g:ExistingGroupSelected = false` **or** `GroupAddressBlock|g:IsDeniedPrimaryLocation = true` |
| Additional | `…AdditionalAddress|m:IsAdditionalAddressSelected` is `false` or blank, **or** `…:IsDeniedAdditionalLocation = true` |

**Group-step states that lead to a new primary row for an existing group**

- The specialist closes or cancels the location picker (`getUpdatedPathCancelClose`).
- This writes `ExistingGroupSelected = false`, `newPracLoc = true` and `PrimaryFacilityDetails = ''`, and keeps
  `ExistingGroupId`.
- This is exactly where duplicates are typed in.

### 8.4 Fields the panel reads per row

| Purpose | Primary row | Additional row |
| --- | --- | --- |
| NPI | `PrimaryOfficeAddressNPI` | `AdditionalAddressNPI` (defaults to the primary NPI) |
| Line 1 / Line 2 | `PrimaryOfficeAddressLine1` / `…Line2` | `AdditionalAddressLine1` / `…Line2` |
| City | `PrimaryOfficeAddressCity` | `AdditionalAddressCity` |
| State | `PrimaryOfficeAddressState`: full name from `Address.PRM_StateCounty__c` (Delaware / Maryland / New Jersey / Pennsylvania) | `AdditionalAddressState` (same) |
| ZIP / ZIP+4 | `PrimaryOfficeZip` / `PrimaryOfficeZipFour` | `AdditionalAddressZip` / `AdditionalAddressZipPlusFour` |
| Existing selection | `FacilityId` with the editability flags above | `FacilityId`, `IsAdditionalAddressSelected`, `IsDeniedAdditionalLocation` |
| Selected group | `PractionerGroup:GroupInformation|g:ExistingGroupId` (with `GroupTypeAhead-Block:ExistingGroupId`), `GroupNPI` | same group |

### 8.5 Established existing-location path (the hand-off to reproduce)

1. In the Group step, `prmTextElementOverrideForGroupSelection` calls
   `PRM_PARProviderSearch.getParProviderSearchData(npi = GroupNPI, taxID, groupId)`.
2. `PRM_ProviderSearchHelper.getPracticeLocation(groupId, npi)` lists facilities with:
   - `AccountId = groupId` and `PRM_NpiId__r.Npi = npi`;
   - not NCPDP, not error, `PRM_IsDelegated__c = false`, `PRM_PracticeClassification__c != 'Facility'`;
   - active, or inactive with no end date;
   - all queried `WITH USER_MODE`.
3. `getLocationAddress` loads active, effective-today addresses (and inactive with no end date) for those Locations.
4. `transformAddresses` builds one `FacilityDetails` row per facility from the **last** Primary/Practice address it
   sees. The row keys are: `FacilityId`, `LocationId`, `Name`, `AccountName`, `PracticeNameFormula`, `AddLine1`,
   `AddLine2`, `City`, `State`, `StateCounty`, `County`, `Zip`, `Zip4`, `Phone`, `PhoneExt`, `Fax`, `AddressType`,
   `UpdatedAddressType`, `PrimaryPractice`, `PLNumber`, `FullAddress`, `PNC`, `IsDenied` and
   `ExistingAddAddressSelected`.
   - `IsDenied = inactive and not pending`.
   - `ExistingAddAddressSelected = !IsDenied`.
5. The picker writes these into `PractionerGroup:GroupInformation|g`:
   - `PrimaryFacilityDetails` and `AdditionalFacilityDetails`;
   - `ExistingGroupSelected = true` and `newPracLoc = false`;
   - `IsPrimaryPracticeSelected`, `IsAdditionalAddressSelected`, `IsDeniedPrimaryLocation`;
   - `MailingAddressForGroup` and `BillingAddress` (resolved per selected location).
6. On entering the address step, `PRMDRTransformDataForAddressScreen` maps these to row fields (§11.9).
7. **Round trip.** Going back to the Group step rebuilds `PrimaryFacilityDetails` / `AdditionalFacilityDetails` from
   the current address rows, through the reverse key map in `groupSelectionUtil.js`.
   - `additionalGrpNodeNames` maps `FacilityId` and `IsAdditionalAddressSelected → ExistingAddAddressSelected`,
     among others.
   - Any key not in that map (for example, panel state) is dropped.

---

## 9. Alternatives

### 9.1 Duplicate panel

| | A. Generalize the Group POC components | **B. Dedicated location components (recommended)** | C. Enhance `PRM_DuplicateAddCheck` |
| --- | --- | --- | --- |
| Idea | Parameterize `prmSimilarRecordsPanel` and `PRM_DuplicateMatchService` by entity | New location panel, service and selector. Reuse only the Group normalizer's Dice, digits and fingerprint helpers, and copy proven UI patterns | Swap the exact DataRaptor filters for fuzzier ones |
| Row path | Group panel reads a one-level `step:block|n` path and uses the last `|` only | Built for the nested `GroupAddressBlock|g … AdditionalAddress|m` path | n/a (after Next) |
| Matching | Name-centric (legal-suffix stripping, Tax ID gate) | Address-specific gates and parsing | DataRaptors cannot parse, score or rank |
| Blocking | Group blocks on Incomplete; the location panel must not | Location rules (§11.8) | Boolean, whole submission, after Next |
| Write cost | Rewrites the whole repeat block on every state change (H5) | Writes JSON only on "Use this location" (§11.10) | n/a |
| Risk to Group POC | High: the deployed panel is under test | None | None |
| UX (View all, Compare, Use) | Possible, but entangled | Yes | No |
| Effort | Similar plus regression of Group | ~23 days | Low, but does not meet the requirements |

**Recommendation: B.** It meets every behavioral requirement without touching the deployed Group POC, and keeps a
path to merge the two panels after both POCs are accepted. Option C stays as the regression baseline (Gate 7).
Option B is what was built (§11.1).

### 9.2 Finding an existing location from Address Line 1 (added 2026-11-10)

The problem is described in §3.4. Five options were considered.

| Option | Idea | Pros | Cons |
| --- | --- | --- | --- |
| A. Choice at the top of the row | Two choices on each row: "Use an existing location" (a searchable list) or "Add a new location" (blank fields plus the duplicate panel) | Very clear intent; no surprise auto-fill | An extra decision on every row; the specialist who starts typing a known address still has to go back and switch mode |
| **B. Address Line 1 typeahead (chosen)** | Address Line 1 lists the group's whole locations, sorted by score as the specialist types, with a pinned "None of these — add a new location" option | Works where the specialist already types; no extra step; finds the location from a partial address; the duplicate panel still guards anything typed as new | Needs careful scoring so the wrong location is not offered first; the Line 1 element must accept a component override (to be confirmed by the POC build) |
| C. ZIP first | The specialist enters the ZIP, then sees that group's locations in that ZIP | Scales to groups with hundreds or thousands of locations | Reverses the normal address order; adds a step for small groups, which are the majority (median pool 1) |
| D. Reuse the Group-step picker | An additional row offers "Choose an existing location", which opens the same picker as the Group step | Exact parity with the established picker | Opens a separate window; the picker is built for the Group step's state, not for one address row; more change to existing components |
| E. Plain text, panel earlier | Keep Address Line 1 as plain text and only make the duplicate panel appear sooner | No new component | Still requires retyping; the panel is a safety net, not a finder |

**Decision: B for the POC.** E is kept as it is today: the duplicate panel stays as the safety net for anything typed
as a new address. C remains a candidate for very large groups if Gate 8 shows the 2,000-location list is not usable
(for example AVR LAB SERVICES, 5,641 locations under one NPI).

**Rejected variations**

- **A list of Address Line 1 strings only.** It hides the suite, city and status, so two suites in one building look
  identical and the specialist can pick the wrong location. Every option must show the whole location (BR-20).
- **Every location for the NPI, regardless of Tax ID.** The same NPI under another group is a warning for the
  duplicate panel (BR-11), not something the specialist can select for this group. The finder lists only the chosen
  group's locations (BR-18).

---

## 10. Target POC Architecture

### 10.1 Components

Status as of 2026-11-10: everything below is **built (POC, QA)** except the typeahead (`prmLocationAddressTypeahead`,
`searchGroupLocations`, `selectGroupLocations`), which is being built. See §11.1.

```mermaid
flowchart TB
    subgraph OmniScript POC copies
        H[Host PRM/PractitionerParticipationFormPOC/English v2<br/>record-writing actions removed; keeps group panel SimilarGroups]
        F[Address form copy PRM/PractitionerParticipationAddressFormLocPOC/English v1<br/>active, embedded by H]
        P1[Text Block SimilarPrimaryLocations<br/>override prmSimilarLocationsPanel]
        P2[Text Block SimilarAdditionalLocations<br/>override prmSimilarLocationsPanel]
        T1[PrimaryOfficeAddressLine1 / AdditionalAddressLine1<br/>override prmLocationAddressTypeahead<br/>placement to be confirmed]
        H --> F --> P1 & P2 & T1
    end
    T1 -->|@AuraEnabled searchGroupLocations| S
    T1 -->|on select: buildLocationSelection| S
    P1 & P2 -->|@AuraEnabled, imperative| S[PRM_LocationDuplicateMatchService<br/>with sharing, zero DML]
    S --> N[PRM_AddressMatchNormalizer]
    N -.reuses.-> GN[PRM_DuplicateMatchNormalizer<br/>calculateSimilarity, toDigits, fingerprints]
    S --> Q[PRM_LocationCandidateSelector<br/>inherited sharing, USER_MODE]
    Q --> DB[(HealthcareProviderNpi → HealthcareFacility<br/>→ PRM_MainAddress__r / Address by ParentId)]
    S -.logs.-> EL[PRM_ExceptionLogger]
```

### 10.2 End-to-end sequence, including the Next block

```mermaid
sequenceDiagram
    actor CS as Credentialing Specialist
    participant R as Address row (OmniScript)
    participant P as prmSimilarLocationsPanel
    participant S as PRM_LocationDuplicateMatchService
    CS->>R: Types NPI and address
    R-->>P: jsonData setter (live row values)
    P->>P: Resolve row from JSONPath; skip if existing selection
    P->>P: Inputs complete? fingerprint changed? debounce 400 ms
    P->>S: findSimilarLocations(request, seq)
    S-->>P: response (classes, %, reasons, eligibility, blocksNext, fingerprints)
    P->>P: Drop if seq is stale; render cards
    CS->>R: Next
    R->>P: checkValidity()
    alt blocksNext (eligible Confirmed) or Searching (< 8 s)
        P-->>R: false + message → Next blocked
    else Clear / Probable / ineligible-only / error / timeout
        P-->>R: true → Next proceeds
    end
    CS->>P: Use this location (candidate)
    P->>S: buildLocationSelection(candidateId, row context)
    S-->>P: selection payload (row values + FacilityDetails)
    P->>R: omniApplyCallResp(target row only, siblings copied unchanged)
    R-->>P: jsonData (row is now existing) → panel idle, checkValidity true
```

### 10.3 Address Line 1 typeahead sequence (added 2026-11-10)

```mermaid
sequenceDiagram
    actor CS as Credentialing Specialist
    participant T as prmLocationAddressTypeahead (Address Line 1)
    participant S as PRM_LocationDuplicateMatchService
    participant P as prmSimilarLocationsPanel (same row)
    CS->>T: Focuses Address Line 1 (existing group, row open for entry)
    T->>T: Resolve row from JSONPath; group Id, row NPI (or group NPI)
    alt no existing group, or row already an existing selection
        T-->>CS: Plain text field
    else
        T->>S: searchGroupLocations(groupId, npi, groupNpi, otherRows, typed = "") (≤ 8 s)
        S-->>T: GroupLocationSearchResponse (≤ 50 whole locations, totalCount, truncated flag)
        T-->>CS: Locations (Active, Primary, location number) + pinned "add new"
        CS->>T: Types "1945 Corl" (300 ms debounce, stale replies dropped)
        T->>S: searchGroupLocations(…, typed = "1945 Corl")
        S->>S: Normalize + score pool; keep ≥ 40; best first; ≤ 20
        S-->>T: GroupLocationSearchResponse (scored options, totalCount)
        alt picks a selectable location
            T->>S: buildLocationSelection(facilityId, row context)
            S-->>T: row values (or error → refresh list)
            T->>T: Snapshot row for "Clear selection"
            T->>T: omniApplyCallResp(target row only)
            T-->>P: jsonData (row is existing) → panel idle
        else picks "None of these — add a new location" or keeps typing
            T-->>P: typed text stays in Line 1 → duplicate panel checks it (BR-1 to BR-16)
        end
    end
```

The design scores on the server, so the typeahead and the duplicate panel share one normalizer
(`PRM_AddressMatchNormalizer`) and cannot drift apart. Caching the pool and scoring in the browser is an allowed
optimization only if it reuses the same normalization rules; where scoring runs is **to be confirmed by the POC
build** (§11.14).

---

## 11. Technical Implementation (high-level)

### 11.1 Component inventory

| Component | Type | Status | Purpose |
| --- | --- | --- | --- |
| `prmSimilarLocationsPanel` | LWC (Text Block override, extends `OmniscriptBaseMixin`) | **Built (POC, QA)** | Per-row panel, View-all window, Compare, Use this location, `checkValidity()`. Debounce 400 ms, timeout 8 s |
| `PRM_LocationDuplicateMatchService` | Apex, `with sharing` | **Built (POC, QA)** | `@AuraEnabled findSimilarLocations`, `viewAllLocations`, `buildLocationSelection` |
| `PRM_LocationDuplicateMatchService.searchGroupLocations` | Apex, new `@AuraEnabled` method on the service above | **Proposed → being built for the POC** | Typeahead pool, scoring and eligibility; returns `GroupLocationSearchResponse` (§11.14) |
| `PRM_LocationCandidateSelector` | Apex, `inherited sharing`, virtual | **Built (POC, QA)** | All SOQL, user mode, bind variables. Slice `LIMIT 1001`, other count `LIMIT 2001` |
| `PRM_LocationCandidateSelector.selectGroupLocations` | Apex, new selector method | **Proposed → being built for the POC** | Typeahead pool: one group, one NPI, `LIMIT 2001` (§11.14) |
| `PRM_AddressMatchNormalizer` | Apex utility | **Built (POC, QA)** | Address parsing and canonical keys; also used by the typeahead score |
| `prmLocationAddressTypeahead` | LWC (component override on Address Line 1) | **Proposed → being built for the POC** | Address Line 1 combobox listing the group's whole locations, pinned "add new" option, hand-off via `buildLocationSelection`, "Clear selection" |
| `PRM_DuplicateMatchNormalizer` | Apex | Existing (deployed) | Reused: `calculateSimilarity`, `toDigits`, `NAME_SIMILARITY_THRESHOLD` (80) |
| `PRM_PARProviderSearch` | Apex | Existing | **Not called by the built service** (see §11.9). Remains the parity reference for the `FacilityDetails` keys |
| `PRM_ExceptionLogger` | Apex | Existing | `logException(...)` |
| `PRM_CredentialingUser` | Permission set | Existing; **updated** | Apex class access for `PRM_LocationDuplicateMatchService` added and deployed to QA. The typeahead method is on the same class, so no further grant is needed |
| Test classes | Apex | **Built (POC, QA)** for two of three | `PRM_AddressMatchNormalizerTest`, `PRM_LocationDuplicateMatchServiceTest`: 11 tests passing, service coverage 83%. `PRM_LocationCandidateSelectorTest` was **not built**; the selector is covered through the service test. Typeahead tests are to be added to the service test |
| Jest | LWC tests | **Built** for the panel; proposed for the typeahead | `prmSimilarLocationsPanel/__tests__`; `prmLocationAddressTypeahead/__tests__` to follow |
| OmniScript POC copies | OmniStudio | **Built (POC, QA)** | `PRM/PractitionerParticipationAddressFormLocPOC/English` v1 (active) embedded by `PRM/PractitionerParticipationFormPOC/English` v2. The separate host copy `…FormLocPOC` proposed in the first draft was **not built** (see the POC Designer Steps) |

### 11.2 Placement

| Row | Element | Placement in the address form copy |
| --- | --- | --- |
| Primary | Text Block `SimilarPrimaryLocations`, override `prmSimilarLocationsPanel` | Inside `PrimaryOfficeAddressBlock`, directly after `PrimaryOfficeZipFour` (seq 13) and before `PrimaryOfficePhone` |
| Additional | Text Block `SimilarAdditionalLocations`, override `prmSimilarLocationsPanel` | Inside `AdditionalAddress`, directly after `AdditionalAddressZipPlusFour` (seq 13) and before `AdditionalAddressPhone` |
| Gate 2 fallback only | Validation `DuplicatePrimaryLocationBlock` / `DuplicateAdditionalLocationBlock` | Directly after each panel (§15) |
| Typeahead, primary | `lwcComponentOverride: prmLocationAddressTypeahead` on the existing Text element `PrimaryOfficeAddressLine1` | Address-form copy only. **To be confirmed by the POC build** |
| Typeahead, additional | `lwcComponentOverride: prmLocationAddressTypeahead` on the existing Text element `AdditionalAddressLine1` | Address-form copy only. **To be confirmed by the POC build** |
| Typeahead fallback | Text Block `FindExistingPrimaryLocation` / `FindExistingAdditionalLocation`, override `prmLocationAddressTypeahead` | Immediately **before** `PrimaryOfficeAddressLine1` / `AdditionalAddressLine1`, used only if a Text element cannot take the override |

Status: the two duplicate panels are placed as above in `…AddressFormLocPOC` v1 (verified 2026-11-10, SOQL archive
2026-11-10 Query 4). The typeahead placement is not yet applied.

**Typeahead placement notes**

- Overriding the Line 1 element keeps one field on screen and keeps the value in the same JSON key, so every
  existing rule that reads `…AddressLine1` (Precisely, the old Boolean check, the comparison step) is unaffected.
- The override must preserve the element's current rules, read from the LocPOC copy on 2026-11-10: label
  ("Primary Office Address Line 1 (*)" / "Additional Address Line 1"), `maxLength` 60, `required` (false on the
  primary element, true on the additional element), and the "Readonly if False" condition that makes the row
  read-only once it holds an existing location.
- In the fallback, Line 1 stays a standard Text element and the Text Block above it is the finder; a selection writes
  the row exactly as in the primary approach.

**Why this placement**

- The block must act on the step where the address is typed (`PractitionerAddress`), before the old check, Precisely
  and the comparison step.
- A Text Block override receives live `jsonData` and its own `JSONPath`, which the Group POC proved at one repeat
  level. A Custom LWC element did not receive live data in the Group POC, and is not used.
- Extending `prmAddressComparisonParForm` is rejected: it sits on the later `AddressValidation` step, after the
  specialist has already left the entry screen.

### 11.3 DTOs (Apex inner classes of the service; design sketch, see "As built" below)

```text
LocationMatchRequest
  rowKey            String   "g2:a3" or "g1:p"   (client label, echoed back; never trusted for logic)
  rowType           String   PRIMARY | ADDITIONAL
  groupIndex        Integer  1-based
  additionalIndex   Integer  1-based, null for primary
  npi               String   entered facility NPI
  groupNpi          String   GroupNPI of this group (eligibility only)
  selectedGroupId   Id       ExistingGroupId of this group, null for a new group
  line1, line2, city, state (full name or code), zip, zip4   entered values
  otherRowFacilityIds  List<Id>   FacilityIds already selected in other rows (can only reduce eligibility)
  otherRowAddressKeys  List<String> canonical keys of other NEW rows (BR-14 notice only)
  clientSequence    Integer  echoed back for stale-response dropping

LocationMatchResponse
  status            IDLE_INCOMPLETE | IDLE_PO_BOX | CLEAR | PROBABLE | CONFIRMED | CONFIRMED_NOT_REUSABLE | ERROR
  blocksNext        Boolean  computed on the server
  blockMessage      String
  confirmed         List<LocationCandidate>   all, never truncated
  probable          List<LocationCandidate>   first 5
  probableTotalCount Integer
  otherCount        Integer   other same-NPI locations available in View all
  otherCountCapped  Boolean   true when otherCount ≥ 2,000
  poolTruncated     Boolean   address-narrowed slice hit its row limit (§11.11)
  inSubmissionDuplicateOf String   e.g. "Group 1, additional location 2" (BR-14)
  requestFingerprint String  SHA-256 of the canonical request
  resultFingerprint  String  SHA-256 of sorted candidate Ids + classes + scores
  clientSequence    Integer

LocationCandidate
  facilityId, locationNumber (PRM_IdentifierHealthcareFacility__r.Name), practiceName,
  groupId, groupName, npi, status (Active | Pending | Denied), effectiveFrom, effectiveTo,
  isPrimaryPractice
  classification    CONFIRMED | PROBABLE | OTHER
  matchPercent      Integer 0–100 (100 only for CONFIRMED); null for OTHER rows without the address gates
  reasons           List<Reason{code, text}>
  currentAddress    {line1, line2, city, state, zip, zip4, phone, addressId, source: MAIN | SINGLE_CHILD | NONE}
  comparison        List<{field, entered, existing, same}>
  canUseExisting    Boolean
  notReusableReason String   e.g. "Belongs to another group: <name>"

LocationPageRequest   = LocationMatchRequest + pageSize (default 25, max 50) + cursor
LocationPageResponse  = candidates, totalCount, totalCountCapped, nextCursor (opaque: tier + last Id), hasMore

LocationSelectionRequest  = LocationMatchRequest + facilityId
LocationSelectionResponse = rowValues Map<String,Object>  (address-row keys, §11.9)
                            facilityDetails Map<String,Object> (FacilityDetails keys, §8.5)
                            groupInformationValues Map<String,Object> (primary rows only)
                            error String
```

The server recomputes classification, eligibility and `blocksNext` on every call, including
`buildLocationSelection`, which rejects a candidate that is not reusable right now. Client-supplied
`otherRowFacilityIds` / `otherRowAddressKeys` can only lower eligibility or add a notice; they cannot create a block.

**As built (2026-11-10).** The deployed DTOs keep the same intent with these differences. The code is the reference;
the sketch above is kept for the reasoning.

| Drafted | As built |
| --- | --- |
| `otherRowFacilityIds`, `otherRowAddressKeys` | One list `otherRows` of `OtherRow { facilityId, label, npi, line1, line2, city, state, zip }`; the server derives both the "already used" check and the in-submission notice from it |
| Separate `LocationPageRequest` / `LocationSelectionRequest` | One `LocationMatchRequest` with optional `pageSize`, `cursor` and `facilityId` |
| `LocationCandidate.currentAddress` (structured), `reasons` as `{code, text}` | `addressSummary` (one display string) plus `comparison` lines; `reasons` is a list of display strings; extra field `groupName` |
| `LocationMatchResponse.blockMessage` | `message`; extra flag `hasViewAll` |
| `LocationPageResponse { candidates, totalCount, totalCountCapped, nextCursor, hasMore }` | `{ status, message, records, hasMore, nextCursor }`; cursor `S:<offset>` (tier 1) or `O:<lastId>` (tier 2) |
| `LocationSelectionResponse { rowValues, facilityDetails, groupInformationValues, error }` | `{ addressRowValues, groupBlockValues, groupInformationValues, error }`; `FacilityDetails` is inside `groupInformationValues.PrimaryFacilityDetails` |

### 11.4 Normalizer (`PRM_AddressMatchNormalizer`, built)

No external address library exists in the repository. The Group normalizer has no address logic. Precisely output
is not available on the entry step. Rules are deliberately small and each one states its error direction.

| Function | Rule | Errs toward |
| --- | --- | --- |
| `normalizeNpi` | Digits only (`PRM_DuplicateMatchNormalizer.toDigits`). Valid when 10 digits. No check-digit test. | — |
| `clean` | Uppercase. Non-breaking space → space. Remove `. , ' "`. `#` → ` # `. Any other non `A–Z 0–9 - /` character → space (non-ASCII letters are removed). Collapse spaces. | Missed match (non-ASCII) |
| `parseHouse` | Leading `\d+[A-Z]?(-\d+[A-Z]?)?( \d/\d)?`. Strip leading zeros. `12A ≠ 12`; `100-102 ≠ 100`; `12 1/2 ≠ 12`. None found → no house. | Missed match |
| `isPoBox` | Line 1 starts with `PO BOX`, `P O BOX`, `POST OFFICE BOX`, `RR `, `RURAL ROUTE`, `HC ` | — |
| `parseUnit` | Designators after the street in Line 1, or at the start of Line 2: `STE SUITE UNIT APT APARTMENT RM ROOM # NO SPC SPACE` → class `UNIT`; `FL FLOOR` and ordinal `4TH FL` → `FL`; `BLDG BUILDING` → `BLDG`; `DEPT LOWR UPPR` kept. Value: alphanumeric, hyphens removed, numeric leading zeros stripped. A short Line 2 with a digit (≤ 6 chars) → `UNIT:<value>`. Any other Line 2 → `OTHER:<text>`. | Missed match (`OTHER` equals only identical text) |
| `normalizeStreet` | Tokens left after house and unit. Hyphens → space. Directionals `NORTH…SOUTHWEST` → `N…SW` (any position). Last suffix token (and a suffix before a trailing directional) → USPS form: `STREET→ST, AVENUE/AV→AVE, ROAD→RD, DRIVE→DR, BOULEVARD→BLVD, LANE→LN, COURT→CT, PLACE→PL, PARKWAY/PKY→PKWY, HIGHWAY→HWY, CIRCLE→CIR, TERRACE→TER, SQUARE→SQ, TURNPIKE→TPKE, TRAIL→TRL, PLAZA→PLZ, CENTER/CENTRE→CTR`. Compared **compact** (spaces removed). | Missed match. Words such as `SAINT`, `MOUNT`, ordinals (`FIRST`) and route forms (`RT 34` vs `STATE ROUTE 34`) are **not** mapped (open decision CQ-18). |
| `normalizeCity` | Letters and spaces only, uppercase, collapse spaces. No alias table. | Missed Confirmed (becomes Probable) |
| `normalizeState` | Full name (`Delaware`, `Maryland`, `New Jersey`, `Pennsylvania`) → code. A 2-letter code is kept. Compared with the candidate's `PRM_State__c`. | — |
| `normalizeZip` | Digits; ZIP5 = first 5. ZIP+4 is shown in Compare and never used to match. | — |
| `canonicalKey` | `npi|house|streetCompact|city|state|zip5|unitSet` | — |

Precisely output (`AddressLine1`, `City`, `StateProvince`, `PostalCode.Base`/`AddOn`) uses the same USPS forms that
stored addresses mostly carry (`PRM_Standardized__c = true` on the replay records). Gate 3 decides whether a second
check on the accepted address is needed.

### 11.5 Current address (decision table)

The candidate's current address, in order:

1. `PRM_MainAddress__c`, if it is a child of the facility's `LocationId`, is active, is not an error, has type
   `Primary` or `Practice`, and is effective today (`EffectiveFrom ≤ today`, `EffectiveTo` blank or `≥ today`).
2. Otherwise, the single valid active Primary/Practice child of the Location.
3. If there are several valid children and they all normalize to the same key, treat them as one.
4. Otherwise there is no current address.

| Candidate state | Main panel | View all | Reuse | Can block |
| --- | --- | --- | --- | --- |
| Active + one current address | Classified | Yes | If eligible | Yes, if Confirmed and eligible |
| Active + multiple active addresses, main valid | Classified on main only | Yes | **No**: "More than one current address on record — select it from the Group step" (the picker may show a different row, §8.5) | No |
| Active + multiple distinct active, no valid main | Not classified | Yes: "Current address could not be determined" | No | No |
| Active + only inactive addresses | Not classified | Yes: "No current address" | No | No |
| Inactive, not pending, no end date (denied) | Classified | Yes | **No**: "Denied location — reapply from the Group step" (CQ-9) | No |
| Inactive + pending | Classified | Yes | Yes, if eligible (the picker lists it as selectable) | Yes |
| Terminated (end-dated) | Not in pool | No | No | No (CQ-12) |
| Relocated (main = new address, old row still active) | Classified on the new address only | Yes | If eligible | Only on the new address |
| External ID text differs from current | External ID ignored | Yes | If eligible | Only on the current address |
| Old address reused by a new facility | The new facility classifies on its own current address | Yes | If eligible | Yes |
| Future-dated main address | Fall through to step 2 | Yes | If eligible | Only on a current address |

### 11.6 Score and classification

**Gates** (all must pass for Confirmed or Probable): same NPI (by query), same house (exact canonical token), same
state, same ZIP5, and a current address that is not a PO Box.

**Street score:** `PRM_DuplicateMatchNormalizer.calculateSimilarity(streetA, streetB)`. This is floored
Sørensen-Dice on compact strings: `⌊200 × shared bigrams ÷ (bigramsA + bigramsB)⌋`, giving 100 when the strings are
equal.

| Class | Rule |
| --- | --- |
| **Confirmed** | Gates pass, compact street equal, city equal, unit sets equal (both empty counts as equal) |
| **Probable** | Gates pass, not Confirmed, and one of: street score ≥ 80; street equal with a unit missing, different or `OTHER`; street equal with a different city or blank city |
| **Other** (View all) | Same NPI, everything else |

**Displayed percentage**

- Confirmed shows 100.
- Probable shows `min(streetScore, 99)`, so only Confirmed shows 100. The reasons explain the cap, for example:
  "Street matches exactly; suite differs (Ste 102 vs Ste 303)".
- Other rows show a percentage only when they pass the house/state/ZIP gates (score < 80); otherwise "Different
  address".

**Missing fields.** There is no weighted denominator: a missing city or suite changes the class (Confirmed →
Probable), never the street percentage. Phone, practice name and ZIP+4 are never scored; they appear in Compare.

**Why the score cannot create a duplicate.** NPI, house, state and ZIP are hard gates applied before scoring.
Without the house gate, `500 W Lancaster Ave` vs `600 W Lancaster Ave` scores 93%; with the gate, the pair is never
compared. Only Confirmed (exact canonical equality) can block. A 99% Probable cannot.

**Sort order (deterministic)**

1. Class (Confirmed, Probable, Other).
2. Displayed percentage, descending.
3. Reusable before not reusable.
4. In the selected group before other groups.
5. Status rank: Active, Pending, Denied (the Group POC's rank).
6. `PRM_EffectiveFrom__c` ascending, blanks last.
7. Id ascending.

Positions 5–7 are the Group POC's `RankedCandidate` tie-breakers.

### 11.7 Candidate retrieval (`PRM_LocationCandidateSelector`, built)

All queries use `Database.queryWithBinds(..., AccessLevel.USER_MODE)` with bind variables, as in
`PRM_DuplicateCandidateSelector`.

1. **NPI:** `HealthcareProviderNpi WHERE Npi = :npi` (index `Npi`). No row → `CLEAR` (no pool).
2. **Address-narrowed slice:** SOQL archive Query 6.
   - Filters: `PRM_NpiId__c = :npiId`, Practice Location record type, not error, active or inactive with no end date.
   - Then: (`PRM_MainAddress__r.PRM_Zip__c = :zip5 AND PRM_MainAddress__r.PRM_AddressLine1__c LIKE :housePrefix`)
     OR main address null OR main address inactive.
   - `ORDER BY Id LIMIT 1001`.
   - The plan leads with the `PRM_NpiId__c` index. `housePrefix` is `<house> %`; house tokens contain only digits,
     letters, `-` and `/`, so no LIKE escaping is needed.
3. **Fallback addresses:** for slice rows whose main address is not usable,
   `Address WHERE ParentId IN :locationIds AND PRM_Active__c = true AND PRM_IsErrorRecord__c = false`
   (index `ParentId`).
4. **Other count (View all):** the same NPI filter, plus NOT the slice predicate, with a trusted active main address,
   `LIMIT 2001` (Ids only). Gives `otherCount`, or "2,000+".
5. **Selected group check:** `Account WHERE Id = :selectedGroupId` in user mode. Missing or invisible → treated as no
   selected group.

**Eligibility** (all must hold) mirrors `PRM_ProviderSearchHelper.getPracticeLocation`, so the panel can hand back
only what the picker could list:

- `AccountId = selectedGroupId`
- facility NPI = `groupNpi`
- `PRM_IsDelegated__c = false`
- `PRM_PracticeClassification__c != 'Facility'`
- not denied
- a single current address
- not in `otherRowFacilityIds`

A parity unit test runs both filters on the same data.

**Already selected elsewhere:** a candidate whose Id is in `otherRowFacilityIds` gets "Already used in Group 1,
additional location 2", with no action, and does not block. (As built: the text is "Already used in another row",
without the row name; see CQ-27.)

**Deliberately missed by the slice:** 9 QA candidates whose main address is active but points to another Location
or has a non-Primary/Practice type. They are reached only through View all; the error direction is a missed block.

### 11.8 UI states and blocking table

| Row state | Panel shows | `checkValidity()` (blocks Next?) | Message |
| --- | --- | --- | --- |
| Existing location selected (picker, Use, or denied re-entry) | Nothing | true (no) | — |
| Incomplete inputs | Hint | true (**no**) | "Enter the NPI, street number and street, state and ZIP to check for existing locations." |
| PO Box / rural route | Note | true (no) | "PO Box addresses are not checked for duplicates." |
| Searching (≤ 8 s) | Spinner, `aria-live` | **false (yes, bounded)** | "Checking for existing locations…" |
| Clear | "No existing locations match" + View all if `otherCount > 0` | true (no) | — |
| Probable only | Probable cards | true (no) | — |
| Confirmed, at least one reusable | Confirmed cards with Use | **false (yes)** | "This location already exists for this NPI and group. Use the existing location or change the address." |
| Confirmed, none reusable | Confirmed cards with reasons | true (no) | "A matching location exists but can't be used for this group. Review it before continuing." |
| Same new address in another row (BR-14) | Notice | true (no) | "The same location is also entered in Group g, additional location m." |
| Error or timeout | Error with Retry | true (no) | "We couldn't check for existing locations. You can continue, but a duplicate may still be created." |

Do not reuse the Group panel's error text ("…will be checked again at submit"): it is not true for this POC.

### 11.9 Hand-off ("Use this location")

**As built (2026-11-10).** `buildLocationSelection` re-reads the facility and its Location addresses, resolves the
current address (§11.5), and re-checks **eligibility** (§11.7) against the row context. It rejects the request with
"This location can no longer be used…" when the facility is gone, not reusable, or has no current address. It does
not require the candidate to be Confirmed, which is what lets the typeahead (§11.14) use the same method for any
selectable location.

It then builds the row values and a `FacilityDetails` map **itself**, with the same keys as
`PRM_PARProviderSearch.transformAddresses` (`FacilityId`, `LocationId`, `Name`, `AccountName`,
`PracticeNameFormula`, `AddLine1`, `AddLine2`, `City`, `State`, `StateCounty`, `County`, `Zip`, `Zip4`, `Phone`,
`PhoneExt`, `Fax`, `PrimaryPractice`, `PLNumber`, `FullAddress`, `IsDenied` = false,
`ExistingAddAddressSelected` = true). The first draft proposed calling `transformAddresses` directly; the built
service does not. As a result `UpdatedAddressType`, `AddressType` and `PNC` are not produced, and `FullAddress` is the
service's own join of the address parts. **Gate 4 must diff these keys against a real picker selection**; if any
differ, either align the map or call `transformAddresses` as first proposed.

**Additional row: values written to `AdditionalAddress|m`**

The mapping follows `PRMDRTransformDataForAddressScreen` and `groupSelectionUtil.additionalGrpNodeNames`.

| Row key | From `FacilityDetails` |
| --- | --- |
| `FacilityId` | `FacilityId` |
| `IsAdditionalAddressSelected` | `ExistingAddAddressSelected` (true) |
| `IsDeniedAdditionalLocation` | `IsDenied` (false) |
| `AdditionalAddressLine1` / `…Line2` | `AddLine1` / `AddLine2` |
| `AdditionalAddressCity` | `City` |
| `AdditionalAddressState` / `AdditionalAddressStateCode` | `StateCounty` / `State` |
| `AdditionalAddressCounty` | `County` |
| `AdditionalAddressZip` / `…ZipPlusFour` | `Zip` / `Zip4` |
| `AdditionalAddressPhone` / `…PhoneExtension` / `…Fax` | `Phone` / `PhoneExt` / `Fax` |
| `AdditionalAddressNPI` | the row NPI (unchanged) |
| `AdditionalGroup` | `AccountName` |
| `AdditionalAddressPracticeName`, `AdditionalAddrPracticeNameReadOnly` | `PracticeNameFormula` (read-only true) |
| `AccountId` | the facility's `AccountId` |

**Primary row: values written to `GroupAddressBlock|g`**

| Key | From `FacilityDetails` |
| --- | --- |
| `PrimaryOfficeAddressBlock:FacilityId` | `FacilityId` |
| `PrimaryOfficeAddressBlock:PrimaryOfficeAddressLine1` / `…Line2` | `AddLine1` / `AddLine2` |
| `PrimaryOfficeAddressBlock:PrimaryOfficeAddressCity` | `City` |
| `PrimaryOfficeAddressBlock:PrimaryOfficeAddressState` / `…Country` | `StateCounty` / `County` (the form's county Select on the primary row is named `PrimaryOfficeAddressCountry`; the first build wrote `PrimaryOfficeAddressCounty`, a key no element reads; **fixed 2026-11-10** in deploy `[sf-id]` to write `PrimaryOfficeAddressCountry`, matching the Group-step picker's `groupSelectionUtil.js`. Re-run Gate 4; CQ-26) |
| `PrimaryOfficeAddressBlock:PrimaryOfficeZip` / `…ZipFour` | `Zip` / `Zip4` |
| `PrimaryOfficeAddressBlock:PrimaryOfficePhone` / `PrimaryPhoneExtension` / `PrimaryOfficeFax` | `Phone` / `PhoneExt` / `Fax` |
| `PrimaryOfficeAddressBlock:PrimaryPracticeName`, `…ReadOnly`, `DoingBusinessAsName` | `PracticeNameFormula` |
| `PrimaryOfficeAddressBlock:newPracticeLocationForExistingGroup` | false |
| `ExistingGroupSelected` / `IsDeniedPrimaryLocation` | true / false (built: returned in `groupBlockValues`) |

The primary row also mirrors into `PractionerGroup:GroupInformation|g` what the picker's `handleSave` writes:

- `ExistingGroupSelected = true`
- `newPracLoc = false`
- `IsPrimaryPracticeSelected = PrimaryPractice`
- `PrimaryFacilityDetails = [FacilityDetails]`
- `IsDeniedPrimaryLocation = false`

Without this mirror, Previous/Next would rebuild an editable primary row that holds a `FacilityId`.

**Not produced by `FacilityDetails`; captured in Gate 4 before they are populated**

- Capabilities: `SelectedCapabilities`, `SelectedCapabilitiesAPI`, `CapabilitiesAtLocationAPI`, `OldCapabilities`
- Taxonomies: `SelectedTaxonomiesForAddressScreen`, plus the capitation data
- `ShowInDirectory`, `AddAddressAssitiveAid` / `PrimaryAddressAssitiveAid`
- `MailingAddressForGroup` / `BillingAddress`

Gate 4 captures a manual picker selection of the same location and lists, field by field, which of these the
established path fills. If any of them come from a server call the panel cannot reproduce, primary-row Use falls back
to guidance (Gate 4 fallback). The design does not invent values for them.

**What prevents record creation.** Two things:

- The row is marked as an existing selection (`FacilityId` plus `IsAdditionalAddressSelected = true`, or
  `ExistingGroupSelected = true` for the primary row). This is the same signal the old check
  (`SVNewAddress` filter) and the submit IPs use to treat a row as existing.
- In the POC, the host `PractitionerParticipationFormPOC` v2 has no record-writing actions, so nothing is submitted.
  (Its v1 still has them; never run the location POC from v1.)

The HCPF association that a future submit would create for the existing location is **intent only**. No HCPF is
created in the POC.

### 11.10 Row resolution and JSON writes

- **Row identity:** parse `jsonDef.JSONPath` with `/GroupAddressBlock\|(\d+)/` and `/AdditionalAddress\|(\d+)/`
  (multi-digit safe, 1-based).
  - Do **not** copy `prmTextElementOverrideForGroupSelection`'s `charAt(lastIndexOf(':') - 1)` (single digit only),
    or the Group panel's last-`|` parser.
  - Real indexes cannot exceed 4 (groups) or 9 (additional rows), so multi-digit indexes are proven in Jest.
- **Reading:** from `jsonData.PractitionerAddress.GroupAddressBlock`, normalized to an array, then the same for
  `AdditionalAddressesBlock.AdditionalAddress`.
- **No status in JSON:** the primary approach writes **no** panel state to the data JSON. Status lives in the
  component; `checkValidity()` reads it. This avoids the H5 whole-subtree render on every keystroke-driven state
  change, and nothing stale survives Save for Later (BR-15).
- **Use this location:** this is the only write.
  1. Read the latest `jsonData` at click time.
  2. Deep-copy `GroupAddressBlock`, change only the target row's keys, and call
     `omniApplyCallResp({ PractitionerAddress: { GroupAddressBlock: copy } })`. OmniScript replaces arrays
     wholesale, so the full array is sent, with every sibling row copied unchanged.
  3. For a primary row, do the same for `PractionerGroup.GroupInformation`.
  4. `locationsToUpsert` (top level, written by `prmAddressComparisonParForm` on a later step) is never touched.
- **Concurrent writers:** other Text Block overrides on the same step (`ClearNestedNodes`, `CheckClosedNetworkLogic`,
  `prmPrimaryPracticeLogic`, taxonomy and assistive-aid overrides) also write. Reading at click time keeps the
  overwrite window to one synchronous call. Gate 1 checks that siblings are unchanged.

### 11.11 Performance and governor targets

| Measure | Target |
| --- | --- |
| Debounce | 400 ms (Group default) after the last relevant change, plus fingerprint dedupe |
| Timeout releasing a Searching block | 8 s (Group default) |
| Typical response (pool ≤ 25) | < 800 ms server time |
| Largest organic pool (`[npi]`, 2,136) | < 2 s; all candidates classified |
| Largest synthetic pool (`[npi]`, 47,890 at one house + ZIP) | Completes; slice capped at 1,001 rows → `poolTruncated = true`; "Search limited to the first 1,000 locations at this address" |
| SOQL per `findSimilarLocations` | ≤ 5 |
| Query rows | ≤ 1,001 slice + ≤ 2,001 Ids + fallback addresses; < 3,500 worst case, < 50 typical |
| CPU | < 1,500 ms worst case (measured with `Limits.getCpuTime()` in the R19 replay) |
| Heap | < 2 MB |
| DML | **0** in every method (asserted in tests with `Limits.getDmlStatements()`) |
| View all page | 25 (max 50); ≤ 4 SOQL; ≤ 1,100 rows; < 1 s |

**Truncation.** It can never create a false Confirmed: every row that is returned is fully classified. It can only
miss one. A Confirmed match found inside a truncated slice still blocks.

**View-all paging.** A score cannot be a SOQL keyset, so paging uses two tiers:

- **Tier 1:** the scored address slice, re-queried and sorted in memory on each page, as the Group POC does.
- **Tier 2:** every other same-NPI location, keyset on `Id > :lastId`.
- The cursor is opaque (tier plus last Id), so "Load more" never repeats or skips.

### 11.12 Security

- `with sharing` on the service; `inherited sharing` on the selector; all SOQL in user mode (object, field and
  record access enforced).
- DTOs carry only display fields. There are no External IDs, no Tax IDs, and no record bodies.
- **Invisible candidates.** A location the specialist cannot see is not returned and **cannot block them**. That is
  acceptable for a screen guard, and stated as a limitation.
- **Apex access.** The service is granted on `PRM_CredentialingUser` (deployed to QA 2026-11-10), the same grant as `PRM_PARProviderSearch` and
  `PRM_DuplicateMatchService` (it reaches `PRM_BusinessAdminPSG` users through that group).
- **Logging.** `PRM_ExceptionLogger.logException('PRM_LocationDuplicateMatchService', …)` with the exception
  message, line and request fingerprint only. Never the OmniScript payload, the address or the NPI.

### 11.13 Error handling and observability

| Case | Behavior |
| --- | --- |
| Invalid input (NPI ≠ 10 digits etc.) | No server call; `IDLE_INCOMPLETE` |
| NPI not found | `CLEAR`, View all hidden |
| Stale response | Dropped by `clientSequence` and request fingerprint |
| Timeout (8 s) | `ERROR`, fail-open, Retry |
| Apex exception | Caught; logged; `ERROR` response; fail-open |
| View-all failure | Error inside the window with Retry; the main panel state is unchanged |
| Hand-off failure (candidate no longer reusable, or Apex error) | Message "This location can no longer be used. The results were refreshed."; re-run the check; no JSON write |
| Observability | The request and result fingerprints are shown in a collapsed "Details" line for testers in the POC |

**System-level truth.** The block is advisory: fail-open errors, other channels, Preview edits and the unchanged
submit path all bypass it.

### 11.14 Address Line 1 typeahead (added 2026-11-10; being built)

Implements BR-18 to BR-26 (option B of §9.2). Zero DML, read-only, no Integration Procedure, Data Mapper or production
OmniScript change. Names are fixed; where a detail below is marked "to be confirmed", the POC build decides and this
section is updated.

**Components**

| Component | Role |
| --- | --- |
| `prmLocationAddressTypeahead` (LWC) | Replaces the Line 1 input on the row (§11.2). Resolves the row from `JSONPath` with the same per-level regexes as the panel (§11.10). Renders the combobox, calls the service, writes the row on selection, keeps the "Clear selection" snapshot |
| `PRM_LocationDuplicateMatchService.searchGroupLocations` | New `@AuraEnabled` method. Validates the context, loads the pool, resolves current addresses, applies eligibility, scores and sorts, returns `GroupLocationSearchResponse` |
| `PRM_LocationCandidateSelector.selectGroupLocations` | New selector method: the pool query below, user mode, bind variables, `LIMIT 2001` |
| `PRM_LocationDuplicateMatchService.buildLocationSelection` | Existing, unchanged: the hand-off on selection (§11.9) |
| `PRM_AddressMatchNormalizer` | Existing: normalization of both the typed text and each location's current address |

**When the typeahead is active (BR-18)**

- The row resolves to a group with `ExistingGroupId` (via `PractionerGroup:GroupInformation|g`, as in §8.4) and the
  row is open for entry (§8.3 editability rules). Otherwise the component renders a plain input with the element's
  label, `maxLength` and `required` setting.
- NPI = the row NPI (`PrimaryOfficeAddressNPI` / `AdditionalAddressNPI`) when it has 10 digits, else the group's
  `GroupNPI`.
- A service response with an empty pool also leaves a plain input.

**Pool query (validated in QA)**

```sql
SELECT Id, Name, AccountId, PRM_PracticeName__c, PRM_Active__c, PRM_Pending__c,
       PRM_EffectiveTo__c, PRM_Primary__c, PRM_IsDelegated__c, PRM_PracticeClassification__c,
       LocationId, PRM_NpiId__r.Npi, PRM_IdentifierHealthcareFacility__r.Name,
       PRM_MainAddress__c, PRM_MainAddress__r.ParentId,
       PRM_MainAddress__r.PRM_AddressLine1__c, PRM_MainAddress__r.PRM_AddressLine2__c,
       PRM_MainAddress__r.PRM_City__c, PRM_MainAddress__r.PRM_State__c,
       PRM_MainAddress__r.PRM_Zip__c, PRM_MainAddress__r.PRM_Active__c
FROM HealthcareFacility
WHERE AccountId = :selectedGroupId
  AND PRM_NpiId__r.Npi = :npi
  AND RecordType.DeveloperName = 'PRM_PracticeLocation'
  AND PRM_IsErrorRecord__c = false
  AND (PRM_Active__c = true OR PRM_EffectiveTo__c = null)
ORDER BY Id
LIMIT 2001
```

Run on 2026-11-10 for Meridian Surgical Associates (`[sf-id]`, NPI `[npi]`): **4 rows**
(`…E2ZYAU` 1944 Corlies Ave Ste 203; `…E2aYAE` 1945 Corlies Ave Ste 453; `…E2bYAE` 1945 Corlies Ave, Primary;
`…E2cYAE` 2101 State Route 34). Largest per-group pools found: AVR LAB SERVICES 5,641 (over the cap), LVPG EXPRESS
CARE LEHIGH - HAZELTON 1,133, AtlantiCare 293. SOQL archive `2026-11-10_PracticeLocationAddressTypeahead.md`,
Queries 1 and 2. The production selector may select by `PRM_NpiId__c` (after resolving the NPI Id, as §11.7 does)
instead of the relationship filter; both use the indexed `AccountId` and `PRM_NpiId__c` paths.

Current addresses are then resolved exactly as §11.5 (main address, else the single valid active Primary/Practice
child via `Address WHERE ParentId IN :locationIds`). Truncation: 2,001 rows returned → keep 2,000 and set
`poolTruncated = true` (BR-19 note).

**Status and selectability**

| Location state | Status shown | Selectable? | Reason (built panel text, 2026-11-10) |
| --- | --- | --- | --- |
| Active, one current address, eligible | Active | Yes | — |
| Inactive and pending, eligible | Pending | Yes (picker parity, CQ-10) | — |
| Inactive, not pending, no end date | Denied | No | "Denied location — reapply from the Group step" |
| Facility Id already in another row (`otherRows`) | as above | No | Typeahead: "Already on this request" (BR-23). Built panel: "Already used in another row" (CQ-27) |
| More than one distinct current address | as above | No | "More than one current address on record — select it from the Group step" |
| Current address could not be determined / no current address | as above | No | "Current address could not be determined" / "No current address" |
| Delegated | as above | No | "Delegated location — not available for this request" |
| `Facility` classification | as above | No | "Facility classification — select it from the Group step" |
| Row NPI differs from the group NPI | as above | No | "Facility NPI does not match the group NPI" |

"Belongs to another group" cannot occur in the typeahead, because the pool is filtered to the chosen group.

Eligibility is the same function the panel uses (§11.7), so the typeahead can never offer a location the panel or the
picker would refuse. `buildLocationSelection` checks it again on selection.

**Score (BR-22)**

- Normalize the typed text with `PRM_AddressMatchNormalizer` (`clean`, `parseHouse`, `parseUnit`, `normalizeStreet`)
  and each location's current address the same way.
- `streetScore` = `PRM_DuplicateMatchNormalizer.calculateSimilarity(typedStreetCompact, locationStreetCompact)`
  (floored Sørensen-Dice, as in §11.6).
- `prefixScore` = ⌊100 × typed words that are the start of at least one location word ÷ typed words⌋. Location
  words are the normalized house, street, unit and city words (to be confirmed by the build).
- `score` = max(`streetScore`, `prefixScore`). If the typed text has a house number and it differs from the
  location's house number (or the location has none), `score` = min(`score`, 50).
- Fewer than 2 typed characters → no score; browse order.

| Setting | Value |
| --- | --- |
| Minimum characters before scoring | 2 |
| Minimum score kept | 40 |
| Options shown while typing | 20 ("Showing 20 of N — keep typing") |
| Options shown before typing | 50, ordered Active → Pending → Denied, Primary first, then location number |
| Sort while typing | score descending, then Active, Primary, location number, Id |
| Pool cap | 2,000 (query `LIMIT 2001`) |
| Debounce | 300 ms; replies carry `clientSequence` and stale ones are dropped |
| Timeout | 8 s → plain input with the BR-26 note (fail-open) |

Not-selectable locations are scored and sorted like any other, so the specialist can see why the location they
expected cannot be chosen.

**DTO sketch (to be confirmed by the build)**

```text
Request: LocationMatchRequest (reused)
  selectedGroupId, npi, groupNpi, line1 = typed text, otherRows, clientSequence, rowType, groupIndex, additionalIndex

GroupLocationSearchResponse
  status            OK | NO_GROUP | EMPTY | ERROR
  options           List<GroupLocationOption>   at most 20 (typing) or 50 (browse)
  totalCount        Integer   locations in the pool (≤ 2,000)
  matchingCount     Integer   locations at or above the minimum score (the "N" in "Showing 20 of N")
  poolTruncated     Boolean
  message           String
  clientSequence    Integer

GroupLocationOption
  facilityId, practiceName, line1, line2, city, state, zip, locationNumber,
  status (Active | Pending | Denied), isPrimary, matchPercent (null before typing),
  selectable, notSelectableReason
```

**Selection and "Clear selection" (BR-25)**

1. The component calls `buildLocationSelection` with the row context and `facilityId`. An error → BR-25 message,
   reload the list, no JSON write.
2. Before writing, it snapshots the row's current values (and, for a primary row, the group block and
   `GroupInformation|g` values that §11.9 changes).
3. It writes the row exactly as §11.10 describes: latest `jsonData`, deep copy, change only the target row, full
   arrays sent through `omniApplyCallResp`, primary mirror into `GroupInformation|g`.
4. "Clear selection" writes the snapshot back the same way. The snapshot lives only in the component, so it does not
   survive leaving the step, Save for Later or a page reload (POC limitation).

After step 3 the row carries `FacilityId` with `IsAdditionalAddressSelected = true` (or `ExistingGroupSelected = true`
for the primary row), so the existing read-only rules lock the fields and the duplicate panel goes idle (BR-12).

**Accessibility (BR-26).** WAI-ARIA combobox pattern: input `role="combobox"` with `aria-expanded`,
`aria-controls` and `aria-activedescendant`; a `role="listbox"` of `role="option"` items; not-selectable options
carry `aria-disabled="true"` and their reason in text; an `aria-live="polite"` region announces "N locations found".
Arrow keys move, Enter selects, Escape closes and keeps the text, Tab leaves the field with the typed text.

**Limits and targets**

| Measure | Target |
| --- | --- |
| SOQL per `searchGroupLocations` | ≤ 3 (NPI Id if used, pool, fallback addresses) |
| Query rows | ≤ 2,001 facilities + their fallback addresses |
| CPU (2,000-row pool, AVR LAB SERVICES) | < 1,000 ms per call |
| Response time | < 1 s typical; < 2 s for a 2,000-row pool |
| DML | **0** (asserted in tests) |

**Security.** Same as §11.12: `with sharing`, user mode, display fields only, no NPI or address text in logs. A
location the specialist cannot see is not listed.

### 11.15 Lessons learned / gotchas (from the 2026-11-10 QA build)

1. **Type the Address SObject as `Schema.Address` in Apex.** A bare `Address` resolves to the Apex compound
   `System.Address` type, so declarations such as `List<Address>` or `Map<Id, List<Address>>` do not compile or do
   not hold `Address` records. The built service and selector use `Schema.Address` throughout.
2. **OmniScripts created by API cloning have no compiled definition.** Copying `OmniProcess` and
   `OmniProcessElement` rows by API does not create the `OmniProcessCompilation` rows. The designer then fails to open
   the copy with "Cannot invoke java.util.Map.keySet() because labelMap is null", and the runtime has nothing to run.
   The compiled definition must be regenerated after every API change (SOQL archive 2026-11-10 Query 4 checks that it
   exists).
3. **The host's compiled definition inlines the embedded OmniScript.** The compiled host contains the embedded
   address form's elements. Editing `…AddressFormLocPOC` therefore requires regenerating the compilation of
   `PractitionerParticipationFormPOC` v2 as well; otherwise Preview of v2 still shows the old address form.
4. **`OmniProcessCompilation` is documented by Salesforce as internal-only.** Writing it directly was acceptable for a
   throwaway POC SubType. It is **not** acceptable for production: production changes must go through the OmniStudio
   designer (Create Version, then Activate) or a DataPack deployment.
5. **`Address.PRM_AddressType__c` is a multi-select picklist.** QA stores values such as `Primary;Mailing`. The first
   build compared it with `=`, so those addresses were never treated as current and replay R1 (`1945 Corlies Ave`,
   location [vendor/location-no]) returned Clear instead of Confirmed. The service now splits the value on `;` and accepts
   the address if any value is `Primary` or `Practice` (deploy `[sf-id]`, 2026-11-10; the test fixture
   uses `Primary;Mailing`). In SOQL use `INCLUDES`, not `=` or `IN`.

---

## 12. Matching Decision Tables and Worked Examples

All examples use the same NPI. Scores are floored Dice on the compact normalized street.

| # | Entered | Existing current address | Canonical result | Class | Block? |
| --- | --- | --- | --- | --- | --- |
| E1 | `1945 Corlies Ave` | `1945 Corlies Ave` | equal | Confirmed 100 | Yes if reusable |
| E2 | `1945  corlies ave.,` | `1945 Corlies Ave` | punctuation/case/space removed → equal | Confirmed 100 | Yes |
| E3 | `1945 Corlies Avenue` | `1945 Corlies Ave` | `AVENUE→AVE` → equal (raw text scores 85) | Confirmed 100 | Yes |
| E4 | `102 James Street`, Line 2 `Suite 102` | `102 James St Ste 102` | street equal, unit `UNIT:102` both | Confirmed 100 | Yes |
| E5 | `1944 Corlies Ave` | `1944 Corlies Ave Ste 203` | unit missing on the entered address | Probable 99 | No |
| E6 | `102 James St Ste 404` | `102 James St Ste 303` | units differ | Probable 99 | No |
| E7 | `1000 Marten Luther King Jr Dr` | `1000 Rev Dr Martin Luther King Jr Dr` | street 79 | Other (View all, 79%) | No |
| E8 | `1000 Rev Doctor Martin Luther King Dr` | same | street 80 | Probable 80 | No |
| E9 | `1000 Rev Martin Luther King Dr` | same | street 81 | Probable 81 | No |
| E10 | `12000 Bustleton Ave` | `10000 Bustleton Ave` | house gate fails | Other ("Different address") | No |
| E11 | `500 W Lancaster Ave` | `600 W Lancaster Ave` | house gate fails (would score 93 without it) | Other | No |
| E12 | `4923 Ogletown-Stanton Road Suite 100` | `4923 Ogletown Stanton Rd Ste 100` | hyphen → space, `ROAD→RD` → equal | Confirmed 100 | Yes |
| E13 | `19 Davis Ave 4th Fl` | `19 Davis Ave Fl 2` | ordinal floor parsed, `FL:4` vs `FL:2` (raw street would score 82) | Probable 99 | No |
| E14 | `106 Court House South Dennis Rd Ste 200` | `106 Court House S Dennis Rd Ste 200` | `SOUTH→S` → equal | Confirmed 100 | Yes |
| E15 | `1000 Rev Dr Martin Luther King Jr Blvd` | `… Jr Dr` | street 88 (a different suffix is a different street, but advisory only) | Probable 88 | No |
| E16 | `1945 Corlies Ave`, city `Neptune City` | `…`, city `Neptune`, same ZIP | city differs | Probable 99 | No |
| E17 | `PO Box 862851` | — | PO Box | Idle | No |
| E18 | `One Medical Center Blvd` | `One Medical Center Blvd` | no house number | Other | No (CQ-8) |

**Boundary note.** Because the score is floored, 79 cannot be produced at all for short streets. For
`BUSTLETON AVE` (12 compact characters), the reachable scores near the threshold jump from 76 to 80 or 81. The R7
replay therefore uses a long real street (E7). Apex tests prove 79/80/81 on synthetic pairs.

---

## 13. OmniScript JSON Contract

Paths are shown for group 2, additional row 3. Values are illustrative; keys are as verified.

**Before a match (new additional row)**

```json
{ "PractitionerAddress": { "GroupAddressBlock": [ { "…": "group 1 unchanged" }, {
  "ExistingGroupSelected": false,
  "AdditionalAddressesBlock": { "AddButton": "Add", "AdditionalAddress": [ {}, {}, {
    "AdditionalAddressNPI": "[npi]",
    "AdditionalAddressLine1": "27 S Cooks Bridge Rd", "AdditionalAddressLine2": "Ste 2",
    "AdditionalAddressCity": "Jackson", "AdditionalAddressState": "New Jersey",
    "AdditionalAddressZip": "08527", "IsAdditionalAddressSelected": false
  } ] } } ] } }
```

**After Confirmed (blocked).** There is **no JSON change** in the primary approach; the block is held by the panel's
`checkValidity()`. In the Gate 2 fallback only, the panel also writes the row key below, on block/release
transitions only:

```json
{ "DuplicateLocationCheck": { "blocksNext": true, "requestFingerprint": "9f2c…" } }
```

**After Probable, or after opening View all.** No JSON change.

**After Use this location (additional row)**

Row 3 now carries the existing location. Rows 1–2, group 1 and `locationsToUpsert` are unchanged.

```json
{ "FacilityId": "[sf-id]", "IsAdditionalAddressSelected": true, "IsDeniedAdditionalLocation": false,
  "AdditionalAddressLine1": "27 S Cooks Bridge Rd Ste 2", "AdditionalAddressLine2": null,
  "AdditionalAddressCity": "Jackson", "AdditionalAddressState": "New Jersey", "AdditionalAddressStateCode": "NJ",
  "AdditionalAddressZip": "08527", "AdditionalAddressZipPlusFour": "…", "AdditionalAddressPhone": "…",
  "AdditionalAddressNPI": "[npi]", "AdditionalGroup": "HMHMG Complex Care PC",
  "AdditionalAddressPracticeName": "HMHMG Complex Care", "AdditionalAddrPracticeNameReadOnly": true,
  "AccountId": "[sf-id]" }
```

**After Use this location (primary row)**

`GroupAddressBlock|g` gets `ExistingGroupSelected: true`, `IsDeniedPrimaryLocation: false`, and a
`PrimaryOfficeAddressBlock` holding `FacilityId` plus the address and practice-name keys of §11.9.
`PractionerGroup.GroupInformation|g` gets `ExistingGroupSelected: true`, `newPracLoc: false`,
`IsPrimaryPracticeSelected` and `PrimaryFacilityDetails: [ { …FacilityDetails… } ]`.

**After a typeahead selection.** Identical to "After Use this location" for the same row and location: the typeahead
reuses `buildLocationSelection` and the same row-only write. Typing in the typeahead writes only the Line 1 value, as
the plain Text element does today. "Clear selection" writes back the row values held before the selection.

---

## 14. Test Strategy

| Layer | What | Key cases |
| --- | --- | --- |
| Apex, normalizer | Table-driven `PRM_AddressMatchNormalizerTest` | Every row of §11.4 and §12. House forms `12A`, `100-102`, `12 1/2`, leading zeros. Unit in Line 1 vs Line 2, `#`, `4TH FL`, `OTHER`. PO Box and RR. Non-ASCII. 79/80/81 boundary pairs. 500 vs 600 W Lancaster. |
| Apex, selector | `PRM_LocationCandidateSelectorTest` (**not built**; selector covered through the service test as of 2026-11-10) | Filter parity with `PRM_ProviderSearchHelper.getPracticeLocation` (same fixture). User mode: a `System.runAs` user without access sees no rows. Slice predicate including the main-null/inactive OR branch. `LIMIT` behavior at 1,001. |
| Apex, service | `PRM_LocationDuplicateMatchServiceTest` | Every state in §11.8. `blocksNext` only for eligible Confirmed. Ineligible reasons (other group, delegated, Facility, denied, multi-address, NPI ≠ group NPI, used elsewhere). Current-address table §11.5. Truncation. Paging never repeats or skips (3 pages over 60 rows). Hand-off rejects a non-reusable candidate, and its payload equals `transformAddresses` output. **0 DML.** SOQL ≤ 5. Bulk fixture of 200+ facilities under one NPI. |
| Jest | `prmSimilarLocationsPanel` | Path parsing (`|1`, `|9`, `|12`; object vs array at both levels). Idle on existing selection. Debounce and fingerprint dedupe. Stale-response drop. `checkValidity` per state. 8 s timeout. Use writes only the target row and preserves siblings, other groups and `locationsToUpsert`. Primary mirror. Modal focus trap and restore. `aria-live` announcements. |
| Apex, typeahead | `searchGroupLocations` cases in `PRM_LocationDuplicateMatchServiceTest` | No group → `NO_GROUP`; empty pool → `EMPTY`; browse order (Active, Primary, location number) and the 50 limit; scoring with `Avenue`/`Ave`, punctuation and suite markers; house cap at 50; minimum 40; 20 limit with `matchingCount`; 2,001-row pool → `poolTruncated`; every not-selectable reason; eligibility equals the panel's; **0 DML**; SOQL ≤ 3 |
| Jest, typeahead | `prmLocationAddressTypeahead/__tests__` | Plain input when no group or existing selection; path parsing as the panel; 300 ms debounce; stale reply dropped; pinned "add new" option always last; keyboard (arrows, Enter, Escape, Tab); `aria-disabled` options not selectable; selection writes only the target row and keeps siblings; "Clear selection" restores the snapshot; 8 s timeout → plain input with note |
| QA replay | R1–R38 (below) in Preview of `PRM/PractitionerParticipationFormPOC/English` v2 | Expected results recorded with screenshots and response fingerprints |
| Accessibility | Keyboard-only and screen-reader pass | BR-17; class stated in text; contrast |
| Security | Restricted-user run | No invisible candidate shown or blocking; no payload in `PRM_ExceptionLog__c` |
| Governor | Anonymous Apex calling the service for R19 with `Limits` output | §11.11 targets |
| Regression | In the POC copy | Precisely comparison, `locationsToUpsert`, primary-location validations, old Boolean warning (Gate 7), existing-location selection, new entry with no match, multiple groups and rows, Save for Later, submit path unchanged in production PAR (not exercised) |

### 14.1 Replay matrix (real QA records, 2026-11-09)

Re-check every record with SOQL archive Query 9 before running. "Group" means the existing group selected in the
Group step (Tax ID taken from that Account); for new-location rows, close the location picker without selecting.

| Case | Setup | Record(s) | Expected |
| --- | --- | --- | --- |
| R1 | Group Meridian Surgical Associates (`[sf-id]`), NPI `[npi]`; new additional row `1945 Corlies Ave, Neptune, NJ 07753` | `[sf-id]` (PL [vendor/location-no]) | Confirmed 100%, Next blocked. `[sf-id]` (Ste 453) appears as Probable (suite missing). |
| R2 | As R1, entered `1945  corlies ave.,` | same | Confirmed 100%, blocked |
| R3 | As R1, entered `1945 Corlies Avenue` | same | Confirmed 100% (supported suffix), blocked |
| R4 | Meridian; `1944 Corlies Ave`, Line 2 `Suite 203` (then `#203`) | `[sf-id]` | Confirmed 100%, blocked |
| R5 | Meridian; `1944 Corlies Ave` with no suite | `[sf-id]` | Probable 99%, "Suite missing on the entered address", not blocked |
| R6 | Group HMHMG Complex Care PC (`[sf-id]`), NPI `[npi]`; `102 James St Ste 404, Edison, NJ 08820` | `[sf-id]` (Ste 303), `[sf-id]` (Ste 102), `[sf-id]` (`102 James Street` / `Suite 102`) | All Probable 99%, "Different suite", not blocked. (`…KCb` and `…pzZ` normalize to the same address: an existing in-group duplicate.) |
| R7 | Group ASHLEY HAMMER (`[sf-id]`), NPI `[npi]`; `1000 Marten Luther King Jr Dr, Willingboro, NJ 08046` | `[sf-id]` | 79%: not Probable; listed in View all with 79% |
| R8 | As R7, `1000 Rev Doctor Martin Luther King Dr` | same | Probable 80%, not blocked |
| R9 | As R7, `1000 Rev Martin Luther King Dr` | same | Probable 81%, not blocked |
| R10 | Group LabCorp (`[sf-id]`), NPI `[npi]`; `12000 Bustleton Ave, Philadelphia, PA 19116` | `[sf-id]` (10000), `[sf-id]` (15200 Unit C) | Neither Confirmed nor Probable; both in View all ("Different address") |
| R11 | Group Jervis Erik MD (`[sf-id]`), NPI `[npi]`; `215 Highland Ave, Haddon Township, NJ 08108` | `[sf-id]`; other NPI `[npi]` at the same address: `[sf-id]` | Confirmed = Jervis only. GENUINE ME LLC is not shown (different NPI; no cross-NPI search) |
| R12 | Group Amy L Spector Crane (`[sf-id]`), NPI `[npi]`; `4 Terry Dr Ste 17J, Newtown, PA 18940` (the External ID text) | `[sf-id]` (current `54 Friends Ln Ste 114`) | Not Confirmed; View all only. Then entering `54 Friends Ln Ste 114` → Confirmed |
| R13 | Group Shanaya Nicole Dantzler (`[sf-id]`), NPI `[npi]`; enter the old active `2449 Golf Rd, 19131` | `[sf-id]` (main `2929 Arch St Ste 1729`) | Not Confirmed (old row ignored). Entering `2929 Arch St Ste 1729` → Confirmed, **not reusable** ("More than one current address on record"), not blocked |
| R14 | Group HMHMG (`[sf-id]`), NPI `[npi]`; `27 S Cooks Bridge Rd Ste 2, Jackson, NJ 08527` | terminated `[sf-id]` (ended 2026-10-10) + active `[sf-id]` | Confirmed = active `…E30` only; terminated not shown. Variant: NPI `[npi]`, `475 Prospect Ave, West Orange, NJ 07052` (terminated-only `[sf-id]`) → Clear |
| R15 | (a) Group MAA MEDICAL ASSOCIATES LLC (`[sf-id]`), NPI `[npi]`, `459 Oregon St, Paramus, NJ 07652`. (b) Group VISWANATH RAMASWAMY `[sf-id]`, NPI `[npi]`, `308 Willow Ave, Hoboken, NJ 07030` | (a) denied `[sf-id]`; (b) `[sf-id]` under the other account `[sf-id]` | Confirmed, not reusable ("Denied…" / "Belongs to another group…"), **not blocked** |
| R16 | R1, then Use this location | `[sf-id]` | Block released; row read-only with the existing payload; no record created |
| R17 | R1, then change to `1947 Corlies Ave` | — | Recheck → not Confirmed; block released |
| R18 | Group AtlantiCare Physician Group of Hospitals (`[sf-id]`), NPI `[npi]` (pool 355); `106 Court House South Dennis Rd Ste 200, Cape May Court House, NJ 08210` | 6 active: `[sf-id]`, `…G8zYAE`, `…G90YAE`, `…G92YAE`, `[sf-id]`, `[sf-id]` | All 6 Confirmed shown (not capped); View all count = the other 349 locations in the pool, minus any shown as Probable |
| R19 | NPI `[npi]` (synthetic, 47,890), `738 Pulaski Hwy …19701`; and NPI `[npi]` (2,136) with an address from its pool | — | Completes within §11.11; synthetic → `poolTruncated` note; organic → all classified; View all pages 1–3 stable |
| R20 | Meridian; new **primary** row `1945 Corlies Ave` (picker closed) → Use | `[sf-id]` (`PRM_Primary__c = true`) | Primary row becomes the existing location; `GroupInformation` mirror written; Previous → Next rebuilds the same row (Gate 4) |
| R21 | Meridian; additional rows 1–3; row 2 `2101 State Route 34, Wall Township, NJ 07719` → Use | `[sf-id]` | Only row 2 changes; rows 1 and 3, other groups and `locationsToUpsert` unchanged |
| R22 | Group 1 Meridian primary `50 Test Clear Ln, Neptune, NJ 07753` (no match); group 2 HMHMG, additional row 3 = R14 address | `[sf-id]` | Only group 2 row 3 blocks Next; group 1 is Clear |
| R23 | Jest only | — | `|12` and `|10` paths resolve. In the UI, indexes never exceed 4 (groups) or 9 (additional rows) |
| R24 | Meridian; additional rows 1 and 2 both `77 New Test Rd, Neptune, NJ 07753` | — | Row 2 shows the in-submission notice; not blocked |
| R25 | Group Mid-Atlantic Endoscopy Center (`[sf-id]`), NPI `[npi]`; `4923 Ogletown-Stanton Road`, Line 2 `Suite 100`, `Newark, DE 19713` | `[sf-id]` | Confirmed on the entered address (E12). Gate 3 records the Precisely output and confirms the same class |
| R26 | R1 with DevTools throttled to "Slow 3G"; press Next immediately | — | Next held with "Checking…"; result → blocked; with a forced > 8 s delay → error, fail-open |
| R27 | R1 with the service forced to throw (permission removed from the tester in a scratch user) | — | Values kept; Next allowed; error and Retry shown |
| R28 | R1 blocked → Save for Later → resume | — | Rechecked on resume; block re-established |

**Typeahead cases (added 2026-11-10).** Same set-up as R1 unless stated: group Meridian Surgical Associates
(`[sf-id]`), NPI `[npi]`, location picker closed, additional row added. The pool is 4 locations
(SOQL archive 2026-11-10 Query 1).

| Case | Setup | Record(s) | Expected |
| --- | --- | --- | --- |
| R29 | Focus additional row Address Line 1 without typing | all 4 | 4 options: `…E2bYAE` (Primary badge) first, then `…E2ZYAU`, `…E2aYAE`, `…E2cYAE` by location number; all Active; pinned "None of these — add a new location" last |
| R30 | Type `1945 Corl` | `…E2bYAE`, `…E2aYAE` | The two `1945 Corlies Ave` locations first (Primary `…E2bYAE` before `…E2aYAE` Ste 453); `1944 Corlies Ave Ste 203` at 50% or less; `2101 State Route 34` not shown |
| R31 | Type `1947 Corl` | — | Every Corlies location at 50% or less (house cap); no option presented as a strong match; "add new" still last |
| R32 | Type `1945 Corlies Avenue`, select `…E2bYAE` | `[sf-id]` | Row filled exactly as R16 (Use this location); fields read-only; duplicate panel idle; Gate 4 diff equals R16's; no record created. Then "Clear selection" → the typed text is back and the duplicate panel shows Confirmed again |
| R33 | Row 1 = `…E2cYAE` (selected via typeahead); in row 2 type `2101` | `[sf-id]` | `…E2cYAE` shown dimmed with "Already on this request"; not selectable |
| R34 | Type `77 New Test Rd`, choose "None of these — add a new location" | — | Text kept; row stays new; duplicate panel checks it and shows Clear |
| R35 | Brand-new group (no existing group chosen); and a group with no locations for the NPI | — | Address Line 1 is a plain text field in both cases; no list |
| R36 | R29 with the service forced to fail (Apex access removed from a scratch tester) or delayed beyond 8 s | — | Plain text field with the BR-26 note; typing works; Next not blocked by the finder; duplicate panel behaves per BR-16 |
| R37 | Group AVR LAB SERVICES (`[sf-id]`), NPI `[npi]` (5,641 locations); focus, then type `187A Old` | — | Browse shows 50 with the "more than 2,000 locations" note; typing returns ≤ 20 within the §11.14 targets; `poolTruncated = true` |
| R38 | Group MAA MEDICAL ASSOCIATES LLC (`[sf-id]`), NPI `[npi]`; type `459 Ore` | denied `[sf-id]` (`459 Oregon St`; inactive, not pending, no end date, re-checked 2026-11-10) | Listed with status Denied and "Denied location — reapply from the Group step"; not selectable |

---

## 15. POC Gates

Do not build visual polish before Gates 0–5 pass. Gate 8 covers the typeahead and can run once Gates 0–2 pass.

| Gate | Question | Required proof | Fallback |
| --- | --- | --- | --- |
| 0 | Can the POC run without activating the production address form? | `PRM/PractitionerParticipationFormPOC/English` **v2** (Preview; record-writing actions removed) embeds the address-form copy `…AddressFormLocPOC` (v1, **active**, a new SubType nobody else embeds). The embedded step shows the location panels, and the Group step still shows the group panel `SimilarGroups`, so one Preview exercises both checks. Both copies have a compiled definition (SOQL archive 2026-11-10 Query 4), and v2's compilation was regenerated after the last LocPOC edit (§11.15). **Set-up built 2026-11-10; Preview evidence still to be recorded.** | If Preview of v2 does not resolve the embedded copy, regenerate v2's compiled definition. Never fall back to v1: it still writes records |
| 1 | Does the component read live values and keep independent state at both repeat levels? | Group 1 primary, group 1 row 3 and group 2 row 3 each show their own result. A Use in one changes only that row. `locationsToUpsert` unchanged. Record whether address fields update the JSON on keystroke or on blur. | Pass row values via Text Block custom attributes using `%GroupAddressBlock|n:…%` merge fields; if nested `|n` fails, place the panel at group level and render one section per additional row |
| 2 | Does a Confirmed row block Next, and only that row? | Confirmed in group 2 row 3 alone blocks `PractitionerAddress` Next. Probable and Clear rows don't. Use releases. Searching blocks ≤ 8 s. | Hidden per-row Validation (`DuplicatePrimaryLocationBlock` / `DuplicateAdditionalLocationBlock`), type Requirement, failing when the row's `DuplicateLocationCheck:blocksNext = true`. The existing row validations use `AdditionalAddress:field` without the inner `|n`, so prove nested `|n` resolution in a Validation first |
| 3 | Which address stage is canonical? | For R1–R6 and R25, capture entered values, `StandardizedAddress` and `locationsToUpsert`. Run the service on each stage (Anonymous Apex; zero DML). Report any class change. | If Precisely changes the class in > 2 of the replay cases, add a second, read-only panel instance on `AddressValidation` that rechecks the accepted address (follow-on) |
| 4 | Does Use reproduce the established payload? | For R20 and R21, a manual picker selection of the same location vs Use: **field-by-field JSON diff** of `GroupAddressBlock|g`, the row, and `GroupInformation|g` is empty for every key the picker writes, including after Previous → Next | Additional row passes but primary fails → primary-row Use becomes guidance ("Go back to the Group step, select Change group, choose PL #…") and the block stays until the address changes or the location is selected there |
| 5 | Is the current address chosen without stale false positives? | R12 and R13 produce no false Confirmed; `[sf-id]` (two equal active children) is reusable | Restrict to `PRM_MainAddress__c` only (no child fallback) and mark the rest "Current address could not be determined" |
| 6 | Is matching complete and within limits? | R18 shows all 6 Confirmed; R19 meets §11.11; View all pages 1–3 stable | Lower the slice limit to 500 and show the truncated note; if CPU is still high, move tier-1 sorting to the page request only |
| 7 | Can the old Boolean warning coexist? | For R1, R16, R17 and R22, the old `Messaging1` either agrees or stays silent. No case where the panel says "continue" and the old message blocks, unless it is explained by row NPI ≠ group NPI or a phone difference | Disable `DuplicateAddressCheck` and `Messaging1` **in the POC copy only** and document the cases |
| 8 | Does the Address Line 1 typeahead find and hand over the right location without disturbing the row? | (a) The override renders on `PrimaryOfficeAddressLine1` and `AdditionalAddressLine1` in the LocPOC copy and keeps their label, length, required and read-only rules. (b) R29–R38 pass, including the house cap (R31), "Already on this request" (R33), plain field for no group / no locations (R35) and fail-open (R36). (c) A typeahead selection produces the same JSON as "Use this location" for the same location (diff against R16 and R20 is empty). (d) "Clear selection" restores the row. (e) Typing in Line 1 still updates the same JSON key, so Precisely, the old Boolean check and the comparison step see the value. | If a Text element cannot take the override, use the fallback Text Blocks `FindExistingPrimaryLocation` / `FindExistingAdditionalLocation` before Line 1 (§11.2). If the 2,000-location list is not usable for AVR LAB SERVICES (R37), consider option C (ZIP first) for large groups (§9.2) |

---

## 16. Deployment Plan

Deployment to QA was approved on 2026-11-10. Steps 1–5 are done for the duplicate panel; the typeahead follows the
same path (step 6).

1. **Done.** Re-ran the version checks: address form still v61 (edited 2026-11-10 10:16 UTC by Anil Kumar
   Thipireddy), host still v118.
2. **Done.** Deployed `PRM_AddressMatchNormalizer`, `PRM_LocationCandidateSelector`,
   `PRM_LocationDuplicateMatchService`, their tests and the `prmSimilarLocationsPanel` LWC to QA. 11 tests pass;
   service coverage is **83%**, below this design's 85% target (§24).
3. **Done.** Apex class access for `PRM_LocationDuplicateMatchService` added to `PRM_CredentialingUser` and deployed.
4. **Done.** Created `PRM/PractitionerParticipationAddressFormLocPOC/English` v1 from address form v61 with the two
   panels, and activated it.
5. **Done.** Created `PRM/PractitionerParticipationFormPOC/English` v2 from the Group POC v1, pointed its embedded
   `PractitionerParticipationAddressForm` element at the LocPOC SubType, and removed the three record-writing
   actions. The copies were made by API, so their compiled definitions had to be regenerated (§11.15).
6. **Next (typeahead).** Deploy `searchGroupLocations`, `selectGroupLocations` and `prmLocationAddressTypeahead` with
   tests; apply the Line 1 overrides (or the fallback Text Blocks) **in the LocPOC copy only**; regenerate the
   compiled definitions of the LocPOC copy **and** of v2; re-run SOQL archive 2026-11-10 Queries 3 and 4.
7. Run Gates 0–8 and the replay matrix in Preview of v2. Do not submit from Preview.
8. No production PAR asset is activated or changed by this POC. Any production version of this work must be built
   through the OmniStudio designer (Create Version, Activate) or a DataPack deployment, never by writing
   `OmniProcessCompilation` directly (§11.15).

---

## 17. Rollback

- Deactivate and delete `PRM/PractitionerParticipationAddressFormLocPOC/English` v1, and delete
  `PRM/PractitionerParticipationFormPOC/English` v2. If v2 is the active Group POC version at that time, re-activate
  v1 only after deciding CQ-21 (v1 still writes records). The production host v118 and address form v61 are never
  edited by this POC, so no re-activation is needed there.
- Remove the class access from `PRM_CredentialingUser`.
- The Apex and LWC can stay deployed unused: nothing references them once the copies are deleted. Alternatively,
  delete them with a destructive change.
- No data clean-up is needed: the POC writes no records.

---

## 18. Success Criteria

| Criterion | Measure |
| --- | --- |
| No false Confirmed blocks | 0 across R1–R38 and a 200-row random sample of real addresses re-entered with formatting noise |
| Typeahead usefulness | In R30 and R32 the intended location is the first option; in R31 no option scores above 50; Gate 8 passes |
| Matching accuracy | R1–R4, R12 and R25 Confirmed; R5–R9 Probable or Other exactly as expected; 100% of the replay matrix passes |
| Hand-off parity | Gate 4 diff empty for additional rows (R21), and for primary rows (R20) or the documented fallback |
| Completeness | R18 shows all Confirmed; R19 either classifies all rows or reports truncation |
| Performance | §11.11 targets met on R19 and on 20 random pools of > 25 rows |
| Isolation | Gate 1 and Gate 2 pass for three rows at once |
| Business walkthrough | The Product Owner and two Credentialing Specialists complete R1, R5, R15, R16, R20 and R32 without help and agree the messages are clear |

---

## 19. Risks and Limitations

| Risk | Impact | Mitigation |
| --- | --- | --- |
| No submit guard | A duplicate can still be created by fail-open, Preview edits, other channels or parallel submissions | Stated limitation; submit-time enforcement and concurrency protection are a production follow-on |
| Anchor too broad (CQ-3) | 4,266 in-group clusters show that the business sometimes keeps several locations at one NPI and address (AtlantiCare ×6). Blocking may stop legitimate entries. | Product Owner decision before the demo; the practice name is shown on every card |
| False block from normalization | A specialist is stuck with no override | Only exact canonical equality blocks; ambiguous rules go to Probable; normalizer tests; success criterion 0 |
| Missed duplicates | Abbreviations not mapped (`SAINT`, ordinals, routes); Precisely-only fixes; PO Boxes; no house number (8,710); 9 slice-missed rows | Accepted; reported in Gate 3 |
| Primary hand-off | A contradictory row after Previous/Next, Mailing/Billing not resolved | `GroupInformation` mirror; Gate 4; fallback to guidance |
| Whole-array write | The H5 render cost, and an overwrite race with other overrides | Write only on Use; read at click time; Gate 1 |
| Stale or multiple active addresses | A false Confirmed on an old address | Main-address policy; reuse disabled for 19 distinct multi-active facilities |
| Suite treatment | Different suites may be separate offices (HMHMG `19 Davis Ave Fl 2/4/6`) | Never blocks (Probable) |
| Synthetic pools | 47,890-row NPIs distort timing | Truncation; organic pool targets measured separately; CQ-20 |
| **Group POC v1 still writes records** | Running or submitting `PractitionerParticipationFormPOC` v1 creates real records. On 2026-11-10 v1 was inactive and v2 (no write actions) was active, the reverse of the intended set-up | Run the location POC only from v2; confirm which version should be active (CQ-21); delete v1's three record-writing actions if it is ever re-activated |
| POC copies created by API | The designer cannot open a copy without a compiled definition; the host's compilation goes stale when the embedded copy changes; writing compilations is internal-only | Regenerate both compilations after every change (§11.15); never use this route for production |
| Address form changed again | v61 was edited on 2026-11-09 and again on 2026-11-10 (10:16 UTC) by another developer; the LocPOC copy is a snapshot | Re-verify before Designer work (§16 step 1); re-copy if v61 changes before the demo |
| Typeahead offers the wrong location | A specialist picks a look-alike (same street, different suite or city) | Whole location on every option (BR-20); house cap (BR-22); server re-check on selection; the duplicate panel still guards new entries |
| Typeahead on very large groups | 2,000-location cap; AVR LAB SERVICES has 5,641 | Truncation note; R37; option C (ZIP first) as the follow-on |
| Line 1 override | Replacing the Line 1 input could lose its label, length, required or read-only rules | Gate 8(a); fallback Text Blocks (§11.2) |
| Visibility | A location hidden from the specialist cannot block | Accepted for a screen guard |

---

## 20. Where This Design Differs from the Group POC and the Prototype

| Topic | Group POC / prototype | This design | Why |
| --- | --- | --- | --- |
| NPI | Prototype: low-weight signal. Group: `sameNpi` ranks first | Hard gate and part of the anchor | Locked decision |
| Incomplete row | Group blocks Next | Never blocks | A location row may legitimately lack inputs |
| Ineligible-only Confirmed | Group: not applicable | Not blocking, with a reason | Never trap the specialist (prompt recommendation) |
| Scoring | Dice on the core name | Dice on the compact street after the house/state/ZIP gates; Confirmed is structural equality | Dice is blind to house numbers |
| 100% display | Similarity value | 100 only for Confirmed; Probable capped at 99 | Avoid "100% but not blocked" |
| JSON state | Writes the panel result to `GroupInformation[n].SimilarGroups` on every change | No state in JSON; writes only on Use | H5 render cost and Save for Later staleness |
| Row path | One level, last `|` | Nested, regex per level, multi-digit safe | Nested repeats |
| View all | In-memory pages after scoring every account | Tier 1 scored slice plus tier 2 keyset | 47,890-row pools exceed the 50,000-row budget once counted |
| Error text | "…checked again at submit" | "…a duplicate may still be created" | No submit guard in this POC |
| Reuse payload | `GroupTypeAhead` keys | `FacilityDetails` keys of `PRM_PARProviderSearch.transformAddresses` (built by the service itself, §11.9) plus the row map | Parity with the location picker |
| Finding an existing record | Group: type-ahead on the group step (existing) | Address Line 1 typeahead listing the chosen group's whole locations (§11.14) | The location equivalent of picking an existing group |
| Old check | Exact-name check left active | Boolean address check left active, with Gate 7 | Regression baseline |

---

## 21. Clarification Questions / Decisions

| # | Question | Recommendation | Default if unanswered | Impact | Owner | Blocking? |
| --- | --- | --- | --- | --- | --- | --- |
| CQ-1 | Can the panel reuse only a location of the group already selected in the Group step? | Yes (picker parity) | Yes | Defines what blocks | Product Owner | **Yes**, before build |
| CQ-2 | If every Confirmed match is not reusable, does Next block? | No; show the reasons | No | Avoids trapping the specialist | Product Owner | **Yes** |
| CQ-3 | Can one group legitimately have two Practice Locations at the same NPI and address with different practice names (AtlantiCare ×6; 4,266 clusters)? | Keep the locked rule for the POC, and show the practice name on every card; revisit before production | Block | Could block legitimate work | Product Owner + Provider Data | **Yes**, before the demo |
| CQ-4 | Phone is in today's check but not in the anchor. Confirm phone is display-only? | Display-only | Display-only | Broader matching than today | Product Owner | No |
| CQ-5 | Different suites at the same base address? | Probable, non-blocking | Probable | 2,058 clusters | Product Owner | No |
| CQ-6 | Suite missing on one side? | Probable, non-blocking | Probable | 3,536 clusters | Product Owner | No |
| CQ-7 | City differs within the same ZIP? | Probable | Probable | 469 clusters | Product Owner | No |
| CQ-8 | Address with no house number ("One Medical Center Blvd")? | No Confirmed/Probable in the POC | Not checked | 8,710 current addresses | Product Owner | No |
| CQ-9 | Offer Use for a denied location (343)? | Not in the POC; reason "reapply from the Group step" (the denied-reuse stories own this path) | No | Aligns with `PAR_DeniedTerminated_RecordReuse_User_Stories.md` | Product Owner | No |
| CQ-10 | Inactive but pending locations (3,545): reusable? | Yes (the picker lists them as selectable) | Yes | Parity | Product Owner | No |
| CQ-11 | Delegated and `Facility` locations (118,405) are never reusable. Show them at all? | Show with a reason; never block | Show | Transparency | Product Owner | No |
| CQ-12 | Show terminated locations as history? | Not in the POC | Hidden | Picker parity | Product Owner | No |
| CQ-13 | Canonical stage: entered vs Precisely-accepted? | Entered, confirmed by Gate 3 | Entered | Block timing | Tech lead | Gate 3 |
| CQ-14 | Keep the old Boolean check active in the POC copy? | Yes, unless Gate 7 fails | Active | Regression | Tech lead | Gate 7 |
| CQ-15 | Same new address in two rows? | Non-blocking notice | Notice | BR-14 | Product Owner | No |
| CQ-16 | Facilities with two different active current addresses (19)? | Classify on main; not reusable | As recommended | Rare | Provider Data | No |
| CQ-17 | Add a "This group only" filter to View all? | Optional filter chip; default All | All (locked) | UX | Product Owner | No |
| CQ-18 | Add `SAINT/ST`, `MOUNT/MT`, ordinal and route equivalences? | Not in the POC (each could create false Confirmed) | No | Missed matches | Product Owner | No |
| CQ-19 | Row NPI differs from the group NPI. Reusable? | Not reusable (the picker could not list it) | No | Rare | Product Owner | No |
| CQ-20 | Remove or flag the synthetic 47,890 / 24,999 / 5,642-row NPIs in QA? | Leave; exclude from accuracy metrics | Leave | Timing noise | QA lead | No |
| CQ-21 | Which `PractitionerParticipationFormPOC` version should be active? The build notes say v1 active and v2 Preview only; QA on 2026-11-10 showed **v2 active, v1 inactive**. v1 still has the record-writing actions | Keep v2 active (it cannot write records) or keep both inactive and use Preview; never re-activate v1 without deleting its three actions | Leave as found | Data safety | Dev lead | **Yes** (safety) |
| CQ-22 | Should the typeahead also appear on the primary row of an existing group (after the picker is closed), or only on additional rows? | Both, as BR-18 states | Both | Primary-row hand-off is the riskier one (Gate 4) | Product Owner | No |
| CQ-23 | Is a 2,000-location list acceptable for very large groups, or should large groups get "ZIP first" (§9.2 option C)? | Accept for the POC; decide after R37 | 2,000 cap | 1 QA group exceeds it | Product Owner | No |
| CQ-24 | Should denied locations appear in the typeahead at all (shown, not selectable)? | Yes, with the reason, so the specialist knows why it cannot be picked | Shown | Transparency | Product Owner | No |
| CQ-25 | Should "Clear selection" survive leaving the step or Save for Later? | No for the POC | No | POC-level restore only | Product Owner | No |
| CQ-26 | The primary-row hand-off writes county to `PrimaryOfficeAddressCounty`, but the form's element is `PrimaryOfficeAddressCountry` (§11.9). Fix before Gate 4? | Yes, fix in the service | — | Primary-row parity | Dev lead | Gate 4 |
| CQ-27 | One wording for "location already used in another row"? The typeahead uses "Already on this request" (BR-23); the built panel says "Already used in another row"; the first draft said "Already used in Group g, additional location m" | Use "Already on this request: Group g, additional location m" in both | Leave as built | Consistency | Product Owner | No |

---

## 22. Impact Analysis

| Component | Type | Impact | Rationale |
| --- | --- | --- | --- |
| `PRM/PractitionerParticipationForm/English` v118 | OmniScript | None | Not edited or activated |
| `PRM/PractitionerParticipationAddressForm/English` v61 | OmniScript | None from this POC | Copied only. (Edited on 2026-11-10 by another developer, unrelated to this POC) |
| `PRM/PractitionerParticipationAddressFormLocPOC/English` v1 | OmniScript (new, built) | Low | New SubType; active only for embedding; will also hold the typeahead overrides |
| `PRM/PractitionerParticipationFormPOC/English` v2 | OmniScript (new version, built) | Low | Group POC host plus the LocPOC address form; no record-writing actions |
| `PRM/PractitionerParticipationFormPOC/English` v1 | OmniScript (existing) | None (CQ-21 recommends a safety change) | Group POC; still writes records |
| `prmSimilarLocationsPanel` | LWC (new, built) | Medium | Referenced only by the POC copy |
| `prmLocationAddressTypeahead` | LWC (new, being built) | Medium | Referenced only by the POC copy; replaces the Line 1 input there |
| `PRM_LocationDuplicateMatchService` (incl. new `searchGroupLocations`), `PRM_LocationCandidateSelector` (incl. new `selectGroupLocations`), `PRM_AddressMatchNormalizer` | Apex (new) | Low | Read-only, zero DML, user mode |
| `PRM_DuplicateMatchNormalizer` | Apex (existing) | None | Called, not changed |
| `PRM_PARProviderSearch` | Apex (existing) | None | Not called by the built service; its `FacilityDetails` keys are the parity reference |
| `PRM_CredentialingUser` | Permission set | Low | One Apex class access entry (deployed); covers the typeahead method too |
| `PRM_DuplicateAddCheck`, `Messaging1` | IP / Validation | None (Gate 7 may disable them in the copy) | Regression baseline |
| `prmAddressComparisonParForm`, Precisely IPs | LWC / IP | None | Untouched; `locationsToUpsert` not written by the panel |
| `prmTextElementOverrideForGroupSelection`, `PRM_PrepareAddressScreenData` | LWC / IP | None | Their round trip is relied on and tested (Gate 4) |
| Data | — | None | No records created or changed |

---

## 23. Estimated Effort

**AI estimate**: to be validated by the delivery team. Person-days.

| Area | Work | Days |
| --- | --- | --- |
| Investigation | Remaining Gate 1/3/4 captures (JSON on keystroke vs blur; picker payload diff) | 1.0 |
| Apex | Normalizer 1.5, selector 1.0, service + DTOs 1.5, hand-off builder 0.5 | 4.5 |
| Apex tests | Three classes, bulk fixtures, parity test | 2.5 |
| LWC | Panel 2.5, View-all window 1.0, Compare 0.5, row read/write + primary mirror 0.5 | 4.5 |
| Jest | Paths, states, debounce, stale, write isolation, accessibility | 1.5 |
| OmniStudio | Two POC copies, placements, fallback validations | 1.5 |
| POC gates 0–7 | Preview runs and evidence | 2.5 |
| QA replay | R1–R28, governor runs, regression list | 2.5 |
| Accessibility + security | Keyboard/screen reader, restricted user | 1.0 |
| Product Owner walkthrough | Preparation + session + changes | 1.0 |
| **Total (duplicate panel)** | | **22.5 (~23)** |

**Address Line 1 typeahead (added 2026-11-10)**

| Area | Work | Days |
| --- | --- | --- |
| Apex | `searchGroupLocations` (pool, eligibility reuse, score, sort) 1.0; `selectGroupLocations` 0.25 | 1.25 |
| Apex tests | Typeahead cases in the service test (§14) | 0.75 |
| LWC | `prmLocationAddressTypeahead` combobox, row resolution, hand-off and "Clear selection" | 2.0 |
| Jest | Keyboard, states, write isolation, timeout | 0.5 |
| OmniStudio | Line 1 overrides (or fallback Text Blocks) in the LocPOC copy; regenerate both compilations | 0.5 |
| Gate 8 + replay R29–R38 | Preview runs and evidence | 1.0 |
| **Total (typeahead)** | | **6.0** |

---

## 24. Definition of Done

- [ ] CQ-1, CQ-2, CQ-3 and CQ-21 answered and recorded in this document.
- [ ] Active versions re-verified on the day of build (§16 step 1).
- [ ] Apex and LWC built to §11, with every new name either kept or the proposed label updated here.
- [ ] Apex tests ≥ 85% coverage, including bulk (200+), boundary 79/80/81, house gate, suite cases, current-address
      table, eligibility, truncation, paging, hand-off parity and **0 DML**.
- [ ] Jest covers path parsing (object/array, nested, multi-digit), states, debounce, stale drop, timeout and write
      isolation.
- [x] Both POC copies built per the Designer Steps (`…AddressFormLocPOC` v1 and `…FormPOC` v2, 2026-11-10); the
      production host and address form are not changed by the POC; v2 has no record-writing actions.
- [ ] Service coverage raised from 83% to ≥ 85% (or the shortfall accepted in writing).
- [ ] Typeahead built to §11.14 (`prmLocationAddressTypeahead`, `searchGroupLocations`, `selectGroupLocations`) with
      tests; placement confirmed and §11.2 updated.
- [ ] Both compiled definitions regenerated after the typeahead placement; SOQL archive 2026-11-10 Queries 3 and 4
      re-run.
- [ ] Gates 0–8 recorded pass/fail with evidence; any fallback applied is documented.
- [ ] Replay R1–R38 recorded with screenshots and fingerprints; 0 false Confirmed blocks.
- [ ] §11.11 performance targets met on R19 and 20 random pools.
- [ ] Accessibility and restricted-user checks pass; no payload in `PRM_ExceptionLog__c`.
- [ ] Product Owner walkthrough complete; the limitations in §19 acknowledged in writing.
- [ ] Submit-time enforcement and concurrency protection logged as a production follow-on.
