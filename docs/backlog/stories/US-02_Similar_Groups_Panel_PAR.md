# USER STORY 2: Similar groups panel on the live PAR form

> **Backlog ID:** US-02 · **Epic:** [EPIC-01](../epics/EPIC-01_Duplicate_Prevention_Screen_Guard.md) · **Feature:** [F-02 Similar groups on the live PAR form](../features/F-02_Similar_Groups_On_PAR.md)
> **Priority:** P0 · **Points:** 13 (XXL) · **Remaining dev days:** 4.0 · **Depends on:** US-01 · **Blocks:** US-06, US-07, US-08, US-09, US-10
> **Build status (checked against this repository, 11 Dec 2026):** **Component built, not live.** `prmSimilarRecordsPanel` (27 Jest tests) and the group service are deployed to QA and run on the POC copy only; the live PAR form (v118) does not host them. Open: the designer-built PAR version, Gate 3 parity evidence, retiring the old exact-match warning. The panel and service still say the group "will be checked again at submit", but this epic ships no submit check — that copy must change.
> **Authoring note:** the story below is the refined 11 Nov 2026 draft, unchanged. Identifiers in it were masked when it was published here. Where it disagrees with the build status above, the status line is the current fact.


**Persona:** Credentialing Specialist
**Priority:** P0
**OmniScript:** `PRM/PractitionerParticipationForm/English` — active **v118** in QA → new version (expected **v119**) built in the OmniStudio designer
**Integration Procedures:** None changed. The group type-ahead IP `PRM_IPExtractGroupNameBasedOnTINNPI` (called by element `IPExtractGroupName`) and the submit chain `PRM_CreateParFormRecordsContainer` → `PRM_CreateParFormRecords` are untouched.
**LWC:** `prmSimilarRecordsPanel` (existing, small change) · `prmTextElementOverrideForGroupSelection` (existing, unchanged — receives the hand-off)
**Epic:** Stop duplicate groups and practice locations at entry (screen guard, all five forms)
**Depends on:** US-1 (shared matching hardening: 80% line in Custom Metadata, large-pool timing, existing-account no-match fix)
**Relevant Requirements:** `Duplicate_Group_Check_Solution_Design.md` §6, §7.1, §7.8, §12 (Gates 1–3) · `Duplicate_Group_Check_POC_Designer_Steps.md` Part B and Part C · `Demo_Script_Duplicate_Group_And_Location.md` §3 (G1–G7) · supersedes old-epic US-4 (`Duplicate_Group_Prevention_User_Stories.md`) for the screen behaviour

---

## Story

**As a** Credentialing Specialist,
**I want** the PAR Group step to show me existing groups that match the one I am entering, stop me when it is
the same group, warn me when it is a close match, and let me reuse the existing group in one click,
**So that** I stop creating second copies of groups that already exist, without being slowed down when the
group is genuinely new.

**Why it matters:** QA holds 1,585 duplicate groups (1,821 extra Accounts); 768 were created by a person on a
form while the original already existed, and 92% of those differ only by punctuation, "&"/"and" or a mix — the
current exact-name warning never fires for them. The business saw the panel catch these cases in the
2026-11-11 demo on a throwaway copy of the form. This story puts it on the real PAR form.

**What this story does not do (stated plainly, per the epic decision):** it is a screen-level guard only.
There is no re-check at submit, no decision log, and no database unique key. A duplicate can still be created
if the check fails open on a technical error, if the group is created through another channel, or if two
specialists enter the same new group at the same time.

---

## Scope

| Flow | OmniScript | Affected Step / Block | Data Source |
|---|---|---|---|
| PAR (Practitioner Participation) | `PRM/PractitionerParticipationForm/English` v118 → new version | Step `PractionerGroup` → Block `GroupInformation` (repeat, `repeatLimit` 4) | `PRM_DuplicateMatchService.findSimilar` / `viewDifferentAccounts` (read-only Apex, built in the POC) |

**In scope:** the new PAR version (panel placed, `DuplicateAccountError` retired), the LWC changes listed in
Technical Implementation, proof of POC Gates 1, 2 and 3 on the new version, PAR regression, activation and rollback.

**Out of scope:** matching rules and timing (US-1), the location panel and typeahead on the embedded address
form (US-3, US-4), other forms (US-6 to US-9), accessibility sign-off and removing the POC copies (US-10),
submit-time re-check and decision log (epic decision — not built). `PRM_DuplicateSubmitGuard` exists in the
org but stays unwired.

---

## Current State (from codebase and QA, verified 2026-11-11)

### PAR OmniScript — QA active v118 (`[sf-id]`, last modified 2026-10-08)

Block `GroupInformation` (repeat, limit 4) elements in order (from `OmniProcessElement`):

| Seq | Element | Type | Note |
|---|---|---|---|
| 0 / 1 | `GroupNPI` / `GroupTaxId` | Text | Required inputs the panel reads |
| 2 | `TextElemOverrideForGroupSelection` | Text Block → LWC override `prmTextElementOverrideForGroupSelection` | Opens the Group Selection modal when an existing group is chosen |
| 3 | `pnc` | Formula | |
| 4 | `NpiErrorBlock` | Text Block | |
| 5 | `CheckDelegatedGroup` | IP Action | **Inactive** in v118 |
| 6 | `DelegatedGroupMessage` | Validation | |
| 7 | `FetchDelegatedGroup` | Line Break | |
| 8 | `GroupTypeAhead` | Type Ahead Block (child `IPExtractGroupName`, input `IsPNC = %IsPNCGroup%`) | Panel goes directly after this |
| 9 | `DuplicateAccountError` | Validation | **To retire.** Shows when `accountDuplicate = true` AND `AccountSelected` blank AND `SelectedAccountName` not blank. Message: "An existing Vendor Account with the same Tax ID exists, please select from the drop-down." |
| 10–33 | `LineBreak12`, `AutoSelectedAddress`, `SoloPractitionerValidation` (12.5), `UseAutoSelectedFacility`, `MSG_PNCGroup`, formulas `SelectedAccountName`, `AccountSelected`, `isDenialGroup`, `Group`, …, `PrimaryGroupSpecialty`, … | various | Unchanged |

Step-level formula `PractionerGroup:IsPNCGroup` = `IF(%PractitionerParticipationQuestion5% == "Yes", true, false)`.
The step also embeds `PRM/PractitionerParticipationAddressForm/English` (seq 36) — handled by US-3/US-4.

### `prmSimilarRecordsPanel` (deployed to QA, placed only in the POC copy)

- **Pattern:** Text Block **LWC override** (`OmniscriptBaseMixin(OmniscriptTextBlock)`), not a Custom LWC element —
  a Custom LWC element does not receive live data-JSON updates in this org (Designer Steps, "Why a Custom LWC
  element showed nothing"). This supersedes design §7.1.1/§7.1.2 (Custom LWC element + `customAttributes`).
- **Defaults** match PAR: step `PractionerGroup`, block `GroupInformation`, `GroupTaxId`, `GroupNPI`,
  `GroupTypeAhead-Block:GroupTypeAhead`, `GroupTypeAhead-Block:ExistingGroupId`, PNC read from
  `PractionerGroup:IsPNCGroup`, `sourceflow` = `PRM/PractitionerParticipationForm/English`, 5 Probable cards.
- **Row resolution:** `parseRowNumber` uses a substring parse of `JSONPath` (safe past row 9).
- **Searches only when** Tax ID = 9 digits, NPI = 10 digits and normalized name ≥ 3 characters; 400 ms debounce,
  8 s timeout, stale responses dropped by sequence number.
- **States** written to the row node `SimilarGroups.status`: `usedExisting`, `incomplete`, `searching`, `clear`,
  `confirmedOpen`, `probableOpen`, `probableReviewed`, `error`.
- **Next gate (`@api checkValidity`)** passes only for `usedExisting`, `clear`, `probableReviewed`, `error`.
  So today **an unreviewed Probable blocks Next** (Jest: "blocks a Probable match until reviewed as not a
  duplicate"), and `incomplete` / `searching` block too.
- **"Not a duplicate"** = reason picklist (2 reasons + Other with mandatory comment), stored session-only in
  `SimilarGroups.review` with request/probable fingerprints; restored on resume only when both fingerprints match.
- **"Use this group"** writes the candidate's `selectionPayload` into the row's `GroupTypeAhead-Block` via
  `omniApplyCallResp` and sets `usedExisting`. Payload (built in `PRM_DuplicateMatchService.buildSelectionPayload`):
  `GroupTypeAhead`, `AccountName`, `ExistingGroupId`, `TINID`, `CaseManagerId`, `CaseManagerNumber`, `PNC`,
  `Pending`, `IsActive`, plus `ExistingGroupIsActive` / `ExistingGroupEffFrom` for non-PNC.
  **Note:** the service *mirrors* the type-ahead's TINID rule (`selectTinId`) rather than calling
  `PRM_OmniUtils.getAccountMap` as design D5 intended — which is exactly why Gate 3 must be proven by a diff.
- **Error message today:** "We couldn't check for similar groups. You can continue; the group will be checked
  again at submit." — the second half is **no longer true** under the screen-only scope and must change.
- **Candidates:** Vendor record type, not Administrative, not error records. **Delegated-only groups are not
  excluded** (design P-3 recommended excluding them).

### `prmTextElementOverrideForGroupSelection` (unchanged, receives the hand-off)

- In its `jsonData` setter, when the row has `GroupNPI` + `GroupTaxId` + `GroupTypeAhead-Block:ExistingGroupId`
  and any differs from its cache, it runs DataRaptor `PRMDRCheckIfGroupIsDelegated`; if delegated = "Yes" it stops
  (the `DelegatedGroupMessage` validation shows); otherwise `fetchGroupData` calls
  `PRM_PARProviderSearch.getParProviderSearchData` and then: one location → auto-selects and saves; several →
  opens the Group Selection modal; none for the NPI → `clickClose` (new-location path).
- It also calls `PRM_ExistingAccountService.extractExistingAccount` when `SelectedAccountName` changes and writes
  `accountTermed` / `accountDuplicate` to the row — `accountDuplicate` feeds only `DuplicateAccountError`.
- When Tax ID or NPI changes it clears the row's `GroupTypeAhead-Block`, which returns the panel to search.
- Row index uses the single-character parse `charAt(lastIndexOf(":") - 1)`; safe for PAR's 5 rows.

### Org dependency index (`sf_deps.py callers`)

- `PRM_DuplicateMatchService` ← `PRM_DuplicateMatchServiceTest`, `PRM_DuplicateSubmitGuard`, `prmSimilarRecordsPanel`.
- `PRM_ExistingAccountService` ← `PRM_ExistingAccountServiceTest`, `prmGroupSelectionAncillaryProvider`, `prmTextElementOverrideForGroupSelection`.
- `prmSimilarRecordsPanel` ← none (OmniScript LWC overrides are not tracked by the index — expected).

### QA safety note (flag only — do not change QA)

On 2026-11-11 `PRM/PractitionerParticipationFormPOC/English` **v1 is active** (modified 14:06 UTC) and v2 is
inactive. v1 still has the three record-writing actions (`CreateParFormRecords`, `ExistingPrimaryAddressLogic`,
`RA_CreateCaseManagerAssociationsFinal`) — CQ-21. The demo ran on v2. Anyone testing the POC copy in QA today
can create real records.

---

## Acceptance Criteria

> Behavioural ACs use Pattern A in business language. Example data comes from the demo (verified in QA
> 2026-11-10); re-verify before QA because QA data drifts (the Nov-5 terminated example was reactivated a day later).

**AC-1 — Similar groups appear under the group name as the specialist types**

**Given** a Credentialing Specialist is on the PAR Group step, has entered a 9-digit group Tax ID and a 10-digit
group NPI, and is typing a group name without picking from the Group Name drop-down,
**When** they pause typing for about half a second,
**Then** a "Similar groups" section appears directly below Group Name for that group row only,
**And** each match card shows the group name, a Confirmed or Probable label, why it matched (for example "Same Tax ID", "Same legal name after normalization", "Name is 84% similar", "Same NPI" or "NPI differs"), the vendor number, Tax ID, participation status, effective-from date, and who created it and when.

**AC-2 — An exact match after tidying blocks Next (demo G1)**

**Given** a Credentialing Specialist enters Tax ID [tax-id-C], NPI [npi] and the name "union general surgery." in a new group row,
**When** the panel finishes checking,
**Then** "Union General Surgery" is shown as a Confirmed match with a "Use this group" button,
**And** pressing Next keeps them on the Group step with the message "This group already exists. Select "Use this group" to continue with the existing group.",
**And** no option to override or create the group anyway is offered.

**AC-3 — An existing duplicate is shown as more than one Confirmed card (demo G2)**

**Given** a Credentialing Specialist enters Tax ID [tax-id-G], NPI [npi] and the name "Biometrics, Inc.",
**When** the panel finishes checking,
**Then** both existing groups "Biometrics, Inc" and "Biometrics, Inc." are shown as Confirmed,
**And** Next stays blocked until one of them is used.

**AC-4 — A close match must be reviewed before Next (demo G3, G5)**

**Given** a Credentialing Specialist enters Tax ID [tax-id-H], NPI [npi] and the name "East Bay Pediatric Adolescent Medicine Associates",
**When** the panel finishes checking,
**Then** the close matches are shown as Probable with their similarity percentage and a warning banner,
**And** Next stays blocked for that row until the specialist either uses one of the shown groups or marks the group as not a duplicate (AC-5).

**AC-5 — "Not a duplicate" releases the row for this form only**

**Given** a Probable match is shown in a group row,
**When** the Credentialing Specialist chooses "Not a duplicate", picks a reason (and enters a comment when the reason is Other) and confirms,
**Then** the row shows "Reviewed — not a duplicate" with the reason,
**And** the reason is kept with this form only — it is not saved anywhere else and is not visible on any other form or request.

**AC-6 — Choosing Other without a comment is rejected**

**Given** a Credentialing Specialist has opened "Not a duplicate" and chosen the reason Other,
**When** they confirm without entering a comment,
**Then** the review is not accepted and the message "Select a reason. A comment is required when the reason is Other." is shown.

**AC-7 — "Use this group" behaves exactly like a manual pick from the drop-down (Gate 3)**

**Given** the Similar groups section shows a reusable Confirmed or Probable group,
**When** the Credentialing Specialist presses "Use this group",
**Then** Group Name shows the existing group's name and the row is treated as an existing-group selection,
**And** the same follow-up happens as when that group is picked from the Group Name drop-down: the Group Selection window opens when the group has several practice locations for the NPI, the single location is selected automatically when it has one, and the new-location path is taken when it has none,
**And** the information the form holds for that row is identical to a manual drop-down pick of the same group, so the records later created at submit are the same.

**AC-8 — Reusing a delegated group gives the same delegated message as a manual pick**

**Given** a match shown in the panel belongs to a delegated group,
**When** the Credentialing Specialist presses "Use this group",
**Then** the form shows the same delegated-group message, and stops in the same way, as when that group is picked from the drop-down.

**AC-9 — A terminated exact match blocks with no Use button (demo G6)**

**Given** a Credentialing Specialist enters Tax ID [tax-id-B], NPI [npi] and the name "PCN Medical Group LLC",
**When** the panel finishes checking,
**Then** the group is shown as Confirmed, marked Terminated, with no "Use this group" button and a reason that it is not available for new requests,
**And** Next stays blocked for that row.

**AC-10 — Nothing similar: no noise, but the Tax ID's groups can be browsed (demo G4, G7)**

**Given** a Credentialing Specialist enters Tax ID [tax-id-E], NPI [npi] and the name "Northstar Family Medicine LLC",
**When** the panel finishes checking,
**Then** the section says no similar groups were found and Next is not blocked,
**And** a "View all 28 groups with this Tax ID and NPI" link opens a list of 25 groups, and "Load more" adds the remaining 3.

**AC-11 — Each group row is checked and gated on its own (Gates 1 and 2)**

**Given** a Credentialing Specialist has three group rows where row 1 is a Confirmed duplicate, row 2 is clear and row 3 has a Probable match,
**When** they press Next,
**Then** they stay on the Group step with the blocking message shown on row 1 only,
**And** rows 2 and 3 show their own results unaffected,
**And** once row 1 uses the existing group, Next proceeds even though row 3 still shows its warning.

**AC-12 — A group already picked from the drop-down is left alone**

**Given** the Credentialing Specialist picked an existing group from the Group Name drop-down,
**When** the row refreshes,
**Then** the Similar groups section does not search and does not block Next.

**AC-13 — Changing the Tax ID, NPI or name checks the row again**

**Given** a row shows results, a "Not a duplicate" review, or a group used from the panel,
**When** the Credentialing Specialist changes that row's Tax ID, NPI or group name (or uses Change Group),
**Then** the earlier result and review are discarded and the row is checked again.

**AC-14 — Save for later and resume keep each row's state**

**Given** the Credentialing Specialist has a row with a "Not a duplicate" review and another row that used an existing group,
**When** they Save for later and later resume the form,
**Then** each row is checked again and shows the same result,
**And** the review is restored without asking again if the matches are unchanged, and is asked for again if the matches have changed.

**AC-15 — Previous and Save for later are never blocked**

**Given** a row has an unresolved Confirmed match,
**When** the Credentialing Specialist presses Previous or Save for later,
**Then** the action completes normally.

**AC-16 — The check fails open on a technical problem**

**Given** the similar-groups check cannot complete within 8 seconds or returns an error,
**When** the row's result is shown,
**Then** the section says "We couldn't check for similar groups. You can continue, but a duplicate may still be created." with a Retry option,
**And** Next is not blocked by the panel.

**AC-17 — The old exact-match warning no longer appears**

**Given** the new PAR version is active,
**When** a Credentialing Specialist types a name that exactly matches an existing group under the same Tax ID,
**Then** the message "An existing Vendor Account with the same Tax ID exists, please select from the drop-down." never appears,
**And** the Similar groups section handles the case instead (AC-2).

**AC-18 — PAR still works exactly as before for everything the panel does not touch**

**Given** the new PAR version is active,
**When** a Credentialing Specialist completes and submits PAR with an existing group picked from the drop-down, a genuinely new group, a PNC group, a delegated group and a solo-practitioner case,
**Then** the Group Selection window, Change Group, the delegated, PNC and solo-practitioner messages, Save for later and the records created at submit behave exactly as on the previous version.

---

## Technical Implementation (high-level)

No records are created or updated by this story (screen guard, zero DML; the panel's Apex is read-only), so
Pattern E field specifications are not needed.

| Component | Type | Change | AC ref |
|---|---|---|---|
| `PRM/PractitionerParticipationForm/English` | New OmniScript version from **v118** via the OmniStudio designer (**Create Version → Activate**) — never by writing `OmniProcessCompilation` | Step `PractionerGroup` → Block `GroupInformation`: add a **Text Block** named exactly `SimilarGroups` directly below Type Ahead Block `GroupTypeAhead` (seq 8), at block level (not inside the type-ahead block); Text empty; **LWC Component Override** = `prmSimilarRecordsPanel`; no custom attributes (defaults match PAR). Set Validation `DuplicateAccountError` (seq 9) inactive (delete if the designer shows no Active flag; v118 keeps it for rollback). Leave `TextElemOverrideForGroupSelection`, `DelegatedGroupMessage`, `MSG_PNCGroup`, `AccountSelected`, `SelectedAccountName`, `SoloPractitionerValidation` unchanged. Do **not** add Designer Steps Part B step 4 (`DuplicateGroupsBlockedScreen`) — that belongs to the out-of-scope submit guard. | AC-1, AC-11, AC-17 |
| `prmSimilarRecordsPanel` | Modified LWC | (1) Keep the built Next gate: an unreviewed Probable blocks Next until "Use this group" or "Not a duplicate" (decision 2026-11-11). (2) Replace the error copy "…will be checked again at submit" with "…You can continue, but a duplicate may still be created." (aligned with `prmSimilarLocationsPanel`). (3) Remove the header comment claiming `PRM_DuplicateSubmitGuard` is authoritative. No change to row resolution, hand-off or View all. | AC-4, AC-5, AC-11, AC-16 |
| `prmSimilarRecordsPanel/__tests__` | Jest | Keep "blocks a Probable match until reviewed"; assert the new error copy; keep the resume-fingerprint and row-12 parse tests. | AC-4, AC-14, AC-16 |
| Gate 1 — per-row state | QA proof on the new version (Preview, before activation) | Three rows; `GroupInformation[0].SimilarGroups.status` and `[2]…status` differ and survive Save for later → resume. Record whether `GroupTypeAhead` updates per keystroke or on blur. | AC-11, AC-14 |
| Gate 2 — per-row Next gate | QA proof | Row 1 Confirmed, row 2 clear → Next blocked; resolving row 1 releases it. Confirms the engine calls `checkValidity()` on every repeated Text Block override instance. | AC-2, AC-11 |
| Gate 3 — hand-off parity | QA proof (the main risk) | In row A press "Use this group"; in row B pick the same group from the type-ahead. Diff both rows' JSON after the override settles: `GroupTypeAhead-Block` (all keys incl. `TINID`, `CaseManagerId`, `PNC`, `Pending`, `ExistingGroupIsActive`, `ExistingGroupEffFrom`), plus row-level `SelectedAccountName`, `AccountSelected`, `ExistingGroupId`, `ExistingGroupSelected`, `PrimaryFacilityDetails`, `AdditionalFacilityDetails`, `MailingAddressForGroup`, `BillingAddress`, `pnc`, `DelegateGroup`, `accountTermed`. Repeat for: PNC (question 5 = Yes; no `ExistingGroupIsActive`/`ExistingGroupEffFrom`), a group with 1 / many / 0 locations for the NPI, a delegated group, a Probable card and a View-all card. Then, on the activated version in QA, submit both paths with the same group and compare created records field by field. Fallback if it fails: Gate 3 row in design §12. | AC-7, AC-8 |
| `PRM_DuplicateMatchService` | Existing Apex (no change in this story) | `findSimilar` / `viewDifferentAccounts`, user mode, read-only. Probable line comes from Custom Metadata after US-1. | AC-1–AC-4, AC-9, AC-10 |
| `prmTextElementOverrideForGroupSelection` | Existing LWC (no change) | Receives the hand-off; regression only. Its `accountDuplicate` write becomes unused on PAR once `DuplicateAccountError` is retired — leave it (`accountTermed` is still read). | AC-7, AC-18 |
| Activation and rollback | Release step | Retrieve v118 fresh from QA before editing (repo holds PAR up to v117). Coordinate with any other PAR version in flight (Denied/Terminated reuse, solo-practitioner restriction) so the new version is cut from the latest active. Rollback = reactivate v118. | AC-18 |

**Remaining risks to watch in Gate 3:** (a) the panel and the override both write the row with
`omniApplyCallResp`; the override builds its write from a snapshot of `PractionerGroup` taken in its setter, so
confirm it does not erase the panel's `SimilarGroups` node; (b) the service mirrors the type-ahead's TINID rule
instead of calling `PRM_OmniUtils` — any difference shows up as a `TINID` mismatch and would make the Data Mapper
treat the Tax ID as new; (c) the extra `SimilarGroups` node now travels to `PRM_CreateParFormRecords` in
`%PractionerGroup%` — confirm it is ignored (AC-18).

---

## Definition of done

- [ ] New PAR version (from v118) built in the designer, `SimilarGroups` placed after `GroupTypeAhead`, `DuplicateAccountError` inactive; activated in QA; v118 kept for rollback.
- [ ] Gates 1, 2 and 3 recorded with screenshots and the JSON diff (Gate 3 incl. PNC, 1/many/0 locations, delegated, Probable and View-all cards).
- [ ] Field-by-field comparison of records created by a "Use this group" submit vs a type-ahead-pick submit of the same group shows no difference.
- [ ] Demo cases G1–G7 re-run on the live PAR version give the results in AC-2 to AC-10 (re-verify the example data first).
- [ ] An unreviewed Probable blocks Next until "Use this group" or "Not a duplicate"; "Not a duplicate" is stored only in the form's data and survives Save for later/resume per AC-14.
- [ ] Fail-open shows the new message and does not block Next (simulate with an 8 s timeout or a forced Apex error).
- [ ] Jest suite for `prmSimilarRecordsPanel` passes; ESLint and Prettier clean.
- [ ] PAR regression (AC-18) passes; no new errors in `PRM_ExceptionLog__c` from `PRM_DuplicateMatchService.findSimilar` during the run.

---

## Clarification Questions (Before Implementation)

| # | Question | Recommendation | Default | Owner | Blocking? |
|---|---|---|---|---|---|
| 1 | **Decided 2026-11-11:** a Probable group match needs a review before Next (as built). It is the only friction against near-duplicates because there is no submit re-check. Note this differs from locations, where Probable is advisory, and from the demo line "a close match doesn't stop the form". | Keep as built | Review required | Product Owner | Closed |
| 2 | "Not a duplicate" records nothing outside the form. Is that enough for the reviewer? | Keep session-only; an audit object is out of this epic | Keep | Product Owner | No |
| 3 | Delegated-only groups are shown as candidates; design P-3 recommended excluding them. If shown, "Use this group" leads to the delegated message (AC-8). | Keep showing them on PAR — the specialist learns the group exists and gets the existing delegated message | Show | Product Owner | No |
| 4 | Terminated exact match (demo G6): is "no Use button, Next blocked, contact PDM to reactivate" the final route until the Denied/Terminated reuse stories land? (design P-2) | Yes | Block | Product Owner + PDM | No |
| 5 | The panel also holds Next while the Tax ID, NPI or name is incomplete and for up to 8 s while searching. Acceptable? (The fields are already required.) | Yes | Keep | Product Owner | No |
| 6 | If Gate 3 shows a JSON difference (most likely `TINID`), fix in `PRM_DuplicateMatchService` by calling the type-ahead's own method, or accept? | Fix in Apex before activation (+1–2 days, folded into US-1 if still open) | Fix | Tech lead | Yes, if Gate 3 fails |
| 7 | Is any other PAR version being prepared from v118 (Denied/Terminated reuse, other fixes)? | Sequence the releases; cut this version from whatever is active at build time | Sequence | Release manager | Yes |

---

## Impact Analysis

| Component | Type | Impact Level | Description |
|---|---|---|---|
| `PRM/PractitionerParticipationForm/English` | OmniScript | HIGH | New version; new element on the Group step; one validation retired |
| `prmSimilarRecordsPanel` | LWC | MEDIUM | Error copy and comment change only; Next gate unchanged |
| `prmTextElementOverrideForGroupSelection` | LWC | MEDIUM | Unchanged code; now also triggered by the panel's hand-off; regression risk on row writes |
| `PRM_ExistingAccountService` | Apex | LOW | Still called by the override; its duplicate flag is no longer shown on PAR (fix ships in US-1) |
| `PRM_CreateParFormRecordsContainer` / `PRM_CreateParFormRecords` | IP | LOW | Unchanged; receive one extra JSON node per row |
| `PRM_IPExtractGroupNameBasedOnTINNPI` | IP | LOW | Unchanged; Gate 3 compares against its output |
| US-6 Add Additional Groups | Story | MEDIUM | Reuses this placement and the Gate 3 result |

---

## Estimated Effort

| Component | Change Type | Size | Points | Notes |
|---|---|---|---|---|
| PAR new version (place panel, retire validation) | OmniScript element | M | 2 | Designer work; retrieve v118 first |
| `prmSimilarRecordsPanel` error copy + comment | LWC | S | 1 | Copy change only; POC already built the panel and its Next gate |
| Jest updates | LWC test | S | 1 | Add copy assertions |
| Gates 1 and 2 on the live repeat block | QA proof | M | 2 | Includes Save for later/resume |
| Gate 3 parity (JSON diff + created-record diff, all variants) | QA proof | L | 3 | Highest risk; may trigger CQ-6 fix |
| PAR regression (AC-18) | QA | L | 3 | Existing, new, PNC, delegated, solo, termed |
| Activation, rollback runbook, version coordination | Release | S | 1 | |

**Total Estimated Effort:** 13 points — XXL (AI-estimated — validate with team)

**Remaining dev days:** about **4.0 developer-days** (LWC + Jest 0.5, OmniScript version 0.5, Gates 1–3 incl. diffs 1.5,
regression 1.0, activation 0.5). The POC already built and deployed the panel, its Apex and tests, so none of that
is re-counted. Add **+1.5 days** if Gate 3 finds a payload mismatch (CQ-6).
