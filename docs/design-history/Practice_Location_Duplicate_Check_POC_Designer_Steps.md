# PAR Practice Location Duplicate Check POC — OmniStudio Designer Steps

**Date:** 2026-11-09 (revised 2026-11-10 to match what was built in QA)
**Org:** QA (`[org-alias]`)
**Companion to:** `Practice_Location_Duplicate_Check_Solution_Design.md` (§8, §11.2, §11.8–§11.10, §11.14, §11.15,
§14.1, §15)

These steps describe the **POC copies as built on 2026-11-10**, the one remaining Designer change (the Address Line 1
typeahead), and how to run the POC gates in Preview. The production PAR form
(`PRM/PractitionerParticipationForm/English` v118) and the production address form
(`PRM/PractitionerParticipationAddressForm/English` v61) are **not edited and not activated** by this POC.

> **What changed from the first draft.** The first draft described a new host SubType
> `PRM/PractitionerParticipationFormLocPOC/English` cloned from host v118. **That was not built.** The location POC
> instead uses a new version, **v2**, of the existing Group POC host `PRM/PractitionerParticipationFormPOC/English`,
> which embeds the address-form copy. One Preview of v2 therefore shows both the group check and the location check.

Element names below were checked against the QA definitions on 2026-11-10 (SOQL archive
`2026-11-10_PracticeLocationAddressTypeahead.md`, Queries 3 and 4). The production address form v61 was edited again
on **2026-11-10 at 10:16 UTC by Anil Kumar Thipireddy**; the LocPOC copy was made after that edit. **Re-check the
active versions first** (Query 3). If v61 is no longer the active version, compare element names before following
these steps.

**Prerequisites (done 2026-11-10):**

- Apex `PRM_LocationDuplicateMatchService` (`findSimilarLocations`, `viewAllLocations`, `buildLocationSelection`),
  `PRM_LocationCandidateSelector`, `PRM_AddressMatchNormalizer` and their tests are deployed to QA (11 tests passing;
  service coverage 83%).
- LWC `prmSimilarLocationsPanel` is deployed.
- Apex class access for `PRM_LocationDuplicateMatchService` is on the `PRM_CredentialingUser` permission set.

**Prerequisites for Part C (typeahead, not yet done):** `PRM_LocationDuplicateMatchService.searchGroupLocations`,
`PRM_LocationCandidateSelector.selectGroupLocations` and the LWC `prmLocationAddressTypeahead` must be deployed.

> **Do not submit from Preview, and never use v1.** `PRM/PractitionerParticipationFormPOC/English` **v1** still
> contains `CreateParFormRecords`, `ExistingPrimaryAddressLogic` and `RA_CreateCaseManagerAssociationsFinal`, so a
> submit from it creates real records. v2 has those three actions removed, but still never press the final Submit.
>
> **Active-version check.** The build notes say v1 is active and v2 is Preview only. QA on 2026-11-10 showed the
> reverse: **v2 active, v1 inactive** (both last modified 2026-11-10 14:21 UTC). This is safe (v2 cannot write
> records), but the owner must confirm the intended state (solution design CQ-21). Either way, run the POC from
> **Preview of v2**.

---

## The POC copies (as built)

An embedded OmniScript always runs the **active** version of its Type/SubType/Language. A new, inactive version of
the production address form therefore cannot be embedded without activating it, which would change live PAR. The
POC uses:

| Copy | Id | Made from | Active? | Purpose |
| --- | --- | --- | --- | --- |
| `PRM/PractitionerParticipationAddressFormLocPOC/English` **v1** | `[sf-id]` | production address form v61 | **Yes** (a new SubType that only v2 embeds) | Holds the two duplicate panels; will hold the typeahead (Part C) |
| `PRM/PractitionerParticipationFormPOC/English` **v2** | `[sf-id]` | Group POC v1 | Intended: No (Preview only). QA on 2026-11-10: **Yes** (see above) | Embeds the LocPOC address form; record-writing actions removed; keeps the group panel `SimilarGroups` (`prmSimilarRecordsPanel`) |
| `PRM/PractitionerParticipationFormPOC/English` v1 | `[sf-id]` | host v118 (Group POC) | Intended: Yes. QA on 2026-11-10: No | Group POC, unchanged; **still writes records — never submit** |

Production `PRM/PractitionerParticipationForm/English` v118 and `PRM/PractitionerParticipationAddressForm/English`
v61 are unchanged by the POC.

---

## Part A — Address form copy `PRM/PractitionerParticipationAddressFormLocPOC/English` v1 (built)

This is the as-built record. To rebuild it, use the designer (Clone, not Create Version); do **not** copy records by
API unless you also regenerate the compiled definition (see "Lessons learned").

1. Copy of `PRM/PractitionerParticipationAddressForm/English` **v61**.
   - Type `PRM`, SubType `PractitionerParticipationAddressFormLocPOC`, Language `English`.
   - 139 elements: the 137 of v61 plus the two panels below. It starts with `SV_ComingFromGroupScreen` →
     `PRM_PrepareAddressScreenData` → Step `PractitionerAddress`.

2. **Primary-row panel.** In Step `PractitionerAddress` → Block `GroupAddressBlock` → Block
   `PrimaryOfficeAddressBlock`, a **Text Block** directly **after `PrimaryOfficeZipFour`** (seq 13) and **before
   `PrimaryOfficePhone`** (seq 14), inside `PrimaryOfficeAddressBlock`.

   | Property | Value |
   | --- | --- |
   | Element Name | `SimilarPrimaryLocations` |
   | Label | `Similar locations` |
   | Text | Empty |
   | LWC Component Override | `prmSimilarLocationsPanel` |
   | Custom attributes | None. The panel derives primary vs additional and the group/row indexes from its own `JSONPath`. |

3. **Additional-row panel.** In `GroupAddressBlock` → Block `AdditionalAddressesBlock` → Block `AdditionalAddress`
   (repeat, limit 9), a **Text Block** directly **after `AdditionalAddressZipPlusFour`** (seq 13) and **before
   `AdditionalAddressPhone`** (seq 14), inside the repeat block so every additional row gets its own panel.

   | Property | Value |
   | --- | --- |
   | Element Name | `SimilarAdditionalLocations` |
   | Label | `Similar locations` |
   | Text | Empty |
   | LWC Component Override | `prmSimilarLocationsPanel` |
   | Custom attributes | None |

   Text Block overrides are used, not Custom Lightning Web Component elements. In the Group POC, a Custom LWC element
   did not receive live data-JSON updates.

4. **Everything else unchanged.** This includes:
   - the existing row overrides: `ClearNestedNodes`, `CheckClosedNetworkLogic`, `PrimaryPrimaryPractice` /
     `AdditionalPrimaryPractice` (`prmPrimaryPracticeLogic`), the taxonomy and assistive-aid overrides, and
     `CheckNpiTypeForAdditionalAddress`;
   - the validations `RestrictUserFromMovingAheadMessage1/2`;
   - the post-step actions: `DuplicateAddressCheck` (IP `PRM_DuplicateAddCheck`), `PreparePreciselyData`,
     `IPPreciselyAPICall`, `SVResetValues`;
   - Step `AddressValidation` with `Messaging1` and `AddressComparisonLWC`, plus `IntegrationProcedureAction1` and
     `SetErrorTermedPL`.

   The old Boolean check stays active on purpose (Gate 7).

5. The fallback validations of Part E are **not** added. Add them only if Gate 2 fails.

6. The copy is **active**. It is a new SubType that only v2 embeds, so this does not affect PAR.

The address form contains no record-writing actions. Its IPs only read data, call Precisely, or transform JSON.

---

## Part B — Host `PRM/PractitionerParticipationFormPOC/English` v2 (built)

1. Cloned from the Group POC `PRM/PractitionerParticipationFormPOC/English` **v1** as a new version, **v2**
   (246 elements). It keeps the Group step's group panel `SimilarGroups` (`prmSimilarRecordsPanel`).

2. **Embedded address form points at the copy.** The embedded OmniScript element is still named
   `PractitionerParticipationAddressForm` (between `SVRunAddressCheck` and `RANpiTypeForLocationAddress`), so nothing
   downstream that refers to the element changes. It now embeds `PRM/PractitionerParticipationAddressFormLocPOC/English`.
   Its other properties (conditional view, etc.) are as in v1.

3. **The three record-writing actions are removed:**

   | Element | Type | Writes |
   | --- | --- | --- |
   | `CreateParFormRecords` | Integration Procedure Action (`PRM_CreateParFormRecordsContainer`) | Account, Case Manager, facilities, addresses |
   | `ExistingPrimaryAddressLogic` | Integration Procedure Action (`PRM_ExistingPrimaryPracticeLocationLogic`) | HCPF updates |
   | `RA_CreateCaseManagerAssociationsFinal` | Remote Action (`PRM_ParFormCmaCreation.createParFormCma`) | Case Manager associations |

   These stay, because they only set or transform data:
   - `SVAccIdForDupAddCheck` and `SVRunAddressCheck`; the old check needs `RunAddCheck = true`.
   - `RANpiTypeForLocationAddress` (`PRM_OmniUtils.SetNpiTypeLocationAddress`), a JSON transform with no DML.
   - The review screen `PractitionerParticipationReviewScreen`.

4. Use **Preview** for every gate (see the active-version check above).

Verify after any change with SOQL archive 2026-11-10 Query 4: v2 must list `PractitionerParticipationAddressForm` and
`SimilarGroups` and none of the three actions.

---

## Part C — Address Line 1 typeahead (built 2026-11-10 ~8 PM CT with the primary approach in step 1)

> **As built:** both Line 1 Text elements in the LocPOC copy carry `lwcComponentOverride: prmLocationAddressTypeahead`;
> all other properties unchanged. The copy was deactivated by API for the edit and reactivated, then both compiled
> definitions were rebuilt with `scripts/omnistudio/omni_compile.py` (`build --keep-maps` for LocPOC, `inline` for
> v2). Rendering in Preview still needs a visual check (Gate 8a).

Implements solution design BR-18 to BR-26 and §11.14. Change the **LocPOC copy only**. Do not change v61, v118 or
Group POC v1.

1. **Primary approach: override the existing Line 1 elements.**

   | Element (existing Text) | Parent | Property to set |
   | --- | --- | --- |
   | `PrimaryOfficeAddressLine1` | `PrimaryOfficeAddressBlock` | LWC Component Override = `prmLocationAddressTypeahead` |
   | `AdditionalAddressLine1` | `AdditionalAddress` (repeat) | LWC Component Override = `prmLocationAddressTypeahead` |

   Leave every other property as it is. Values read from the LocPOC copy on 2026-11-10 that the override must keep:

   | Property | `PrimaryOfficeAddressLine1` | `AdditionalAddressLine1` |
   | --- | --- | --- |
   | Label | `Primary Office Address Line 1 (*)` | `Additional Address Line 1` |
   | Required | false | **true** |
   | Max length | 60 | 60 |
   | Condition | `Readonly if False`: `GroupAddressBlock|n:ExistingGroupSelected = false` OR `…IsDeniedPrimaryLocation = true` | `Readonly if False`: `…AdditionalAddress|n:IsAdditionalAddressSelected` is `false` or blank OR `…IsDeniedAdditionalLocation = true` |

2. **Fallback, only if a Text element cannot take the override.** Leave Line 1 as a standard Text element and add a
   **Text Block** immediately **before** it:

   | Property | Primary row | Additional row |
   | --- | --- | --- |
   | Element Name | `FindExistingPrimaryLocation` | `FindExistingAdditionalLocation` |
   | Placement | inside `PrimaryOfficeAddressBlock`, before `PrimaryOfficeAddressLine1` | inside `AdditionalAddress`, before `AdditionalAddressLine1` |
   | Text | Empty |  Empty |
   | LWC Component Override | `prmLocationAddressTypeahead` | `prmLocationAddressTypeahead` |

3. Save the LocPOC copy and keep it active.

4. **Regenerate the compiled definitions of both the LocPOC copy and v2.** v2's compiled definition inlines the
   embedded address form, so Preview of v2 keeps showing the old Line 1 until v2 is recompiled too. Re-run SOQL archive
   2026-11-10 Queries 3 and 4.

5. Record the placement actually used in solution design §11.2 and remove "to be confirmed".

---

## Part D — POC gates (Preview of v2)

Run the gates in order. Do not spend time on visual polish until Gates 0–5 pass. Gate 8 can run once Gates 0–2 pass
and Part C is done. For each run, keep:
- the data JSON (Preview → Data JSON tab), before and after;
- a screenshot of the panel (and of the typeahead list for Gate 8); and
- the request/result fingerprints from the panel's "Details" line.

**How to reach a new-location row for an existing group.** In the Group step:
1. Enter the group's Tax ID (as recorded on the group's Account) and the group NPI.
2. Pick the group in the type-ahead. (The group duplicate panel `SimilarGroups` also runs here; that is expected.)
3. When the location picker opens, **close it without selecting** (this is the cancel/close path: `newPracLoc = true`,
   `ExistingGroupSelected = false`).

On the address screen, the primary row is then editable. Add additional rows with the Add button.

| Gate | How to run it | Pass when | If it fails |
| --- | --- | --- | --- |
| **0 — POC isolation** | Open `PRM/PractitionerParticipationFormPOC/English` **v2** in Preview and reach the address screen. | The location panels appear in the primary row and in each additional row (proves the embedded **LocPOC copy** is running). The group panel appears on the Group step. The three actions in Part B step 3 are absent (Query 4). Both copies have a compiled definition. | Regenerate v2's compiled definition (it inlines the embedded form). Never fall back to v1: it still writes records |
| **1 — Live values, independent rows** | Group 1: Meridian Surgical Associates (NPI `[npi]`). Primary `50 Test Clear Ln, Neptune, NJ 07753`. Additional row 3 `1945 Corlies Ave, Neptune, NJ 07753`. Add group 2: HMHMG Complex Care PC (NPI `[npi]`), additional row 3 `27 S Cooks Bridge Rd Ste 2, Jackson, NJ 08527`. | Each of the three panels shows its own result (Clear / Confirmed / Confirmed). Typing in one row never changes another panel. `locationsToUpsert` is absent or unchanged. **Record whether address fields update the data JSON on each keystroke or only on blur.** | Pass row values as Text Block custom attributes (`%GroupAddressBlock|n:…%`). If nested `|n` does not resolve, move the additional panel to group level (one section per row). |
| **2 — Per-row Next block** | Same setup. Press Next. Then select **Use this location** in group 2 row 3 and press Next again. Then repeat with group 1 row 3 changed to `1947 Corlies Ave`. | Next is blocked while either Confirmed row is unresolved, and the message names the row. The Clear primary does not block. After both rows are resolved, Next proceeds. With network throttling (DevTools "Slow 3G"), pressing Next during "Checking…" is held, then released by the result or by the 8-second timeout. | Part E (hidden per-row Validation) |
| **3 — Canonical stage** | For replay R1–R6 and R25 (solution design §14.1), go past the address screen to `AddressValidation`. Copy `PractitionerAddress:GroupAddressBlock`, `StandardizedAddress` and (after Confirm) `locationsToUpsert`. Run the service in Anonymous Apex with each stage's values (read-only, zero DML). | The class is the same for entered and accepted values in all but at most 2 cases, and each difference is explained. | Plan a second, read-only panel on `AddressValidation` (follow-on; not in this POC) |
| **4 — Hand-off parity** | **Manual:** Meridian; let the picker open and select `[sf-id]` (2101 State Route 34) as an additional location and `[sf-id]` as primary. Save both JSON trees. **Use:** a new Preview; close the picker; type the same addresses as new rows; select **Use this location** for each. Save both JSON trees. Then press Previous to the Group step and Next back, and save again. | A field-by-field diff of `PractionerGroup:GroupInformation|1`, `PractitionerAddress:GroupAddressBlock|1:PrimaryOfficeAddressBlock` and `…AdditionalAddress|m` shows **no difference** in any key the picker writes, both before and after Previous → Next. Write down every key the picker writes that the service does not provide (capabilities, taxonomies, assistive aid, Mailing/Billing, `AddressType`, `UpdatedAddressType`, `PNC`). **Known defect to check:** the service writes the primary county to `PrimaryOfficeAddressCounty`, but the form element is `PrimaryOfficeAddressCountry` (CQ-26). | Additional row passes but primary fails → switch primary-row Use to guidance only ("Select it on the Group step"); the block remains until the location is selected there or the address changes |
| **5 — No stale false positives** | R12: Amy L Spector Crane (NPI `[npi]`), enter `4 Terry Dr Ste 17J, Newtown, PA 18940`. R13: Shanaya Nicole Dantzler (NPI `[npi]`), enter `2449 Golf Rd, Philadelphia, PA 19131`. R25: Mid-Atlantic Endoscopy Center (NPI `[npi]`), `4923 Ogletown-Stanton Road`, Line 2 `Suite 100`, `Newark, DE 19713`. | R12 and R13 show no Confirmed. R13 with `2929 Arch St Ste 1729` shows Confirmed, not reusable, not blocking. R25 is Confirmed and reusable. | Use the main address only; mark the other facilities "Current address could not be determined" |
| **6 — Completeness and limits** | R18: AtlantiCare (NPI `[npi]`), `106 Court House South Dennis Rd Ste 200, Cape May Court House, NJ 08210`. R19: NPI `[npi]` with an address from its pool, and NPI `[npi]` (`738 Pulaski Hwy`, ZIP 19701). Open View all and load 3 pages. | All 6 AtlantiCare Confirmed cards show. R19 returns within the solution design §11.11 targets (check with an Anonymous Apex run that prints `Limits`). The synthetic NPI shows the "Search limited" note. Pages never repeat or skip a location. | Lower the slice limit to 500; sort tier 1 only on page requests |
| **7 — Old warning coexists** | Run R1, R16, R17 and R22, and continue to `AddressValidation` each time. | `Messaging1` (the old "same Address, Phone & NPI" message) either agrees with the panel or stays silent. Any disagreement is explained by row NPI ≠ group NPI or a phone difference. | Delete `DuplicateAddressCheck` and `Messaging1` **from the LocPOC copy only**, re-activate the copy, regenerate both compilations, and record the cases |
| **8 — Address Line 1 typeahead** | After Part C. Meridian (NPI `[npi]`), picker closed, additional row added. Run solution design R29–R38: focus without typing; type `1945 Corl`; type `1947 Corl`; type `1945 Corlies Avenue` and select `[sf-id]`, then **Clear selection**; select `[sf-id]` in row 1 and type `2101` in row 2; choose "None of these — add a new location"; a brand-new group and a group with no locations; service failure; AVR LAB SERVICES (NPI `[npi]`); denied `[sf-id]` (MAA MEDICAL ASSOCIATES LLC, NPI `[npi]`). | The override keeps Line 1's label, length, required and read-only rules. Browse shows the 4 Meridian locations, Primary first, with "add new" last. `1945 Corl` lists the two 1945 Corlies Ave locations first; `1947 Corl` scores nothing above 50. A selection gives the same JSON as **Use this location** for the same location (diff against Gate 4's Use capture is empty), the fields lock and the duplicate panel goes idle; Clear selection restores the row. The location already in row 1 shows "Already on this request" and cannot be chosen. No group / no locations / failure → plain field (with the note on failure). AVR shows the "more than 2,000" note. The denied location is shown as Denied and cannot be chosen. Typing still updates the same Line 1 JSON key. | If the Line 1 override does not render or loses a rule, use the fallback Text Blocks (Part C step 2). If the list is not usable for AVR, record it for solution design CQ-23 (ZIP first) |

**Save for Later (R28).** In Gate 2's setup, leave group 1 row 3 Confirmed, then Save for Later and resume. Pass
when the row is checked again on resume and blocks again. The panel keeps no result in the data JSON.

---

## Part E — Gate 2 fallback only: hidden per-row Validation

Use this only if Gate 2 shows that the panel's `checkValidity()` is not consulted on Next.

1. Switch the panel to fallback mode. The LWC then writes `DuplicateLocationCheck: { blocksNext, requestFingerprint }`
   into its own row, but only when the block turns on or off.
2. In the LocPOC copy, add a **Validation** element directly after each panel:

   | Property | Primary row | Additional row |
   | --- | --- | --- |
   | Element Name | `DuplicatePrimaryLocationBlock` | `DuplicateAdditionalLocationBlock` |
   | Placement | inside `PrimaryOfficeAddressBlock`, after `SimilarPrimaryLocations` | inside `AdditionalAddress`, after `SimilarAdditionalLocations` |
   | Message type | Requirement | Requirement |
   | Fails when | `GroupAddressBlock|n:PrimaryOfficeAddressBlock:DuplicateLocationCheck:blocksNext` `=` `true` | `GroupAddressBlock|n:AdditionalAddressesBlock:AdditionalAddress|n:DuplicateLocationCheck:blocksNext` `=` `true` |
   | Message | `This location already exists for this NPI and group. Use the existing location or change the address.` | same |

3. **Prove nested `|n` first.** The existing `RestrictUserFromMovingAheadMessage2` refers to
   `…AdditionalAddress:addAddressUnderClosedNetwork` **without** the inner `|n`, while the field read-only rules use
   `AdditionalAddress|n:`.
   - Make group 2 row 3 blocking and rows 1–2 clear, then confirm that only row 3's Validation fires.
   - If it fires for every row, place one Validation per group at `GroupAddressBlock` level, failing when any row
     in that group has `blocksNext = true`, and list the blocked rows in the message.
4. Save, keep the LocPOC copy active, regenerate the compiled definitions of the LocPOC copy and v2, and re-run Gate 2.

---

## Lessons learned / gotchas (2026-11-10 build)

Full text in solution design §11.15.

1. **Apex must type the Address SObject as `Schema.Address`.** A bare `Address` resolves to the Apex compound address
   type.
2. **API-cloned OmniScripts have no `OmniProcessCompilation`.** The designer then fails with "Cannot invoke
   java.util.Map.keySet() because labelMap is null". Regenerate the compiled definition after every API change.
3. **The host's compiled definition inlines the embedded OmniScript.** After editing the LocPOC copy, regenerate the
   compilation of v2 as well, or Preview of v2 shows the old address form.
4. **`OmniProcessCompilation` is documented by Salesforce as internal-only.** Writing it is acceptable only for a
   throwaway POC SubType. Production changes must go through the designer (Create Version, then Activate) or a
   DataPack deployment.

---

## Rollback

- Deactivate and delete `PRM/PractitionerParticipationAddressFormLocPOC/English` v1.
- Delete `PRM/PractitionerParticipationFormPOC/English` v2. If v2 is the active version at that time, decide CQ-21
  before re-activating v1, because v1 still writes records.
- Remove the Apex class access from `PRM_CredentialingUser`.

The production host v118 and address form v61 were never changed by the POC, so nothing needs re-activating there.
The Apex and LWCs can stay deployed; nothing references them once the copies are gone. No data clean-up is needed:
the POC creates no records.
