# USER STORY 9: Ancillary rollout — "Similar providers" panel on the Provider step

> **Backlog ID:** US-09 · **Epic:** [EPIC-01](../epics/EPIC-01_Duplicate_Prevention_Screen_Guard.md) · **Feature:** [F-04 Rollout to the other four forms](../features/F-04_Rollout_To_Other_Forms.md)
> **Priority:** P0 · **Points:** 15 (XXL) · **Remaining dev days:** 4.5 · **Depends on:** US-02 · **Blocks:** US-10
> **Build status (checked against this repository, 11 Dec 2026):** **Not started.** Confirmed in the code: the group panel is parameterised for a step plus block and its wording says "group"; a step without a block and "provider" wording are part of this story.
> **Authoring note:** the story below is the refined 11 Nov 2026 draft, unchanged. Identifiers in it were masked when it was published here. Where it disagrees with the build status above, the status line is the current fact.


**Persona:** Ancillary Cred Specialist
**Priority:** P0
**OmniScript:** `PRM/AncillaryProviderForm/English` (QA active **v44**, `[sf-id]`, verified 2026-11-11) — new version from v44
**Integration Procedures:** N/A (no IP change). Read but unchanged: `PRM_PrepareAncillaryAddressScreenData` (active v2), `PRM_AncillaryFormRecordsCreationParent` (active v2)
**LWC:** `prmSimilarRecordsPanel` (existing, POC-built — extended), `prmGroupSelectionAncillaryProvider` (existing picker — regression and hand-off parity only)
**Relevant Requirements:** Epic "Stop duplicate groups and practice locations at entry (screen guard, all five forms)"; `Duplicate_Group_Check_Solution_Design.md` §7.1, §7.9, §12 (Gate 3), §17; old epic `Duplicate_Group_Prevention_User_Stories.md` host table (Ancillary row); depends on **US-1** (shared matching hardening) and **US-2** (panel proven on PAR, Gate 3 pattern)

---

## Story

**As an** Ancillary Cred Specialist,
**I want** the Ancillary form's Provider step to show me existing providers that look like the one I am entering — blocking me when it is clearly the same provider and advising me when it is only probably the same —
**So that** I reuse the existing ancillary provider instead of creating a second vendor account for the same Tax ID and name.

**Why it matters:** the Ancillary form creates the vendor account, Case and Case Manager in one submission. A provider entered by hand with a slightly different spelling ("Lodi Pharmacy Inc" vs "LODI PHARMACY, INC.") creates a duplicate vendor that then carries its own locations, licences and network rows. The PAR form gets the same guard in US-2; without this story the Ancillary form stays the open door.

**Limitation (stated plainly):** this is a screen-level guard only. If the check errors and fails open, if a provider is created through another channel, or if two specialists enter the same new provider at the same moment, a duplicate can still be created. There is no submit-time re-check, no decision log and no database unique key in this epic.

---

## Scope

| Flow | OmniScript | Affected Step | Data Source |
|------|------------|---------------|-------------|
| Ancillary provider credentialing | `PRM/AncillaryProviderForm/English` (new version from v44) | `Provider` (Provider Information) — flat step, no block | `PRM_DuplicateMatchService.findSimilar` (read-only, user mode) via `prmSimilarRecordsPanel` |
| Ancillary provider credentialing | same | `Addresses` (practice location entry) | **Out of scope for this epic — see "Location panel and typeahead: not applicable" below** |

**In scope**
- "Similar providers" panel on the Provider step, after the Provider Name type-ahead.
- Same matching rules as every other host (from US-1): Confirmed blocks Next; Probable at or above the tunable line (80%, Custom Metadata) shows the score and must be reviewed (Use, or "Not a duplicate") before Next, as on PAR; same group + same NPI + same address but a different practice name is Probable (CQ-3); terminated providers are shown but cannot be reused; "Not a duplicate" is remembered for this form only.
- "Use this provider" hands off exactly as a manual type-ahead pick does, including the existing-provider address prefill on the next step.
- Apex access for Ancillary Cred Specialists through their own permission set.

**Out of scope**
- Duplicate practice-location panel and Address Line 1 typeahead on the Ancillary `Addresses` step (not applicable — reasons below; recommended as a follow-on).
- Submit-time re-check, decision audit object, steward override, clean-up of existing duplicate vendors.

### Location panel and typeahead: not applicable to the Ancillary form (decided from the v44 elements)

Queried `OmniProcessElement` for v44 on 2026-11-11 (SOQL archive `2026-11-11_DuplicatePreventionScreenGuardEpic.md`, "US-9: Ancillary form v44 element tree"). The location panel (`prmSimilarLocationsPanel`) and typeahead (`prmLocationAddressTypeahead`) do **not** apply, for four reasons:

1. **Nothing is inherited.** The Ancillary form does not embed `PRM/PractitionerParticipationAddressForm/English`. Its only embedded OmniScripts are `AncillarySubcontractorQMInfoScreen`, `AncillaryTypesAndServices` and `AncillaryproviderFormDocumentation`. Add Additional Groups gets the location guard for free through address form v61; Ancillary does not.
2. **Different data contract.** Ancillary address entry lives on its own step `Addresses`: block `Physical_Address` (`paAddressLine1`, `paAddressLine2`, `paCity`, `paState`, `paZip`, `paZip4`, `paPhone`…) and the repeat block `additionalOfficeLocation` (limit 9: `additionalLocationName`, `additionaladdressLine1`, `additionalCity`, `additionalState`, `additionalZip`…). The location panel resolves rows under `PractitionerAddress:GroupAddressBlock|g` and `AdditionalAddressesBlock:AdditionalAddress|n`, and its "Use this location" writes `FacilityId`, `IsAdditionalAddressSelected`, `AdditionalAddress*`, `PrimaryOfficeAddressBlock` and the `GroupInformation` mirror. None of those keys exist on the Ancillary form, and `PRM_AncillaryFormRecordsCreationParent` receives only `%Addresses:Physical_Address%` and `%Addresses:additionalOfficeLocation%`. A "Use this location" button would write keys nothing reads, so the specialist would believe a location was reused when a new one is still created. The typeahead replaces `PrimaryOfficeAddressLine1` / `AdditionalAddressLine1`, which also do not exist here.
3. **Existing locations are already loaded for an existing provider.** When the selected provider, Tax ID or NPI changes, `SV_AddressPrefillKey` → `PRM_PrepareAncillaryAddressScreenData` (active v2) returns the provider's `PrimaryFacilityDetails` and `ExistingAdditionalAddresses`, and `prmAdditionalAddressValidation` on `AddressValidation` receives `isExistingAccount` / `isExistingNPI`. The screen already presents the existing provider's locations.
4. **The elements named in the host table are review-only.** `AddAddressZip` sits in `ReviewAdditionalOfficeLocations` and `ReviewAddresses` is a block of Formula elements, both on the `Review` step. They display entered data; there is nothing to guard there.

**Residual risk:** on an existing provider, a specialist can still type a *new* additional office that is the same as one already on record. Closing it needs an Ancillary adapter for the location service (row paths for `Physical_Address` / `additionalOfficeLocation`, a hand-off into the prefill structure, and parity with the records IP). That is a separate story (Clarification Question 1), not a configuration of the PAR components.

---

## Current State (from codebase)

### `PRM/AncillaryProviderForm/English` v44 — `Provider` step (QA, 2026-11-11)

- **Flat step, no block.** Inputs are direct children of `Provider`: `npi` (Text, seq 6), `taxId` (Text, seq 7), `TermedAccountError` (Validation, seq 8), `TextElemOverrideForGroupSelection` (Text Block, seq 9, `lwcComponentOverride = prmGroupSelectionAncillaryProvider`), `GroupTypeAhead` (Type Ahead Block, seq 10, label "Provider Name", `typeAheadKey = AccountName`, child DataRaptor `PRMDRExtractGroupNameBasedOnTINNPI` on `taxId`), `providerDBAName` (seq 11), `providerName` (Formula, seq 12).
- **Step validation:** `validationRequired = true`, `allowSaveForLater = true` — a custom LWC's `checkValidity()` is honoured on Next.
- **After the step:** `TaxonomyNotFilledSE`, `ValidateNPI` (`PRM_ValidateNPIContainer`, NPI-2), `SV_AddressPrefillKey` (`'GRP:' + Provider:GroupTypeAhead-Block:ExistingGroupId + '|TIN:' + Provider:taxId + '|NPI:' + Provider:npi + '|SEL:' + Provider:GroupSelectionStamp`), `PRM_PrepareAncillaryAddressScreenData` (runs only when the key changed), `SV_AddressPrefillApplied`.
- **Terminated provider:** `TermedAccountError` blocks with "You entered information for the terminated group…" when `Provider:accountTermed = true`.

### `prmGroupSelectionAncillaryProvider` (picker, `force-app/main/default/lwc/prmGroupSelectionAncillaryProvider/`)

- Reads `jsonData.Provider` directly (no block): `npi`, `taxId`, `GroupTypeAhead-Block.ExistingGroupId` / `GroupTypeAhead` / `AccountName` / `AccountDBAName`.
- Calls `PRM_ExistingAccountService.extractExistingAccount` to set `accountTermed`; runs `PRMDRCheckExistingGroupNPI`; on a new account Id calls `fetchGroupData`, which writes `ExistingGroupData`, `ExistingAdditionalAddresses`, `PrimaryFacilityDetails`, `AdditionalFacilityDetails` into `Provider` via `omniApplyCallResp`.
- `Provider:GroupSelectionStamp` (used in the prefill key) is **not written by any file in source** — it is either set by a QA-only change or always blank. Must be confirmed for hand-off parity (Clarification Question 3).

### `prmSimilarRecordsPanel` (POC-built, `force-app/main/default/lwc/prmSimilarRecordsPanel/`)

- `@api` properties: `stepname` (default `PractionerGroup`), `blockname` (default `GroupInformation`), `taxidfield`, `npifield`, `namefield`, `selectedidfield`, `ispnc`, `sourceflow`, `maxprobableresults`.
- **Does not support a step without a block today.** `readRow()` reads `dataJson[stepname][blockname]`; with an empty `blockname` it returns `{}` so the panel stays idle. `applyRowValues()` returns early for the same reason, so `SimilarGroups` would never be saved. The old epic's assumption of "configuration only, `blockname` empty" does not hold.
- **Wording is group-specific.** "group(s)" is hard-coded in the JS messages and the HTML (17 and 13 occurrences); there is no label/noun property, so "Similar providers" and "Use this provider" need a code change.
- Writes its state under the row key `SimilarGroups` (hard-coded); hand-off writes `GroupTypeAhead-Block` with the payload from `PRM_DuplicateMatchService.buildSelectionPayload` (`GroupTypeAhead`, `AccountName`, `ExistingGroupId`, `TINID`, `CaseManagerId`, `CaseManagerNumber`, `PNC`, `Pending`, `IsActive`, …). No `AccountDBAName` — the picker falls back to the name.

### `PRM_DuplicateMatchService` / `PRM_DuplicateCandidateSelector`

- Candidates are Accounts with the Vendor record type (`PRM_GlobalConstant.RECTYPEID_VENDOR`) and participation status not Administrative — the same record type the Ancillary type-ahead returns. PAR groups and ancillary vendors share it, so a PAR group under the same Tax ID can appear as a "similar provider" (Clarification Question 2).
- Errors are logged through `PRM_ExceptionLogger` as `PRM_DuplicateMatchService.findSimilar` with `{rowNumber, sourceFlow}` only.

### Permission sets (`force-app/main/default/permissionsets/`, QA 2026-11-11)

- `PRM_CredentialingUser` grants `PRM_DuplicateMatchService`, `PRM_LocationDuplicateMatchService`, `PRM_ExistingAccountService`.
- `PRM_AncillaryCredSpecialist` grants **none** of them (it has `PRM_OmniUtils`). In QA all 3 non-admin Ancillary Cred Specialists also hold `PRM_CredentialingUser` (4 of 8 assignees overall), which is the only reason the Ancillary picker's Apex works for them today.

---

## Acceptance Criteria

**AC-1 — Clearly the same provider blocks the Provider step**

**Given** an Ancillary Cred Specialist is on the Provider Information step and has not picked a provider from the Provider Name list,
**When** they enter a Tax ID and a provider name that matches an existing active provider under that Tax ID after ignoring case, punctuation, spacing and legal suffix spelling (for example "LODI PHARMACY, INC." against "Lodi Pharmacy Inc"),
**Then** a "Similar providers" panel appears below Provider Name showing the existing provider marked "Confirmed match",
**And** Next is blocked with a message telling them to use the existing provider,
**And** the message and class are stated in text, not only by colour.

**AC-2 — Use this provider behaves exactly like picking from the list**

**Given** the panel shows a Confirmed or Probable provider that can be reused,
**When** the Ancillary Cred Specialist selects "Use this provider",
**Then** the Provider Name shows that provider and the existing-provider details load just as they do when the same provider is picked from the Provider Name list,
**And** the Addresses step opens pre-filled with that provider's existing locations, identical to a manual pick of the same provider,
**And** the panel shows that an existing provider is in use and Next is no longer blocked by the panel.

**AC-3 — A probable match must be reviewed before Next**

**Given** an Ancillary Cred Specialist enters a Tax ID and a provider name that is close to, but not the same as, an existing provider under that Tax ID, at or above the agreed similarity line,
**When** the panel finishes checking,
**Then** the existing provider is shown as "Probable match" with its similarity score,
**And** Next stays blocked until they either use the provider or mark it "Not a duplicate".

**AC-4 — Same provider details but a different practice name is Probable, not Confirmed**

**Given** an existing provider has the same Tax ID, the same NPI and the same address as the one being entered, but a different practice name,
**When** the panel finishes checking,
**Then** the existing provider is shown as "Probable match", not "Confirmed match",
**And** the Ancillary Cred Specialist may continue after reviewing it.

**AC-5 — "Not a duplicate" is remembered for this form only**

**Given** the panel shows one or more Probable providers,
**When** the Ancillary Cred Specialist marks them "Not a duplicate",
**Then** they may continue to the Addresses step,
**And** after Save for Later and resume of the same form the choice is still applied while the entered details are unchanged,
**And** the choice is not visible on any other form or to any other specialist.

**AC-6 — Terminated providers are shown but cannot be reused**

**Given** the only Confirmed provider under the entered Tax ID and name is terminated,
**When** the panel finishes checking,
**Then** it is listed with its terminated status and no "Use this provider" action,
**And** Next stays blocked with the agreed message for terminated providers,
**And** the existing terminated-provider message on the step does not contradict the panel's message.

**AC-7 — Picking from the Provider Name list needs no further review**

**Given** the Ancillary Cred Specialist picked an existing provider from the Provider Name list,
**When** the Provider step is shown,
**Then** the panel is idle and does not block Next,
**And** if they change the Tax ID or clear the selection, the panel checks again.

**AC-8 — A failed check never stops the specialist**

**Given** the check fails or takes longer than 8 seconds,
**When** the panel reports the problem,
**Then** the entered values are kept, Next is allowed, and the message says the check could not run and a duplicate may still be created, with a Retry action,
**And** the failure is recorded for support follow-up.

**AC-9 — Ancillary Cred Specialist access** *(Pattern C)*

- **PRM_AncillaryCredSpecialist:**
  - Apex class access: `PRM_DuplicateMatchService` (enabled)
  - Apex class access: `PRM_ExistingAccountService` (enabled — the existing Ancillary picker already calls it; today it works only for users who also hold `PRM_CredentialingUser`)
  - Object level / Field level: no change (the panel reads only Account, Identifier, HealthcareProviderNpi and HealthcareFacility fields the Provider Name list already shows; user mode)
- **PRM_CredentialingUser:** no change (already grants both classes).

**AC-10 — Existing Ancillary submission is unchanged**

**Given** an Ancillary Cred Specialist completes the Ancillary form for an existing provider (picked from the list or via "Use this provider") and, separately, for a genuinely new provider,
**When** they submit,
**Then** the provider, Case, Case Manager, locations, licences and identifiers created are the same as on the current live form for the same input,
**And** the panel's own saved state causes no error and no extra record.

---

## Technical Implementation (high-level)

No record-creating outcomes exist in this story (screen guard, zero DML), so Pattern E field specifications are not needed.

| Component | Type | Change | AC ref |
|---|---|---|---|
| `prmSimilarRecordsPanel` | Existing LWC (POC-built) | **Step-level mode:** when `blockname` is blank, `readRow()` reads `dataJson[stepname]` and `applyRowValues()` writes `{ [stepname]: {...stepNode, ...rowValues} }`; `rowNumber` fixed at 1. Jest for both the blank and the repeat paths (PAR unchanged). | AC-1, AC-5, AC-7 |
| `prmSimilarRecordsPanel` | Existing LWC | **Noun properties:** new `@api recordnoun` / `recordnounplural` (default "group" / "groups") used by every message, the title ("Similar providers"), "Use this provider" and the View-all header. No PAR copy change with the defaults. Jest. | AC-1–AC-6 |
| `PRM/AncillaryProviderForm/English` | New OmniScript version from v44 (**OmniStudio designer** Create Version → Activate, or DataPack — never `OmniProcessCompilation`) | Custom LWC element `SimilarGroups` (keeps the panel's state key) in `Provider` after `GroupTypeAhead` (between seq 10 and 11). Properties: `stepname = Provider`, `blockname` blank, `taxidfield = taxId`, `npifield = npi`, `namefield = GroupTypeAhead-Block:GroupTypeAhead`, `selectedidfield = GroupTypeAhead-Block:ExistingGroupId`, `ispnc = false`, `sourceflow = PRM/AncillaryProviderForm/English`, `recordnoun = provider`, `recordnounplural = providers`. Nothing else changes. | AC-1–AC-8 |
| `prmGroupSelectionAncillaryProvider` | Existing LWC | No change expected. **Gate 3 (Ancillary):** prove that the panel's `GroupTypeAhead-Block` write triggers this picker's `fetchGroupData` and changes `SV_AddressPrefillKey` so `PRM_PrepareAncillaryAddressScreenData` runs. If `GroupSelectionStamp` is required, the panel must set it as the picker's modal does (CQ-3). | AC-2 |
| `TermedAccountError` (Validation, v44) | OmniScript element | Unchanged; verify its message and the panel's terminated message agree (P-2 wording). | AC-6 |
| `PRM_DuplicateMatchService` / `PRM_DuplicateMatchNormalizer` / `PRM_DuplicateCandidateSelector` | Existing Apex | No Ancillary-specific change. Consumes US-1 (80% line in Custom Metadata, CQ-3 Probable rule, coverage, large-pool timing). | AC-1, AC-3, AC-4 |
| `PRM_AncillaryCredSpecialist` | Modified permission set | Class access per AC-9. | AC-9 |
| Ancillary location duplicate check | — | **Not built** (see Scope). Follow-on story proposed. | — |

Deep design: `Duplicate_Group_Check_Solution_Design.md` §7.1 (panel), §7.9 (existing-account fix), §12 Gate 3.

---

## Definition of done

- [ ] AC-1, AC-3, AC-4, AC-6 replayed on the new Ancillary version in QA with real vendor records (group replay R1–R9 adapted to an ancillary vendor Tax ID; cases recorded with screenshots in the US-10 evidence pack).
- [ ] Gate 3 (Ancillary) passed: "Use this provider" vs a Provider Name list pick of the same provider gives an empty field-by-field diff of the `Provider` node and the Addresses step prefill.
- [ ] AC-5 verified across Save for Later and resume; AC-7 verified for a list pick and for clearing it.
- [ ] AC-8 verified by removing class access from a test user (panel fails open; error recorded).
- [ ] A user holding only `PRM_AncillaryCredSpecialist` (no `PRM_CredentialingUser`) sees the panel and the picker working (AC-9).
- [ ] Jest for `prmSimilarRecordsPanel` passes for step-level and repeat modes and both nouns; PAR copy unchanged with defaults.
- [ ] AC-10: one existing-provider and one new-provider Ancillary submission in QA create the same records as v44 for the same input.
- [ ] New version built through the OmniStudio designer or a DataPack; v44 kept as the rollback version.
- [ ] Location-panel "not applicable" decision accepted by the Product Owner and the follow-on story logged.

---

## Clarification Questions (Before Implementation)

| # | Question | Recommendation | Default | Owner | Blocking? |
|---|---|---|---|---|---|
| 1 | The location panel and typeahead do not fit the Ancillary address step (different elements, different hand-off, records IP reads other nodes). Accept "not applicable in this epic" and log a follow-on Ancillary location-check story? This narrows the ratified "all five forms" scope for locations. | Yes — log the follow-on with an Ancillary adapter (row paths, prefill-shaped hand-off, records-IP parity) | Group panel only on Ancillary | Product Owner | **Yes** (scope) |
| 2 | Candidates are all Vendor-record-type accounts, so a PAR medical group under the same Tax ID can show as a "similar provider" on the Ancillary form (and vice versa). Keep, or restrict to ancillary vendors? | Keep — the Provider Name list returns the same pool, so the panel and the list stay consistent; revisit if the walkthrough finds noise | Keep | Product Owner + Tech lead | No |
| 3 | `SV_AddressPrefillKey` includes `Provider:GroupSelectionStamp`, which no file in source writes. Is it set in QA by an undeployed change, or always blank? | Confirm in QA Preview on day 1; if the picker sets it on modal selection, the panel's hand-off must set it too | Assume blank | Developer | Yes (Gate 3) |
| 4 | Is "Similar providers" / "Use this provider" the agreed wording? | Yes, as in the host table | "Similar providers" | Product Owner | No |
| 5 | Terminated provider message: keep the existing "terminated group" text, or align both to the P-2 wording ("Contact Provider Data Management to reactivate")? | Align both to P-2 and say "provider" | P-2 wording | Product Owner + PDM | No |
| 6 | Grant class access through `PRM_AncillaryCredSpecialist` even though today's Ancillary users also hold `PRM_CredentialingUser`? | Yes — do not depend on a second permission set; check production assignments in US-10 | Grant | Tech lead | No |

---

## Impact Analysis

| Component | Type | Impact Level | Description |
|---|---|---|---|
| `PRM/AncillaryProviderForm/English` | OmniScript | HIGH | New active version; Provider step gains a blocking panel |
| `prmSimilarRecordsPanel` | LWC | MEDIUM | Step-level mode and noun properties; shared with PAR, AAG, Off-Cycle, Delegated — defaults keep their behaviour; Jest guards it |
| `prmGroupSelectionAncillaryProvider` | LWC | MEDIUM | Receives the hand-off; no code change expected |
| `PRM_PrepareAncillaryAddressScreenData` | IP | MEDIUM | Must run after "Use this provider" exactly as after a list pick |
| `PRM_AncillaryFormRecordsCreationParent` | IP | LOW | Unchanged; receives an extra `Provider:SimilarGroups` node it ignores |
| `PRM_AncillaryCredSpecialist` | Permission set | LOW | Two class accesses added |
| `TermedAccountError` | OmniScript element | LOW | Message alignment only |

---

## Estimated Effort

| Component | Change Type | Size | Points | Notes |
|---|---|---|---|---|
| `prmSimilarRecordsPanel` step-level mode + Jest | LWC | M | 2 | Two methods plus tests; PAR path regression in Jest |
| `prmSimilarRecordsPanel` noun properties + Jest | LWC | M | 2 | About 30 strings move behind two properties |
| `PRM/AncillaryProviderForm/English` new version | OmniScript element (designer) | M | 2 | One element, properties per Technical Implementation |
| Gate 3 (Ancillary) hand-off parity + prefill | Verification / possible LWC fix | L | 3 | Includes CQ-3 (`GroupSelectionStamp`) |
| `TermedAccountError` / panel message alignment | OmniScript / copy | S | 1 | |
| `PRM_AncillaryCredSpecialist` class access | Config | S | 1 | |
| QA replay (R1–R9 on an ancillary vendor) + submit regression (AC-10) | QA | L | 3 | |
| Location "not applicable" decision + follow-on story | Analysis | S | 1 | Analysis already done in this story |

**Total Estimated Effort:** 15 points — XXL (AI-estimated — validate with team)

**Remaining dev days:** about 4.5 developer-days. The POC already built the panel, the matching Apex and its tests, so the remaining work is the two panel extensions (1.5 days), the new Ancillary version and hand-off parity (1.5 days), access and copy (0.5 day) and QA replay with submit regression (1 day).
