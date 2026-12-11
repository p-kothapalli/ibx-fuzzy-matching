# IBX Fuzzy Matching — As-Built Solution Design

| | |
|---|---|
| **Document type** | As-built solution design (derived from the code in this repository, not from the original proposals) |
| **Vertical** | Provider Network Management (PNM) — PAR (Practitioner Participation) forms |
| **Primary persona** | Credentialing Specialist (Ancillary Cred Specialist on the Ancillary form) |
| **Scope** | (1) Group-name duplicate check ("Similar groups"); (2) Practice-location duplicate check ("Similar locations" + Address Line 1 typeahead) |
| **Code baseline** | Source read from the IBXQA workspace on 11 Dec 2026; Salesforce API 66.0 (LWC meta 59.0); QA org replay 10 Nov 2026 |
| **Status of the feature** | Built and deployed to QA; **not wired into the live PAR form** (see §13) |
| **Purpose of this document** | Single reference from which user stories, acceptance criteria and estimates can be written later (see §16 for the story-seed backlog) |

> **How to read this document.** Sections 1–3 explain the problem and the shape of the solution. Sections 4–8 specify behaviour precisely enough to write acceptance criteria. Sections 9–12 cover security, failure policy, performance and tests. Section 13 states what is and is not deployed. Section 14 lists where the code differs from the earlier design documents. Section 16 turns everything into traceable requirement IDs and a story backlog seed.
>
> Requirement IDs (`FR-G-xx`, `FR-L-xx`, `NFR-xx`) are stable anchors for story writing. They describe **built behaviour** unless marked *(proposed)*.

---

## Table of contents

1. [Problem and goals](#1-problem-and-goals)
2. [Scope](#2-scope)
3. [Solution overview and architecture](#3-solution-overview-and-architecture)
4. [Group-name matching — algorithm specification](#4-group-name-matching--algorithm-specification)
5. [Group check — service contracts, panel and submit guard](#5-group-check--service-contracts-panel-and-submit-guard)
6. [Practice-location matching — algorithm specification](#6-practice-location-matching--algorithm-specification)
7. [Location check — service contracts, panels and typeahead](#7-location-check--service-contracts-panels-and-typeahead)
8. [OmniScript integration contract](#8-omniscript-integration-contract)
9. [Security and sharing model](#9-security-and-sharing-model)
10. [Failure policy and logging](#10-failure-policy-and-logging)
11. [Performance, limits and governor budget](#11-performance-limits-and-governor-budget)
12. [Test strategy and current coverage](#12-test-strategy-and-current-coverage)
13. [Deployment state and known gaps](#13-deployment-state-and-known-gaps)
14. [Design-versus-built drift](#14-design-versus-built-drift)
15. [Risks, limitations and open questions](#15-risks-limitations-and-open-questions)
16. [Requirements catalogue and story-seed backlog](#16-requirements-catalogue-and-story-seed-backlog)
17. [Component inventory and external dependencies](#17-component-inventory-and-external-dependencies)
18. [Glossary](#18-glossary)
19. [Appendix — worked examples](#19-appendix--worked-examples)

---

## 1. Problem and goals

### 1.1 Problem

When a Credentialing Specialist completes a PAR form they type a **group** (Tax ID, NPI, name) and one or more **practice-location addresses**. The legacy check only caught a duplicate when the name matched exactly, ignoring case. Everything else created a second record.

Evidence from the QA sandbox (analysis of 4 Nov 2026; QA data, **not production**):

| Measure | Value |
|---|---|
| Look-alike sets of vendor groups (same Tax ID + same cleaned name) | 1,585 |
| Extra Accounts those sets created | 1,821 |
| Created by a person while a twin already existed | 768 (by 49 different creators) |
| …of which differ by whitespace only | 62 |
| …of which differ by punctuation, `&`, or a mix | 706 |

Nine in ten person-created duplicates differ by more than spacing, so trimming alone would not have stopped them. A single live pair shows the gap: `Biometrics, Inc` and `Biometrics, Inc.` share a Tax ID and differ by one period.

For locations, the same practice was re-entered with `Avenue` vs `Ave`, `Suite 105A` vs `#105A`, or a missing suite, producing parallel Practice Location records under the same NPI.

### 1.2 Goals

| ID | Goal |
|---|---|
| G1 | Stop a specialist creating a **second** group when the same group already exists under the typed Tax ID. |
| G2 | Warn on **close** names (≥ 80% similar) and force an explicit decision. |
| G3 | Stop a specialist re-entering a Practice Location that already exists for the same NPI and group. |
| G4 | Let the specialist **reuse** the existing group/location in one click, producing the same hand-off data as the existing type-ahead. |
| G5 | Be **read-only** on the screen path, bulk-safe, and never block the specialist because the check itself failed (fail open on screen; fail closed at submit). |
| G6 | Be explainable: every card says *why* it matched. |

### 1.3 Non-goals (as built)

- No fuzzy search across Tax IDs. The candidate pool is **always** the vendor Accounts that already share the typed Tax ID.
- No decision-log object. "Not a duplicate" is remembered only in the form's own data.
- No match-weight metadata, no "Related" or "Insufficient" classes (proposed in the original design, never built).
- No duplicate prevention for data loads, MuleSoft, or the standalone Add Location action.

---

## 2. Scope

### 2.1 In scope (this repository)

| Area | Components |
|---|---|
| Group-name check | `PRM_DuplicateMatchNormalizer`, `PRM_DuplicateCandidateSelector`, `PRM_DuplicateMatchService`, `PRM_DuplicateSubmitGuard`, LWC `prmSimilarRecordsPanel` |
| Location check | `PRM_AddressMatchNormalizer`, `PRM_LocationCandidateSelector`, `PRM_LocationDuplicateMatchService`, LWC `prmSimilarLocationsPanel`, `prmLocationAddressTypeahead`, `prmLocationRowUtils` |
| Tests | 4 Apex test classes, 3 Jest suites |
| Evidence and history | Original designs, POC specs, demo script, epic and story drafts, SOQL archive, replay script, explainer pages |

### 2.2 Out of scope here (consumed, not owned)

`PRM_ExceptionLogger`, `PRM_RecordQueryServiceUtils`, `PRM_GlobalConstant`, `PRM_TestDataFactory`, the OmniStudio base LWCs (`omnistudio/omniscriptBaseMixin`, `omniscriptTextBlock`, `omniscriptText`), the PAR OmniScripts, the submit Integration Procedure and the existing group type-ahead (`GroupTypeAhead` hand-off). See §17.2.

---

## 3. Solution overview and architecture

### 3.1 Layers

```mermaid
flowchart TB
  subgraph UI["Screen layer — LWC inside OmniScript steps"]
    GP["prmSimilarRecordsPanel\n(Group step)"]
    LP["prmSimilarLocationsPanel\n(Address row)"]
    LT["prmLocationAddressTypeahead\n(Address Line 1)"]
    RU["prmLocationRowUtils\n(shared row read/write)"]
  end
  subgraph SVC["Service layer — Apex, with sharing"]
    GS["PRM_DuplicateMatchService\nfindSimilar · viewDifferentAccounts · call()"]
    SG["PRM_DuplicateSubmitGuard\ncheckDuplicateGroups"]
    LS["PRM_LocationDuplicateMatchService\nfindSimilarLocations · viewAllLocations\nbuildLocationSelection · searchGroupLocations"]
  end
  subgraph LOGIC["Pure logic — no SOQL, no DML"]
    DN["PRM_DuplicateMatchNormalizer\nname clean · core · Dice · fingerprints"]
    AN["PRM_AddressMatchNormalizer\naddress parse · canonical key"]
  end
  subgraph DATA["Selectors — all SOQL, read-only"]
    DS["PRM_DuplicateCandidateSelector"]
    LCS["PRM_LocationCandidateSelector"]
  end
  GP --> GS
  LP --> LS
  LT --> LS
  LP --- RU
  LT --- RU
  SG --> GS
  GS --> DN
  GS --> DS
  LS --> AN
  LS --> DN
  LS --> LCS
  AN --> DN
  DS --> DB[("Account · Identifier · HealthcareProviderNpi · HealthcareFacility")]
  LCS --> DB2[("HealthcareFacility · Address · HealthcareProviderNpi · Account")]
```

Design rules that the code follows (and that new work should keep):

1. **One query per object type per classification.** Rows are classified in bulk (`classifyRows`), shared by the screen and the submit guard.
2. **All SOQL lives in selectors** and uses `Database.queryWithBinds` with an explicit `AccessLevel`.
3. **Pure logic is `inherited sharing` and does no I/O**, so it is unit-testable and reusable by both the group and location checks (the location check reuses the group check's Dice function).
4. **The screen path is read-only.** The only DML anywhere is exception logging.
5. **Selection hand-off is built server-side** (`selectionPayload`, `buildLocationSelection`) so reusing a record produces exactly the keys the existing type-ahead produces.

### 3.2 End-to-end flow (screen time)

```mermaid
sequenceDiagram
  actor CS as Credentialing Specialist
  participant GP as prmSimilarRecordsPanel
  participant SVC as PRM_DuplicateMatchService
  participant SEL as PRM_DuplicateCandidateSelector
  participant N as PRM_DuplicateMatchNormalizer
  CS->>GP: types Tax ID, NPI, name (debounced 400 ms)
  GP->>SVC: findSimilar(MatchRequest)  [USER_MODE]
  SVC->>SEL: EIN Identifiers for Tax ID
  SVC->>SEL: Vendor Accounts in pool
  SVC->>SEL: Accounts by NPI (two indexed steps)
  SVC->>N: exact name, core name, Dice score
  SVC->>SEL: display fields for shown cards only
  SVC-->>GP: MatchResponse (confirmed, probable≤5, counts, fingerprints)
  GP-->>CS: Confirmed holds the row · Probable asks for a decision · Clear
```

### 3.3 End-to-end flow (submit time)

```mermaid
flowchart LR
  IP["Submit Integration Procedure\nRemote Action: checkDuplicateGroups"] --> C["PRM_DuplicateMatchService.call()"]
  C --> G["PRM_DuplicateSubmitGuard"]
  G --> R["classifyRows(SYSTEM_MODE)"]
  R --> D{"blocked rows?"}
  D -- no --> OK["success=true, blocked=false\n→ record creation continues"]
  D -- yes --> B["success=false, blocked=true\nerrorMessage + blockedRows"]
```

---

## 4. Group-name matching — algorithm specification

### 4.1 Candidate pool

The check **never searches the whole database by likeness**. For one typed row:

1. Take the typed **Tax ID** (digits only, must be 9 digits) and **NPI** (digits only, must be 10 digits).
2. Find every non-error `Identifier` of type `EIN` whose `IdValue` equals the Tax ID and has a parent (`ParentRecordId`). Active and historical identifiers both count.
3. The parent Accounts form the **pool**. Keep only Accounts that are **vendors** (`PRM_Vendor` record type), whose participation status is **not Administrative**, and that are **not error records**.
4. Resolve **same NPI**: look up `HealthcareProviderNpi` by the typed NPI, then collect `AccountId` from `HealthcareFacility` rows on that NPI that are non-error, not `PRM_NCPDP` record type, and either Active or (inactive with no effective-to date). An Account in that set is "same NPI".

> **FR-G-01** The pool is restricted to vendor Accounts sharing the typed Tax ID. NPI never widens or narrows the pool; it only affects reasons, sort order, and whether a below-threshold candidate is shown as "Different".

### 4.2 Input validity

A row is valid only if: Tax ID has exactly 9 digits, NPI has exactly 10 digits, and the exact-normalized name has at least 3 characters.

> **FR-G-02** An invalid row is not checked on screen (`status = error` with message "Enter a 9-digit Tax ID, a 10-digit NPI and a group name.") and is **blocked** at submit ("Group *n* needs a 9-digit Tax ID, a 10-digit NPI and a group name.").

### 4.3 Name normalization

Two normalized forms are computed for every typed and candidate name.

**Exact name** (`normalizeExactName`) — the suffix is retained:

| Step | Rule |
|---|---|
| 1 | Tabs, line breaks and non-breaking spaces become plain spaces |
| 2 | Lower-case. Accented letters are preserved (`Clínica José` ≠ `Clinica Jose`) |
| 3 | `&` becomes ` and ` (so `A&B` cannot fuse into one word) |
| 4 | Delete `.` `,` straight apostrophe and curly apostrophes (`L.L.C.` → `llc`) |
| 5 | Any other run of non-letter/non-digit characters becomes one space (Unicode-aware: `\p{L}` and `\p{N}` survive) |
| 6 | Collapse whitespace and trim. `null` returns empty string |

**Core name** (`normalizeCoreName`) — the exact name with **trailing** legal-suffix tokens removed, one at a time, until none remains. It never removes the last remaining token.

Legal-suffix list (13 words): `llc`, `inc`, `incorporated`, `pc`, `pllc`, `corp`, `corporation`, `co`, `company`, `ltd`, `lp`, `llp`, `pa`.

| Typed | Exact | Core | Note |
|---|---|---|---|
| `ABC Health, L.L.C.` | `abc health llc` | `abc health` | one suffix removed |
| `ABC Health Co Inc` | `abc health co inc` | `abc health` | stacked suffixes |
| `PA Family Care` | `pa family care` | `pa family care` | `pa` is not trailing — kept |
| `Inc LLC` | `inc llc` | `inc` | last token is kept |

Because the suffix is retained in the exact name, `ABC Health LLC` and `ABC Health Inc` are **different exact names** and can never be Confirmed against each other. Their cores are equal, so they are Probable at 100.

> **FR-G-03** Normalization is deterministic and locale-independent; the same function normalizes the typed name and every candidate name.

### 4.4 Source System ID name part

Accounts created through the group data mapper store `HealthCloudGA__SourceSystemId__c` as `{TaxId}-{Name}`. `getSourceSystemNamePart` returns the `{Name}` part only when the stored value starts with the **same 9-digit Tax ID plus a hyphen**; otherwise `null`.

> **FR-G-04** If the normalized Source-System-ID name part equals the typed exact name, the candidate is **Confirmed** even after the Account has been renamed. The card reason is "Same name as originally registered".

### 4.5 Similarity score (Sørensen–Dice on character pairs)

`scoreIfSimilar(coreA, coreB)`:

1. If either core is blank → no score (`null`).
2. If the cores are equal strings → **100** (no pairs counted).
3. Remove all whitespace from each core → *compact* strings.
4. Pair counts: `pairsA = len(compactA) − 1`, `pairsB = len(compactB) − 1` (min 0); `total = pairsA + pairsB`. If `total = 0` → `null`.
5. **Length pre-filter (exact, not heuristic):** if `200 × min(pairsA, pairsB) < 80 × total` → `null` (such a pair cannot reach 80, so no pairs are built).
6. Build the bigram multiset of A, then count shared bigrams from B, consuming one copy per match (a repeated pair counts once per copy).
7. `score = floor( 200 × shared / total )` — **integer division**, so the score is floored.
8. Return the score if `score ≥ 80` (`NAME_SIMILARITY_THRESHOLD`), else `null`.

`calculateSimilarity` is the same score **without** the threshold and pre-filter (returns 0–100; 0 if either side is blank). It is used for the "Different" ordering and by the location check.

> **FR-G-05** The Probable threshold is **80**, floored. A floored 79 is rejected even though it would round to 80. The constant is hard-coded in `PRM_DuplicateMatchNormalizer.NAME_SIMILARITY_THRESHOLD`. *(The epic decided to move it to `PRM_Constant__mdt`; not built.)*

### 4.6 Classification — first matching rule wins

For each candidate in the pool:

```mermaid
flowchart TD
  C["Candidate in Tax-ID pool"] --> E{"Exact name equal\nOR Source-System-ID name part equal?"}
  E -- yes --> CF["CONFIRMED · 100\nholds the row"]
  E -- no --> S{"Core scores ≥ 80?\n(equal cores = 100)"}
  S -- yes --> PR["PROBABLE · 80–100\nuse it, or mark not a duplicate"]
  S -- no --> N{"Same NPI?"}
  N -- yes --> DF["DIFFERENT\ncounted, shown in View all"]
  N -- no --> DR["Dropped — not a candidate"]
```

| Class | Rule | Blocks Next? |
|---|---|---|
| **Confirmed** | exact names equal, or SSID name part equals the typed exact name | **Yes** — until the specialist uses the group (only if reusable) |
| **Probable** | not Confirmed, and core score ≥ 80 (equal cores = 100) | **Yes until reviewed** (use the group, or "Not a duplicate" with a reason) |
| **Different** | not Confirmed/Probable, **same NPI** as typed | No. Counted (`differentCount`) and listed in **View all** |
| Dropped | none of the above | Not shown |

> **FR-G-06** NPI never changes Confirmed or Probable. It is a reason and the first sort key.
> **FR-G-07** Confirmed is strict: fuzzy scoring can only produce Probable.
> **FR-G-08** There is **no override** for a reusable Confirmed match; the row stays held until "Use this group" is chosen.

### 4.7 Reasons shown on every card

Always `Same Tax ID`, then:

| Class | Second reason |
|---|---|
| Confirmed | `Same name as originally registered` (SSID rule) **or** `Same legal name after normalization` |
| Probable | `Names match without the legal suffix` (cores equal) **or** `Name is {n}% similar` |
| Different | — |

Then `Same NPI` or `NPI differs`.

### 4.8 Ordering

Candidates sort by: (1) same NPI first, (2) higher similarity, (3) status Active → Pending → Terminated, (4) earlier `PRM_EffectiveFrom__c` (nulls last), (5) Id. The "View all" modal orders by name score descending, then name, then Id.

### 4.9 Display caps

| Item | Limit |
|---|---|
| Probable cards per row | **5** (`MAX_PROBABLE_RESULTS`); full count returned in `probableTotalCount` |
| Confirmed cards | all (no cap) |
| View all page size | default **25**, max **50** |
| Display fields fetched | only for cards actually shown |

### 4.10 Reuse eligibility (the "Use this group" button)

A Confirmed or Probable candidate can be used (`canUseExisting = true`) only when **none** of these block it, evaluated in this order:

| Order | Condition | `notReusableReason` shown |
|---|---|---|
| 1 | Terminated (`!IsActive && !PRM_Pending__c && !PRM_IsErrorRecord__c`) | "Terminated – not available for new requests" |
| 2 | Not active and has an effective-to date | "Not available for selection" |
| 3 | No selectable TIN identifier (see below) | "No current Tax ID record" |
| 4 | PNC flow and the group has no PNC facility | "Not available for PNC requests" |

**TIN selection** mirrors the existing type-ahead: for non-PNC, an identifier qualifies if (active and has an effective-from) or (inactive and no effective-to); for PNC, (active and effective-from) or (inactive and effective-to null or in the past). Preferred = active, then latest effective-from.

An unavailable Confirmed card **still holds the row** but has no Use button.

### 4.11 Fingerprints (stale-state protection)

| Fingerprint | Definition | Purpose |
|---|---|---|
| `requestFingerprint` | SHA-256 of `taxId + '|' + npi + '|' + exactName` | Detects that the typed row changed after review |
| `probableFingerprint` | SHA-256 of the sorted `{AccountId}:{similarity}` strings of **all** current Probable candidates (not just the 5 shown); empty string when none | Detects that the Probable set changed since the specialist reviewed it |

> **FR-G-09** A "Not a duplicate" review is valid only while both fingerprints still equal the server's current values.

---

## 5. Group check — service contracts, panel and submit guard

### 5.1 Entry points on `PRM_DuplicateMatchService`

| Method | Callable from | Access level | Returns |
|---|---|---|---|
| `findSimilar(MatchRequest)` | LWC (`@AuraEnabled`) | `USER_MODE` | `MatchResponse` |
| `viewDifferentAccounts(RelatedRequest)` | LWC | `USER_MODE` | `RelatedPage` |
| `call('checkDuplicateGroups', args)` (`Callable`) | OmniStudio Remote Action | `SYSTEM_MODE` (via guard) | output map |
| `classifyRows(rows, accessLevel)` | internal, shared by screen and guard | caller-supplied | `List<ClassificationResult>` |

### 5.2 Data contracts

**`MatchRequest`**: `taxId`, `npi`, `name`, `isPnc`, `rowNumber`, `sourceFlow`.

**`MatchResponse`**

| Field | Meaning |
|---|---|
| `status` | `confirmed` · `probable` · `clear` · `error` |
| `errorMessage` | set when `status = error` |
| `confirmed[]` | all Confirmed candidates |
| `probable[]` | up to 5 Probable candidates |
| `probableTotalCount` | total Probable count (≥ shown) |
| `differentCount` | same-Tax-ID + same-NPI groups with a different name |
| `requestFingerprint`, `probableFingerprint` | see §4.11 |

`status` precedence: `confirmed` if any Confirmed; else `probable` if any Probable; else `clear`.

**`Candidate`**: `recordId`, `name`, `classification`, `similarityPercent`, `sameNpi`, `reasons[]`, `display{}` (`vendorNumber`, `taxId`, `status`, `participationStatus`, `effectiveFrom`, `createdByName`, `createdDate`, `sourceSystemId`, `doingBusinessAs`), `canUseExisting`, `reuseType` (`Standard` | `Unavailable`), `isTerminated`, `notReusableReason`, `selectionPayload{}`.

**`RelatedRequest`**: `taxId`, `npi`, `name`, `isPnc`, `pageSize`, and a keyset cursor (`afterName`, `afterId`, `afterSimilarity`). **`RelatedPage`**: `status`, `errorMessage`, `records[]`, `hasMore`, `nextAfterName`, `nextAfterId`, `nextAfterSimilarity`.

> **FR-G-10** "View all" recomputes Confirmed and Probable server-side and removes them, so the list is the *different-name, same-NPI* groups only. Paging is **keyset** on (score desc, name, Id) so it is stable.

### 5.3 Panel behaviour — `prmSimilarRecordsPanel`

Runs inside the OmniScript Group row (extends `OmniscriptBaseMixin(OmniscriptTextBlock)`).

| Parameter (`@api`) | Default |
|---|---|
| `stepname` / `blockname` | `PractionerGroup` / `GroupInformation` |
| `taxidfield`, `npifield` | `GroupTaxId`, `GroupNPI` |
| `namefield` | `GroupTypeAhead-Block:GroupTypeAhead` |
| `selectedidfield` | `GroupTypeAhead-Block:ExistingGroupId` |
| `ispnc` | none (PNC flow flag) |
| `sourceflow` | `PRM/PractitionerParticipationForm/English` |
| `maxprobableresults` | 5 |

Timing: debounce **400 ms**; client timeout **8 s**; page size 25.

**Status model (state machine)**

| Status | Entered when | Blocks Next? | Message |
|---|---|---|---|
| `incomplete` | Tax ID / NPI / name not yet valid | no | "Enter the group Tax ID (9 digits), NPI (10 digits) and name to check for existing groups." |
| `searching` | a check is in flight | **yes** | "Checking for existing groups. Wait for the check to finish." |
| `clear` | server says clear | no | — |
| `confirmedOpen` | server says confirmed, group not yet used | **yes** | reusable: 'This group already exists. Select "Use this group" to continue with the existing group.' · unavailable: "This group already exists and can't be used for a new request." |
| `probableOpen` | probable found, no valid review | **yes** | "Similar groups were found. Use an existing group, or mark this group as not a duplicate." |
| `probableReviewed` | valid "Not a duplicate" review | no | — |
| `usedExisting` | specialist chose "Use this group" | no | — |
| `error` | server error, timeout, or invalid response | no (**fail open**) | "We couldn't check for similar groups. You can continue; the group will be checked again at submit." |

Valid (non-blocking) states: `usedExisting`, `clear`, `probableReviewed`, `error`.

**Review ("Not a duplicate")**: decision = `Not a Duplicate`; reason ∈ {`Different legal entity under the same Tax ID`, `Name is similar but represents a different organization`, `Other`}; a **comment is required when the reason is `Other`**. Review data is stored in the row under `SimilarGroups.review`, together with both fingerprints. If the typed row or the Probable set changes, the stored review is discarded.

**Row number**: parsed from the OmniScript JSON path (segment after the last `|`), default 1. A client-side `normalizeName` mirrors the server's exact-name rule for quick comparisons.

> **FR-G-11** A Confirmed or unreviewed Probable match holds the row (`checkValidity()` returns false) until resolved.
> **FR-G-12** Technical failure on screen never holds the row; the submit guard re-checks.
> **FR-G-13** Terminated candidates show the terminated notice text: "The following group(s) or practice location(s) have been terminated and are no longer available for new requests. Please select an active one to continue."

### 5.4 Submit guard — `PRM_DuplicateSubmitGuard`

Invoked through `PRM_DuplicateMatchService.call('checkDuplicateGroups', args)`; unknown action returns `success=false, blocked=true, errorMessage="Unknown duplicate-check action."`.

Input: the Integration Procedure input; reads `PractionerGroup.GroupInformation` (object or list). Reads the group name and existing group Id first from the `GroupTypeAhead-Block` node, falling back to the row-level key.

Rules, evaluated per row in order (**system mode**, so the guarantee does not depend on the submitter's sharing):

| # | Rule | Block message (summary) |
|---|---|---|
| 1 | Row has `ExistingGroupId` → skipped (reuse of an existing group) | — |
| 2 | Row invalid (Tax ID / NPI / name) | "Group *n* needs a 9-digit Tax ID, a 10-digit NPI and a group name." |
| 3 | Two rows in the same submission share Tax ID + exact name | "Groups *a* and *b* have the same Tax ID and group name. Keep only one of them." |
| 4 | Any Confirmed match (reusable **or** terminated) | 'Group *n*, "*name*," already exists. Go back and use the existing group.' |
| 5 | Raw **Source System ID collision**: `{taxId}-{typed name}` (upper-cased) already exists on any Account (any record type, any error state) | "…matches an existing record that can't be used for this request. No records were created. Contact your administrator before submitting." |
| 6 | Probable exists and the stored review is not current | "Group *n* has new or changed similar groups. Go back and review the Similar groups section." |

A review is **current** when: decision = `Not a Duplicate`; reason is one of the three allowed values; a comment exists if reason = `Other`; and **both** stored fingerprints equal the server's current values.

Result map: `success`, `blocked`, `errorMessage` (all messages joined), `blockedRows` (row number → message). Technical failure is **logged and returned as blocked** (`technicalFailure = true`, "We couldn't verify the groups. No records were created. Try again.") — it is not thrown, so the log survives and the Integration Procedure stops on its blocked response.

> **FR-G-14** The guard blocks before any record is created.
> **FR-G-15** The guard fails **closed**; the screen fails **open**. This asymmetry is intentional.

---

## 6. Practice-location matching — algorithm specification

### 6.1 Address parsing (`PRM_AddressMatchNormalizer.parse`)

Inputs: line 1, line 2, city, state, ZIP, ZIP+4. Output `ParsedAddress`: `house`, `streetCompact`, `city`, `state`, `zip5`, `zip4` (ignored for matching), `unitKey`, `isPoBox`, `hasHouse`.

| Step | Rule |
|---|---|
| Clean | Upper-case; remove `. , ' "`; `#` becomes a spaced token; other non-`A-Z0-9-/ ` characters become spaces; collapse whitespace |
| PO Box | Line 1 starting `PO BOX`, `P O BOX`, `POST OFFICE BOX`, `RR `, `RURAL ROUTE`, `HC ` → `isPoBox` (not checked) |
| House | Regex `^(\d+)([A-Z])?(?:-(\d+)([A-Z])?)?(?: (\d)/(\d))?` — leading zeros stripped; supports `12A`, `12-14`, `12 1/2` |
| Unit designators | `STE`, `SUITE`, `UNIT`, `APT`, `APARTMENT`, `RM`, `ROOM`, `NO`, `SPC`, `SPACE`, `#` → `UNIT`; `FL`/`FLOOR`; `BLDG`/`BUILDING`; `DEPT`; `LOWR`; `UPPR`. `2nd Floor` style (ordinal + floor) → `FL:n` |
| Line 2 | A designator-led value is parsed as units; a short (≤ 6 chars) value containing a digit becomes `UNIT:` + value; anything else becomes `OTHER:` + text |
| Unit value | Digits-only values lose leading zeros; others keep letters/digits only (`105A`) |
| Unit key | All units sorted and joined with `|` — order-independent |
| Street | Directionals shortened (`NORTH`→`N` … `SOUTHWEST`→`SW`); the street-type suffix abbreviated (`STREET`→`ST`, `AVENUE`/`AV`→`AVE`, `ROAD`→`RD`, `DRIVE`→`DR`, `BOULEVARD`→`BLVD`, `LANE`→`LN`, `COURT`→`CT`, `PLACE`→`PL`, `PARKWAY`/`PKY`→`PKWY`, `HIGHWAY`→`HWY`, `CIRCLE`→`CIR`, `TERRACE`→`TER`, `SQUARE`→`SQ`, `TURNPIKE`→`TPKE`, `TRAIL`→`TRL`, `PLAZA`→`PLZ`, `CENTER`/`CENTRE`→`CTR`); if the final token is a short directional the suffix is the token before it; hyphens removed and tokens joined |
| City | Letters and spaces only |
| State | Full name or code mapped to the 2-letter code |
| ZIP | First 5 digits; ZIP+4 captured but ignored |

`canonicalKey(npi)` = `npi | house | streetCompact | city | state | zip5 | unitKey`.

`stateName(code)` returns the full name for DE, MD, NJ, PA (used when copying values back into the OmniScript state field).

### 6.2 Gates

A candidate is only scored when **all** gates pass:

1. Entered and existing address both have a house number, and the **house numbers are equal**.
2. **State** equal.
3. **ZIP5** equal.
4. Existing address is not a PO Box.

A candidate that fails a gate scores 0 and is classed "Other" with reason "Different address".

### 6.3 Classification

Let `score = calculateSimilarity(entered.streetCompact, existing.streetCompact)` (Dice, same function as §4.5, unthresholded).

| Class | Rule | Match % | Reasons |
|---|---|---|---|
| **Confirmed** | gates pass **and** street equal **and** city equal (entered city non-blank) **and** unit key equal | 100 | "Same NPI, street number, street, city, state and ZIP" |
| **Probable** | gates pass and not Confirmed, and (score ≥ 80, **or** street equal but unit differs, **or** street equal but city differs) | `min(score, 99)` | suite reason / "City differs" / "Street is similar (n%)" |
| **Other** | everything else | score if gates passed, else none | "Different address" |

Suite reasons: "Suite missing on the entered address", "Suite missing on the existing location", or "Street matches exactly; suite differs (*x* vs *y*)".

A row with an unresolved or missing current address is classed Other with reason "Current address could not be determined" or "No current address".

> **FR-L-01** House number is a hard gate: a different building is never the same location.
> **FR-L-02** Confirmed requires the unit to match; the same street with a different suite is Probable, never Confirmed.
> **FR-L-03** `blocksNext` is true **only** for a Confirmed match that is **reusable**.

### 6.4 "Current address" resolution

A facility's current address is chosen from its `Location` child `Address` rows. An address is **current** only if: it belongs to the facility's location; is active; is not an error record; its address type includes `Primary` or `Practice`; effective-from is not in the future; and effective-to is empty or not in the past.

Resolution order:

1. If the facility's **main address** is current → use it. If other current child addresses have a **different canonical key**, set `multipleDistinct` (the location is **not reusable**: "More than one current address on record — select it from the Group step").
2. Else if exactly one distinct current child key → use it.
3. Else if more than one distinct key → `ambiguous` ("Current address could not be determined").
4. Else no current address ("No current address").

### 6.5 Reuse eligibility (can the specialist use this existing location?)

Evaluated in order; the first failing rule supplies the reason:

| Order | Condition | Reason |
|---|---|---|
| 1 | Facility already selected on another row of this request | "Already on this request" |
| 2 | No existing group selected | "A new group has no location to reuse" |
| 3 | Facility belongs to a different group | "Belongs to another group: *group name*" |
| 4 | Facility NPI ≠ the group's NPI | "Facility NPI does not match the group NPI" |
| 5 | Delegated location | "Delegated location — not available for this request" |
| 6 | Classification = `Facility` | "Facility classification — select it from the Group step" |
| 7 | Status is Denied | "Denied location — reapply from the Group step" |
| 8 | Multiple distinct current addresses | multi-address reason |
| 9 | No / ambiguous current address | "No current address" / "Current address could not be determined" |

Location status label: Active if `PRM_Active__c`; else Pending if `PRM_Pending__c`; else **Denied**.

### 6.6 Overall status of a row check

| Status | Meaning | Blocks Next? |
|---|---|---|
| `IDLE_INCOMPLETE` | NPI not 10 digits, or no house number, state or ZIP5 | no |
| `IDLE_PO_BOX` | PO Box address — not checked | no |
| `CLEAR` | nothing Confirmed/Probable (also when the NPI is unknown) | no |
| `PROBABLE` | at least one Probable | no (advisory) |
| `CONFIRMED` | a reusable Confirmed exists | **yes** — message "This location already exists for this NPI and group. Use the existing location or change the address." |
| `CONFIRMED_NOT_REUSABLE` | Confirmed exists but none reusable | no — message "A matching location exists but can't be used for this group. Review it before continuing." |
| `ERROR` | exception | no (**fail open**) — "We couldn't check for existing locations. You can continue, but a duplicate may still be created." |

> **FR-L-04** Probable location matches are **advisory** and never block.
> **FR-L-05** A Confirmed-but-not-reusable location warns but does not block.

### 6.7 In-submission duplicate notice

If another row **in the same submission** (no facility Id yet — i.e. a brand-new address) has the same canonical key and NPI as the entered row, the response carries `inSubmissionDuplicateOf` = that row's label. Rows that already chose an existing facility add that facility to `usedFacilityIds` instead.

### 6.8 Candidate retrieval and slicing (performance design)

The check does **not** load every facility on an NPI (an NPI can have hundreds of locations).

| Set | Query | Cap |
|---|---|---|
| **Slice** | Practice-Location facilities on the NPI that are active (or inactive with no effective-to), non-error, whose main address is in the entered **ZIP5** and whose Line 1 matches `{house} %`, **or** whose main address is missing/inactive | 1,000 (`SLICE_LIMIT` 1,001 − 1) |
| **Others (count)** | Same-NPI facilities with an active main address **outside** the slice | counts up to 2,000 (`OTHER_LIMIT` 2,001 − 1; `otherCountCapped` when reached) |
| **Group pool** (typeahead) | All Practice Locations of the selected group on the NPI | 2,000 (`GROUP_POOL_LIMIT`) |

When a cap is reached the response sets `poolTruncated` (and the UI says so). All ordering is by `Id` so truncation is stable.

### 6.9 Result ordering

Class (Confirmed, Probable, Other) → higher match % → reusable first → same group first → status (Active, Pending, Denied) → earlier effective-from → Id.

### 6.10 "View all" paging

Cursor-based, two phases:

- `S:{offset}` — pages through the already-classified in-slice "Other" rows.
- `O:{lastId}` — then pages by Id through the outside-slice facilities, classifying each page on demand.

Page size default 25, max 50. `hasMore` is true while the slice has rows left, the outside count is positive, or the count was capped.

### 6.11 Address Line 1 typeahead scoring (`searchGroupLocations`)

Lists the **selected group's** current Practice Locations on the row/group NPI as whole locations (status `IDLE_NO_GROUP` when no existing group is selected or the NPI is not 10 digits).

| Item | Rule |
|---|---|
| Query active | Typed text ≥ `MIN_QUERY_LENGTH` (2) after cleaning |
| Empty query | Browse mode: up to **50** options, Active first, then primary |
| Typed query | Up to **20** options |
| Score | max of: Dice(typed compact, existing compact **without** city), Dice(typed compact, existing compact **with** city), and token-prefix coverage `100 × (typed tokens with a prefix hit) ÷ typed tokens` |
| House mismatch | If a house number was typed and differs, score is **capped at 50** (`HOUSE_MISMATCH_CAP`). While *only* the house number is typed, an existing house that merely *starts with* it is not a mismatch |
| Minimum | Options scoring below **40** (`MIN_TYPED_SCORE`) are dropped |
| Ordering | score desc, Active first, primary first, location number, Id |

> **FR-L-06** The typeahead returns whole locations (not individual addresses) and marks each `selectable` using the same reuse rules as §6.5.

### 6.12 Building the selection (`buildLocationSelection`)

When the specialist chooses an existing location, the service re-reads the facility and **re-validates** reuse (so a stale list cannot select an unusable location; error text "This location can no longer be used. The results were refreshed."). It returns three value maps that the LWC writes into the OmniScript:

- `addressRowValues` — for a **primary** row: `PrimaryOfficeAddressLine1/2/City/State/Country/Zip/ZipFour/Phone/PhoneExtension/Fax`, `PrimaryPracticeName`, `PrimaryPracticeNameReadOnly`, `DoingBusinessAsName`, `newPracticeLocationForExistingGroup=false`, plus `FacilityId`, `AccountId`. For an **additional** row: `IsAdditionalAddressSelected`, `AdditionalAddress*` (Line1/2, City, State, StateCode, County, Zip, ZipPlusFour, Phone, PhoneExtension, Fax, NPI), `AdditionalGroup`, `AdditionalAddressPracticeName`, `AdditionalAddrPracticeNameReadOnly`, `FacilityId`, `AccountId`.
- `groupBlockValues` — `ExistingGroupSelected=true`, `IsDeniedPrimaryLocation=false`.
- `groupInformationValues` — `ExistingGroupSelected`, `newPracLoc=false`, `IsPrimaryPracticeSelected`, `IsDeniedPrimaryLocation=false`, and `PrimaryFacilityDetails[]` (one facility-details map: `FacilityId`, `LocationId`, `Name`, `AccountName`, `PracticeNameFormula`, address parts, phone/fax, `PrimaryPractice`, `PLNumber`, `FullAddress`, `IsDenied=false`, `ExistingAddAddressSelected=true`).

---

## 7. Location check — service contracts, panels and typeahead

### 7.1 Entry points on `PRM_LocationDuplicateMatchService`

| Method | Purpose | Returns |
|---|---|---|
| `findSimilarLocations(LocationMatchRequest)` | Screen-time check of one address row | `LocationMatchResponse` |
| `viewAllLocations(LocationMatchRequest)` | Page the remaining same-NPI locations | `LocationPageResponse` |
| `buildLocationSelection(LocationMatchRequest)` | Server-built hand-off for a chosen existing location | `LocationSelectionResponse` |
| `searchGroupLocations(LocationMatchRequest)` | Typeahead options for the selected group | `GroupLocationSearchResponse` |

All run `USER_MODE` through `PRM_LocationCandidateSelector` and are `@AuraEnabled`.

### 7.2 Data contracts

**`LocationMatchRequest`**: `rowKey`, `rowType` (`PRIMARY` or additional), `groupIndex`, `additionalIndex`, `npi`, `groupNpi`, `selectedGroupId`, `line1`, `line2`, `city`, `state`, `zip`, `zip4`, `otherRows[]` (`facilityId`, `label`, `npi`, `line1`, `line2`, `city`, `state`, `zip`), `clientSequence`, `pageSize`, `cursor`, `facilityId`, `query`.

**`LocationMatchResponse`**: `status` (§6.6), `blocksNext`, `message`, `confirmed[]`, `probable[]` (max **5**, `MAX_PROBABLE`), `probableTotalCount`, `otherCount`, `otherCountCapped`, `hasViewAll`, `poolTruncated`, `inSubmissionDuplicateOf`, `requestFingerprint`, `resultFingerprint`, `clientSequence`.

**`LocationCandidate`**: `facilityId`, `practiceName`, `locationNumber`, `groupName`, `npi`, `status`/`statusLabel`, `classification`, `matchPercent`, `reasons[]`, `canUseExisting` (true only for a reusable **Confirmed**), `notReusableReason`, `addressSummary`, `comparison[]` (`field`, `entered`, `existing`, `same` for Street, Line 2, City, State, ZIP, Phone), and for typeahead options `isPrimary`, `selectable`, `fullAddress`, `line1`, `line2`, `city`, `state`, `zip`.

`clientSequence` echoes back so the panel ignores out-of-order responses (stale-response guard).

### 7.3 Panel behaviour — `prmSimilarLocationsPanel`

Debounce **400 ms**, timeout **8 s**, page size 25.

| Status | Blocks Next? | Message |
|---|---|---|
| `idle` | no | — |
| `incomplete` | no | "Enter the NPI, street number and street, state and ZIP to check for existing locations." |
| `poBox` | no | "PO Box addresses are not checked for duplicates." |
| `searching` | **yes** | "Checking for existing locations…" |
| `clear` | no | — |
| `probable` | no | advisory cards |
| `confirmedBlock` | **yes** | "This location already exists for this NPI and group. Use the existing location or change the address." |
| `confirmedAdvisory` | no | not-reusable warning |
| `error` | no (**fail open**) | "We couldn't check for existing locations. You can continue, but a duplicate may still be created." |

Each card shows the class badge, status pill (Active / Pending / Denied), the reasons, and a **comparison table** (entered vs existing, highlighting differences). "Use this location" calls `buildLocationSelection` and writes the returned maps via `omniApplyCallResp`. Row read/write helpers are shared with the typeahead in `prmLocationRowUtils`.

### 7.4 Typeahead behaviour — `prmLocationAddressTypeahead`

Extends `OmniscriptBaseMixin(OmniscriptText)` on Address Line 1. Debounce **300 ms**, timeout **8 s**. Calls `searchGroupLocations`; shows the group's existing locations; choosing one calls `buildLocationSelection` and applies the same value maps as the panel. An **"Add new location"** option (`add-new`) keeps typed text as a new address. Implements `checkValidity`/`reportValidity` for OmniScript.

### 7.5 `prmLocationRowUtils` (pure helpers)

`parseLocationPath` (extracts `GroupAddressBlock|n` and `AdditionalAddress|n` indexes; defaults to 1; primary when there is no additional segment), `asArray`, `isTrue`, `digitsOnly`, `line1Key` (`PrimaryOfficeAddressLine1` vs `AdditionalAddressLine1`), `readGroups`, `readGroupInfo`, and row read/apply helpers. Shared so both components interpret the OmniScript JSON identically.

---

## 8. OmniScript integration contract

### 8.1 Group step (`PractionerGroup` → `GroupInformation` block)

| Direction | Key | Notes |
|---|---|---|
| Read | `GroupTaxId`, `GroupNPI` | row-level inputs |
| Read | `GroupTypeAhead-Block:GroupTypeAhead` | typed name |
| Read | `GroupTypeAhead-Block:ExistingGroupId` | set once an existing group is chosen |
| Write (on "Use this group") | `GroupTypeAhead`, `AccountName`, `ExistingGroupId`, `TINID`, `CaseManagerId`, `CaseManagerNumber`, `PNC`, `Pending`, `IsActive`; non-PNC also `ExistingGroupIsActive`, `ExistingGroupEffFrom` | produced by `selectionPayload`, mirroring the type-ahead TINID rule |
| Write (state) | `SimilarGroups` (`review`, `requestFingerprint`, `probableFingerprint`, status) | read back by the submit guard |

### 8.2 Address step (`PractitionerAddress` → `GroupAddressBlock` / `AdditionalAddress`)

Reads Line 1/2, city, state, ZIP/ZIP+4, NPI, group NPI, selected group Id and the other rows' state (to compute `otherRows`). Writes the maps in §6.12.

### 8.3 Submit Integration Procedure

Remote Action class `PRM_DuplicateMatchService`, method `checkDuplicateGroups`. Input must carry `PractionerGroup.GroupInformation`. The IP must **stop on `blocked = true`** and surface `errorMessage` / `blockedRows`.

---

## 9. Security and sharing model

| Concern | Decision |
|---|---|
| Sharing | All service/selector classes are `with sharing` or `inherited sharing`; pure logic is `inherited sharing` |
| Screen reads | `AccessLevel.USER_MODE` — object and field security of the signed-in specialist is enforced |
| Submit guard reads | `AccessLevel.SYSTEM_MODE` — the "no duplicates" guarantee must not depend on what the submitter can see |
| Source System ID collision check | Always **system mode** and across all record types and error states, because the database unique index ignores sharing and would otherwise fail the later insert |
| DML | None on the screen path. Only `PRM_ExceptionLogger` writes |
| Logged payload | Errors log row number / source flow or a request fingerprint, **not** the OmniScript payload |
| SOQL injection | All dynamic SOQL uses bind variables via `Database.queryWithBinds`; the only concatenated tokens are constants and numeric limits |
| Class access | Granted through the credentialing permission set (the repository's source org grants `PRM_DuplicateMatchService` and `PRM_LocationDuplicateMatchService` there). `PRM_DuplicateSubmitGuard` is reached only through `PRM_DuplicateMatchService.call()` |
| Data exposure on cards | `display` includes vendor number, Tax ID, status, creator name and creation date. **Confirm with the business that creator name on the card is acceptable** (open question OQ-6) |

---

## 10. Failure policy and logging

| Path | Policy | Rationale |
|---|---|---|
| Group check, screen | **Fail open.** Status `error`, specialist continues, message says it will be checked at submit | A transient failure must not stop credentialing work |
| Group check, submit | **Fail closed.** Returned as `blocked` with `technicalFailure` | Prevents silent duplicate creation |
| Location check, screen | **Fail open.** Status `ERROR` with an explicit warning that a duplicate may still be created | No submit-time location guard exists (see §13) |
| Typeahead | Non-blocking error "Couldn't load existing locations" | Optional convenience |
| Stale selection | `buildLocationSelection` re-validates and refuses with "This location can no longer be used. The results were refreshed." | Lists can go stale |
| Client timeout | 8 s → treated as `error` (fail open) | Responsiveness |
| Logging | `PRM_ExceptionLogger.logException` with process name, stack trace, message, row number/source flow or request fingerprint | Reuse the org logger |

---

## 11. Performance, limits and governor budget

| Concern | Design |
|---|---|
| Queries per group check | A fixed handful: EIN identifiers, vendor Accounts in pool, NPI lookup, facilities by NPI, display query for the cards actually shown (all Confirmed plus at most 5 Probable). **Independent of row count when batched** (`classifyRows` takes many rows). Tested at 200 rows with bounded query count |
| Pool size | Bounded by the number of Accounts sharing one Tax ID |
| Pre-filter | Exact length pre-filter skips bigram construction for names that cannot reach 80 |
| Probable cards | Cap 5; full count still returned |
| View all | Keyset paging, 25 default / 50 max |
| Location slice | ZIP5 + house-prefix filter; 1,000-row cap; others counted to 2,000 |
| Typeahead pool | 2,000 cap; result cap 20 (typed) / 50 (browse) |
| Client | 300–400 ms debounce, `clientSequence` stale-response guard, 8 s timeout |
| CPU | Dice is O(len) per pair; pool sizes are small. **Large-pool timing target was not measured in this repo** (the epic carries a +2-day contingency if it misses) |

> **NFR-01** The screen check should return within the client timeout (8 s); target typical latency well under 2 s *(proposed — not measured)*.
> **NFR-02** Queries must not scale with the number of candidates shown.

---

## 12. Test strategy and current coverage

### 12.1 Apex (`*Test.cls`)

| Class | Test methods | What they prove |
|---|---|---|
| `PRM_DuplicateMatchNormalizerTest` | 21 | Exact-name rules (case, punctuation, `&`, apostrophes, NBSP/line breaks, accents, null, suffix kept); core rules (trailing suffixes, last-token kept); SSID name part; score at floored 80 accepted / 79 rejected; length pre-filter; blank/single-character input; repeated-bigram counting; digits; both fingerprints (order independence, score sensitivity) |
| `PRM_DuplicateMatchServiceTest` | 28 | Confirmed (normalized and original-registered name), Probable (suffix and fuzzy), terminated not reusable, no-TIN, administrative excluded, PNC rules and payload, clear with different-count, invalid input, query failure, keyset paging of View all; **guard**: allows unique, blocks Confirmed/terminated/unreviewed Probable, accepts current review, blocks stale/unknown-reason/`Other`-without-comment, blocks in-submission duplicates and SSID collision, invalid rows, skips existing-group rows, **200 rows with bounded queries**, technical failure, unknown action |
| `PRM_AddressMatchNormalizerTest` | 4 (3 distinct scenarios) | Avenue/Ave and punctuation share one street; house, suite and PO Box stay distinct; different house numbers never share a key |
| `PRM_LocationDuplicateMatchServiceTest` | 16 | Avenue vs stored abbreviation blocks; different house does not confirm; PO Box / incomplete do not query; use-location returns the existing address; primary-row selection copies the office address; View all paging; same address on another row is called out; unknown NPI / missing facility do not block; typeahead empty-query browse with primary first, partial-street ranking, house-mismatch cap, location used on another row is not selectable, no selected group idles, pool > 2,000 truncates; selector failure fails open |

`PRM_DuplicateSubmitGuard`, `PRM_DuplicateCandidateSelector` and `PRM_LocationCandidateSelector` are exercised through the service tests.

> **Not run in this repository.** The Apex tests require the host org's data model (`PRM_TestDataFactory`, `PRM_GlobalConstant`, the PRM custom fields, Health Cloud/Provider Network objects). They were written and last run in the source org; re-run them after any deployment (`sf apex run test -n PRM_DuplicateMatchServiceTest -n PRM_DuplicateMatchNormalizerTest -n PRM_AddressMatchNormalizerTest -n PRM_LocationDuplicateMatchServiceTest -r human -c -w 20`). Record the coverage figure when re-run — it was not captured for this document.

### 12.2 LWC Jest (run from this repository)

| Suite | Tests |
|---|---|
| `prmSimilarRecordsPanel` | 27 |
| `prmSimilarLocationsPanel` | 7 |
| `prmLocationAddressTypeahead` | 12 |
| **Total** | **46 — all passing** (`npm install && npm test`, verified 11 Dec 2026) |

The suites virtual-mock the OmniStudio modules and Apex imports, so they run standalone.

### 12.3 Replay evidence

`scripts/apex/duplicateGroupExplainerReplay.apex` replays seven QA names through the deployed service and prints outcomes only. In this repository its Tax ID and NPI inputs are **masked** (see README); fill them from your own secure source before running. Results (10 Nov 2026) are summarised in §19.

### 12.4 Test gaps *(candidates for stories)*

- Boundary cases of the Source System ID rule (stored Tax ID prefix differing, names containing hyphens) should be reviewed for explicit test coverage.
- No performance test with a realistic large pool (thousands of Accounts under one Tax ID).
- No accessibility test (keyboard, screen-reader announcement of status changes) — US-10 in the epic.
- No end-to-end (OmniScript-hosted) test: the panels are tested in isolation with mocks.
- `PRM_DuplicateSubmitGuard` has no dedicated test class (covered by the service test).

---

## 13. Deployment state and known gaps

As of the 10 Nov 2026 activation check:

| Item | State |
|---|---|
| Apex and LWC | **Deployed to QA** |
| Active PAR form (`PRM/PractitionerParticipationForm/English`, QA version 118) | **References none of the panels.** Specialists do not see the check |
| Active submit Integration Procedure (version 31) | **Does not call `checkDuplicateGroups`** |
| Demo | Worked on POC copies of the PAR OmniScripts (created by API; the designer cannot open a copy without a compiled definition — production versions must be built through the OmniStudio designer) |
| Other forms (Add Additional Groups, Off-Cycle, Delegated Practitioner Creation, Ancillary) | Not integrated |
| Permission set | Class access granted in the source org's credentialing permission set |

**Decision of 11 Nov 2026 (epic):** the first production release is a **screen guard only**. The submit-time guard that exists in this code is therefore **out of the epic's first release** and a follow-on item, and the stated limitation is that a duplicate can still be created when the check fails open, through another channel (data loads, MuleSoft, the standalone Add Location action), or when two specialists submit at the same moment.

---

## 14. Design-versus-built drift

| Topic | Original design | Developer POC spec | **As built** |
|---|---|---|---|
| Similarity cut | 85% | 85% hard-coded | **80** (hard-coded; epic wants it in `PRM_Constant__mdt`) |
| Classes | Confirmed · Probable · **Related** · **Insufficient** | Confirmed · Probable | Confirmed · Probable · **Different** (or dropped) |
| Below the cut | Related for any same-Tax-ID record | Different only with same Tax ID + NPI | Different if same NPI, else not shown |
| Match weights metadata | proposed | excluded | not built |
| Decision record / audit object | proposed | excluded | not built (review lives only in the form data) |
| Cross-Tax-ID name search | proposed | excluded | not built (pool is always one Tax ID) |
| Location: same group + NPI + address, **different practice name** | — | — | Built as **Confirmed** (practice name is not compared). The epic (CQ-3) says this should be **Probable** — **drift to resolve** |
| Submit guard | in design | in POC | built, but excluded from epic scope (§13) |

When the design documents in `docs/design-history/` disagree with this document, this document reflects the code; the history documents show the intent and are kept for context.

---

## 15. Risks, limitations and open questions

### 15.1 Known algorithmic limitations (from the 10 Nov 2026 audit — no defects found; these are gaps in what the core treats as "the same")

| # | Case | Effect |
|---|---|---|
| 1 | One distinctive word or digit differs (`Riverside Pediatrics Group 1` vs `2` = 95; `North`/`South Bay Pediatric Associates` = 88; `Radiology`/`Cardiology` = 84) | **False Probable** — sister practices clear 80 |
| 2 | Abbreviations (`Univ Physicians Ctr` vs `University Physicians Center` = 63; `Northeast Ortho Assoc` = 73) | **Missed** — real duplicates fall below 80 |
| 3 | Accents (`Clínica José` vs `Clinica Jose` = 70) | **Missed** |
| 4 | `dba` trade names (`Riverside Health LLC dba Sunrise Pediatrics` vs `Riverside Health LLC` = 54) | **Missed** |
| 5 | Long-form suffixes (`A Professional Corporation` = 68) and spaced letters (`P. C.`, `L. L. C.`) | Suffix not stripped; cores not equal |
| 6 | Missing suffix words (`sc`, `lc`, `md`, …) | Not stripped |
| 7 | Equal cores with different suffixes (`LLC` vs `Inc`) | Probable at 100, not Confirmed (product decision pending) |

Scores in this table came from a Python port of the Apex logic and need re-checking in Apex.

### 15.2 Improvement backlog (proposed, **not built**)

| # | Change | Where | Risk |
|---|---|---|---|
| 1 | **Number veto:** if both names contain digits and the digits differ, return no score | `scoreIfSimilar` | Low |
| 2 | **Richer core:** fold accents, drop `and` and a leading `the`, join spaced single letters, expand a short abbreviation list (`st`, `ctr`, `assoc`, `univ`, `ortho`, `med`, `grp`, `svcs`, `hosp`) — core only, exact name unchanged | `normalizeCoreName` | Medium (`st` may mean street; apply only as first word) |
| 3 | **More suffix words:** `lc`, `sc`, `plc`, `psc`, `ps`, `apc`, `lllp`, `limited`, `chartered`, `chtd`, and the phrases "a professional corporation", "professional association" | `LEGAL_SUFFIXES` | Low |
| 4 | **Trade names:** split on `dba`, `d b a`, "doing business as"; score each side and keep the best; test each side for exact equality too | `classifyCandidate` | Medium (can add Confirmed hits) |
| 5 | **"Differs by" hint** on the card (e.g. "North → South") | panel + response | Low (no score change) |
| 6 | **Regression tests** — one assertion per illustrative case so a rule change shows as a score change | `PRM_DuplicateMatchNormalizerTest` | Low |

Recommendation recorded in the audit: **keep 80** — changes 1 and 2 fix more than moving the threshold either way.

### 15.3 Open questions

| ID | Question | Owner |
|---|---|---|
| OQ-1 | Should equal cores with different suffixes (`LLC` vs `Inc`) become **Confirmed**? | Business / Product Owner |
| OQ-2 | Keep the 80 floor and move it to `PRM_Constant__mdt`? | Product Owner |
| OQ-3 | Location with the same address and a different practice name: Confirmed (built) or Probable (CQ-3)? | Product Owner |
| OQ-4 | Is a submit-time guard in or out of the first release? (epic says out; code has it) | Product Owner |
| OQ-5 | Add the same checks to the other forms (Add Additional Groups, Off-Cycle, Delegated, Ancillary)? In what order? | Product Owner |
| OQ-6 | Is creator name on the card acceptable for all specialist profiles? | Business / Security |
| OQ-7 | What is the production-scale pool size and p95 latency? (never measured) | Engineering |
| OQ-8 | Should "Not a duplicate" decisions be audited (decision-log object)? Epic says no | Business / Compliance |

### 15.4 Risks

| Risk | Mitigation |
|---|---|
| A duplicate can still be created when the check fails open or through another channel | Stated limitation; submit guard and other-channel enforcement are follow-on items |
| False Probable fatigue trains specialists to click "Not a duplicate" | Improvements 1–3; measure review-reason distribution after rollout |
| Panels are OmniStudio-hosted; POC copies were created by API and have no compiled definition | Rebuild versions through the designer (epic US-10) |
| Reliance on org-specific fields (`PRM_*`) | Document in §17.2; this repository is an extract, not a standalone package |

---

## 16. Requirements catalogue and story-seed backlog

### 16.1 Functional requirement index

**Group check**

| ID | Requirement | §|
|---|---|---|
| FR-G-01 | Candidate pool = vendor Accounts sharing the typed Tax ID | 4.1 |
| FR-G-02 | Invalid rows are not checked on screen and are blocked at submit | 4.2 |
| FR-G-03 | Deterministic name normalization (exact and core) | 4.3 |
| FR-G-04 | Source-System-ID name-part rule yields Confirmed after rename | 4.4 |
| FR-G-05 | Probable threshold 80, floored integer Dice | 4.5 |
| FR-G-06 | NPI is a reason and sort key only | 4.6 |
| FR-G-07 | Confirmed is strict | 4.6 |
| FR-G-08 | No override for a reusable Confirmed | 4.6 |
| FR-G-09 | Review valid only while both fingerprints match | 4.11 |
| FR-G-10 | View all: server-side recompute, keyset paging | 5.2 |
| FR-G-11 | Confirmed / unreviewed Probable holds the row | 5.3 |
| FR-G-12 | Screen fails open | 5.3 |
| FR-G-13 | Terminated notice text | 5.3 |
| FR-G-14 | Guard blocks before any record is created | 5.4 |
| FR-G-15 | Guard fails closed | 5.4 |

**Location check**

| ID | Requirement | § |
|---|---|---|
| FR-L-01 | House number is a hard gate | 6.3 |
| FR-L-02 | Same street, different suite is Probable | 6.3 |
| FR-L-03 | Only a reusable Confirmed blocks Next | 6.3 |
| FR-L-04 | Probable is advisory | 6.6 |
| FR-L-05 | Confirmed-not-reusable warns, never blocks | 6.6 |
| FR-L-06 | Typeahead returns whole locations with selectable flag | 6.11 |
| FR-L-07 | Selection is re-validated server-side before values are applied | 6.12 |
| FR-L-08 | Same address on another row in the submission is called out | 6.7 |
| FR-L-09 | PO Box and incomplete addresses are not checked | 6.6 |
| FR-L-10 | Pool/slice truncation is reported to the user | 6.8 |

**Non-functional**

| ID | Requirement |
|---|---|
| NFR-01 | Screen check responds inside the 8 s client timeout *(target well under 2 s, proposed)* |
| NFR-02 | Query count independent of candidates shown; bulk-safe at 200 rows |
| NFR-03 | Screen path read-only; only logging writes |
| NFR-04 | USER_MODE on screen; SYSTEM_MODE only for the submit guard and SSID collision |
| NFR-05 | ≥ 85% Apex coverage (org standard; **current figure not captured**) |
| NFR-06 | Accessible: keyboard operable, status changes announced *(epic US-10; not verified)* |
| NFR-07 | Match threshold configurable without a deploy *(epic decision; not built)* |

### 16.2 Story-seed backlog

Source: the 11 Nov 2026 epic "Duplicate Prevention Screen Guard" (10 stories, 166 points / 51.0 developer-days, worst case ≈ 55.5), reconciled with what is built. The epic, features and full stories are in [`docs/backlog/`](../backlog/README.md); the table below is the dependency-ordered seed. **Persona for every story: Credentialing Specialist** (Ancillary Cred Specialist for US-9).

| Seed | Title | Depends on | Built today? | Remaining work (from the code and this design) |
|---|---|---|---|---|
| US-1 | Shared matching hardening (read-only Apex) | — | Mostly built | Move threshold to metadata (NFR-07); resolve OQ-3; add improvement items 1–3 if approved (§15.2); large-pool timing test (OQ-7); `PRM_Constant__mdt` row; test gaps §12.4 |
| US-2 | Similar groups panel on the live PAR form | US-1 | Panel built; **not wired** | Build a new version of the PAR OmniScript in the designer that hosts `prmSimilarRecordsPanel`; confirm payload (epic Gate 3); accessibility |
| US-3 | Similar locations panel on the PAR address form | US-1 | Panel built; **not wired** | Host `prmSimilarLocationsPanel` on the address step; row-key and `otherRows` wiring |
| US-4 | Address Line 1 typeahead on the PAR address form | US-3 | Component built; **not wired** | Replace Line 1 with `prmLocationAddressTypeahead`; hand-off verification |
| US-5 | Recheck locations after address standardization (conditional) | US-3 | Not built | Only if standardization rewrites addresses after entry (epic Gate 3) |
| US-6 | Add Additional Groups rollout | US-2, US-3, US-4 | Not built | Host the components on that form |
| US-7 | Off-Cycle Credentialing rollout | US-2, US-3, US-4 | Not built | Same |
| US-8 | Delegated Practitioner Creation rollout | US-2, US-3, US-4 | Not built | Same; Confirmed non-delegated location **warns only** on this host |
| US-9 | Ancillary rollout — "Similar providers" (group check only) | US-2 | Not built | Same; location check is a follow-on |
| US-10 | Release readiness | all | Not built | Accessibility, restricted-user testing, replay, production build via designer, rollback plan, POC clean-up, fail-open logging review |
| *(new)* US-11 | Submit-time guard wired into the submit IP | US-2 | Apex built; IP not wired | Decision OQ-4; add the Remote Action step; stop on `blocked` |
| *(new)* US-12 | Core improvements (number veto, richer core, suffixes, dba) | US-1 | Not built | §15.2 items 1–6 |
| *(new)* US-13 | Duplicate-prevention outside the screen (data loads, MuleSoft, Add Location action) | US-11 | Not built | Out of scope of the epic; candidate follow-on |

```mermaid
flowchart LR
  US1[US-1 Matching hardening] --> US2[US-2 Groups panel - PAR]
  US1 --> US3[US-3 Locations panel - PAR]
  US3 --> US4[US-4 Line 1 typeahead - PAR]
  US3 --> US5[US-5 Recheck after standardization - conditional]
  US2 --> US6[US-6 Add Additional Groups]
  US3 --> US6
  US4 --> US6
  US2 --> US7[US-7 Off-Cycle]
  US4 --> US7
  US2 --> US8[US-8 Delegated]
  US4 --> US8
  US2 --> US9[US-9 Ancillary - groups only]
  US6 --> US10[US-10 Release readiness]
  US7 --> US10
  US8 --> US10
  US9 --> US10
  US5 --> US10
  US2 --> US11[US-11 Submit guard wired]
  US1 --> US12[US-12 Core improvements]
```

### 16.3 Behavioural acceptance-criteria seeds (business language)

These are written in the Given / When / Then style the story template uses. Technical detail stays in this document, not in the criteria.

**Similar groups**

- *Given* a Credentialing Specialist has entered a Tax ID, NPI and group name, *when* an existing group under that Tax ID has the same name apart from punctuation, spacing or capitalisation, *then* the system tells them the group already exists, shows why it matched, and holds the row until they use the existing group.
- *Given* the existing group is terminated, *when* it is an exact match, *then* the row is still held, the card explains the group is not available for new requests, and there is no button to use it.
- *Given* a close but not exact name (at least 80% similar), *when* the specialist reviews the match, *then* they must either use the existing group or record that it is not a duplicate with a reason (and a comment when the reason is "Other") before continuing.
- *Given* the specialist recorded "Not a duplicate", *when* they later change the Tax ID, NPI or name, or a new similar group appears, *then* the earlier decision no longer counts and they must review again.
- *Given* the similar-group check cannot complete, *when* the specialist is on the Group step, *then* they can continue and are told the group will be checked again at submit.
- *Given* more than five similar groups exist, *when* the specialist views results, *then* they see the five closest and can open the full list in pages of 25.

**Submit guard** *(if approved — OQ-4)*

- *Given* a submission contains a group that already exists, *when* the specialist submits, *then* nothing is created and they are told which group row to fix.
- *Given* two groups in one submission have the same Tax ID and name, *when* they submit, *then* the submission is stopped and they are asked to keep one.

**Similar locations**

- *Given* the specialist has entered the NPI, street number and street, state and ZIP, *when* the same location already exists for that NPI and group (even written as "Ave" versus "Avenue"), *then* Next is blocked and they can use the existing location or change the address.
- *Given* the same street exists with a different suite, *when* the specialist enters the address, *then* the existing location is shown as a possible match and does not block them.
- *Given* the address is a PO Box, *when* it is entered, *then* no duplicate check is run and they are told so.
- *Given* the specialist picks an existing location, *when* it is no longer usable, *then* they are told the results were refreshed and nothing is changed on the form.

**Address Line 1 typeahead**

- *Given* an existing group is selected, *when* the specialist starts typing a street, *then* the group's existing locations on that NPI appear, best match first, and choosing one fills the row exactly as the existing selection does.

---

## 17. Component inventory and external dependencies

### 17.1 Components in this repository

| Component | Type | Lines (approx.) | Role |
|---|---|---|---|
| `PRM_DuplicateMatchNormalizer` | Apex (pure) | 182 | Name cleaning, core, Dice, SSID name part, fingerprints |
| `PRM_DuplicateCandidateSelector` | Apex (SOQL) | 169 | All group-check SOQL |
| `PRM_DuplicateMatchService` | Apex (`@AuraEnabled`, `Callable`) | 621 | Classification, screen entry points, Remote Action entry |
| `PRM_DuplicateSubmitGuard` | Apex | 162 | Submit-time group guard |
| `PRM_AddressMatchNormalizer` | Apex (pure) | 293 | Address parsing and canonical key |
| `PRM_LocationCandidateSelector` | Apex (SOQL) | 182 | All location-check SOQL; limits |
| `PRM_LocationDuplicateMatchService` | Apex (`@AuraEnabled`) | 1042 | Location classification, paging, selection, typeahead |
| `prmSimilarRecordsPanel` | LWC | — | Similar groups panel |
| `prmSimilarLocationsPanel` | LWC | — | Similar locations panel |
| `prmLocationAddressTypeahead` | LWC | — | Address Line 1 typeahead |
| `prmLocationRowUtils` | LWC (module) | — | Shared row helpers |
| 4 Apex test classes, 3 Jest suites | Tests | — | §12 |

### 17.2 External dependencies (not in this repository)

| Dependency | Used by | Needed for |
|---|---|---|
| `PRM_ExceptionLogger` | both services | Error logging |
| `PRM_RecordQueryServiceUtils.getAccountPncFromFacilities` | group service | PNC flag from facilities |
| `PRM_GlobalConstant` (`EIN`, vendor record type, administrative status) | group selector/service | Constants |
| `PRM_TestDataFactory` | Apex tests | Test data |
| OmniStudio runtime LWCs (`omnistudio/omniscriptBaseMixin`, `omniscriptTextBlock`, `omniscriptText`) | panels, typeahead | Hosting |
| Existing group type-ahead and its hand-off keys | group panel | Reuse hand-off parity |
| Standard / Health Cloud objects: `Account`, `Identifier`, `HealthcareProviderNpi`, `HealthcareFacility`, `Location`, `Address`, `IndividualApplication` | selectors | Data |
| Custom fields (`PRM_*`) on those objects, e.g. `PRM_Type__c`, `PRM_IsErrorRecord__c`, `PRM_ParticipationStatus__c`, `PRM_Pending__c`, `PRM_EffectiveFrom__c`/`To__c`, `PRM_NpiId__c`, `PRM_MainAddress__c`, `PRM_PracticeName__c`, `PRM_IsDelegated__c`, `PRM_PracticeClassification__c`, `PRM_AddressType__c` | selectors, services | Match inputs |
| Record types `PRM_Vendor` (Account), `PRM_PracticeLocation` and `PRM_NCPDP` (HealthcareFacility) | selectors | Filtering |

This repository is an **extract** for design and story-writing. It will not deploy standalone to a clean org.

---

## 18. Glossary

| Term | Meaning |
|---|---|
| **PAR** | Practitioner Participation (the form family) |
| **Group** | A vendor `Account` representing a practice group |
| **Tax ID / TIN / EIN** | 9-digit employer identifier; stored as an `Identifier` of type `EIN` |
| **NPI** | 10-digit National Provider Identifier; `HealthcareProviderNpi` |
| **Practice Location** | A `HealthcareFacility` with record type `PRM_PracticeLocation` |
| **Confirmed / Probable / Different** | Match classes (§4.6, §6.3) |
| **Core name** | Name without trailing legal-suffix words |
| **Dice score** | Sørensen–Dice coefficient on character pairs, floored percent |
| **Fingerprint** | SHA-256 over inputs/results, used to detect stale reviews |
| **PNC** | A request flow type with extra eligibility (facility PNC) |
| **SSID** | `HealthCloudGA__SourceSystemId__c`, written as `{TaxId}-{Name}` |
| **Fail open / closed** | Let the user continue on a technical failure / stop them |
| **View all** | Paged list of the remaining same-NPI records |
| **Slice** | The ZIP/house-filtered subset of an NPI's facilities that is fully classified |

---

## 19. Appendix — worked examples

Identifiers are omitted. Group names are QA sandbox data unless marked illustrative. Replay of 10 Nov 2026 through the deployed service.

### 19.1 Cleaning pipeline (unit-test names)

| Typed | Exact | Core |
|---|---|---|
| `ABC Health, L.L.C.` | `abc health llc` | `abc health` |
| `A&B Medical` | `a and b medical` | `a and b medical` |
| `North-East/Pediatrics` | `north east pediatrics` | `north east pediatrics` |
| `St. Mary’s Clinic` | `st marys clinic` | `st marys clinic` |

### 19.2 Score walk-through — "A&M Health Services LLC" vs "AM HEALTH SERVICES LLC"

- Typed core: `a and m health services` → compact `aandmhealthservices` → **18 pairs** (4 from "and").
- Existing core: `am health services` → compact `amhealthservices` → **15 pairs**.
- Shared pairs: **14**.
- `floor(200 × 14 ÷ (18 + 15)) = floor(2800 ÷ 33) = floor(84.8) = 84` → ≥ 80 → **Probable**.
- Length pre-filter check: `200 × min(18,15) = 3000 ≥ 80 × 33 = 2640` → pairs are built.

### 19.3 QA replay — seven names, four outcomes

| # | Typed (QA name) | Result | Why |
|---|---|---|---|
| 1 | `union general surgery.` | **Confirmed 100**, reusable | Only the period differs from `Union General Surgery` |
| 2 | `Biometrics, Inc.` | **Confirmed ×2** | Both existing groups clean to the same exact name |
| 3 | `East Bay Pediatric Adolescent Medicine Associates` | **Probable ×2** — `… Associates Inc` = 100 (equal cores), `… Pediatric & Adolescent …` = 96 | 43 shared pairs of 43 + 46 floors to 96; View all lists 2 |
| 4 | `Harbor Light Pediatrics LLC` | No card; nearest `East Bay … Inc` = **25** | Below 80; same-NPI groups listed in View all (2) |
| 5 | `A&M Health Services LLC` | **Probable 84** | §19.2; an error-record twin is skipped |
| 6 | `Incrementum Counseling` | **Confirmed 100**, now reusable | Was terminated on 5 Nov, active on 10 Nov |
| 7 | `Northstar Family Medicine LLC` | No card; nearest `PSHCMG Family Medicine Enola` = **60**; View all = **28** (25 + 3 on "Load more") | Shows paging at scale; first row 60%, second page starts at 22% |

### 19.4 Location examples

| Entered | Existing | Class | Why |
|---|---|---|---|
| `1945 Corlies Avenue`, same city/ZIP, no suite | `1945 Corlies Ave` | **Confirmed 100** (blocks Next) | `Avenue` = `AVE`; street, city and unit equal |
| `1945 Corlies Avenue` (no suite) | `1945 Corlies Ave Ste 453` | **Probable 99** | Street equal, unit differs — "Suite missing on the entered address" |
| `1100 E Hector St #105A` (same city and ZIP) | `1100 East Hector Street Suite 105A` | **Confirmed** | Directional, suffix and unit normalise identically |
| `1100 E Hector St Ste 105` | `… Ste 105A` | **Probable** | "Street matches exactly; suite differs (UNIT:105 vs UNIT:105A)" |
| `500 Main St` | `501 Main St` | **Other** | House number gate fails |
| `PO Box 12` | — | not checked | PO Box |

---

*End of document. Source of truth for behaviour is the code in `force-app/`. Prior design documents, the epic, story drafts, SOQL evidence (identifiers masked) and the explainer pages are under `docs/`.*
