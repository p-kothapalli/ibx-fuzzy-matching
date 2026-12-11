# Prompt — Design the PAR Practice Location Duplicate Check POC

**Version:** 1.1  
**Date:** 2026-11-09  
**Target:** QA sandbox (`[org-alias]`)  
**Deliverable:** End-to-end solution design document plus an OmniStudio Designer Steps companion; do not build or
deploy the POC

> **How to use:** Paste everything below this note into a fresh Cursor session opened on the IBXQA repository
> with the QA org authorized as `[org-alias]`. The agent must investigate the active metadata and current POC
> before writing the solution. Save the finished documents under `requirements/DuplicatePrevention/`.

### Change log

| Version | Date       | Change                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                             |
| ------- | ---------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| 1.1     | 2026-11-09 | Product Owner decision: a Confirmed (100%) match blocks Next; Probable matches never block and have no "Not a duplicate" action. Added a house-number gate, nested-repeat row addressing, the embedded-OmniScript active-version constraint, POC-copy deployment, a superseded-design table for the Group POC, the real View-all paging behavior, a safe row-write requirement, a fixed View-all scope, a definition of "compatible" city/state/ZIP, in-submission duplicate rows, and a Designer Steps companion. |
| 1.0     | 2026-11-09 | Initial prompt.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                    |

---

## ROLE

You are a **Salesforce Provider Network Management solution architect** with deep experience in OmniStudio,
Lightning Web Components, Apex, Health Cloud provider data, address standardization, and duplicate prevention.

Design a **screen-level Practice Location duplicate-check POC** for the PAR Practitioner Participation Form. The
experience is for a **Credentialing Specialist** entering primary or additional Practice Locations. Follow the
interaction pattern actually built for the PAR Group duplicate-check POC, while grounding the location design in
the actual PAR address flow and Practice Location data model.

Produce a **detailed solution design, not code and not a user-story epic**. Use business-language Given/When/Then
requirements for behavior. Put all API names, classes, OmniStudio assets, JSON paths, algorithms, security,
governor limits, and implementation details in a later `## Technical Implementation (high-level)` section.

Never invent a component, object, field, relationship, record type, OmniScript, Integration Procedure,
DataRaptor/Data Mapper, or version number. Verify existing names in the repository and the QA org. Clearly label
new proposed components as **proposed**, not existing.

---

## BUSINESS PROBLEM

The PAR address flow currently performs an exact, account-scoped duplicate-address check and returns only a
validation flag. It does not:

- show the existing Practice Locations that caused the match;
- rank likely duplicates;
- explain why a candidate matched;
- show a match percentage;
- distinguish a true current duplicate from stale historical address data;
- let the Credentialing Specialist reuse an eligible existing Practice Location from the duplicate warning; or
- let the specialist inspect all other locations sharing the same NPI.

This can cause two opposite failures:

1. A duplicate Practice Location is created because harmless formatting differences prevent the exact check.
2. A legitimate new location is blocked because an old active Address row or a stale
   `HealthcareFacility` External ID still contains the former address.

The POC must prove that the PAR form can provide an explainable, ranked duplicate check, stop the specialist on
a confirmed duplicate, and hand an eligible existing Practice Location back to the current form without creating
records.

---

## LOCKED POC DECISIONS

These decisions are already made. Do not silently replace them with assumptions from the Group POC or the older
HTML prototype.

| Topic                     | Locked decision                                                                                                                                                                                  |
| ------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Business vertical         | Provider Network Management                                                                                                                                                                      |
| Persona                   | Credentialing Specialist                                                                                                                                                                         |
| Host                      | PAR Practitioner Participation Form only                                                                                                                                                         |
| POC depth                 | Screen-level only: no submission, no final record creation, no audit object, and no submit-time enforcement. The only enforcement is the Next block on a Confirmed match.                        |
| Entity being matched      | Practice Location (`HealthcareFacility`)                                                                                                                                                         |
| Duplicate anchor          | Same **facility NPI** and same **current normalized physical address**                                                                                                                           |
| Address signals           | House number, street, city, state, and ZIP; suite/unit is parsed and evaluated separately                                                                                                        |
| House number              | The primary house/building number is an **exact gate**, not a fuzzy signal. Different house numbers are never Confirmed or Probable.                                                             |
| Similarity threshold      | **80%**, applied to the normalized street name only (after the house number gate)                                                                                                                |
| Confirmed (100%) match    | **Blocks Next** for that address row until the specialist selects "Use this location" or changes the address or NPI so the match no longer applies. No override and no "Not a duplicate" action. |
| Probable match            | **Advisory only.** Never blocks Next. No "Not a duplicate" dismissal, reason, or comment is captured in the POC.                                                                                 |
| UX pattern                | Confirmed / Probable / View all, following the Group duplicate-check POC as built                                                                                                                |
| Score display             | Show the match percentage for every matched candidate; Confirmed is shown as 100%                                                                                                                |
| Ordering                  | Classification order first (Confirmed, then Probable), then score descending, then deterministic tie-breakers                                                                                    |
| View-all scope            | Every other current Practice Location with the same facility NPI that is not Confirmed or Probable. Account/group scoping is a clarification, not the default.                                   |
| Main action               | Allow the Credentialing Specialist to select/reuse an eligible existing Practice Location                                                                                                        |
| Reuse meaning in this POC | Update only the current OmniScript row/state as though the existing location had been selected through the established PAR path; do not submit or create records                                 |
| Historical data           | Match the current active physical address, not address text embedded in a stale External ID                                                                                                      |

The older `Duplicate_Prevention_UX_Prototype.html` treated NPI as a low-weight supporting signal. That is
**superseded** here: facility NPI is part of the duplicate anchor. The design must call out and reconcile this
difference explicitly.

### Classification rules — starting recommendation

Turn the locked decisions into deterministic rules. Validate the following or identify a blocking Product Owner
decision:

- **Confirmed (100%, blocks Next):** same facility NPI, and after normalization the same house number, street,
  city, state, ZIP5, and suite/unit (both present and equal, or both absent).
- **Probable (advisory):** same facility NPI, same house number, same state and ZIP5, and either
  - normalized street similarity of at least 80%, or
  - the same base street but one suite/unit missing or the two suites different.
- **View all:** other current Practice Locations with the same facility NPI that are neither Confirmed nor
  Probable.

"Compatible city" starts as: same state and ZIP5 are required; a differing normalized city name with the same
ZIP5 is allowed for Probable and shown as a reason (USPS accepts several city names per ZIP). Confirmed requires
the same normalized city. Validate this against QA data.

Do not let an aggregate score override the structural NPI or house-number requirement. Explain whether a
differing suite is a separate legitimate office, an incomplete candidate, or a probable duplicate. The starting
recommendation is Probable (advisory), so a different suite never blocks. If current business rules do not answer
this, place it in the clarification table with a recommendation and owner.

### Blocking rule — starting recommendation

| Row state                                              | Blocks Next? | Notes                                                                                                                                |
| ------------------------------------------------------ | ------------ | ------------------------------------------------------------------------------------------------------------------------------------ |
| Existing location already selected                     | No           | Panel stays idle                                                                                                                     |
| Incomplete (no valid NPI or address)                   | **No**       | Unlike the Group panel, incomplete must not block, because a location row may legitimately lack inputs the panel needs               |
| Searching                                              | Yes, bounded | Prevents passing a duplicate by pressing Next before the result returns; released by the timeout                                     |
| Clear (no Confirmed or Probable)                       | No           |                                                                                                                                      |
| Probable only                                          | **No**       | Advisory                                                                                                                             |
| Confirmed with at least one reusable candidate         | **Yes**      | Released by "Use this location" or by changing NPI/address                                                                           |
| Confirmed, but every Confirmed candidate is ineligible | Decide       | Recommendation: do not block; show the candidates with their reason. Blocking with no way forward traps the specialist. PO decision. |
| Technical error or timeout                             | No           | Fail-open; retry offered                                                                                                             |
| Used existing location (from the panel)                | No           |                                                                                                                                      |

The design must confirm or amend this table, state each message, and confirm that a stale External ID or a
historical Address row can never produce a blocking Confirmed.

---

## VERIFIED STARTING POINT — RECONFIRM BEFORE WRITING

The following was verified in QA on 2026-11-09. Re-query active versions because OmniStudio metadata can change.

### Active PAR assets

- PAR host: `PRM/PractitionerParticipationForm/English`, active version **118**.
- Existing isolated Group POC host: `PRM/PractitionerParticipationFormPOC/English`, active version **1**.
- Embedded address form: `PRM/PractitionerParticipationAddressForm/English`, active version **61**.
  Versions 62 and 63 existed but were inactive.
- Submit Integration Procedure: `PRM_CreateParFormRecords`, active version **31**.
- Address record-creation Integration Procedure: `PRM_CreatePractitionerAddressRecords`, active version **43**.
- Address preparation Integration Procedure: `PRM_PrepareAddressScreenData`, active version **9**.
- Existing duplicate-address Integration Procedure:
  `PRM/DuplicateAddCheck/Procedure`, active version **4**. The org-facing name was also observed as
  `PRMDuplicateAddCheck`; reconcile the OmniProcess name, source folder name, and action reference rather than
  assuming they are interchangeable.
- Existing cross-reference duplicate Integration Procedure:
  `PRM_DuplicatePracticeLocationCheck`, active version **1**. It checks duplicate entries within an
  existing/cross-reference list and is not a ranked database candidate-search service.

The repository may contain stale versions. The org's active version is authoritative.

### Embedded-OmniScript version constraint

The address form is embedded in the PAR host as a reusable OmniScript. An embedded OmniScript is resolved by
Type/SubType/Language, which loads the child's **active** version. An inactive new version of the address form
therefore cannot be exercised from the PAR host's Preview. Verify this in QA, then design the test path around
it. The expected approach, following the Group POC's `PRM/PractitionerParticipationFormPOC/English` copy, is:

- a POC copy of the address form with its own SubType;
- a POC copy of the PAR host that embeds that address-form copy; and
- removal of the host copy's record-writing actions. In the Group POC copy these were `CreateParFormRecords`,
  `ExistingPrimaryAddressLogic`, and `RA_CreateCaseManagerAssociationsFinal`; reverify against v118.

Do not assume the existing Group POC host is structurally read-only merely because the demo stops before
submission. Its active copy was observed to still contain production write actions. The Practice Location POC
must remove or make unreachable every submit/record-creation action in its isolated copy and include a
zero-DML verification test.

### Current PAR address flow

Start with:

- `requirements/PARFormRedesign/01_PAR_Group_Address_Current_State_Analysis.md`
- active QA OmniScript metadata;
- `vlocity_export/OmniScript/PRM_PractitionerParticipationAddressForm_English/`
- `vlocity_export/IntegrationProcedure/PRM_DuplicateAddCheck/`

The current address form contains:

- `PractitionerAddress`;
- repeated `GroupAddressBlock` — **one per group**;
- `PrimaryOfficeAddressBlock` inside each group block (not itself a repeat);
- repeated `AdditionalAddressesBlock.AdditionalAddress` inside each group block, with a current limit of 9
  additional rows;
- `PrimaryOfficeAddressNPI`;
- `AdditionalAddressNPI`;
- `DuplicateAddressCheck`, which calls `PRM_DuplicateAddCheck`;
- `PreparePreciselyData`;
- `IPPreciselyAPICall`;
- `AddressValidation`;
- LWC `prmAddressComparisonParForm`, which writes `locationsToUpsert`.

**Address rows are nested repeats.** A row is identified by group index **and** additional-row index (or by
group index plus "primary"). The design must resolve the full repeat path, not only the last index.

Confirm exactly when the duplicate check runs relative to Precisely in the active version and which entered,
standardized, or accepted address should drive matching.

### Existing duplicate-address check

The current OmniScript action sends:

- `AddressBlock = %PractitionerAddress:GroupAddressBlock%`
- `SelAccountIds = %AccountIdsAddCheck%`

The current `PRM_DuplicateAddCheck` chain includes:

- `TransformAddress` using `PRMDRTransformAddData`;
- `SVNewAddress`;
- `DRExtractLocIdByAccountId` using `PRMDRGetHcfIdByAccNpi` in the active implementation; historical
  documentation may say `PRMDRGetHcfIdByAcc`, so verify the active action's exact Data Mapper reference;
- `DRGetAddressData` using `PRMDRGetAddressDataForDupCheck`;
- `DRGetAddressData2` using `PRMDRGetAddressDataForDupLine`;
- `RAToShowError`, which sets `ShowValidationMsg` when either extract returns data.

Verify the active versions and exact filters. The current behavior is understood to use exact comparisons for
address lines, city, state, ZIP, and other fields, scoped to facilities related to selected Accounts. It returns
only a validation result, not ranked candidate records, reasons, scores, or a selection payload. Confirm whether
`ShowValidationMsg` blocks Next today, because the new Confirmed block must not contradict it.

### Relevant data model

Verify all relationships and API names in QA before using them:

- `HealthcareFacility` — Practice Location.
- `Location` and `Address` — current physical-address data.
- `HealthcareProviderNpi` — facility NPI, expected through `HealthcareFacility.PRM_NpiId__c`.
- `HealthcareFacility.PRM_MainAddress__c` — verified reference to an Address; determine whether it is
  authoritative for current matching.
- `HealthcareFacility.PRM_PrimaryAddress__c` — verified main-address display value; do not substitute this
  display field for the relational source without proving its freshness.
- `HealthcarePractitionerFacility` — practitioner-to-facility association used when an existing Practice
  Location is reused.
- `Account` — group/vendor context.

Do not assume whether `Address.ParentId` points directly to `HealthcareFacility` or to its `Location`; prove the
active data path and explain any legacy variation.

Precedent: `PRM_DuplicateCandidateSelector.findAccountIdsByNpis` already resolves NPI through
`HealthcareProviderNpi` → `HealthcareFacility.PRM_NpiId__c`. It excludes the NCPDP record type and error records
and includes facilities that are active, or inactive with no end date. Start from that filter when defining which
facility states are candidates, and justify any difference.

QA contains at least one high-volume facility-NPI pool: NPI `[npi]` was observed with **616**
`HealthcareFacility` rows. Re-query the count and use this NPI, or a larger current pool, as a mandatory
performance and candidate-completeness replay case.

### Precisely and address review

Inspect:

- Apex `PRM_PreciselyAddressService`;
- LWC `prmAddressComparisonParForm`;
- Integration Procedure `PRM_PrepareAddressScreenData` (verify the active version);
- the active address-form Precisely IP actions and transforms.

The design must state whether duplicate matching uses:

1. the entered address before standardization;
2. the Precisely-standardized candidate;
3. the address accepted by the specialist; or
4. more than one form for recall, with one canonical form for classification.

Avoid a timing gap where the panel classifies the raw address but downstream record creation uses a materially
different standardized address. A Confirmed block must be based on the stage that downstream creation would use.

### Known stale-address defect

Read:

- `requirements/PracticeLocation_StaleExternalId_DuplicateBlock_RootCause.md`
- `requirements/SOQL/2026-06-19_StaleExternalId_PracticeLocation.md`
- `requirements/SOQL/2026-10-21_DuplicateAccountAndPracticeLocation.md`

The known failure modes are:

1. A `HealthcareFacility` External ID embeds creation-time address text and can remain stale after relocation.
2. An old Address child can remain active after an address update.

The new design must never classify a current duplicate solely from the External ID's embedded address. It must
define how to select the authoritative current active physical address when:

- more than one active Address row exists;
- the location was relocated;
- an Address row is inactive or historical;
- the facility is inactive or terminated;
- effective dates overlap or are missing; or
- the External ID and current address disagree.

Because a Confirmed match now blocks Next, an ambiguous current address (for example, two active Address rows)
must not produce a blocking Confirmed unless the design proves which address is current.

### Primary-location regression area

Read:

- `requirements/PAR_NewPrimaryPracticeLocation_ExistingActivePrimary_UserStories.md`

Selecting an existing location must preserve:

- the entered primary versus additional-location intent;
- current HCPF association behavior;
- deferred demotion rules;
- existing primary-location validation; and
- current Group/Practice Location downstream JSON expectations.

The POC must not redesign those rules. Treat them as hand-off parity and regression requirements.

---

## GROUP POC — WHAT WAS ACTUALLY BUILT

Read these before proposing the Practice Location design:

- `requirements/DuplicatePrevention/Duplicate_Group_Check_POC_Developer_Spec.md`
- `requirements/DuplicatePrevention/Duplicate_Group_Check_POC_Designer_Steps.md`
- `requirements/DuplicatePrevention/Duplicate_Group_Check_Solution_Design.md` (partly superseded — see below)
- `requirements/DuplicatePrevention/Duplicate_Prevention_UX_Prototype.html`
- `force-app/main/default/lwc/prmSimilarRecordsPanel/`
- `force-app/main/default/classes/PRM_DuplicateMatchService.cls`
- `force-app/main/default/classes/PRM_DuplicateMatchNormalizer.cls`
- `force-app/main/default/classes/PRM_DuplicateCandidateSelector.cls`
- `force-app/main/default/classes/PRM_DuplicateSubmitGuard.cls`
- `force-app/main/default/permissionsets/PRM_CredentialingUser.permissionset-meta.xml`

**Source of truth order:** the code, then the Designer Steps, then the Developer Spec, then the Solution Design.
On 2026-11-09 all Group POC source and the whole `requirements/DuplicatePrevention/` folder were **untracked in
git**, so the repository cannot show history. Confirm what is deployed to QA through the org, not through git.

### Superseded parts of the Group Solution Design

Do not carry these forward:

| Topic        | Group Solution Design says                         | What was built                                                                       |
| ------------ | -------------------------------------------------- | ------------------------------------------------------------------------------------ |
| Host element | Custom LWC element                                 | Text Block LWC override; a Custom LWC element received no live data JSON in this org |
| Threshold    | 85% (the Developer Spec also says 85%)             | `NAME_SIMILARITY_THRESHOLD = 80` in `PRM_DuplicateMatchNormalizer`                   |
| Classes      | Confirmed / Probable / Related / Insufficient      | Confirmed / Probable / Different                                                     |
| Row write    | `omniUpdateDataJson` into the element's own node   | `omniApplyCallResp` that copies and rewrites the whole repeat block                  |
| Score        | Hidden                                             | Shown for Probable and Different; not shown for Confirmed                            |
| Audit/config | `PRM_DuplicateDecision__c`, weight Custom Metadata | Neither exists; the Probable review lives only in the OmniScript JSON                |
| Submit guard | Wired into `PRM_CreateParFormRecords`              | `PRM_DuplicateSubmitGuard` exists in source but is not wired for the view-only scope |
| Compare      | Inline only, no modal                              | Inline compare plus a View-all modal                                                 |
| US-1 fix     | `PRM_ExistingAccountService` fixed                 | Verify; do not assume                                                                |

### What the Group POC proved, and its limits

- A Text Block LWC override receives live OmniScript JSON and its row `JSONPath`.
- Confirmed and Probable matches can be shown per row, with an 80% threshold applied deterministically.
- The View-all modal shows percentages, sorts highest score first, loads 25 rows per page (maximum 50), and
  supports "Use" from the modal.
  **Limit:** each page re-runs the full classification and pages **in memory** after scoring. The keyset
  selector `findAccountPage` exists but is unused. Keyset paging over a computed score cannot be done in SOQL.
- Row state can live in the OmniScript JSON.
  **Limit:** the write copies and rewrites the whole repeat block on every status change.
- `parseRowNumber` handles multi-digit rows.
  **Limit:** it reads only the last `|` index, and `readRow` reads a one-level `step:block` path. It cannot
  address a nested group × additional-row repeat as-is.
- The panel's `checkValidity()` blocks Next on Confirmed, unreviewed Probable, searching, **and incomplete**.
  This location POC keeps only the Confirmed and bounded searching blocks (see the blocking rule above).
  Confirm whether Group Gate 2 (the engine calls `checkValidity()` on a Text Block override per repeated
  instance) actually passed. If it was never proven, it is a gate here.
- Client values worth reusing as defaults: 400 ms debounce, 8 s timeout, 5 main-panel cards, request
  fingerprints to drop stale responses.
- The Group error message says the record "will be checked again at submit". That is false for this POC; do
  not copy it.
- No decision object, weight Custom Metadata, or submit guard is required for this POC.
- The Group POC's Apex access is granted through `PRM_CredentialingUser`; verify the actual permission sets held
  by PAR demo users before proposing the Practice Location class-access changes.

### Implementation alternatives

Compare:

1. Extend `prmSimilarRecordsPanel` and the matching Apex through an entity-specific request/adapter.
2. Create a dedicated Practice Location panel and matching service while reusing shared presentation or
   normalization utilities.
3. Incrementally enhance `PRM_DuplicateAddCheck` so it returns candidates rather than only a Boolean.

Do not automatically choose option 1 because the Group panel exists. The Group service is Account- and
Tax-ID-specific (EIN `Identifier` pool, type-ahead payload), and its row resolution is single-level. Compare
coupling, DTO clarity, query shape, address normalization, nested-row addressing, regression risk, deployment
effort, and future reuse. Recommend one option.

---

## PHASE 0 — REQUIRED INVESTIGATION

Before authoring the design:

1. Retrieve or query the active QA versions of the PAR host, embedded address form, duplicate IP, and Precisely
   path.
2. Map the exact JSON paths, including the full nested repeat path, for:
   - primary office address in group _n_;
   - every additional address row _m_ in group _n_;
   - facility NPI;
   - selected Account/group;
   - existing facility and location IDs;
   - Precisely-standardized address;
   - accepted address;
   - primary/additional intent; and
   - `locationsToUpsert`.
3. Capture the element `JSONPath` a Text Block override receives for the primary block and for additional
   row _m_ of group _n_ (for example group 2, row 3).
4. Capture one real JSON example for:
   - a new primary location;
   - a new additional location;
   - an existing selected location; and
   - an address after Precisely acceptance.
5. Record whether address fields write to the data JSON on each keystroke or only on blur, including any
   address type-ahead.
6. Prove the current active-address relationship:
   `HealthcareFacility → Location → Address`, or the actual alternative.
7. Determine how the active PAR flow currently hands an existing Practice Location forward. Document the exact
   payload and downstream trigger/modal behavior.
8. Confirm whether the existing `ShowValidationMsg` duplicate warning blocks Next today.
9. Confirm the embedded-OmniScript version behavior and the POC-copy approach described above.
10. Measure QA patterns:
    - facility NPIs with more than 5 associated Practice Locations;
    - multiple facilities with the same NPI and normalized current address;
    - same NPI and street with a different house number;
    - same NPI and base address but different suites;
    - multiple active Address rows;
    - inactive/terminated/relocated facilities;
    - stale External ID address versus current active address;
    - candidate-pool sizes and the largest pool.
11. Identify all permission sets used by QA Credentialing Specialists who run PAR.
12. Establish query plans and governor measurements for the largest candidate pools.
13. Verify whether `prmSimilarRecordsPanel` and the Group Apex classes are deployed to QA or source-only.
14. Search `requirements/` for overlapping location, primary-location, PAR-redesign, stale-address, and
    duplicate-prevention work; identify conflicts rather than duplicating them.

If you produce SOQL for the team to run, save every query under `requirements/SOQL/` according to the repository
rule.

---

## BEHAVIORAL REQUIREMENTS TO DESIGN

Write these as detailed Given/When/Then scenarios in business language. Keep API names out of the scenarios.

### BR-1 — Wait for enough information

The panel remains idle until the required facility NPI and address values are valid. Define which values are
required before a search, how incomplete ZIP or state values behave, and whether a minimum street length applies.
An idle or incomplete row never blocks Next.

### BR-2 — Recheck after meaningful changes

Changing NPI, house number, street, city, state, ZIP, or suite/unit invalidates the prior result and runs a
debounced check. Stale responses must not replace newer results. A change that removes a Confirmed match releases
the Next block.

### BR-3 — Confirmed duplicate blocks Next

An existing current Practice Location with the same facility NPI and the same normalized physical address is
shown as Confirmed at 100%. Next is blocked for that row, with a message telling the specialist to use the
existing location. There is no override and no "Not a duplicate" action. The block is released only by
"Use this location" or by changing the NPI or address. Define the behavior when every Confirmed candidate is
ineligible (see the blocking rule).

### BR-4 — Probable duplicate at 80% is advisory

A candidate meeting the approved Probable rule is shown as Probable with its score and an explanation of which
parts match, differ, or were normalized. It never blocks Next, and the specialist is not asked to dismiss it.

### BR-5 — House number and suite/unit handled separately

A different house number is never Confirmed or Probable. The UI must distinguish:

- same base street and same suite;
- same base street with one suite missing;
- same base street with different suites; and
- suite text embedded inconsistently in line 1 versus line 2.

The design must recommend the class and action for each case and identify any Product Owner decision. Any case
that is not an exact 100% match must not block.

### BR-6 — Ranking and deterministic sorting

Results are grouped in the agreed class order and sorted by percentage descending within each class. Define
stable tie-breakers (the Group POC uses status, effective-from date, then Id) so paging and repeat searches do
not reorder equal scores.

### BR-7 — Main-panel limit and all matches

Specify:

- how many cards appear in the main panel;
- whether every Confirmed match is always shown;
- how overflow Probable matches are represented; and
- how "View all" exposes every other same-NPI candidate.

The Group POC used five main results and pages of 25. Reuse those values unless evidence supports a different
Practice Location rule. Five is a display limit, not a search limit.

### BR-8 — View-all modal

The modal:

- shows the match percentage where applicable;
- sorts highest score first;
- loads records lazily;
- supports "Load more" with a stable cursor;
- keeps the count consistent with the rows;
- closes back to the invoking control with focus restored; and
- supports selecting an eligible existing Practice Location.

### BR-9 — Compare

The specialist can compare entered/standardized address values with the candidate's current address. Show the
NPI, Practice Location number, Practice Name, group/vendor, status, effective dates, and address differences.
Do not use stale External ID text as the candidate's displayed current address.

### BR-10 — Use this location

For an eligible candidate, "Use this location" updates the current address row with the same IDs and values the
established PAR existing-location path expects, and releases any Next block on that row. It preserves whether the
row is primary or additional. It does not create an HCPF or any other Salesforce record in the POC.

### BR-11 — Candidate cannot be reused

Inactive, terminated, relocated, historical, inaccessible, or otherwise ineligible candidates are labeled with
the reason and have no reuse action. Define whether each category remains Confirmed/Probable, becomes historical
information, or is excluded, and whether it can block Next. A stale External ID alone must never block reuse or
creation.

### BR-12 — Existing selection

When the row already references an existing Practice Location, the duplicate panel does not search, block, or
interfere unless the specialist switches the row back to new-location entry.

### BR-13 — Multiple groups, primary and additional rows

Every address row keeps independent search, selection, and block state, addressed by group and row. A result
in one row must not overwrite, block, or release another row. Cover one-row object and repeated-array JSON
shapes at both repeat levels, and multi-digit row numbers.

### BR-14 — Same new address in two rows

When two new rows in the same submission carry the same NPI and normalized address, define whether this is shown,
and whether it blocks. The starting recommendation is a non-blocking notice, because neither row is an existing
record. Put the final rule in the clarification table.

### BR-15 — Save, back, and resume

Define the POC behavior when navigating backward/forward or using Save for Later. On resume, current
Salesforce data is checked again; stale UI state is not trusted, and a Confirmed block is re-established from the
fresh result.

### BR-16 — Screen error

A technical search failure preserves entered values, does not block Next, and shows a retryable message. Make the
limitation explicit: fail-open behavior plus the unchanged submit path means a duplicate can still be created
when the check fails, through other channels, or by any path that skips the screen block.

### BR-17 — Accessibility

Results, score, classification, the Next-block message, modal, compare expansion, errors, and selection work with
keyboard and assistive technology. Classification is not communicated by color alone.

---

## TECHNICAL DESIGN QUESTIONS THE DOCUMENT MUST ANSWER

### 1. Canonical address and normalization

Define separate normalization functions for:

- NPI: digits only and length validation;
- house/building number, including ranges (`100-102`), fractions (`12 1/2`), and alphanumeric numbers (`12A`);
- street name;
- suite/unit type and number;
- city;
- state;
- ZIP5 and ZIP+4; and
- Precisely output.

At minimum address:

- case and whitespace;
- punctuation;
- directional abbreviations;
- street suffixes such as Street/St, Road/Rd, Avenue/Ave;
- PO boxes and rural routes;
- apartment/suite/unit markers;
- numeric and alphanumeric unit values;
- ZIP+4;
- missing unit values;
- non-ASCII characters; and
- Precisely-normalized versus user-entered values.

Do not invent an address-normalization library. Determine whether existing Precisely output or repository
utilities can safely supply canonical values. If abbreviation equivalence is not supported by verified code,
list it as an open implementation decision. A normalization gap that turns a real duplicate into Probable only
loses a block; one that turns two different addresses into Confirmed wrongly blocks the specialist. Say which
direction each rule errs.

### 2. Score and classification

The percentage must be explainable and deterministic. Specify:

- the exact similarity algorithm;
- which fields are gates (NPI, house number, state, ZIP5) versus scored signals;
- how street, city, ZIP, and suite contribute;
- why 80% is safe for street names. Bigram (Dice) similarity is near-blind to short numeric tokens: without the
  house-number gate, `500 W Lancaster Ave` and `600 W Lancaster Ave` score about 95%. Show worked examples;
- boundary behavior at 79%, 80%, and 81%;
- how missing fields affect the denominator;
- why the score cannot make a different NPI or house number into a duplicate;
- why only an exact 100% match can block; and
- how the UI reasons map to the calculation.

Prefer explicit structural rules for Confirmed and Probable classification, with score used for ranking, over an
opaque weighted total. If a weighted score is recommended, provide the full formula and worked examples.

### 3. Candidate retrieval

Design indexed, bulk-safe retrieval from facility NPI to the complete candidate pool. Then fetch only the
current address and display details needed for shown rows. Answer:

- What is the authoritative NPI relationship?
- What facility states are included (start from the Group selector precedent)?
- How is the current active physical Address selected?
- How are duplicate active Address children reconciled?
- How is the locked "same NPI" View-all scope implemented, and should Account/group scoping be offered?
- How are candidates excluded when already selected in another PAR row?
- How are large NPI pools paged? Ordering by a computed score cannot use a SOQL keyset. State the approach
  (for example, recompute and page in memory as the Group POC does) and measure its per-page cost for the
  largest pool.

Do not cap the candidate pool at five. Candidate completeness and UI display limits are separate concerns.

### 4. Current versus historical location

Create a decision table for:

- active facility + one current active address;
- active facility + multiple active addresses;
- active facility + only inactive addresses;
- inactive/terminated facility;
- relocated facility;
- External ID address differs from current address;
- old address reused by a new current facility; and
- effective-dated future address.

State what appears in the main panel and View all, whether a reuse action is offered, and whether it can block
Next, for each.

### 5. Apex and LWC contracts

Define typed request/response DTOs, including at least:

- row identity (group index, primary/additional, additional-row index);
- facility NPI;
- entered address;
- standardized/accepted address;
- selected Account/group context;
- Confirmed and Probable candidates;
- total counts;
- percentage;
- match reasons;
- current address display;
- status and effective dates;
- reuse eligibility and reason;
- whether the result blocks Next, computed on the server;
- exact selection payload;
- request/candidate fingerprints; and
- page cursors.

Never trust candidate classes, scores, eligibility, block state, or display values supplied by the browser.

### 6. OmniScript placement, row state and the Next block

Recommend the exact host:

- a Text Block LWC override in each primary/additional address row (the pattern proven by Group);
- an extension to `prmAddressComparisonParForm`; or
- another verified OmniScript extension point.

A Custom LWC element failed to receive live data JSON in the Group POC. Consider it only if reverified.

Explain:

- placement relative to entry, duplicate check, Precisely, and comparison;
- how live row JSON reaches the component;
- how the nested group/row position is resolved safely from `JSONPath`;
- how state is written without replacing sibling rows, other groups, or `locationsToUpsert`. The Group
  whole-block rewrite is a known client-render cost (H5 in the current-state analysis) and a race risk with
  `prmAddressComparisonParForm`;
- how the Next block is enforced: `checkValidity()` on the override, or a fallback such as a hidden per-row
  Validation element driven by row status;
- whether Next is on the embedded address form's step or the host's, and which one must be blocked;
- how a current existing-location selection disables search;
- whether the existing Boolean duplicate check remains active during the POC; and
- how contradictory old and new warnings or blocks are avoided.

### 7. Existing-location hand-off

Capture and enumerate the real current PAR payload for a manually selected existing Practice Location. The
design must map every field written by "Use this location" and prove field-for-field parity.

Verified current flow:

- `prmTextElementOverrideForGroupSelection` uses `FacilityId` as the existing Practice Location key;
- selected primary locations are written under `PrimaryFacilityDetails`;
- selected additional locations are written under `AdditionalFacilityDetails`;
- `PRMDRTransformDataForAddressScreen` transforms those selections into address rows; and
- the transformed address JSON includes `FacilityId`.

Therefore, `FacilityId` alone is not a sufficient hand-off contract unless runtime evidence proves otherwise.
Capture and reproduce the complete primary/additional row payload, including every display and downstream field
the transform expects.

State how the POC prevents creation of a new `HealthcareFacility`, `Location`, or `Address` by marking the row as
an existing selection, while still preserving the downstream HCPF-association intent for future submission.
Because the POC creates no records, do not claim that an HCPF is created.

### 8. Security

Specify:

- `with sharing`;
- user-mode screen queries;
- object and field access enforcement;
- Apex class access for verified PAR personas;
- data minimization in DTOs;
- safe logging through `PRM_ExceptionLogger`;
- no full OmniScript payload in logs; and
- behavior when a candidate exists but is not visible or reusable by the specialist, including whether a
  candidate the specialist cannot see can block them.

### 9. Performance and governor safety

Provide measurable targets for:

- debounce (Group default 400 ms);
- timeout that releases a searching block (Group default 8 s);
- typical response time;
- largest QA NPI pool;
- SOQL count;
- query rows;
- CPU;
- heap;
- zero DML in all POC matching methods; and
- View-all page size and per-page cost.

Use one query per object type where practical, no SOQL/DML in loops, and indexed anchor queries. Measure rather
than assume the largest NPI pool.

### 10. Error handling and observability

Define invalid-input, timeout, stale-response, Apex exception, View-all failure, and hand-off failure behavior.
Reuse verified logging. State clearly that the screen block is advisory at the system level: it can be bypassed
by fail-open errors, other channels, or the unchanged submit path.

---

## REQUIRED OUTPUT

Save two documents:

1. `requirements/DuplicatePrevention/Practice_Location_Duplicate_Check_Solution_Design.md`
2. `requirements/DuplicatePrevention/Practice_Location_Duplicate_Check_POC_Designer_Steps.md` — a companion in
   the style of `Duplicate_Group_Check_POC_Designer_Steps.md`: the POC copies to create, exact element names,
   placement, override and properties, which record-writing actions to remove, how to run each gate in Preview,
   and a "do not submit from Preview" warning.

Use this canonical order for the solution design:

1. **Document Control**
   - date, status, target org, host, persona, source documents, verified active versions.
2. **Executive Summary**
   - problem, proposed experience, POC purpose, the Confirmed-only Next block, major limitations, estimated effort.
3. **Problem and Root Cause**
   - current failure flow, stale External ID, stale active Address, false negatives and false positives.
4. **Evidence and Current-State Measurements**
   - QA counts, candidate-pool sizes, stale/historical patterns, query-plan results.
5. **Scope**
   - in scope and out of scope; state no submit, no record creation, and Next block on Confirmed only.
6. **Locked Decisions**
   - include the 80% threshold, house-number gate, Confirmed-only block, score display/sort, NPI+current-address
     anchor, View-all scope, and suite separation.
7. **Behavioral Requirements**
   - detailed Given/When/Then scenarios in business language.
8. **Current-State Architecture**
   - active PAR/address/Precisely/duplicate-check flow, nested repeat structure, and exact JSON paths.
9. **Alternatives**
   - generic extension, dedicated location components, and enhancing the existing IP; compare and recommend.
10. **Target POC Architecture**
    - component diagram and end-to-end sequence, including the Next block.
11. **Technical Implementation (high-level)**
    - component inventory, placement, DTOs, selector, normalizer, score/classification, UI states and blocking
      table, modal, hand-off, security, performance, and error handling.
12. **Matching Decision Tables and Worked Examples**
    - punctuation, abbreviations, house numbers, suite differences, relocation, historical data, and 79/80/81
      boundaries.
13. **OmniScript JSON Contract**
    - before match, after Confirmed (blocked), after Probable, after View all, and after Use this location.
14. **Test Strategy**
    - Apex, Jest, QA replay, accessibility, security, governor and regression.
15. **POC Gates**
    - high-risk assumptions to prove first, pass criteria, and fallbacks.
16. **Deployment Plan**
    - retrieve active versions, dependencies, POC copies of the address form and host, test, then optional
      activation.
17. **Rollback**
    - delete or deactivate the POC copies, or re-activate prior versions; state whether new source remains unused.
18. **Success Criteria**
    - measurable matching accuracy, zero false Confirmed blocks on the sample, hand-off parity, completeness,
      performance, and business walkthrough.
19. **Risks and Limitations**
    - especially no submit guard, fail-open bypass, concurrent creation, stale data, multiple active addresses,
      false blocks from normalization, and suite treatment.
20. **Where This Design Differs from the Group POC and the Prototype**
    - topic, Group/prototype behavior, this design, and why.
21. **Clarification Questions / Decisions**
    - question, recommendation, default if unanswered, impact, owner, and blocking status.
22. **Impact Analysis**
    - component, type, impact level, and rationale.
23. **Estimated Effort**
    - person-days by investigation, Apex, LWC, OmniStudio, tests, QA, and Product Owner walkthrough.
24. **Definition of Done**
    - checkable POC completion criteria.

Use Mermaid only where it materially clarifies architecture or sequence. Do not use diagrams as a substitute
for exact contracts.

---

## TEST AND REPLAY MATRIX TO INCLUDE

The design must identify real QA records for the final replay matrix instead of inventing IDs. Include at least:

| Case | Scenario                                                                      | Expected                                                                                |
| ---- | ----------------------------------------------------------------------------- | --------------------------------------------------------------------------------------- |
| R1   | Same NPI and exact current address                                            | Confirmed 100%; Next blocked                                                            |
| R2   | Same NPI; punctuation/case/spacing-only address difference                    | Confirmed 100%; Next blocked                                                            |
| R3   | Same NPI; street abbreviation difference that verified normalization supports | Confirmed (blocked) or Probable (not blocked) per the approved rule                     |
| R4   | Same NPI and base address; same suite expressed differently                   | Confirmed 100%; Next blocked                                                            |
| R5   | Same NPI and base address; one suite missing                                  | Probable; reason calls out missing suite; Next not blocked                              |
| R6   | Same NPI and base address; different suite                                    | Follows the approved suite decision; not blocked                                        |
| R7   | Same NPI; street score 79%                                                    | Not Probable; available only through View all if otherwise eligible                     |
| R8   | Same NPI; street score exactly 80%                                            | Probable; not blocked                                                                   |
| R9   | Same NPI; street score 81%                                                    | Probable; not blocked                                                                   |
| R10  | Same NPI and street; different house number (e.g. 500 vs 600)                 | Not Confirmed or Probable; View all only                                                |
| R11  | Different NPI, same address                                                   | Not a duplicate under this POC anchor; document any informational treatment             |
| R12  | External ID contains entered address but current active address differs       | Not Confirmed from External ID; classify from current address only; never blocked by it |
| R13  | Old active Address and new active Address coexist                             | Deterministic current-address policy; ambiguity visible/logged; no unproven block       |
| R14  | Terminated/inactive facility at same NPI/address                              | Per approved historical rule; never silently reusable; block behavior per decision      |
| R15  | Confirmed match where every candidate is ineligible                           | Per the approved blocking rule; the specialist is never stuck with no way forward       |
| R16  | Confirmed, then "Use this location"                                           | Block released; row holds the existing-location payload; no record creation             |
| R17  | Confirmed, then address changed to a non-matching value                       | Block released after the recheck                                                        |
| R18  | More than five matching facilities                                            | Search finds all; main limit and View all behave correctly                              |
| R19  | Largest NPI pool                                                              | Completes within governor and response targets, including View-all pages                |
| R20  | Primary address row selects existing location                                 | Primary intent preserved; no record creation                                            |
| R21  | Additional row selects existing location                                      | Correct row updated; siblings and other groups unchanged                                |
| R22  | Group 1 primary Clear; group 2 additional row 3 Confirmed                     | Only group 2 row 3 is blocked; group 1 unaffected                                       |
| R23  | Multi-digit row index                                                         | Row resolution works; state how the row is reached given the 9-row limit                |
| R24  | Two new rows with the same NPI and address                                    | Per the approved in-submission rule                                                     |
| R25  | Precisely materially changes the address                                      | Match uses the approved canonical stage and refreshes correctly                         |
| R26  | Next pressed while the search is still running                                | Held until result or timeout; timeout fails open                                        |
| R27  | Screen Apex failure                                                           | Entered work preserved; Next not blocked; limitation and Retry shown                    |
| R28  | Save for Later on a Confirmed row, then resume                                | Rechecked on resume; block re-established from current data                             |

Regression must include:

- current Precisely comparison behavior;
- current primary-location validations;
- the existing Boolean duplicate warning, if left active;
- existing-location selection;
- new-location entry when no match exists;
- multiple groups and multiple address rows;
- Save for Later;
- existing `locationsToUpsert` behavior; and
- unchanged submit behavior, because submit is out of POC scope.

---

## POC GATES

At minimum, define these gates:

| Gate | Question                                                                                              | Required proof                                                                                                |
| ---- | ----------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------- |
| 0    | Can the POC be exercised without activating the address form?                                         | POC copy of the host embeds the POC copy of the address form, and its record-writing actions are removed      |
| 1    | Can the component read live values and write independent state in primary and nested additional rows? | Group 1 primary, group 1 row 3, and group 2 row 3 retain independent state; `locationsToUpsert` unchanged     |
| 2    | Does a Confirmed row block Next, and only that row?                                                   | Confirmed in group 2 row 3 alone blocks Next; Probable and Clear rows do not; "Use this location" releases it |
| 3    | Which address stage is canonical?                                                                     | Entered, standardized, and accepted values are captured and compared; one stage is selected with evidence     |
| 4    | Can "Use this location" reproduce the established PAR payload?                                        | Field-by-field JSON parity with a manual existing-location selection                                          |
| 5    | Can current address be selected without stale External ID or historical Address false positives?      | Relocation and duplicate-active-address replay cases pass with no false block                                 |
| 6    | Is matching complete and within limits?                                                               | More-than-five and largest-NPI cases find all candidates and meet measured targets                            |
| 7    | Can the old Boolean warning coexist safely during the POC?                                            | No contradictory block/message; otherwise disable it only in the POC copy                                     |

For every gate provide a fallback. For Gate 2, the minimum fallback is a hidden per-row Validation element driven
by row status. Do not proceed to visual polish before Gates 0–5 pass.

---

## OUT OF SCOPE — DO NOT QUIETLY ADD

- Submit-time duplicate enforcement.
- Blocking Next on Probable matches.
- A "Not a duplicate" dismissal, reason, or comment for Probable matches.
- An override of a Confirmed block.
- Creation or modification of `HealthcareFacility`, `Location`, `Address`, or
  `HealthcarePractitionerFacility`.
- A decision/audit custom object.
- Match-weight Custom Metadata.
- Database unique-key backstop.
- Historical duplicate cleanup, merge, or External ID remediation.
- Changes to PDM Manual Update, Off Cycle, Add Additional Groups, Initial Credentialing, PSV, Ancillary, or
  other hosts.
- Replacing Precisely.
- Redesigning primary-location demotion logic.
- Activating the PAR host or address form in QA before the gates pass.
- Production deployment.

List future submit-time enforcement and concurrency protection as a production follow-on, not as completed POC
scope.

---

## QUALITY BAR / SELF-CHECK

Before finalizing the design:

- [ ] Active QA versions were reverified and cited.
- [ ] Every existing component and API name was verified; proposed names are labeled proposed.
- [ ] The Group POC was read from code first; no superseded Solution Design item was carried forward.
- [ ] Current-state flow includes duplicate check, Precisely, comparison, and `locationsToUpsert`.
- [ ] The design matches `HealthcareFacility` using facility NPI plus the current normalized physical address.
- [ ] NPI and house number are gates, not merely scored signals.
- [ ] Suite/unit is parsed and evaluated separately.
- [ ] Confirmed, Probable, and View-all rules are deterministic.
- [ ] Only a Confirmed (100%) match blocks Next; Probable, incomplete, and error states never block.
- [ ] The block is released by "Use this location" or by changing the address/NPI, and the ineligible-only
      Confirmed case cannot trap the specialist.
- [ ] The threshold is 80%, the percentage is displayed, and results are sorted highest first.
- [ ] More than five matches are all discoverable; five is never treated as a query cap.
- [ ] Every candidate displays the current address, not stale External ID text.
- [ ] Relocated, inactive, terminated, future, and duplicate-active-address cases are addressed, with no
      unproven block.
- [ ] Nested group × row addressing is resolved and tested; row writes do not overwrite siblings or
      `locationsToUpsert`.
- [ ] The embedded-OmniScript version constraint is handled with POC copies.
- [ ] "Use this location" has a verified field-by-field JSON contract and performs no DML.
- [ ] Primary/additional intent and current primary-location rules are preserved.
- [ ] Component reuse versus a dedicated implementation is compared rather than assumed.
- [ ] Security, accessibility, performance, logging, tests, deployment, and rollback are concrete.
- [ ] The advisory limitation (no submit guard, fail-open) is prominent.
- [ ] Clarifications have recommendations, owners, defaults, and blocking status.
- [ ] The Designer Steps companion is written.
- [ ] Estimated Effort is included and labeled as an AI estimate for team validation.
- [ ] Any SOQL produced for team use is archived under `requirements/SOQL/`.
