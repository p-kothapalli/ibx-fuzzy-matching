# USER STORY 10: Release readiness — accessibility, restricted users, replay evidence, production build, rollback, POC clean-up and fail-open monitoring

> **Backlog ID:** US-10 · **Epic:** [EPIC-01](../epics/EPIC-01_Duplicate_Prevention_Screen_Guard.md) · **Feature:** [F-05 Release readiness](../features/F-05_Release_Readiness.md)
> **Priority:** P0 · **Points:** 24 (XXL) · **Remaining dev days:** 7.5 · **Depends on:** US-01 to US-09 · **Blocks:** —
> **Build status (checked against this repository, 11 Dec 2026):** **Not started.** Confirmed gap: none of the three LWCs logs a fail-open timeout (the 8-second timeout only changes the panel state).
> **Authoring note:** the story below is the refined 11 Nov 2026 draft, unchanged. Identifiers in it were masked when it was published here. Where it disagrees with the build status above, the status line is the current fact.


**Persona:** Credentialing Specialist (Ancillary Cred Specialist on the Ancillary form)
**Priority:** P0
**OmniScript:** every live version created by US-2 to US-9 — new versions of `PRM/PractitionerParticipationForm/English` (QA v118), `PRM/PractitionerParticipationAddressForm/English` (v61), `PRM/AddAdditionalGroups/English` (v7), `PRM/OffCycleCredentialing/English` (v64), `PRM/PractitionerCreation/English` (v27) with `PRM/DelegatedPractitionerAddressForm/English` (v12), `PRM/AncillaryProviderForm/English` (v44). POC copies to remove: `PRM/PractitionerParticipationFormPOC/English` v1 and v2, `PRM/PractitionerParticipationAddressFormLocPOC/English` v1
**Integration Procedures:** N/A (no IP change in this epic)
**LWC:** `prmSimilarRecordsPanel`, `prmSimilarLocationsPanel`, `prmLocationAddressTypeahead`
**Relevant Requirements:** `Duplicate_Group_Check_Solution_Design.md` §9, §10.2–10.3, §11.3, §13–§15; `Practice_Location_Duplicate_Check_Solution_Design.md` BR-16, BR-17, BR-26, §11.15, §14, §14.1, §15, §17, CQ-21; depends on **all** of US-1 to US-9

---

## Story

**As a** Credentialing Specialist,
**I want** the duplicate group and location checks to reach production only after they have been proven on the live forms with real records, work for keyboard and screen-reader users and for specialists with ordinary access, can be switched back in minutes, and report every time they could not run,
**So that** I can trust the "Confirmed" and "Probable" messages on every form, and the team knows when a duplicate may have slipped through.

**Why it matters:** the guard blocks Next on five production forms. A false block stops credentialing work; a silent failure lets duplicates through without anyone knowing. Today the POC evidence is not recorded (location Gates 0–8 have no evidence), the copies were built by API in a way that is not allowed in production, a POC copy that still writes records is **active in QA**, and an 8-second timeout leaves no trace in any log.

**Limitation (stated plainly):** this epic is a screen-level guard only. A check that fails open, a provider or location created through another channel, or two specialists entering the same new record at the same moment can still create a duplicate. Monitoring (AC-12) makes the first case visible; it does not prevent it.

---

## Scope

| Area | What | Where |
|---|---|---|
| Accessibility | Keyboard-only and screen-reader pass of the group panel, location panel and Address Line 1 typeahead | Every live host |
| Restricted users | A Credentialing Specialist and an Ancillary Cred Specialist with ordinary access, no View All | PAR, Ancillary (+ one smoke run per other host) |
| Replay evidence | Group R1–R9; location R1–R38 | Live versions in QA (not the POC copies) |
| Business sign-off | Credentialing Specialist and Product Owner walkthrough | QA |
| Production build | New versions through the OmniStudio designer or DataPack; Apex/LWC by deploy | Production |
| Access | Class access on `PRM_CredentialingUser` and `PRM_AncillaryCredSpecialist` | Production |
| Rollback | Re-activate prior versions | Production |
| POC clean-up | Deactivate and delete the three POC versions; resolve CQ-21 | QA (and confirm absent in production) |
| Monitoring | Fail-open errors in `PRM_ExceptionLog__c` | Production |

**Out of scope:** submit-time re-check (`PRM_DuplicateSubmitGuard` stays unwired), decision log object, database unique key, clean-up of existing duplicates, non-OmniScript channels. Group replay R10 and R11 test the submit re-check and are therefore not run.

---

## Current State (from codebase and QA, 2026-11-11)

### POC copies (QA `[org-alias]`, SOQL archive `2026-11-11_DuplicatePreventionScreenGuardEpic.md`, "US-9: Active Ancillary form version and POC copy activation state")

| OmniScript | Version | Id | Active | Note |
|---|---|---|---|---|
| `PRM/PractitionerParticipationFormPOC/English` | v1 | `[sf-id]` | **true** | Still has the three record-writing actions (CQ-21). Modified 2026-11-11 14:06 UTC |
| `PRM/PractitionerParticipationFormPOC/English` | v2 | `[sf-id]` | false | Record-writing actions removed; embeds the LocPOC copy |
| `PRM/PractitionerParticipationAddressFormLocPOC/English` | v1 | `[sf-id]` | true | Copy of address form v61 with the two location panels |

The design documents recorded the opposite state on 2026-11-10 (v2 active, v1 inactive). The activation flipped on 2026-11-11, so anyone launching the Group POC in QA now runs the version that writes records.

### Built by API, not by the designer

The POC copies were created by copying `OmniProcess` / `OmniProcessElement` rows and regenerating `OmniProcessCompilation` directly (location design §11.15 items 2–4). Salesforce documents that object as internal-only. The host's compiled definition also inlines the embedded address form, so a host must be re-activated after its embedded form changes.

### Permission sets (`force-app/main/default/permissionsets/`)

- `PRM_CredentialingUser` (source and QA): grants `PRM_DuplicateMatchService`, `PRM_LocationDuplicateMatchService`, `PRM_ExistingAccountService`.
- `PRM_AncillaryCredSpecialist` (the Ancillary equivalent — verified name): grants none of them today; US-9 adds `PRM_DuplicateMatchService` and `PRM_ExistingAccountService`. In QA all 3 non-admin Ancillary Cred Specialists also hold `PRM_CredentialingUser`; production assignments are unknown.
- `PRM_DuplicateMatchService` references `PRM_DuplicateSubmitGuard` (line 296), so the guard class must deploy with it even though it is not wired.

### Logging (`force-app/main/default/classes/`, `lwc/`)

- Group: `PRM_DuplicateMatchService.logError` → `PRM_ExceptionLogger.logException`, `PRM_ProcessName__c = 'PRM_DuplicateMatchService.findSimilar'`, payload `{rowNumber, sourceFlow}` (no OmniScript data).
- Location: `PRM_LocationDuplicateMatchService` logs `PRM_ProcessName__c = 'PRM_LocationDuplicateMatchService'` with only a request fingerprint — **no source flow**, so a location failure cannot be tied to a form.
- Client side: `prmSimilarRecordsPanel`, `prmSimilarLocationsPanel` and `prmLocationAddressTypeahead` do **not** import `PrmExceptionLoggerUtil` and log nothing. An 8-second timeout (`TIMEOUT_MS = 8000`) or a network failure — the most likely fail-open on large Tax IDs (6,284 groups) and large groups (AVR LAB SERVICES, 5,641 locations) — leaves no row anywhere.
- QA, last 30 days: 0 screen-guard rows in `PRM_ExceptionLog__c`.

### Evidence status

- Group: Gates 3 and 4 not proven (host-specific Gate 3 runs in US-2 and US-6 to US-9).
- Location: Gates 0–8 have no recorded evidence; Gate 3 (standardized address) and Gate 4 (hand-off parity) are the known gaps; CQ-26 county key fixed 2026-11-10, Gate 4 to re-run.
- Service coverage: `PRM_LocationDuplicateMatchService` 83% (raised to 85% in US-1).

---

## Acceptance Criteria

**AC-1 — Keyboard-only use of every panel**

**Given** a Credentialing Specialist who uses only the keyboard is on a Group step or an address step of any live form,
**When** similar groups or locations appear and they work through them with Tab, Shift+Tab, Enter, Space, the arrow keys and Escape,
**Then** every card, Compare, View all, Load more, "Use this …", "Not a duplicate", Retry and each typeahead option can be reached and operated in a logical order,
**And** the View-all window keeps focus inside it while open and returns focus to the button that opened it when closed,
**And** focus is never lost to the page body.

**AC-2 — Screen-reader announcements**

**Given** a Credentialing Specialist uses a screen reader on any live form,
**When** the check starts, finishes, blocks Next, fails, or a typeahead list opens,
**Then** each change is announced once in plain words, including the match class ("Confirmed match", "Probable match") and the score,
**And** a blocking message is announced as an alert,
**And** no meaning depends on colour alone and text meets the colour-contrast standard.

**AC-3 — Specialists with ordinary access see only what they may see**

**Given** a Credentialing Specialist and an Ancillary Cred Specialist who each hold only their standard credentialing access,
**When** they run the group and location replay cases that involve records they cannot see,
**Then** no group, provider or location they cannot see is shown or used to block them,
**And** everything they can see behaves exactly as it does for an administrator,
**And** no form data appears in the exception log.

**AC-4 — Group replay on the live forms**

**Given** the live versions of all five forms are active in QA,
**When** the group replay cases R1 to R9 are run on the live PAR form, and R1, R5, R7 and R9 on each of the other four forms,
**Then** every case gives its expected result,
**And** no genuinely different group among the 20 sampled under shared Tax IDs is shown as "Confirmed",
**And** the large Tax ID case completes within the agreed time.

**AC-5 — Location replay on the live forms**

**Given** the live address-form versions are active in QA,
**When** the location replay cases R1 to R38 are run on the live PAR form, and the cases agreed in US-7 and US-8 on Off-Cycle and Delegated,
**Then** every case gives its expected result with a screenshot and a recorded response,
**And** location Gates 0 to 8 each have recorded evidence,
**And** no case shows a false "Confirmed" block.

**AC-6 — Business walkthrough sign-off**

**Given** the replay evidence is complete,
**When** a Credentialing Specialist, an Ancillary Cred Specialist and the Product Owner walk through the agreed cases on each form,
**Then** they accept the wording, the block and advisory behaviour, and the reuse flow,
**And** any change they request is either fixed and re-run or recorded as a follow-on before release.

**AC-7 — Production versions are built the supported way**

**Given** the screen guard is being released to production,
**When** each new form version is created and activated in production,
**Then** it is created through the OmniStudio designer or a DataPack deployment, never by writing the compiled form definition directly,
**And** every form that embeds a changed address form is re-activated after it so the change is visible,
**And** each production version opens in the designer and previews without error.

**AC-8 — Access for both specialist roles** *(Pattern C)*

- **PRM_CredentialingUser** (production):
  - Apex class access: `PRM_DuplicateMatchService`, `PRM_LocationDuplicateMatchService`, `PRM_ExistingAccountService` (enabled)
  - Object level / Field level: no change (read-only, user mode; fields already visible in the existing pickers)
- **PRM_AncillaryCredSpecialist** (production):
  - Apex class access: `PRM_DuplicateMatchService`, `PRM_ExistingAccountService` (enabled — from US-9)
  - Object level / Field level: no change
- **Verification:** a user holding only `PRM_AncillaryCredSpecialist` (no `PRM_CredentialingUser`) runs the Ancillary panel without an access error.

**AC-9 — Rollback in minutes**

**Given** the screen guard is live in production and a serious defect is reported,
**When** the release lead follows the rollback runbook,
**Then** the prior version of each changed form is active again within 30 minutes,
**And** the forms behave exactly as before the release, with no data clean-up needed,
**And** the Apex and components may stay deployed unused.

**AC-10 — POC copies removed and the record-writing copy can no longer run**

**Given** the live versions have passed AC-4 to AC-6,
**When** the POC copies are retired,
**Then** neither POC form name has an active version and all three POC versions are deleted,
**And** nothing in QA or production still launches or embeds them,
**And** any records created while the record-writing POC version was active have been identified and reported to the Product Owner.

**AC-11 — The POC copy that writes records is made safe before anyone uses it again (CQ-21)**

**Given** the Group POC copy that still writes records is active in QA,
**When** the dev lead resolves CQ-21,
**Then** that version is deactivated, or its three record-writing actions are removed, before any further POC session,
**And** the decision and date are recorded in the location design's CQ-21 row.

**AC-12 — Every fail-open is recorded and reviewed**

**Given** a group check, location check or typeahead on any live form errors or times out and lets the specialist continue,
**When** support reviews the exception log,
**Then** the failure appears with the form it came from, the kind of failure (error or timeout) and the time, and without any form data,
**And** a saved view lists all screen-guard failures for the last 7 days,
**And** a named owner reviews it on an agreed schedule and raises a defect when failures exceed the agreed threshold.

---

## Technical Implementation (high-level)

No record-creating outcomes exist in this story (screen guard, zero DML), so Pattern E field specifications are not needed.

| Component | Type | Change | AC ref |
|---|---|---|---|
| `prmSimilarRecordsPanel`, `prmSimilarLocationsPanel`, `prmLocationAddressTypeahead` | Existing LWCs | Accessibility fixes from the audit (focus order, `aria-live="polite"` results, `role="alert"` block, combobox `aria-expanded`/`aria-activedescendant`, modal focus trap/restore, contrast). Jest assertions for each attribute. | AC-1, AC-2 |
| Same three LWCs | Existing LWCs | Client-side fail-open logging through `PrmExceptionLoggerUtil` on error and on the 8 s timeout: process name = component name, payload = `{sourceFlow, kind: error|timeout, elapsedMs}` only. Throttle to one log per element per form session. | AC-12 |
| `PRM_LocationDuplicateMatchService` | Existing Apex (read-only) | Add `sourceFlow` (passed by the panel/typeahead) to the log payload next to the fingerprint. Test asserts no OmniScript payload is logged. | AC-3, AC-12 |
| `PRM_ExceptionLog__c` | New list view (or report) "Duplicate screen guard failures — last 7 days" | Filter per SOQL archive "US-10: Fail-open monitoring" (process names `PRM_DuplicateMatchService%`, `PRM_LocationDuplicateMatchService%`, `prmSimilar%`, `prmLocationAddressTypeahead%`). | AC-12 |
| Restricted-user test users (QA) | Test set-up | One user with `PRM_CredentialingUser` only; one with `PRM_AncillaryCredSpecialist` only; no View All / Modify All. Plus the existing `System.runAs` Apex tests. | AC-3, AC-8 |
| Evidence pack `requirements/DuplicatePrevention/evidence/` (new) | Document | Group R1–R9 (R10/R11 excluded — submit re-check out of scope), location R1–R38, Gates 0–8, Gate 3 per host, accessibility and restricted-user results, screenshots, response fingerprints. Records re-checked first with the 2026-11-09 SOQL archive Query 9. | AC-4, AC-5, AC-6 |
| Production OmniScript versions | OmniStudio designer (Create Version → Activate) or DataPack | Rebuild each US-2–US-9 version in the target org; activate embedded address forms first (`PractitionerParticipationAddressForm`, `DelegatedPractitionerAddressForm`), then re-activate their hosts (PAR, Add Additional Groups, Delegated) so the inlined definition refreshes. **Never** write `OmniProcessCompilation`. | AC-7 |
| Production deploy manifest | Metadata deploy | Apex: `PRM_DuplicateMatchNormalizer`, `PRM_DuplicateCandidateSelector`, `PRM_DuplicateMatchService`, `PRM_DuplicateSubmitGuard` (dependency, not wired), `PRM_ExistingAccountService` fix, `PRM_AddressMatchNormalizer`, `PRM_LocationCandidateSelector`, `PRM_LocationDuplicateMatchService` + tests (`RunSpecifiedTests`); US-1 Custom Metadata; the three LWCs; permission sets. Validate first (`sf project deploy validate`). | AC-7, AC-8 |
| `PRM_CredentialingUser`, `PRM_AncillaryCredSpecialist` | Permission sets | Deploy the class access; verify with SOQL archive "US-9 / US-10: Duplicate-check Apex access…" and "…Ancillary Cred Specialists who also hold PRM_CredentialingUser" in production. | AC-8 |
| Rollback runbook | Document | Capture each form's **production** active version number before release (QA today: PAR v118, address form v61, AAG v7, Off-Cycle v64, Delegated v27 + Delegated address form v12, Ancillary v44); rollback = re-activate those in the designer (address forms first, then hosts). Optional destructive change for the class access. | AC-9 |
| POC copies | OmniStudio designer | CQ-21 first (deactivate v1 or remove its three record-writing actions), then deactivate `…FormPOC` and `…AddressFormLocPOC`, delete all three versions; search FlexiPages, quick actions and custom tabs for the two SubTypes; confirm neither exists in production. | AC-10, AC-11 |

---

## Definition of done

- [ ] Keyboard-only and screen-reader passes recorded for all three components on every live host (screen reader + browser pair agreed in CQ-4); all defects fixed or logged with an owner.
- [ ] Restricted-user runs pass for both roles; no OmniScript data in `PRM_ExceptionLog__c`.
- [ ] Group R1–R9 and location R1–R38 evidence recorded on the live QA versions; location Gates 0–8 and each host's Gate 3 have evidence; 0 false Confirmed in the 20-group sample.
- [ ] Walkthrough sign-off from a Credentialing Specialist, an Ancillary Cred Specialist and the Product Owner recorded.
- [ ] Production versions created through the designer or a DataPack; each opens in the designer and previews; hosts re-activated after their embedded address forms.
- [ ] Class access verified in production for both permission sets, including a user with only `PRM_AncillaryCredSpecialist`.
- [ ] Rollback runbook with production prior-version numbers written and rehearsed once in QA (re-activate, check, re-activate the new versions).
- [ ] CQ-21 resolved and recorded; the three POC versions deleted; no launcher references remain; records created by POC v1 identified and reported.
- [ ] Client-side and location-service logging deployed; the 7-day failure view exists; owner and threshold agreed; a forced timeout in QA produces exactly one log row with the source form.
- [ ] Jest and Apex tests pass (≥ 85% on changed Apex).

---

## Clarification Questions (Before Implementation)

| # | Question | Recommendation | Default | Owner | Blocking? |
|---|---|---|---|---|---|
| 1 | **CQ-21.** `PractitionerParticipationFormPOC` v1 (record-writing) is active in QA today and v2 is inactive — the reverse of 2026-11-10. Deactivate v1 now, or remove its three actions? | Deactivate v1 immediately (no one needs it; v2 covers every POC case) and delete all POC versions once the live versions pass replay | Flag only until the dev lead decides | Dev lead | **Yes** (data safety) |
| 2 | Were any Case Managers, groups or locations created from POC v1 while it was active? Who decides whether they are kept? | Query records created by the POC testers between the activation times and list them for the Product Owner | Report, do not delete | Dev lead + Product Owner | No |
| 3 | Production release path for OmniScripts: designer rebuild in production, or DataPack from QA? | DataPack from QA (repeatable, reviewable) with activation in production; designer rebuild only as a fallback | DataPack | Release manager | Yes |
| 4 | Which screen reader and browser pairs must pass (e.g. NVDA + Chrome, JAWS + Edge)? Is there a formal accessibility standard to cite? | NVDA + Chrome and JAWS + Edge, to WCAG 2.1 AA | NVDA + Chrome | Product Owner / Accessibility lead | No |
| 5 | Who owns the fail-open review, how often, and what threshold raises a defect? | Provider Data Management support lead, weekly; more than 5 failures in a week or any day with more than 2 on one form raises a defect | Weekly, 5 per week | Product Owner + Support | No |
| 6 | Do production Ancillary Cred Specialists also hold `PRM_CredentialingUser` (as all non-admins do in QA)? | Check with the archived query before release; the US-9 grant removes the dependency either way | Grant on both | Tech lead | No |
| 7 | Which Off-Cycle and Delegated location replay cases apply after US-7/US-8 (inline address step; Delegated address form)? | Take the subset US-7 and US-8 define; at minimum R1, R5, R14, R16, R26 equivalents | Subset from US-7/US-8 | QA lead | No |
| 8 | Rollback window: is 30 minutes acceptable for re-activating up to eight form versions? | Yes, with the runbook ordered address forms first | 30 min | Release manager | No |

---

## Impact Analysis

| Component | Type | Impact Level | Description |
|---|---|---|---|
| All US-2–US-9 OmniScript versions | OmniScript | HIGH | Production activation path, re-activation of hosts after embedded forms, rollback |
| `PRM/PractitionerParticipationFormPOC/English` v1/v2, `PRM/PractitionerParticipationAddressFormLocPOC/English` v1 | OmniScript (POC) | HIGH | Deactivated and deleted; v1 currently active and writes records |
| `prmSimilarRecordsPanel`, `prmSimilarLocationsPanel`, `prmLocationAddressTypeahead` | LWC | MEDIUM | Accessibility fixes and client-side logging; shared by every host |
| `PRM_LocationDuplicateMatchService` | Apex | LOW | Source flow added to the log payload |
| `PRM_CredentialingUser`, `PRM_AncillaryCredSpecialist` | Permission set | MEDIUM | Production class access |
| `PRM_ExceptionLog__c` | Object | LOW | New list view/report; more rows from client-side logging |
| `PRM_DuplicateSubmitGuard` | Apex | LOW | Deployed as a compile dependency only; not wired |

---

## Estimated Effort

| Component | Change Type | Size | Points | Notes |
|---|---|---|---|---|
| Accessibility audit (3 components × hosts) | QA | L | 3 | Keyboard + two screen-reader pairs |
| Accessibility fixes + Jest | LWC | M | 2 | Most ARIA is already in the panels; typeahead combobox is the main risk |
| Restricted-user set-up and runs | QA / config | M | 2 | Two QA users plus existing `runAs` tests |
| Replay evidence: group R1–R9 + location R1–R38 + Gates 0–8 on live versions | QA | XL | 5 | Location Gates 3 and 4 are the known gaps |
| Credentialing / Ancillary / Product Owner walkthrough + fixes | Business review | M | 2 | |
| Production OmniScript build (designer/DataPack), re-activation order | Release | L | 3 | Up to eight versions |
| Permission set verification in production | Config | S | 1 | Grants themselves come from US-2–US-9 |
| Rollback runbook + QA rehearsal | Release | S | 1 | |
| POC clean-up + CQ-21 + POC record audit | OmniStudio / analysis | M | 2 | |
| Fail-open logging (3 LWCs + location service) + 7-day view | LWC / Apex / config | L | 3 | |

**Total Estimated Effort:** 24 points — XXL (AI-estimated — validate with team)

**Remaining dev days:** about 7.5 developer-days (plus business time for the walkthrough). The POC already built the Apex, the panels, their ARIA basics and the replay matrices, so nothing is credited for design; what remains is evidence on the live versions (2.5 days), accessibility and restricted-user work (2 days), logging and monitoring (1 day), production build and rollback runbook (1.5 days) and POC clean-up (0.5 day).
