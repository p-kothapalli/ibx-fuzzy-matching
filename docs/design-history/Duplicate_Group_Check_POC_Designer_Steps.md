# PAR Duplicate Group Check POC — OmniStudio Designer Steps

**Date:** 2026-11-04
**Org:** QA (`[org-alias]`)
**Companion to:** `Duplicate_Group_Check_POC_Developer_Spec.md` (§6.1–§6.2, §7.1, §14, §16)

The Apex, the LWC and the permission-set entry are already deployed to QA. These steps create the two new
**inactive** OmniStudio versions, then run the POC gates. Element names below were checked against the QA
definitions of `PRM/PractitionerParticipationForm/English` v118 and `PRM_CreateParFormRecords` v31 (both active
on 2026-11-04).

**Do not activate either new version until Gates 1–5 pass.**

---

## View-only POC (current scope)

The current POC only **shows** similar groups. It does not block submit or create records. For this scope:

| Part | Needed? |
|---|---|
| Part A — submit guard in `PRM_CreateParFormRecords` | **No.** It only matters when records are submitted. |
| Part B — panel in the OmniScript | **Step 2 only**, built in the POC copy `PRM/PractitionerParticipationFormPOC/English` instead of a new PAR version. Steps 3–4 are not needed. |
| Part C — gates | **Gates 1–3 only**, in Preview. Gate 4 was covered by the sheet run (`Duplicate_Account_1102.csv`, 2026-11-04). Gate 5 is not needed. |

**Why a Custom LWC element showed nothing.** A Custom Lightning Web Component element does not receive live
data-JSON updates in this org, so the panel never saw the Tax ID or name that was typed. The panel is now a
**Text Block LWC override**, the same pattern `prmTextElementOverrideForGroupSelection` uses in this block.

**Setup in the POC OmniScript**

1. Delete the Custom LWC element you added.
2. In Step `PractionerGroup` → Block `GroupInformation`, drag a **Text Block** directly below the Type Ahead
   Block `GroupTypeAhead`, at block level (not inside the type-ahead block).
3. Name it `SimilarGroups`. Leave the text empty. Set **LWC Component Override** to `prmSimilarRecordsPanel`.
4. Do not add custom attributes. The panel's defaults match this block, and it reads `IsPNCGroup` from the
   `PractionerGroup` step.
5. Save and use **Preview**. The POC copy does not need to be active.
6. Enter a Tax ID, a 10-digit NPI and a group name. After about half a second, the panel lists Confirmed and
   Probable matches for that Tax ID. Each group row has its own panel.

**Keep the POC copy from creating records.** The copy still ends with three actions that write data:
`CreateParFormRecords` (`PRM_CreateParFormRecordsContainer`), `ExistingPrimaryAddressLogic`, and
`RA_CreateCaseManagerAssociationsFinal`. Delete them from the POC copy, or never go past the Review step. The
earlier actions in the copy only look up or validate data.

**Behavior to expect in Preview**

- The panel writes its result to `GroupInformation[n].SimilarGroups` in the data JSON. This is in-memory data
  only; no record is saved.
- The existing exact-name check (`ValidateDuplicateAccount` → `DuplicateAccountError`) is still in the copy, so
  an exact duplicate still stops Next with the old message. The panel shows its matches either way.
- A Confirmed match can also hold Next until the specialist picks **Use this group**. To move past a row while
  testing, pick a group or change the name.

---

## Part A — `PRM_CreateParFormRecords` v32 (build first)

1. Open Integration Procedure `PRM/CreateParFormRecords` v31 and choose **Create Version**. Confirm the new version
   is **v32** and leave it **inactive**.
2. Current v31 order, for reference:

   | Seq | Element |
   |---|---|
   | 1 | `GetFeatureConfigSetting` (DataRaptor Turbo Action) |
   | 2 | `IP_PractitionerScreenRecordCreation` |
   | 3 | `IP_PractitionerScreenExistingNPIRecordsUpdate` |
   | 4 | `IP_CreateGroupScreenRecord` |
   | 5–10 | address, provider, contact, `SV_PractitionerIds`, `RA_CreateCaseManagerAssociations`, `ResponseAction` |

3. Drag a **Remote Action** between `GetFeatureConfigSetting` and `IP_PractitionerScreenRecordCreation`.

   | Property | Value |
   |---|---|
   | Element Name | `RA_CheckDuplicateGroups` |
   | Remote Class | `PRM_DuplicateMatchService` |
   | Remote Method | `checkDuplicateGroups` |
   | Send Only Additional Input | Checked |
   | Additional Input | `PractionerGroup` → `%PractionerGroup%` |
   |  | `IsPNCGroup` → `%PractionerGroup:IsPNCGroup%` |
   |  | `SourceFlow` → `PRM/PractitionerParticipationForm/English` |
   | Fail On Step Error | Checked |
   | Execution Conditional Formula | Leave blank (always runs) |
   | Response JSON Path / Node | Leave blank, so the output lands under `RA_CheckDuplicateGroups` |

   The guard reads only `PractionerGroup`. `IsPNCGroup` and `SourceFlow` are sent because spec §7.1 lists them;
   classification never depends on PNC.

4. Directly after it, drag a **Response Action**.

   | Property | Value |
   |---|---|
   | Element Name | `RES_DuplicateGroupsBlocked` |
   | Execution Conditional Formula | `%RA_CheckDuplicateGroups:blocked% == true` |
   | Return Only Additional Output | Checked |
   | Additional Output | `DuplicateGroupsBlocked` → `%RA_CheckDuplicateGroups:blocked%` |
   |  | `DuplicateGroupsTechnicalFailure` → `%RA_CheckDuplicateGroups:technicalFailure%` |
   |  | `DuplicateGroupsMessage` → `%RA_CheckDuplicateGroups:errorMessage%` |
   |  | `DuplicateGroupsBlockedRows` → `%RA_CheckDuplicateGroups:blockedRows%` |

   **Do not add a `success` key to this output.** The container's `IP_CreateParFormRecords` step has
   Failure Conditional Formula `%success% == false`. A `success: false` would route every business block into the
   container's Try/Catch: it would be logged as an exception and shown as the generic "Record Creation Failed" screen.

   The keys are prefixed with `DuplicateGroups` because the container returns this output into the root of the PAR
   data JSON, where a bare `errorMessage` could collide with other elements.

5. Save. **Do not activate.** Do not change `PRM_CreateParFormRecordsContainer`.

---

## Part B — `PRM/PractitionerParticipationForm/English` v119

1. Open the OmniScript v118 and choose **Create Version**. Confirm **v119**, inactive.

2. **Add the panel.** In Step `PractionerGroup` → Block `GroupInformation` (repeat, limit 4), drag a
   **Text Block** directly below the Type Ahead Block `GroupTypeAhead` (seq 8) and above the Validation
   `DuplicateAccountError` (seq 9). Place it at block level, **not inside** the type-ahead block.

   | Property | Value |
   |---|---|
   | Element Name | `SimilarGroups` (exact; the submit guard reads this key) |
   | Text | Empty |
   | LWC Component Override | `prmSimilarRecordsPanel` |

   Use a Text Block override, not a Custom Lightning Web Component element. A Custom LWC element does not receive
   live data-JSON updates, so the panel would never see the typed Tax ID or name.

   No custom attributes are needed. The panel's defaults are: step `PractionerGroup`, block
   `GroupInformation`, Tax ID `GroupTaxId`, NPI `GroupNPI`, name `GroupTypeAhead-Block:GroupTypeAhead`, selected Id
   `GroupTypeAhead-Block:ExistingGroupId`, up to 5 Probable results. When no `ispnc` attribute is set, it reads
   `PractionerGroup:IsPNCGroup`. In v118, `IsPNCGroup` is a Formula inside the `PractionerGroup` step, not the
   root `%IsPNCGroup%` that spec §6.2 shows.

3. **Disable `DuplicateAccountError`** (Validation, seq 9, same block). Clear its **Active** checkbox if your
   designer shows one; otherwise delete it from v119 (v118 keeps it for rollback). Leave everything else as is:
   `TextElemOverrideForGroupSelection`, `DelegatedGroupMessage`, `MSG_PNCGroup`, `AccountSelected`,
   `SelectedAccountName`, and `IPValidateTermedGroup`.

4. **Add the submit-block screen.** This addition is not in the spec. Without it, the guard's message never
   reaches the specialist. In v118, the only post-submit failure screen is Step `ErrorScreen` (seq 49). It shows
   only when the container's Try/Catch sets `result`, and its text ends with "Please contact your administration".

   Add a **Step** between `ErrorScreen` (seq 49) and `NavigateToCaseManager` (seq 50):

   | Property | Value |
   |---|---|
   | Element Name | `DuplicateGroupsBlockedScreen` |
   | Label | `Groups need attention` |
   | Conditional View | Show when `DuplicateGroupsBlocked` `=` `true` **AND** `PractitionerScreenRecordIds:CaseManagerId` `=` (blank) |
   | Next button | Width `0` (hidden), same as `ErrorScreen` |
   | Previous label | `Previous` |

   Inside the step, add a **Text Block** named `DuplicateGroupsBlockedMsg` with the text:
   `%DuplicateGroupsMessage%` followed by the line `No records were created.`

   The Case Manager condition hides a stale block after a later successful submit, because a successful run does
   not reset `DuplicateGroupsBlocked`.

5. Save. Use **Preview** for Gates 1–3. **Do not activate.**

---

## Part C — POC gates

**Version caveat.** PAR calls `PRM_CreateParFormRecordsContainer`, which calls the *active*
`PRM_CreateParFormRecords`. While v32 is inactive, a submit from the v119 Preview runs **v31 without the guard
and creates records**. Do not submit from Preview during Gates 1–3.

| Gate | How to run it | Pass when |
|---|---|---|
| 1 — Repeated-row state | v119 Preview. Add 3 group rows. Row 1: an existing Tax ID + exact name (Confirmed). Row 3: a new name (Clear). Open the data JSON. Save for later, then resume. | `GroupInformation[0].SimilarGroups.status` and `[2].SimilarGroups.status` differ and survive resume (the panel rechecks on resume). Note whether `GroupTypeAhead-Block:GroupTypeAhead` updates on each keystroke or only on blur. |
| 2 — Per-row Next gate | Same Preview: row 1 Confirmed, row 2 Clear, then Next. | Next is blocked. Clearing row 1's problem lets Next proceed. |
| 3 — Existing-group hand-off | Pick a group with **Use this group** in one row, and pick the same group from the type-ahead in another. Repeat with participation question 5 = Yes (PNC). | Both rows' `GroupTypeAhead-Block` JSON match (PNC rows have no `ExistingGroupIsActive`/`ExistingGroupEffFrom`). `SelectedAccountName`/`AccountSelected` update, and the delegated check and Group Selection modal behave as after a type-ahead pick. |
| 4 — Matching correctness/performance | Replay matrix in spec §15.5, with debug logs on. | Cases classify as expected. SOQL and CPU stay within spec §11 for the largest Tax-ID pool (Query 4 in `requirements/SOQL/2026-11-04_DuplicateGroupCheckDesign.md`). |
| 5a — Guard in IP Preview (v32 inactive) | Open v32 → Preview and paste the payload below. | Execution stops at `RES_DuplicateGroupsBlocked`. The response holds both row messages, and no later step runs. |
| 5b — End-to-end (after activation only) | Activate v32 first, then v119 (spec §16). Submit a Confirmed duplicate that was forced past the screen (see below). | `DuplicateGroupsBlockedScreen` shows the message, and no `IndividualApplication`/`Account` is created. |

**Gate 5a Preview payload.** Row 2 is intentionally invalid, so the guard always blocks and the Preview can
never reach DML. The QA group `Union General Surgery` (Tax ID [tax-id]) was confirmed on 2026-11-04.

```json
{
  "PractionerGroup": {
    "IsPNCGroup": false,
    "GroupInformation": [
      { "GroupTaxId": "[tax-id]", "GroupNPI": "[npi]",
        "GroupTypeAhead-Block": { "GroupTypeAhead": "union general surgery." } },
      { "GroupTaxId": "[tax-id]", "GroupNPI": "12",
        "GroupTypeAhead-Block": { "GroupTypeAhead": "Gate Five Safety Row" } }
    ]
  }
}
```

Expected `DuplicateGroupsMessage`: `Group 1, "union general surgery.," already exists. Go back and use the existing
group. Group 2 needs a 9-digit Tax ID, a 10-digit NPI and a group name.` This was verified against the deployed
guard with anonymous Apex.

**Forcing a stale duplicate for Gate 5b.** Open PAR in two tabs. In tab A, enter a brand-new group name
(Clear). In tab B, submit a request that creates that group under the same Tax ID. Then submit tab A: the
guard must block it even though the screen said Clear.

---

## Rollback

Reactivate `PRM_CreateParFormRecords` v31 and PAR v118. The deployed Apex and LWC can stay; nothing calls them.
