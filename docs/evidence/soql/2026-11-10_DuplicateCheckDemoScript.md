# Duplicate Check Demo Script — Pre-demo Checks

**Date:** 2026-11-10
**Context:** Read-only checks to run the morning of the 30-minute demo of the duplicate group and practice location
checks (`requirements/DuplicatePrevention/Demo_Script_Duplicate_Group_And_Location.md`). They confirm the right POC
form is active, the demo records haven't changed, and the Address Line 1 typeahead is wired. Group examples build on
`2026-11-05_DuplicateGroupCheckDemoExamples.md`; location examples on `2026-11-10_PracticeLocationAddressTypeahead.md`.

---

## Query 1 — Which POC form versions are active

**Object:** `OmniProcess`
**Use case:** The demo runs from Preview of FormPOC v2, which embeds the LocPOC address form. v1 still writes records.

```sql
SELECT Id, SubType, VersionNumber, IsActive, LastModifiedDate, LastModifiedBy.Name
FROM OmniProcess
WHERE Type = 'PRM'
  AND SubType IN ('PractitionerParticipationFormPOC', 'PractitionerParticipationAddressFormLocPOC')
ORDER BY SubType, VersionNumber
```

**Sample result / row count (if known):** 3 rows on 2026-11-10. FormPOC v1 `[sf-id]` inactive; FormPOC v2
`[sf-id]` **active** (switched 14:21 UTC by Prashanth Kothapalli in the designer); LocPOC v1
`[sf-id]` active.
**Notes / gotchas:** Activating v2 in the designer also regenerated its compiled definition (14:19 UTC), which now
inlines both location panels. Re-run after any LocPOC edit.

---

## Query 2 — Demo groups' status (catches reactivations)

**Object:** `Account`
**Use case:** Confirms the "terminated, can't reuse" example is still terminated and the other groups are still active.

```sql
SELECT Id, Name, IsActive, PRM_Pending__c, PRM_ParticipationStatus__c, PRM_EffectiveTo__c,
       LastModifiedDate, LastModifiedBy.Name
FROM Account
WHERE RecordType.DeveloperName = 'PRM_Vendor'
  AND Name IN ('Union General Surgery', 'Incrementum Counseling', 'PCN Medical Group LLC',
               'Meridian Surgical Associates', 'HMHMG Complex Care PC', 'MAA MEDICAL ASSOCIATES LLC')
```

**Sample result / row count (if known):** 2026-11-10. **Incrementum Counseling** (`[sf-id]`) is now Active,
Participating, end date 2027-03-19 — reactivated 2026-11-06 by "Test Provider Data Specialist", so it no longer demos
the terminated case. **PCN Medical Group LLC** (Tax ID `[tax-id]`, NPI `[npi]`) is terminated and returns
Confirmed with "Terminated – not available for new requests"; it replaces Incrementum as demo row G6.
**Notes / gotchas:** QA data is shared; testers change records. Re-run this every demo morning.

---

## Query 3 — Tax IDs for the location demo groups

**Object:** `Identifier`
**Use case:** The Tax ID to type on the Group step before reaching the address screen.

```sql
SELECT ParentRecordId, ParentRecord.Name, IdValue, PRM_Active__c
FROM Identifier
WHERE PRM_Type__c = 'EIN'
  AND PRM_IsErrorRecord__c = false
  AND ParentRecordId IN ('[sf-id]', '[sf-id]', '[sf-id]')
```

**Sample result / row count (if known):** 3 rows. Meridian Surgical Associates `[tax-id]`; HMHMG Complex Care PC
`[tax-id]`; MAA MEDICAL ASSOCIATES LLC `[tax-id]`. All active.
**Notes / gotchas:** Pair with the NPIs in the demo script (Meridian `[npi]`, HMHMG `[npi]`, MAA
`[npi]`).

---

## Query 4 — Is the Address Line 1 typeahead placed on the form

**Object:** `OmniProcessElement`
**Use case:** Decides whether to run demo §4.2 live or use the §4.4 fallback.

```sql
SELECT Name, Type, LastModifiedDate, PropertySetConfig
FROM OmniProcessElement
WHERE OmniProcessId = '[sf-id]'
  AND (Name IN ('PrimaryOfficeAddressLine1', 'AdditionalAddressLine1') OR Name LIKE 'FindExisting%')
```

**Sample result / row count (if known):** 2026-11-10 ~8 PM CT: 2 rows, both `Text` with
`"lwcComponentOverride" : "prmLocationAddressTypeahead"` (primary-approach placement; no `FindExisting*` fallback
blocks). Compilations regenerated with `scripts/omnistudio/omni_compile.py` — LocPOC `[sf-id]`/`…BbfOYAS`,
FormPOC v2 `[sf-id]`…`…Bbh2YAC`; each differs from the previous platform-generated compilation only by the
two overrides.
**Notes / gotchas:** Elements of an **active** OmniScript can't be edited by API ("You can't update or delete
elements in an active Omniscript"); LocPOC was deactivated for a few seconds, patched and reactivated. Reactivating by
API does **not** regenerate the compilation, so FormPOC v2's compiled definition must be rebuilt too, or Preview shows
the old Line 1 (Practice Location solution design §11.15).

---

## Query 5 — Meridian location addresses and their address type

**Object:** `Address`
**Use case:** Explains why `1945 Corlies Ave` was not matching before the 2026-11-10 fix, and confirms the demo
location still has a usable current address.

```sql
SELECT Id, ParentId, PRM_AddressLine1__c, PRM_AddressType__c, PRM_Active__c, PRM_IsErrorRecord__c,
       PRM_EffectiveFrom__c, PRM_EffectiveTo__c
FROM Address
WHERE ParentId = '131UW0000015SvgYAE'
```

**Sample result / row count (if known):** 2 rows. `130UW00000MMZvwYAH` 1945 Corlies Ave, type **`Primary;Mailing`**,
active (the main address of location [vendor/location-no]); `130UW00000MMZvxYAH` PO Box 19597, type `Billing`.
**Notes / gotchas:** `PRM_AddressType__c` is a **multi-select** picklist, so it can't be grouped or compared with `=`
(use `INCLUDES ('Primary', 'Practice')` in SOQL). The service compared it with `=` and skipped this address; fixed to
check each value (deploy `[sf-id]`). The full set of demo results is re-checked by running
`scripts/apex/demo-verify.apex` (`sf apex run --target-org [org-alias] -f scripts/apex/demo-verify.apex`), which
calls `findSimilar`, `findSimilarLocations` and `searchGroupLocations` for every example — zero DML.
