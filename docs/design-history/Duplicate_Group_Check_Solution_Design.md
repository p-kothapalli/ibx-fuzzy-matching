# Duplicate Group Check — End-to-End Solution Design (POC)

| | |
|---|---|
| **Component** | Similar groups panel on the Group step (`prmSimilarRecordsPanel` + `PRM_DuplicateMatchService`) |
| **Date** | 2026-11-04 |
| **Status** | Draft for review — POC approved by the business for the QA sandbox |
| **POC target org** | QA sandbox (`[org-alias]`) |
| **POC host form** | PAR — `PRM/PractitionerParticipationForm/English` (active v118 in QA) |
| **Persona** | Credentialing Specialist |
| **Source documents** | [UX prototype](./Duplicate_Prevention_UX_Prototype.html) · [User-story epic](./Duplicate_Group_Prevention_User_Stories.md) · [UX design prompt v2](./Duplicate_Prevention_UX_Design_Prompt.md) · [SOQL evidence](../SOQL/2026-11-04_DuplicateGroupCheckDesign.md) |
| **Overlapping work** | [PAR Denied/Terminated record reuse](../PAR_DeniedTerminated_RecordReuse_User_Stories.md) — changes which ended groups the type-ahead offers; this design follows that rule automatically (§7.2.6) |

---

## 1. Executive summary

A Credentialing Specialist entering a group on the PAR Group step today can create a second Account for a
group that already exists, simply by typing its name slightly differently ("INC." instead of "INC", "&"
instead of "and", a stray leading space). The existing warning never fires for these cases, and the database
only rejects an exact repeat.

The POC adds a **Similar groups panel** under the group name. As the specialist types, it looks up existing
groups under the same Tax ID, compares names after normalizing punctuation, spacing and case, and explains
every match in plain language. A **confirmed** duplicate blocks the step until the specialist uses the
existing group. A **probable** duplicate requires an explicit, recorded decision. Before any record is
created at submit, the server **re-runs the same check** so the screen cannot be bypassed.

What the POC must prove, in order of risk:

1. The panel can live inside the repeating Group block, save its result per row, and gate **Next** for
   that row (§12, gates 1–2). Finding its own row is already a proven pattern in this repo.
2. "Use this group" can hand the existing group to the form exactly as the type-ahead does, so the
   downstream Group Selection modal and record creation behave identically (gate 3).
3. Matching is accurate on real QA data and runs within governor limits for the largest Tax IDs (gate 4).
4. The submit-time re-check stops a duplicate before any DML and shows the specialist a usable message
   (gate 5).

Estimated POC effort: **~20 engineer-days**, plus a 2-day contingency if the in-repeat placement fails and the
fallback is needed (§17).

### Why this matters — measured in QA on 2026-11-04

| Measure | Value |
|---|---|
| Duplicate groups (same Tax ID + same normalized name, excluding error and Administrative) | **1,585** groups, **1,821** extra Accounts |
| Accounts **created by a person on a form** when a matching group already existed | **768**, by 49 different creators |
| …of which an earlier twin is still **active** (could have been reused) | 694 (90%) |
| …of which every earlier twin is **inactive** (terminated case, §7.2.6) | 74 (10%) |
| …differing from the twin **only by whitespace** (fixable by TRIM alone) | 62 (8%) |
| …differing by punctuation, "&"/"and", or a mix | 706 (92%) |

The last two rows are the key design driver: trimming the typed name would fix only 8% of real duplicates.
Normalized matching is required. (QA is a sandbox copy; production counts will differ, but the shape of the
problem is the same.)

---

## 2. Problem and root cause

### 2.1 How a duplicate gets created today

```mermaid
flowchart TD
    A["Specialist types group name in the type-ahead<br/>(no existing group selected)"] --> B["PRMCreateGroupRecords DataRaptor builds<br/>Source System ID = TaxId + '-' + typed name<br/>(no trimming or normalization)"]
    B --> C{"Account Source System ID<br/>unique index"}
    C -- "identical ignoring case" --> D["Insert rejected — DUPLICATE_VALUE"]
    C -- "any difference in spacing or punctuation" --> E["Second Account created"]
    F["Existing check: PRM_ExistingAccountService<br/>exact Name = typed text, LIMIT 1"] -. "never matches a variant;<br/>throws when no row" .-> G["DuplicateAccountError validation<br/>stays hidden"]
```

### 2.2 Verified facts

| # | Fact | Evidence |
|---|---|---|
| F1 | The Source System ID is written as `CONCAT(GroupTaxId, "-", GroupTypeAhead)` when no existing group is selected, with no trim. | `PRMCreateGroupRecords_1.rpt-meta.xml` |
| F2 | `Account.HealthCloudGA__SourceSystemId__c` is External ID + Unique, **case-insensitive**. It blocks exact repeats only. | Field describe, QA |
| F3 | The existing check compares `Account.Name = :accName` exactly. SOQL equality ignores case but **not whitespace**: `' [individual-provider] LLC'` returns 0 rows; the exact name returns 2. | SOQL Q1 in the evidence file |
| F4 | The existing check assigns a single-row query (`Account accs = [... LIMIT 1]`). With no match, it throws `QueryException`, the catch logs it, and the duplicate flag stays false. | `PRM_ExistingAccountService.cls` |
| F5 | 20 vendor Accounts have a space directly after the Tax ID prefix; 18 have a trimmed twin. | SOQL Q3 |
| F6 | Tax ID pools can be very large: [tax-id] has 6,284 groups; 43 Tax IDs have more than 200. | SOQL Q4 |
| F7 | Of active vendor Source System IDs, 314,084 follow `TaxId-Name`, 96 `TaxId-NPI`, 54 other formats, 28 blank. | Bulk export analysis |
| F8 | Account OWD is Public Read/Write. User-mode and system-mode reads return the same Accounts. | Organization `DefaultAccountAccess = Edit` |

The screenshot example: `[individual-provider] LLC` (`[sf-id]`, SSID `[tax-id]-[individual-provider] LLC`,
2025-05-28) and its twin `[sf-id]` (SSID `[tax-id]- [individual-provider] LLC`, 2025-10-21). They
differ only by a space after the hyphen.

---

## 3. Scope

### 3.1 In the POC

| Area | Included |
|---|---|
| Host | PAR Group step only (`PractionerGroup` → `GroupInformation` repeat block) |
| Screen | `prmSimilarRecordsPanel` inside each group row; Next gate per row; "Use this group", "Compare", "Not a duplicate" |
| Matching | `PRM_DuplicateMatchService`, `PRM_DuplicateMatchNormalizer`, `PRM_DuplicateCandidateSelector`, `PRM_DuplicateMatchWeight__mdt` |
| Audit | `PRM_DuplicateDecision__c` (fields per epic US-3), `recordDecision`, `withdrawDecisions` |
| Server re-check | `RA_CheckDuplicateGroups` and `RA_ApplyDuplicateDecisions` in a new `PRM_CreateParFormRecords` version |
| Fix | US-1 — `PRM_ExistingAccountService` single-row query bug |
| Retire | `DuplicateAccountError` validation on the new PAR version |

### 3.2 Out of the POC (planned later)

- The other four hosts: Add Additional Groups, Off-Cycle, Delegated, Ancillary (epic US-6).
- Practice Location duplicate check (prototype tab 2).
- Database-level backstop on a normalized key (§10.5) — needs cleanup of the 1,585 existing groups first.
- Merging or retiring the existing 1,821 duplicate Accounts.
- Steward override of a Confirmed duplicate — the epic decided there is **no override**.

---

## 4. Key design decisions

| # | Decision | Rationale |
|---|---|---|
| D1 | **Confirmed** = same Tax ID **and** same normalized legal name (legal suffix kept). The name is compared against both `Account.Name` and the name part of the Source System ID. | It is the business definition of "same group". It is structural, so an equal normalized Source System ID is a special case of it, and a later rename on either field doesn't hide the match. |
| D2 | Classification is by **explicit rules**; the weighted score only **orders** results within a class. | A specialist must be told *why* something blocks. With the seed weights, the epic's score thresholds produce the same classes for same-Tax-ID cases (§7.2.5). |
| D3 | Normalization turns hyphens, slashes and other separators into **spaces** before collapsing whitespace, and deletes `. , ' ’`. | On QA data, it finds 1,585 duplicate groups against 1,484 for the epic's "delete all punctuation" rule and 1,210 for the prototype's key. The difference is names like "A-WARD" vs "A - WARD" (§7.3). |
| D4 | Candidates come from **Tax ID-anchored**, index-backed queries. Confirmed detection always scans the **full** Tax ID pool; only similarity scoring is narrowed for very large pools. | A block that can be bypassed for exactly the largest groups is not a block. Equality checks are cheap; bigram similarity is not. |
| D5 | "Use this group" builds its hand-off through the **same Apex the type-ahead uses** (`PRM_OmniUtils.getIdentifierMap` / `getAccountMap`). | Guarantees the panel only offers groups the type-ahead would offer, and writes the same keys (including `TINID`), so the DataRaptor doesn't treat the Tax ID as new. |
| D6 | A Confirmed match to a group that can't be reused (for example, terminated with an end date) **still blocks**, without a "Use" button, and says why. | An identical Source System ID would be rejected by the unique index anyway; allowing a variant would recreate the exact workaround that causes duplicates. Reuse of ended groups belongs to the Denied/Terminated reuse stories. |
| D7 | Screen check **fails open** on a technical error; the server re-check **fails closed** on a match. | The screen must not stop work when Apex times out. The re-check is the guarantee. |
| D8 | The panel's result is stored in **its own element node per row** (`SimilarGroups`), written with `omniUpdateDataJson`, rather than in a separate output node. | The engine already keys a repeated element's value by row, which removes a whole class of row-index bugs. The `outputnode` property is dropped. |
| D9 | The re-check runs **inside** `PRM_CreateParFormRecords`, before its first DML step, and is bulk across all group rows. | `PRM_CreateParFormRecords` is chainable; checking first guarantees nothing is written for a blocked submission. |
| D10 | Fix US-1 and retire `DuplicateAccountError` on the new PAR version. Keep `extractExistingAccount` itself, because the Text Block override also reads `accountTermed` from it. | Avoids two contradictory duplicate messages on the same row. |

---

## 5. Architecture

### 5.1 Component view

```mermaid
flowchart LR
    subgraph OS["PAR OmniScript — new version from v118 — Group step"]
        TA["GroupTypeAhead block<br/>existing"]
        TB["TextElemOverrideForGroupSelection<br/>prmTextElementOverrideForGroupSelection<br/>existing"]
        P["SimilarGroups<br/>prmSimilarRecordsPanel<br/>NEW custom LWC element"]
    end

    P -- "findSimilar, recordDecision,<br/>withdrawDecisions" --> S["PRM_DuplicateMatchService<br/>NEW, with sharing"]
    S --> N["PRM_DuplicateMatchNormalizer<br/>NEW"]
    S --> Q["PRM_DuplicateCandidateSelector<br/>NEW"]
    S --> W[("PRM_DuplicateMatchWeight__mdt<br/>NEW")]
    S --> U["PRM_OmniUtils<br/>eligibility + hand-off payload<br/>existing"]
    S --> D[("PRM_DuplicateDecision__c<br/>NEW")]
    P -- "writes selected group keys" --> TA
    TB -- "sees ExistingGroupId change,<br/>opens Group Selection modal" --> TA

    SUB["CreateParFormRecords<br/>IP action, existing"] --> C["PRM_CreateParFormRecordsContainer v1<br/>existing"]
    C --> I["PRM_CreateParFormRecords<br/>NEW version from v31"]
    I --> R1["RA_CheckDuplicateGroups<br/>NEW, before any DML"]
    R1 --> S
    I --> G["IP_CreateGroupScreenRecord<br/>existing"]
    G --> A[("Account<br/>SSID unique index")]
    I --> R2["RA_ApplyDuplicateDecisions<br/>NEW, after group creation"]
    R2 --> D
```

### 5.2 Component inventory

| Component | Type | New / existing | Verified in |
|---|---|---|---|
| `prmSimilarRecordsPanel` | LWC, OmniScript Custom LWC element | **New** | — |
| `PRM_DuplicateMatchService` | Apex, `@AuraEnabled` + `Callable` | **New** | — |
| `PRM_DuplicateMatchNormalizer` | Apex | **New** | — |
| `PRM_DuplicateCandidateSelector` | Apex selector | **New** | — |
| `PRM_DuplicateMatchWeight__mdt` | Custom Metadata Type + 13 rows | **New** | Precedent: `PRM_CAQHMatchWeight__mdt` (11 rows in QA) |
| `PRM_DuplicateDecision__c` | Custom Object | **New** | Fields per epic US-3 AC-1 |
| `PRM_PractitionerParticipationForm` | OmniScript | New version from **v118** | QA active version |
| `PRM_CreateParFormRecords` | Integration Procedure | New version from **v31** | QA active version |
| `PRM_CreateParFormRecordsContainer` | Integration Procedure | Unchanged (v1) | QA |
| `PRM_IPExtractGroupNameBasedOnTINNPI` | Integration Procedure (type-ahead) | Unchanged (v4) | QA; repo `PRM_IPExtractGroupNameBasedOnTINNPI_English_4` |
| `PRM_OmniUtils` | Apex (`global with sharing`, `Callable`) | Unchanged; public methods reused | Repo, lines 4721–4881 |
| `prmTextElementOverrideForGroupSelection` | LWC Text Block override | Unchanged in the POC (see gate 3) | Repo |
| `PRM_ExistingAccountService` | Apex | **Fixed** (US-1) | Repo; org callers via `sf_deps` |
| `PRMCreateGroupRecords` | DataRaptor Load | Unchanged | Repo |
| `PRM_ExceptionLogger` | Apex | Reused | Repo |
| `PRM_GlobalConstant` | Apex | Reused (`RECTYPE_VENDOR`, `EIN`, `Administrative`) | Repo |
| `PRM_RecordQueryServiceUtils.getAccountsWhereAllFacilitiesDelegated` | Apex | Reused | Repo, line 136 |

---

## 6. End-to-end flows

### 6.1 Type → search → result

```mermaid
sequenceDiagram
    actor CS as Credentialing Specialist
    participant Row as Group row n
    participant P as prmSimilarRecordsPanel
    participant S as PRM_DuplicateMatchService
    participant DB as Account / Identifier / NPI

    CS->>Row: Enters Tax ID, NPI, types group name
    Row-->>P: Row values change
    P->>P: Skip if an existing group is selected,<br/>Tax ID isn't 9 digits or name is under 3 characters
    P->>P: Debounce 400 ms, tag request with sequence number
    P->>S: findSimilar(MatchRequest)
    S->>DB: Identifier by EIN value, Account by SSID prefix,<br/>Account by name, NPI owner
    S->>S: Normalize, classify, score, check eligibility
    S-->>P: MatchResponse (candidates, counts, partial flag)
    P->>P: Drop response if a newer request is pending
    P-->>CS: Banner + cards (Confirmed / Probable),<br/>collapsed Related, info for Insufficient
    P->>Row: omniUpdateDataJson(SimilarGroups = status + candidate Ids)
```

### 6.2 "Use this group"

```mermaid
sequenceDiagram
    actor CS as Credentialing Specialist
    participant P as prmSimilarRecordsPanel
    participant JSON as OmniScript data JSON
    participant TB as Text Block override
    participant M as Group Selection modal (existing)

    CS->>P: Use this group
    P->>JSON: Rewrite row n GroupTypeAhead-Block with the candidate's<br/>selectionPayload (same keys as the type-ahead)
    P->>JSON: SimilarGroups.status = usedExisting
    JSON-->>TB: ExistingGroupId changed
    TB->>TB: Delegated check, fetch group data (existing behavior)
    TB->>M: Open Group Selection modal
    P-->>CS: "Using existing group [individual-provider] LLC"
```

### 6.3 "Not a duplicate" (Probable only)

```mermaid
sequenceDiagram
    actor CS as Credentialing Specialist
    participant P as prmSimilarRecordsPanel
    participant S as PRM_DuplicateMatchService
    participant D as PRM_DuplicateDecision__c

    CS->>P: Not a duplicate, picks reason (+ comment if Other)
    P->>S: recordDecision(DecisionRequest)
    S->>S: Re-run the match server-side; reject if any candidate is now Confirmed
    S->>D: Insert one Pending decision per Probable candidate
    S-->>P: decisionIds
    P->>P: SimilarGroups.status = reviewed, store decisionIds + candidate fingerprint
    Note over P: If the name or Tax ID later changes, the panel calls<br/>withdrawDecisions and searches again
```

### 6.4 Next and submit

```mermaid
sequenceDiagram
    actor CS as Credentialing Specialist
    participant OS as OmniScript engine
    participant P as prmSimilarRecordsPanel (each row)
    participant IP as PRM_CreateParFormRecords (new version)
    participant S as PRM_DuplicateMatchService
    participant G as IP_CreateGroupScreenRecord

    CS->>OS: Next on Group step
    OS->>P: checkValidity() per row
    P-->>OS: false if Confirmed open, Probable unreviewed,<br/>or search still running
    OS-->>CS: Stays on step, row message shown
    CS->>OS: ... later steps ... Submit
    OS->>IP: via PRM_CreateParFormRecordsContainer
    IP->>S: RA_CheckDuplicateGroups(PractionerGroup, SourceFlow)
    alt Any new group is Confirmed, an unreviewed Probable,<br/>or two rows are the same new group
        S-->>IP: success false + message
        IP-->>CS: Submission stopped before any record is written; Go Back
    else Clear
        IP->>IP: Existing steps 2–3 (practitioner)
        IP->>G: Step 4 group creation
        IP->>S: RA_ApplyDuplicateDecisions (link decisions to created groups)
    end
```

### 6.5 Save for later and resume

The panel's row node (`SimilarGroups`) is part of the saved JSON. On resume the panel searches again. If
the stored candidate fingerprint (sorted candidate Ids + classes) still matches, a `reviewed` status is
restored without asking again. If it differs, the old decisions are withdrawn and the specialist reviews the
new set.

---

## 7. Component design

### 7.1 `prmSimilarRecordsPanel` (LWC)

#### 7.1.1 Placement

- One Custom Lightning Web Component element named **`SimilarGroups`**, placed in the `GroupInformation`
  repeat block **directly after `GroupTypeAhead`** (current sequence 8). It shows in each row.
- `DuplicateAccountError` (sequence 9) is set inactive in the new version.
- Class: `export default class PrmSimilarRecordsPanel extends OmniscriptBaseMixin(LightningElement)`.
- Meta XML: `isExposed` true, `<runtimeNamespace>omnistudio</runtimeNamespace>`, target
  `lightning__AppPage` / OmniScript usage, as in `prmSubmitGuardIPAction`.

#### 7.1.2 Properties (`customAttributes`, lowercase)

| Property | PAR value | Purpose |
|---|---|---|
| `objecttype` | `Account` | Matched object (only Account in the POC) |
| `taxidfield` | `GroupTaxId` | Path, relative to this row, of the typed Tax ID |
| `npifield` | `GroupNPI` | Relative path of the typed group NPI |
| `namefield` | `GroupTypeAhead-Block:GroupTypeAhead` | Relative path of the typed name |
| `selectedidfield` | `GroupTypeAhead-Block:ExistingGroupId` | Existing group already chosen → panel stays idle |
| `ispnc` | `%IsPNCGroup%` | Mirrors the type-ahead's `IsPNC` input (§7.2.6) |
| `stepname` / `blockname` | `PractionerGroup` / `GroupInformation` | Where to write the hand-off |
| `sourceflow` | `PRM/PractitionerParticipationForm/English` | Logged on decisions and errors |
| `maxresults` | `5` | Main results shown |
| `blockonconfirmed` | `true` | Next gate on Confirmed |
| `requirereviewonprobable` | `true` | Next gate on unreviewed Probable |
| `showscore` | `false` | Score hidden from specialists in the POC |

The epic's `outputnode` property is dropped (D8).

**Row awareness.** The panel finds its row from its own `jsonDef.JSONPath` and reads the row from
`omniJsonData`, so the field properties are paths relative to the row. This is the established pattern in
this repo: about 15 components already do it, including `prmPractitionerSelector`, `prmTypeAheadOverride`,
`prmAddNetworks` and `prmMultiSelectEditBlock`.

```js
const p = this.jsonDef?.JSONPath; // e.g. "PractionerGroup:GroupInformation|2:SimilarGroups"
const rowNumber = p?.includes("|")
    ? parseInt(p.substring(p.lastIndexOf("|") + 1, p.lastIndexOf(":")), 10) // 1-based
    : null;
const block = this.omniJsonData?.[this.stepname]?.[this.blockname];
const row = Array.isArray(block) ? block[rowNumber - 1] : block; // one row is stored as an object
```

The engine stores a repeat block with a single row as an object, not an array, so both shapes are handled,
as in `prmPractitionerSelector`. The single-character parse in `prmTextElementOverrideForGroupSelection`
(`charAt(lastIndexOf(":") - 1)`) must not be copied; it breaks at row 10.

#### 7.1.3 State model

| Status (stored in `SimilarGroups.status`) | When | Next allowed? | Shown |
|---|---|---|---|
| `idle` | Existing group selected, or Tax ID / name incomplete | Yes | Nothing |
| `searching` | Request in flight | **No** — "Still checking for similar groups…" | Spinner line |
| `clear` | No Confirmed or Probable | Yes | "No similar groups found" (or collapsed Related) |
| `confirmedOpen` | At least one Confirmed | **No** | Error banner + cards |
| `probableOpen` | Probable present, no decision | **No** | Warning banner + cards |
| `reviewed` | Decision recorded for the current candidate fingerprint | Yes | "Reviewed — not a duplicate" + Undo |
| `usedExisting` | Panel handed off an existing group | Yes | "Using existing group …" |
| `error` | Apex error or timeout (8 s) | Yes (fail-open, D7) | "Couldn't check for similar groups. They'll be checked again when you submit." |

`checkValidity()` is an `@api` method returning `false` for the blocking states and calling
`reportValidity`-style rendering of the row message. This follows the pattern in
`prmProvideChangeNPITypeAhead`, where the engine calls `checkValidity()` on Next for Custom LWC elements.
Gate 2 confirms the engine calls it once **per repeated instance**.

#### 7.1.4 Mapping the screenshot to the build

| Screen element | Source |
|---|---|
| Section title "Similar groups" | Static label (Custom Label `PRM_DP_SimilarGroupsTitle`) |
| Banner "This group already exists… same Source System ID." | Shown when any candidate is Confirmed; text chosen by the strongest reason (same SSID vs same Tax ID + name) |
| Badge "CONFIRMED DUPLICATE" / "PROBABLE DUPLICATE" | `Candidate.classification` |
| Group name | `Account.Name` |
| Vendor # [vendor/location-no] | `Account.PRM_IdentifierVendor__r.Name` (lookup labelled "Vendor Number") |
| Tax ID [tax-id] | EIN `Identifier.IdValue` |
| NPI [npi] | `HealthcareProviderNpi.Npi` for the Account |
| Participating · Since Jan 1, 2017 | `PRM_ParticipationStatus__c` · `PRM_EffectiveFrom__c` |
| Created by MuleSoft Integration User | `CreatedBy.Name` |
| Source System ID | `HealthCloudGA__SourceSystemId__c` |
| Match reasons with checkmarks | `Candidate.signals[]` (labels from `PRM_DuplicateMatchWeight__mdt.PRM_Label__c`) |
| "differs only by spacing, case or punctuation" | Added when the raw values differ but the normalized values are equal |
| "Use this group" | Shown only when `Candidate.selectionPayload` is present (§7.2.6) |
| "Compare" | Inline expandable side-by-side of typed vs existing values (no modal, to avoid modal stacking with the existing Group Selection modal) |

#### 7.1.5 Hand-off write ("Use this group")

The panel reads the latest `omniJsonData`, copies the `PractionerGroup` node, replaces row *n*'s
`GroupTypeAhead-Block` with:

```json
{
  "GroupTypeAhead": "[individual-provider] LLC",
  "AccountName": "[individual-provider] LLC",
  "ExistingGroupId": "[sf-id]",
  "TINID": "<EIN Identifier Id>",
  "CaseManagerId": "<Account.PRM_CaseManager__c>",
  "CaseManagerNumber": "<PRM_CaseManager__r.Name>",
  "PNC": false,
  "Pending": false,
  "ExistingGroupIsActive": true,
  "ExistingGroupEffFrom": "2017-01-01",
  "IsActive": true
}
```

…and writes the whole step back with `omniApplyCallResp({ PractionerGroup: … })`, the same pattern the Text
Block override uses. Every key except `GroupTypeAhead` comes verbatim from
`PRM_OmniUtils.getAccountWrapperData`, the method behind the type-ahead (D5). `TINID` matters most:
`PRMCreateGroupRecords` treats a blank `TINID` as a new Tax ID and sets the pending Tax ID fields.

#### 7.1.6 Behaviour details

- **Debounce** 400 ms. Stale responses are discarded by sequence number.
- **Inputs normalized client-side only for the "is it worth searching" check** (9 digits, ≥ 3 name
  characters). All matching happens in Apex.
- **Related** candidates are collapsed: "12 other groups share this Tax ID", expandable to the first 5.
- **Partial search** (large Tax ID pool): an info line "This Tax ID has 6,284 groups; similar names were
  searched by key words." Confirmed detection is never partial (D4).
- **Accessibility:** results region is `aria-live="polite"`; the banner uses `role="alert"` only for
  Confirmed; buttons have names that include the group ("Use [individual-provider] LLC"); classification is
  conveyed by text, not colour alone; keyboard order banner → cards → buttons.
- **Logging:** client errors go through `PrmExceptionLoggerUtil` (already used by the Text Block override).

### 7.2 `PRM_DuplicateMatchService` (Apex)

`public with sharing class PRM_DuplicateMatchService implements Callable`

#### 7.2.1 API

| Method | Caller | Mode | Purpose |
|---|---|---|---|
| `@AuraEnabled(cacheable=false) static MatchResponse findSimilar(MatchRequest req)` | Panel | User mode | Search and classify |
| `@AuraEnabled static List<Id> recordDecision(DecisionRequest req)` | Panel | User mode | Insert Pending decisions after re-running the match |
| `@AuraEnabled static void withdrawDecisions(List<Id> decisionIds)` | Panel | System mode, restricted to the caller's own Pending records (documented in code) | Withdraw stale decisions |
| `call('checkDuplicateGroups', args)` | `RA_CheckDuplicateGroups` | System mode | Bulk re-check of all group rows |
| `call('applyDuplicateDecisions', args)` | `RA_ApplyDuplicateDecisions` | System mode | Mark decisions Applied, link Created Group + Case Manager |

The `Callable` entry point uses the standard OmniStudio `input` / `output` / `options` argument shape, as
`PRM_OmniUtils` does.

#### 7.2.2 DTOs

```apex
public class MatchRequest {
    @AuraEnabled public String objectType;   // 'Account'
    @AuraEnabled public String taxId;
    @AuraEnabled public String npi;
    @AuraEnabled public String name;
    @AuraEnabled public Boolean isPnc;
    @AuraEnabled public List<Id> excludeIds;
    @AuraEnabled public Integer maxResults;
    @AuraEnabled public String sourceFlow;
}

public class MatchResponse {
    @AuraEnabled public List<Candidate> candidates;   // Confirmed + Probable (+ top Related, Insufficient)
    @AuraEnabled public Integer relatedCount;         // groups sharing the Tax ID but not similar
    @AuraEnabled public Integer taxIdPoolSize;
    @AuraEnabled public Boolean partialSearch;        // similarity narrowed for a large pool
    @AuraEnabled public String fingerprint;           // sorted "Id:class" list, used by decisions
}

public class Candidate {
    @AuraEnabled public Id recordId;
    @AuraEnabled public String name;
    @AuraEnabled public String classification;        // Confirmed | Probable | Related | Insufficient
    @AuraEnabled public Integer score;
    @AuraEnabled public List<Signal> signals;         // label + whether it differs only by formatting
    @AuraEnabled public Map<String, Object> display;  // vendor #, Tax ID, NPI, status, since, created by, SSID
    @AuraEnabled public Map<String, Object> selectionPayload; // null when it can't be reused
    @AuraEnabled public String notReusableReason;     // e.g. "Terminated on 2024-06-30"
}
```

#### 7.2.3 Algorithm (`findSimilar`)

1. **Normalize inputs** — Tax ID and NPI to digits; name via `PRM_DuplicateMatchNormalizer` (§7.3). Return
   an empty response if the Tax ID isn't 9 digits or the normalized name is shorter than 3 characters.
2. **Probe the Tax ID pool** (index-backed, §7.4): EIN Identifier parents ∪ Accounts whose Source System ID
   starts with `<taxId>-`. Apply the existing exclusions: `PRM_Vendor` record type, not Administrative, not
   an error record, and not delegated-only (`getAccountsWhereAllFacilitiesDelegated`, matching
   `PRM_ExistingAccountService`).
3. **Confirmed pass over the full pool**, streamed with a SOQL `for` loop over 200-row chunks so heap stays
   flat: compare the normalized typed name to the normalized `Name` and the normalized name part of the
   Source System ID. Keep matches only.
4. **Similarity pass.**
   - If the pool size ≤ `Account_FullScoringPoolLimit` (default 2,000): compute "same ignoring trailing legal
     suffix" and the bigram similarity for every pool member, in the same loop as step 3.
   - Otherwise: compute them only for members whose core name shares the typed name's longest token, and set
     `partialSearch = true`.
5. **Name probe** (outside the pool): Accounts with `Name = :typedCollapsed` (indexed, case-insensitive),
   vendor record type, `LIMIT 20`. These are "same name, different Tax ID" → **Insufficient**, at most 3
   shown, to catch a mistyped Tax ID.
6. **NPI probe**: `HealthcareProviderNpi` by `Npi` (indexed) → owning Account. Adds the NPI signal to pool
   members; a non-pool owner is shown as Insufficient.
7. **Classify** (§7.2.5), **score** from `PRM_DuplicateMatchWeight__mdt`, sort by class then score.
8. **Display fields** for the kept candidates only (≤ 50): one Account query with vendor number, created by,
   participation and dates, plus NPIs.
9. **Eligibility and hand-off payload** (§7.2.6) for Confirmed and Probable candidates.

#### 7.2.4 Governor budget per `findSimilar` call (targets, to be measured in gate 4)

| Resource | Budget | Basis |
|---|---|---|
| SOQL queries | ≤ 9 | Pool Identifier, pool Account (streamed), name probe, NPI probe, display, candidate NPIs, delegated check, eligibility Identifier + Account |
| Query rows | ≤ 13,000 | Worst case Tax ID [tax-id]: ~6,300 Identifiers + ~6,300 Accounts |
| CPU | < 2,000 ms worst case; < 300 ms typical | Equality pass is linear; similarity capped by the pool limit |
| Heap | < 2 MB | Streamed pool; only kept candidates retained |
| DML | 0 | Search is read-only |

The existing type-ahead already loads every group under a Tax ID (`PRM_OmniUtils.getUniqueAccountForTaxId`),
so these volumes have a working precedent in the same screen.

#### 7.2.5 Classification

Rules are evaluated in order; the first match wins.

| Class | Rule | Screen | Submit re-check |
|---|---|---|---|
| **Confirmed** | Same Tax ID **and** normalized typed name = normalized `Name` **or** = normalized SSID name part | Blocks Next; "Use this group" if reusable | **Fails** |
| **Probable** | Same Tax ID **and** (same name ignoring trailing legal suffix **or** bigram similarity ≥ 85%) | Blocks Next until "Use this group" or "Not a duplicate" + reason | **Fails** unless a Pending decision covers it |
| **Related** | Same Tax ID, name not similar | Collapsed count | Passes |
| **Insufficient** | Different Tax ID with the same name, or same NPI only | Info: "Check the Tax ID" | Passes |

"Same Tax ID" means the candidate has an EIN Identifier with that value **or** its Source System ID starts
with it; either is enough because 314,084 of 314,262 classified SSIDs follow `TaxId-Name`.

**Score (ordering only).** With the epic's seed weights, a same-Tax-ID Confirmed scores 30 + 30 = 60 (or
100+ when the SSID itself is equal), a Probable 30 + 20 or 30 + 15, and any different-Tax-ID candidate scores
≤ 0 because of the −40 signal. The epic's score thresholds (Probable ≥ 60, Insufficient ≥ 25) therefore
agree with these rules for same-Tax-ID cases. The one intentional difference is the name probe: a
different-Tax-ID exact name scores −10 and would not be returned under the epic; this design returns it as
Insufficient, informational only, because it catches a mistyped Tax ID.

#### 7.2.6 Eligibility and the hand-off payload

For Confirmed and Probable candidates, the service calls the **public** `PRM_OmniUtils` instance methods the
type-ahead uses, but only for the candidate rows:

```apex
PRM_OmniUtils.pnc = req.isPnc == true;
PRM_OmniUtils utils = new PRM_OmniUtils();
Map<String, String> tinByAccount = utils.getIdentifierMap(candidateIdentifiers, false);
Map<Id, Map<String, Object>> payloads = utils.getAccountMap(candidateAccounts, tinByAccount, false);
```

- A candidate with an entry in `payloads` gets `selectionPayload` = that map and shows "Use this group".
- A candidate without one is **not reusable**. Today that means inactive with an end date, error record,
  Administrative, or no valid EIN Identifier (`isValidAccRecord` + `getIdentifierMap`). The card shows the
  reason and no Use button; if it is Confirmed, it still blocks (D6) with: "This group already exists but
  is no longer available for new requests. It can't be created again. Contact Provider Data Management to
  reactivate it."
- When the PAR Denied/Terminated reuse stories change the type-ahead's eligibility, the panel inherits it
  with no change.
- **PNC flow:** the type-ahead calls `PRM_RecordQueryServiceUtils.getGroupDataForTaxIdNPI` (a private
  method behind `Callable`) when `IsPNCGroup` is true. The POC must confirm during build whether its
  eligibility differs from `PRM_OmniUtils` with `pnc = true` and, if it does, call it through `Callable`
  for the candidates' Tax ID (open item T-2).

#### 7.2.7 `recordDecision`

- Re-runs `findSimilar` server-side for the same request. If any candidate is now Confirmed, it throws
  `AuraHandledException("This group now has a confirmed duplicate…")`.
- Requires the request's candidate fingerprint to equal the fresh one; otherwise asks the panel to refresh.
- Inserts one `PRM_DuplicateDecision__c` per Probable candidate with `PRM_Decision__c = 'Not a Duplicate'`,
  `PRM_Status__c = 'Pending'`, the entered name / Tax ID / NPI, match class, score, reasons, source flow and
  row number. Uses `Security.stripInaccessible(AccessType.CREATABLE, …)` and a user-mode insert.
- "Use this group" also records a decision (`Used Existing Group`) when the candidate was Probable, so the
  audit shows both outcomes; for Confirmed it is optional (open decision P-4).

### 7.3 `PRM_DuplicateMatchNormalizer`

| Function | Rule |
|---|---|
| `digits(s)` | Keep `0-9` only |
| `name(s)` | Replace non-breaking space, tab and newline with a space → lower-case → `&` becomes ` and ` → delete `.` `,` `'` `’` → replace any other run of non-`[a-z0-9]` characters with one space → collapse whitespace → trim |
| `core(s)` | `name(s)` with **trailing** legal-suffix tokens removed repeatedly: llc, inc, incorporated, pc, pllc, corp, corporation, co, company, ltd, lp, llp, pa |
| `ssidParts(ssid)` | Regex `^\s*(\d{9})\s*-(.*)$` → `{taxId, namePart}`; null when the SSID doesn't follow `TaxId-Name` (the NPI and blank formats) |
| `similarity(a, b)` | Sørensen–Dice on character bigrams of `core()` with spaces removed; returns 0–100 |

Differences from the earlier rules, and why:

| Input pair | Prototype key | Epic AC-12 | This design |
|---|---|---|---|
| `A-WARD COUNSELING` / `A - WARD COUNSELING` | — | different | **same** |
| `Smith/Jones PC` / `Smith / Jones PC` | — | different | **same** |
| `Johnson & Johnson` / `Johnson and Johnson` | same | same | same |
| `REHABCLINICS (SPT) INC.` / `Rehabclinics SPT INC` | same | same | same |
| QA duplicate groups found | 1,210 | 1,484 | **1,585** |

Suffixes are removed only at the end of the name, so "Main Line PA Physicians" keeps its "PA". The prototype
removed them anywhere.

### 7.4 `PRM_DuplicateCandidateSelector`

All queries are bulk-safe and take a mode flag (user mode for the panel, system mode for the re-check).
Query plans were taken in QA; every leading filter is index-backed with relative cost 0.

| Method | Query (shape) | Index evidence |
|---|---|---|
| `einParentsByTaxIds(Set<String>)` | `SELECT Id, ParentRecordId, IdValue, PRM_Active__c, PRM_EffectiveFrom__c, PRM_EffectiveTo__c, PRM_IsErrorRecord__c, PRM_IDEffectiveToday__c, PRM_CaseManager__c, PRM_CaseManager__r.Name, PRM_Pending__c FROM Identifier WHERE PRM_Type__c = 'EIN' AND IdValue IN :taxIds AND ParentRecordId != null` | `IdValue` index; Identifier has 2,213,617 rows |
| `poolAccounts(Set<Id>, Set<String> ssidPrefixes)` | `SELECT Id, Name, HealthCloudGA__SourceSystemId__c, IsActive, PRM_ParticipationStatus__c, PRM_EffectiveTo__c, PRM_IsErrorRecord__c, PRM_PNC__c FROM Account WHERE RecordType.DeveloperName = 'PRM_Vendor' AND (Id IN :ids OR HealthCloudGA__SourceSystemId__c LIKE :prefixes)` | SSID unique index; `LIKE '[tax-id]-%'` cost 0 on 688,677 Accounts |
| `accountsByExactName(String)` | `… WHERE Name = :name AND RecordType.DeveloperName = 'PRM_Vendor' LIMIT 20` | Standard `Name` index |
| `npiOwners(Set<String>)` | `SELECT AccountId, Npi FROM HealthcareProviderNpi WHERE Npi IN :npis` | `Npi` index; 557,986 rows |
| `displayDetails(Set<Id>)` | `SELECT Id, Name, PRM_IdentifierVendor__r.Name, CreatedBy.Name, CreatedDate, PRM_EffectiveFrom__c, PRM_ParticipationStatus__c, PRM_DoingBusinessAsName__c, PRM_CaseManager__c, PRM_CaseManager__r.Name, PRM_Pending__c, IsActive, HealthCloudGA__SourceSystemId__c FROM Account WHERE Id IN :ids` | Primary key |

The record type is resolved by `PRM_GlobalConstant.RECTYPE_VENDOR`. Administrative and error filtering is done
in Apex while streaming, so the selector filters remain index-friendly.

### 7.5 `PRM_DuplicateMatchWeight__mdt`

The object and its 12 seed rows are as defined in epic US-2 AC-13. The POC adds one threshold row:

| DeveloperName | Category | Display Label | Value |
|---|---|---|---|
| `Account_FullScoringPoolLimit` | Threshold | Full similarity scoring pool limit | 2000 |

Rows are read with `PRM_DuplicateMatchWeight__mdt.getAll()` (no SOQL), filtered by `PRM_IsActive__c`.

### 7.6 `PRM_DuplicateDecision__c`

The object, its 16 fields, the `PRM_CommentRequiredForOther` validation rule and the permission-set matrix
are as defined in epic US-3 AC-1 and AC-2; this design doesn't change them. Lifecycle:

```mermaid
stateDiagram-v2
    [*] --> Pending: recordDecision
    Pending --> Withdrawn: name/Tax ID changed, or panel refreshed with a new candidate set
    Pending --> Applied: RA_ApplyDuplicateDecisions after the group is created
    Applied --> [*]
    Withdrawn --> [*]
```

For the POC, permission sets are limited to what the PAR persona and the reviewers need:
`PRM_CredentialingUser` (Read, Create) and `PRM_DataViewAll` (Read, View All). `PRM_DataModifyAll` and
`PRM_NetworkManagementQC` follow in the rollout.

### 7.7 Server re-check in `PRM_CreateParFormRecords` (new version from v31)

| Seq | Element | Change |
|---|---|---|
| 1 | `GetFeatureConfigSetting` | Unchanged |
| **1.5** | **`RA_CheckDuplicateGroups`** (Remote Action, **new**) | Class `PRM_DuplicateMatchService`, method `checkDuplicateGroups`. Additional input: `PractionerGroup = %PractionerGroup%`, `SourceFlow = 'PRM/PractitionerParticipationForm/English'`. Fail On Step Error = true. |
| 2–4 | `IP_PractitionerScreenRecordCreation`, `IP_PractitionerScreenExistingNPIRecordsUpdate`, `IP_CreateGroupScreenRecord` | Unchanged (`IP_CreateGroupScreenRecord` already receives `%PractionerGroup%`) |
| **4.5** | **`RA_ApplyDuplicateDecisions`** (Remote Action, **new**) | Input: decision Ids from each row's `SimilarGroups.decisionIds`, created group Ids from step 4's response, Case Manager Id. Fail On Step Error = false (audit must not undo a submission). |
| 5–9 | Remaining steps | Unchanged |

`checkDuplicateGroups` logic, bulk across up to 4 rows:

1. Collect rows where `GroupTypeAhead-Block:ExistingGroupId` is blank (new groups).
2. **In-request duplicates:** if two new rows share the Tax ID and normalized name, fail.
3. Run the match once for all rows (one Identifier query, one streamed Account query for the union of Tax
   IDs), system mode, Confirmed + Probable only.
4. Fail if any row has a Confirmed candidate, or a Probable candidate not covered by a `Pending` decision
   whose Id is in the row's `SimilarGroups.decisionIds` and whose Existing Group is that candidate.
5. For rows with `ExistingGroupId` set, nothing is checked: reusing a group cannot create a duplicate.
6. On failure, return `success = false` and a message naming the row and group, for example: "Group 2,
   'Duke University Health System, Inc.', already exists under Tax ID &lt;Tax ID&gt;. Go back and use the
   existing group." Log through `PRM_ExceptionLogger.logException` with the source flow.

How that message reaches the screen is gate 5. The container wraps `IP_CreateParFormRecords` in a
`TryCatchBlock` (`PRM_OmniUtils.logTryCatchException`), and the OmniScript action has
`failureGoBackLabel = 'Go Back'`. If the try-catch replaces the message with a generic one, the fallback is to
put the re-check in the container just before the `TryCatchBlock` and return its message through the
container's `ResponseAction`.

### 7.8 PAR OmniScript (new version from v118)

| Element | Change |
|---|---|
| `SimilarGroups` (new) | Custom LWC `prmSimilarRecordsPanel` in `GroupInformation`, after `GroupTypeAhead`, properties per §7.1.2 |
| `DuplicateAccountError` | Inactive |
| `TextElemOverrideForGroupSelection` | Unchanged; it keeps opening the Group Selection modal when `ExistingGroupId` changes |
| Everything else | Unchanged |

### 7.9 US-1 fix — `PRM_ExistingAccountService.extractExistingAccount`

Replace the single-row assignment with a list query and `isEmpty()` checks, and compare on trimmed names, so
the service no longer throws when no group matches. Its callers are `prmTextElementOverrideForGroupSelection`,
`prmGroupSelectionAncillaryProvider` and `PRM_ExistingAccountServiceTest` (org dependency index). Behaviour for
`accountTermed` is unchanged.

---

## 8. Data contract — one group row in the OmniScript JSON

Before (typed, nothing selected):

```json
{
  "GroupNPI": "[npi]",
  "GroupTaxId": "[tax-id]",
  "GroupTypeAhead-Block": { "GroupTypeAhead": "[individual-provider], LLC" },
  "SimilarGroups": {
    "status": "confirmedOpen",
    "candidateIds": ["[sf-id]", "[sf-id]"],
    "fingerprint": "[sf-id]:Confirmed|[sf-id]:Confirmed",
    "decisionIds": []
  }
}
```

After "Use this group": `GroupTypeAhead-Block` holds the payload in §7.1.5 and `SimilarGroups.status` is
`usedExisting`. After "Not a duplicate": `status` is `reviewed` and `decisionIds` holds the Pending decision
Ids.

---

## 9. Security and sharing

| Concern | Design |
|---|---|
| Class sharing | `PRM_DuplicateMatchService` is `with sharing`. The panel's reads run in user mode, so the panel shows only what the specialist could see. |
| Re-check visibility | The re-check runs in system mode so it can't be blinded by sharing. Account OWD is Public Read/Write, so in practice both modes see the same groups. |
| CRUD / FLS | Selector queries use `WITH USER_MODE` on the panel path and `WITH SYSTEM_MODE` on the re-check path, chosen explicitly. Decision insert uses `stripInaccessible` + user mode. |
| `withdrawDecisions` | System-mode update limited to Pending records whose `CreatedById` is the running user; the reason is documented in the code. |
| Apex access | Class access granted through `PRM_CredentialingUser` only. |
| Input trust | All inputs are re-normalized server-side; `recordDecision` re-runs the match instead of trusting the client's classification. |
| Data exposure | Card fields are those already visible in the Group Selection modal. The score is hidden by default. |

---

## 10. Non-functional design

### 10.1 Performance targets

| Measure | Target |
|---|---|
| Panel result after the last keystroke | ≤ 1.5 s typical (400 ms debounce + Apex) |
| `findSimilar` server time, Tax ID [tax-id] (6,284 groups) | ≤ 3 s, within §7.2.4 limits |
| Re-check added to submit, 4 group rows | ≤ 1 s, ≤ 4 SOQL |

### 10.2 Error handling

| Failure | Behaviour |
|---|---|
| `findSimilar` throws or times out | Panel status `error`, fail-open message, error logged; the re-check still runs at submit |
| `recordDecision` finds a new Confirmed | Panel refreshes and blocks; message explains why |
| Re-check finds a duplicate | Submission stops before any DML; message names row and group; Go Back |
| Re-check itself throws | Submission stops (fail closed) with "We couldn't verify the groups. Try again." and an exception log entry |
| `RA_ApplyDuplicateDecisions` fails | Submission continues; decisions stay Pending; error logged for follow-up |

### 10.3 Observability

- `PRM_ExceptionLog__c` entries for every Apex failure, with source flow and the request.
- Decisions are reportable through the "Duplicate Decisions with Existing Group" report type.
- POC measurement: a small anonymous-Apex script records `Limits.getCpuTime()` / `getQueries()` /
  `getHeapSize()` for the replay cases in §11.3.

### 10.4 Concurrency

Two specialists submitting the same new group at the same moment can both pass the re-check. An identical raw
Source System ID is still rejected by the unique index; a variant would get through. This is an accepted POC
limitation, closed by §10.5.

### 10.5 Database backstop (strategic, not in the POC)

A unique normalized key on Account (for example `PRM_NormalizedGroupKey__c` = Tax ID + normalized name, set by
`PRM_AccountTriggerHandler` before insert/update) would make duplicates impossible from any channel, including
integrations. It can't be deployed while 1,585 duplicate groups exist, so it depends on a cleanup or on
excluding retired records from the key. A cheaper interim option is to TRIM and collapse spaces in the
`PRMCreateGroupRecords` Source System ID formula; it fixes only 8% of real cases and is shared with Provider
Change through `PRM_CreateGroupScreenRecord`, so it is listed as an open decision rather than included.

---

## 11. Test strategy

### 11.1 Apex (≥ 85% coverage)

| Class | Cases |
|---|---|
| `PRM_DuplicateMatchNormalizerTest` | Every row of the §7.3 table; NBSP, tabs, curly apostrophe; trailing vs embedded "PA"; SSID formats `TaxId-Name`, `TaxId-NPI`, blank |
| `PRM_DuplicateMatchServiceTest` | Each class (Confirmed by Name, Confirmed by SSID part only, Probable by suffix, Probable by similarity, Related, Insufficient by name, Insufficient by NPI); excluded records (Administrative, error, delegated-only); not-reusable Confirmed; pool above the limit (lower the limit via a test seam rather than creating 2,000 rows); in-request duplicate; re-check pass/fail; decision coverage and fingerprint mismatch; `withdrawDecisions` only touches own records; bulk 200-request `checkDuplicateGroups`; `System.runAs` restricted user |
| `PRM_ExistingAccountServiceTest` | Updated for US-1: no match returns `accountDuplicate = false` without throwing |

Test data comes from a factory; no `SeeAllData`.

### 11.2 Jest (`prmSimilarRecordsPanel`)

Mock `omnistudio/omniscriptBaseMixin` as in `prmSubmitGuardIPAction` (`{ OmniscriptBaseMixin: (Base) => Base }`,
virtual). Cases: idle conditions; debounce and stale-response drop; each state's `checkValidity()` result;
hand-off payload written to the right row (rows 1 and 10, to prove the parse); collapsed Related; fail-open
on error; resume with matching and changed fingerprints; accessibility attributes.

### 11.3 QA replay cases (real QA records)

| # | Typed Tax ID / name | Expected |
|---|---|---|
| R1 | [tax-id] / ` [individual-provider] LLC` (leading space) | Confirmed, 2 cards |
| R2 | [tax-id] / `[individual-provider], L.L.C.` | Confirmed |
| R3 | Duke University Health System's Tax ID / `Duke University Health System, Inc.` | Confirmed |
| R4 | Same Tax ID / `Rehabclinics (SPT) Inc` | Confirmed |
| R5 | [tax-id] / `[individual-provider]` | Probable (suffix only) |
| R6 | [tax-id] / `[name] Physical Therapy` | Related (count only) |
| R7 | [tax-id] (one digit off) / `[individual-provider] LLC` | Insufficient — "check the Tax ID" |
| R8 | [tax-id] / any name | Completes within §10.1; `partialSearch` true |
| R9 | A terminated group's Tax ID and exact name | Confirmed, not reusable, blocks |
| R10 | Two rows in one PAR with the same new group | Submit re-check fails before DML |
| R11 | Bypass: remove the panel's block by editing JSON (devtools) and submit | Re-check fails before DML |

The exact Tax IDs for R3, R4 and R9 are pulled during test preparation with the queries in the SOQL evidence
file.

### 11.4 Regression

PAR end to end with an existing group (type-ahead pick), a new group, PNC flow, a delegated group, and a
termed group; confirm Group Selection modal behaviour and created records are unchanged.

---

## 12. POC gates (prove first, days 1–3)

| Gate | Question | Pass criterion | Fallback if it fails |
|---|---|---|---|
| 1 | Does the panel, placed in the `GroupInformation` repeat, resolve its own row and does `omniUpdateDataJson` save `SimilarGroups` to that row? | Rows 1 and 3 show different results; `SimilarGroups` saved per row, including after Save for later | Row resolution is proven in this repo (§7.1.2). If the per-row save fails, write `SimilarGroups` into the row through the same `omniApplyCallResp` step rewrite as the hand-off; if placement itself fails, host the panel inside the existing Text Block override (+2 days) |
| 2 | Is `checkValidity()` called per repeated instance on Next? | A Confirmed in row 2 alone blocks Next | Gate through a hidden per-row Validation element driven by `SimilarGroups.status` |
| 3 | Does writing the row's `GroupTypeAhead-Block` make the type-ahead show the name and the Text Block override open the Group Selection modal? | Same modal and same JSON as a manual type-ahead pick | Have the panel set the value and call the override's fetch path by firing the same data change; worst case, instruct the specialist to pick from the type-ahead, which the panel then confirms |
| 4 | Accuracy and limits on real data | R1–R9 pass; R8 within §10.1 | Lower `Account_FullScoringPoolLimit`; narrow the Confirmed pass to SSID prefix + exact normalized name candidates |
| 5 | Does the re-check message reach the specialist with Go Back to the Group step? | Message visible, no records written | Move the re-check to the container before `TryCatchBlock` (§7.7) |

---

## 13. QA deployment plan

Order (dependencies first), each step validated with `sf project deploy validate` before `deploy start`:

1. `PRM_DuplicateMatchWeight__mdt` + 13 records.
2. `PRM_DuplicateDecision__c` + fields, validation rule, list view, report type.
3. Apex: `PRM_DuplicateMatchNormalizer`, `PRM_DuplicateCandidateSelector`, `PRM_DuplicateMatchService`, the
   US-1 fix, and their tests (`RunSpecifiedTests`).
4. Permission set changes (`PRM_CredentialingUser`, `PRM_DataViewAll`).
5. LWC `prmSimilarRecordsPanel`.
6. `PRM_CreateParFormRecords` new version (activate).
7. PAR OmniScript new version (activate).

The OmniScript and IP are retrieved fresh from QA before editing (the repo holds PAR only up to v117;
v118 is QA's active version).

## 14. Rollback

Re-activate PAR v118 and `PRM_CreateParFormRecords` v31. The new Apex, LWC, object and metadata stay deployed
but unused. Decisions already recorded remain for audit.

---

## 15. POC success criteria

| Criterion | Measure |
|---|---|
| Blocks known duplicates | R1–R4, R9 block; 0 false "Confirmed" on 20 sampled genuinely different groups under shared Tax IDs |
| Correct hand-off | "Use this group" produces the same created records as a type-ahead pick (field-by-field comparison) |
| Cannot be bypassed | R10 and R11 stop before DML |
| Within limits | §10.1 targets met, measured |
| Retrospective coverage | Run the classifier over the 768 historical form-created duplicates: ≥ 95% would have been Confirmed or Probable |
| Business sign-off | Credentialing Specialist walkthrough of the R-cases accepts the wording and flow |

---

## 16. Risks

| Risk | Impact | Mitigation |
|---|---|---|
| Per-row save of the panel's own node doesn't work (gate 1) | Status lost between rows or on resume | Row resolution is a proven repo pattern; step-rewrite fallback, Text Block fallback +2 days |
| Programmatic hand-off doesn't trigger the Group Selection modal (gate 3) | Reused group misses existing enrichment | Field-by-field parity test; fallback in gate 3 |
| False Confirmed on genuinely different entities under one Tax ID (e.g. "ABC Medical" vs "ABC Medical Group") | Specialist blocked with no override | Confirmed requires equal normalized names; "Medical Group" vs "Medical" is only Probable. Sample review in §15 |
| Large Tax ID pools exceed CPU | Panel errors (fail-open) | Streamed loop, pool limit, gate 4 measurement |
| Terminated Confirmed blocks a legitimate re-credentialing | 74 of 768 historical cases | Clear message and route; depends on the Denied/Terminated reuse stories (P-2) |
| Re-check message masked by the container's try-catch | Specialist sees a generic error | Gate 5 fallback |
| Sandbox data differs from production | Thresholds tuned on QA only | Re-run the evidence queries in production (read-only) before rollout |

---

## 17. Open decisions

| # | Question | Recommendation | Owner |
|---|---|---|---|
| P-1 | Show the "same name, different Tax ID" information line (Insufficient by name)? | Yes, informational only, max 3 | Product Owner |
| P-2 | Message and route for a Confirmed match to a terminated group | Block, "Contact Provider Data Management to reactivate", until the reuse stories make it selectable | Product Owner + PDM |
| P-3 | Exclude delegated-only groups from candidates, as the existing check does? | Yes for the POC (the existing `DelegatedGroupMessage` covers them); revisit for the Delegated host | Product Owner |
| P-4 | Record a decision when the specialist uses a Confirmed group? | No — only for Probable; Confirmed has a single outcome | Product Owner |
| P-5 | Adopt the TRIM quick win in `PRMCreateGroupRecords` now? | Not in the POC; reassess with the Provider Change owners | Tech lead |
| T-1 | Similarity threshold 85% and pool limit 2,000 | Keep; tune from gate 4 results | Tech lead |
| T-2 | PNC eligibility: does `PRM_RecordQueryServiceUtils.getGroupDataForTaxIdNPI` differ from `PRM_OmniUtils` with `pnc = true`? | Confirm on day 1; reuse whichever the type-ahead uses | Developer |

---

## 18. Where this design deliberately differs from the prototype and the epic

| Topic | Prototype / epic | This design | Why |
|---|---|---|---|
| Confirmed rule | Prototype: equal normalized SSID only | Same Tax ID + same normalized name (Name or SSID part) | Matches the epic's AC-12 intent and survives renames |
| Normalization | Delete all punctuation | Separators become spaces; delete `. , ' ’` | +101 real duplicate groups found in QA (§7.3) |
| Suffix stripping | Anywhere in the name | Trailing tokens only | Keeps "PA" in "Main Line PA Physicians" |
| Classification | Score thresholds | Explicit rules; score orders | Explainable blocks; equivalent for same-Tax-ID cases |
| Large Tax IDs | Not addressed | Full Confirmed pass; narrowed similarity with a partial flag | 43 Tax IDs have > 200 groups; one has 6,284 |
| Output node | `outputnode` property | Element's own row node `SimilarGroups` | Removes row-index bugs |
| Hand-off | Write `ExistingGroupId` | Write the type-ahead's full payload via `PRM_OmniUtils` | `TINID` drives new-Tax-ID logic in the DataRaptor |
| Terminated groups | Offered for reuse | Shown, block, not reusable until the reuse stories land | The type-ahead and PAR rules exclude them today |
| Steward override | Shown in prototype | None | Epic decision |
| Re-check placement | Before step 2 of `PRM_CreateParFormRecords` | Same (step 1.5), with a container fallback | Gate 5 |

---

## 19. Estimated Effort (POC)

| Work item | Days |
|---|---|
| Day-1 spike: gates 1–3 and T-2 on a throwaway PAR version in QA | 1.5 |
| US-1 fix + test | 1.0 |
| `PRM_DuplicateMatchNormalizer` + `PRM_DuplicateCandidateSelector` + CMDT + tests | 2.5 |
| `PRM_DuplicateMatchService` (`findSimilar`, eligibility, scoring) + tests | 3.0 |
| `PRM_DuplicateDecision__c` + permissions + `recordDecision` / `withdrawDecisions` + tests | 2.0 |
| `prmSimilarRecordsPanel` + Jest | 4.0 |
| PAR OmniScript new version wiring | 1.0 |
| Re-check and apply Remote Actions + IP new version + tests (gate 5) | 2.5 |
| QA deployment, replay cases R1–R11, limit measurements, retrospective run over the 768 cases | 2.0 |
| Business walkthrough and fixes | 0.5 |
| **Total** | **20.0** |
| Contingency if gate 1 needs the Text Block fallback | +2.0 |

*AI-estimated — validate with the team.*
