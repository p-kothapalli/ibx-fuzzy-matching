# Duplicate Prevention Screen Guard Epic

**Date:** 2026-11-11
**Context:** Grounding queries for the epic "Stop duplicate groups and practice locations at entry (screen guard, all five forms)" — active OmniScript versions, element trees, class access and fail-open monitoring in QA (`[org-alias]`).

---

## Query 1 — US-9: Active Ancillary form version and POC copy activation state (CQ-21)

**Object:** `OmniProcess`
**Use case:** Which version of the Ancillary form is live, and whether the POC copies (`PractitionerParticipationFormPOC`, `PractitionerParticipationAddressFormLocPOC`) still have an active version.

```sql
SELECT Id, SubType, VersionNumber, IsActive, LastModifiedDate, LastModifiedBy.Name
FROM OmniProcess
WHERE Type = 'PRM'
  AND SubType IN ('AncillaryProviderForm', 'PractitionerParticipationFormPOC', 'PractitionerParticipationAddressFormLocPOC')
  AND IsIntegrationProcedure = false
ORDER BY SubType, VersionNumber DESC
```

**Sample result / row count (if known):** 2026-11-11: Ancillary v44 active (`[sf-id]`). `PractitionerParticipationFormPOC` **v1 active** (`[sf-id]`), v2 inactive (`[sf-id]`) — both modified 2026-11-11 14:06 UTC. `PractitionerParticipationAddressFormLocPOC` v1 active (`[sf-id]`).
**Notes / gotchas:** v1 of the Group POC still holds the three record-writing actions (CQ-21). Re-run before release and before deleting the copies.

---

## Query 2 — US-9: Ancillary form v44 element tree

**Object:** `OmniProcessElement`
**Use case:** List every element of the active Ancillary form with its parent, to decide where the panel goes and which address elements exist.

```sql
SELECT Name, Type, ParentElement.Name, Level, SequenceNumber, IsActive
FROM OmniProcessElement
WHERE OmniProcessId = '[sf-id]'
ORDER BY Level, ParentElement.Name, SequenceNumber
```

**Sample result / row count (if known):** 428 elements. Provider step is flat (no block): `npi`, `taxId`, `GroupTypeAhead`, `TextElemOverrideForGroupSelection` (override `prmGroupSelectionAncillaryProvider`), `TermedAccountError`. Address entry is in step `Addresses`: block `Physical_Address` (`paAddressLine1`…) and repeat block `additionalOfficeLocation` (limit 9). `AddAddressZip` / `ReviewAddresses` are Review-step read-only elements. No embedded `PractitionerParticipationAddressForm`.
**Notes / gotchas:** Replace the OmniProcessId with the current active Id if the version changes. Add `PropertySetConfig` to the SELECT (with `--json`) to read element properties.

---

## Query 3 — US-9 / US-10: Duplicate-check Apex access on the Credentialing and Ancillary permission sets

**Object:** `SetupEntityAccess`
**Use case:** Does each permission set grant the screen-guard classes (and the existing-account service the Ancillary picker calls)?

```sql
SELECT Parent.Name, SetupEntityId
FROM SetupEntityAccess
WHERE Parent.Name IN ('PRM_CredentialingUser', 'PRM_AncillaryCredSpecialist')
  AND SetupEntityType = 'ApexClass'
  AND SetupEntityId IN (SELECT Id FROM ApexClass
                        WHERE Name IN ('PRM_DuplicateMatchService', 'PRM_LocationDuplicateMatchService',
                                       'PRM_ExistingAccountService', 'PRM_DuplicateSubmitGuard'))
```

**Sample result / row count (if known):** 2026-11-11: 3 rows, all on `PRM_CredentialingUser` (`PRM_ExistingAccountService`, `PRM_DuplicateMatchService`, `PRM_LocationDuplicateMatchService`). `PRM_AncillaryCredSpecialist` grants none of them.
**Notes / gotchas:** Map `SetupEntityId` back to names with `SELECT Id, Name FROM ApexClass WHERE Id IN (...)`.

---

## Query 4 — US-9 / US-10: Ancillary Cred Specialists who also hold PRM_CredentialingUser

**Object:** `PermissionSetAssignment`
**Use case:** Ancillary users get Apex access today only if they also hold the Credentialing permission set. Find who would lose the panel if they did not.

```sql
SELECT AssigneeId, Assignee.Name, Assignee.Profile.Name
FROM PermissionSetAssignment
WHERE PermissionSet.Name = 'PRM_AncillaryCredSpecialist' AND Assignee.IsActive = true

-- then, with the AssigneeIds from the first query:
SELECT Assignee.Name
FROM PermissionSetAssignment
WHERE PermissionSet.Name = 'PRM_CredentialingUser' AND AssigneeId IN (:ancillaryAssigneeIds)
```

**Sample result / row count (if known):** 2026-11-11 QA: 8 active Ancillary assignees (5 System Administrator, 3 PRM Credentialing). 4 also hold `PRM_CredentialingUser`, including all 3 non-admin users.
**Notes / gotchas:** SOQL rejects a semi-join on the same object (`PermissionSetAssignment` inside `PermissionSetAssignment`), so run it as two queries. Re-run in production before release.

---

## Query 5 — US-10: Fail-open monitoring — screen-guard errors in the exception log

**Object:** `PRM_ExceptionLog__c`
**Use case:** Daily or weekly check of errors raised by the group and location screen checks (each one is a moment the guard failed open).

```sql
SELECT Id, CreatedDate, CreatedBy.Name, PRM_ProcessName__c, PRM_ExceptionType__c,
       PRM_ErrorMessage__c, PRM_RequestPayload__c
FROM PRM_ExceptionLog__c
WHERE (PRM_ProcessName__c LIKE 'PRM_DuplicateMatchService%'
       OR PRM_ProcessName__c LIKE 'PRM_LocationDuplicateMatchService%'
       OR PRM_ProcessName__c LIKE 'prmSimilar%'
       OR PRM_ProcessName__c LIKE 'prmLocationAddressTypeahead%')
  AND CreatedDate = LAST_N_DAYS:7
ORDER BY CreatedDate DESC
```

**Sample result / row count (if known):** 2026-11-11 QA, last 30 days: 0 rows.
**Notes / gotchas:** Group errors log `PRM_ProcessName__c = 'PRM_DuplicateMatchService.findSimilar'` with `{rowNumber, sourceFlow}` in the payload. Location errors log `'PRM_LocationDuplicateMatchService'` with only a request fingerprint (no source flow). The three LWCs do **not** log client-side timeouts or failures today, so an 8-second timeout leaves no row — US-10 adds that. The `prmSimilar%` / `prmLocationAddressTypeahead%` filters cover the client-side names US-10 introduces.

---

## Query 6 — US-2 / US-6: Active versions of PAR, Add Additional Groups and the embedded address form

**Object:** `OmniProcess`
**Use case:** Confirm which PAR, Add Additional Groups and address-form versions are live before cutting a new version from them.

```sql
SELECT Id, SubType, VersionNumber, IsActive, LastModifiedDate, LastModifiedBy.Name
FROM OmniProcess
WHERE IsIntegrationProcedure = false
  AND Type = 'PRM'
  AND SubType IN ('PractitionerParticipationForm', 'AddAdditionalGroups', 'PractitionerParticipationAddressForm')
  AND (IsActive = true OR VersionNumber >= 117)
ORDER BY SubType, VersionNumber
```

**Sample result / row count (if known):** 2026-11-11: PAR v118 active (`[sf-id]`, 2026-10-08), v117 inactive; Add Additional Groups v7 active (`[sf-id]`, 2026-10-09); address form v61 active (`[sf-id]`, modified 2026-11-10 by Anil Kumar Thipireddy).
**Notes / gotchas:** Re-run right before building — other PAR / AAG stories also plan new versions.

---

## Query 7 — US-2 / US-6: Group step elements of PAR and Add Additional Groups

**Object:** `OmniProcessElement`
**Use case:** List the `GroupInformation` block (and `PractionerGroup` step) elements so the panel is placed after `GroupTypeAhead` and the right validation is retired.

```sql
SELECT Name, Type, SequenceNumber, IsActive, ParentElement.Name
FROM OmniProcessElement
WHERE OmniProcessId = '[sf-id]'   -- PAR v118; use '[sf-id]' for AAG v7
  AND (ParentElement.Name IN ('GroupInformation', 'PractionerGroup', 'GroupTypeAhead')
       OR Type IN ('Step', 'OmniScript'))
ORDER BY ParentElement.Name, SequenceNumber
```

**Sample result / row count (if known):** PAR v118: 54 rows; `GroupTypeAhead` seq 8, `DuplicateAccountError` seq 9; step formula `IsPNCGroup`. AAG v7: 46 rows; `GroupTypeAhead` seq 7, `DuplicateAccountError` seq 8, `TermedAccountError` seq 9 (AAG only); no `IsPNCGroup` on the step.
**Notes / gotchas:** Add `PropertySetConfig` with `--json` to read conditions: AAG's `IPExtractGroupName` passes `IsPNC = false` (hard-coded); PAR passes `%IsPNCGroup%`.

---

## Query 8 — US-6: Which active OmniScripts embed the PAR address form

**Object:** `OmniProcessElement`
**Use case:** Blast radius of activating a new `PractitionerParticipationAddressForm` version (US-3/US-4) — every parent that must be retested and possibly reactivated.

```sql
SELECT OmniProcess.Type, OmniProcess.SubType, OmniProcess.VersionNumber, Name
FROM OmniProcessElement
WHERE Type = 'OmniScript'
  AND Name LIKE 'PractitionerParticipationAddressForm%'
  AND OmniProcess.IsActive = true
```

**Sample result / row count (if known):** 2026-11-11: 3 rows — PAR v118, Add Additional Groups v7, `PractitionerParticipationFormPOC` v1.
**Notes / gotchas:** Matches on the element name only. An embed renamed in the designer would be missed; confirm with `PropertySetConfig` (`Sub Type`) if in doubt.

---

## Query 9 — US-3 / US-4 / US-6: Which address-form version carries the location panel and typeahead

**Object:** `OmniProcessElement`
**Use case:** Check whether a given address-form version has the `prmSimilarLocationsPanel` / `prmLocationAddressTypeahead` overrides placed (i.e. whether PAR and AAG inherit them).

```sql
SELECT Name, Type, IsActive, ParentElement.Name, PropertySetConfig
FROM OmniProcessElement
WHERE OmniProcessId = '[sf-id]'   -- address form v61; LocPOC v1 = '[sf-id]'
```

**Sample result / row count (if known):** 2026-11-11: v61 has 137 elements and **neither** override. LocPOC v1 has 139, with `SimilarPrimaryLocations` / `SimilarAdditionalLocations` (→ `prmSimilarLocationsPanel`) and `PrimaryOfficeAddressLine1` / `AdditionalAddressLine1` (→ `prmLocationAddressTypeahead`).
**Notes / gotchas:** Run with `--json` and filter `PropertySetConfig.lwcComponentOverride` client-side; long text can't be filtered in SOQL.

---

## Query 10 — US-3 / US-4: Row element order and Line 1 rules in the address form

**Object:** `OmniProcessElement`
**Use case:** Where the two location panels go (between ZIP+4 and Phone) and which label / max length / required / read-only rules the Line 1 typeahead override must keep.

```sql
SELECT Name, Type, ParentElement.Name, SequenceNumber, PropertySetConfig
FROM OmniProcessElement
WHERE OmniProcessId = '[sf-id]'   -- address form v61; use the new version's Id after Create Version
  AND ParentElement.Name IN ('PrimaryOfficeAddressBlock', 'AdditionalAddress')
ORDER BY ParentElement.Name, SequenceNumber
```

**Sample result / row count (if known):** 2026-11-11 v61: `PrimaryOfficeAddressBlock` 27 elements (`PrimaryOfficeAddressLine1` seq 7 … `PrimaryOfficeAddressCountry` 11 (county Select), `PrimaryOfficeZip` 12, `PrimaryOfficeZipFour` 13, `PrimaryOfficePhone` 14); `AdditionalAddress` 29 elements (`AdditionalAddressLine1` 7 … `AdditionalAddressZipPlusFour` 13, `AdditionalAddressPhone` 14). Line 1: primary label "Primary Office Address Line 1 (*)", maxLength 60, required false; additional label "Additional Address Line 1", maxLength 60, required true; both with the existing-selection read-only rule. **No practice-name element on either row** (affects CQ-3).
**Notes / gotchas:** Read `PropertySetConfig` with `--json` (label, maxLength, required, show, lwcComponentOverride). Panels go at seq 13.5 as in the LocPOC copy.

---

## Query 11 — US-3 / US-4: Deploy state of the location screen-guard Apex and LWC (Tooling API)

**Object:** `ApexClass`, `LightningComponentBundle` (Tooling API)
**Use case:** Confirm what the POC already deployed before estimating remaining work, and that the deployed body equals source.

```sql
-- run with --use-tooling-api
SELECT Name, LastModifiedDate FROM ApexClass
WHERE Name IN ('PRM_LocationDuplicateMatchService', 'PRM_LocationCandidateSelector',
               'PRM_AddressMatchNormalizer', 'PRM_LocationDuplicateMatchServiceTest')

SELECT DeveloperName, LastModifiedDate FROM LightningComponentBundle
WHERE DeveloperName IN ('prmSimilarLocationsPanel', 'prmLocationAddressTypeahead', 'prmLocationRowUtils')
```

**Sample result / row count (if known):** 2026-11-11: service + test 2026-11-11 01:07 UTC, selector 01:01 UTC, normalizer 2026-11-10 13:33 UTC; all three LWC bundles 2026-11-10 23:27 UTC. Deployed service body contains `searchGroupLocations` and the CQ-26 `PrimaryOfficeAddressCountry` fix (1,042 lines = source).
**Notes / gotchas:** `Body` can't be filtered in SOQL; add `Body` to the first query with `--json` and compare client-side.

---

## Query 12 — US-1: Existing-account "no rows" errors before and after the fix

**Object:** `PRM_ExceptionLog__c`
**Use case:** Prove the `PRM_ExistingAccountService` no-match fix: errors per message over time, then the count since the fix was deployed (re-run in production after release).

```sql
SELECT PRM_ErrorMessage__c, COUNT(Id) total, MIN(CreatedDate) firstSeen, MAX(CreatedDate) lastSeen
FROM PRM_ExceptionLog__c
WHERE PRM_ProcessName__c = 'PRM_ExistingAccountService.extractExistingAccount'
GROUP BY PRM_ErrorMessage__c

SELECT COUNT(Id) total
FROM PRM_ExceptionLog__c
WHERE PRM_ProcessName__c = 'PRM_ExistingAccountService.extractExistingAccount'
  AND CreatedDate > 2026-11-04T20:50:36Z
```

**Sample result / row count (if known):** QA 2026-11-11: "List has no rows for assignment to SObject" 21,330 rows, 2026-03-20 → 2026-11-04 13:48 UTC; **0** since the 2026-11-04 deploy.
**Notes / gotchas:** In production replace the timestamp with the release deploy time. Same process-name string as the 2026-10-28 archive Query 1.

---

## Query 13 — US-1: Size of the largest Tax ID pool (group timing case R8)

**Object:** `Identifier`
**Use case:** How many EIN identifiers (≈ groups) the group check loads for Tax ID [tax-id-D].

```sql
SELECT COUNT(Id) total
FROM Identifier
WHERE PRM_Type__c = 'EIN' AND IdValue = '[tax-id]'
  AND ParentRecordId != null AND PRM_IsErrorRecord__c = false
```

**Sample result / row count (if known):** QA 2026-11-11: 6,538 identifiers (design F6: about 6,284 groups).
**Notes / gotchas:** Standard object — do not use `--use-tooling-api`. One group can have more than one EIN identifier.

---

## Query 14 — US-1 / US-4: Current practice locations of AVR LAB SERVICES (location timing case R37)

**Object:** `HealthcareFacility`
**Use case:** Pool size for the location check and the typeahead on the largest group.

```sql
SELECT COUNT(Id) total
FROM HealthcareFacility
WHERE AccountId = '[sf-id]'
  AND RecordType.DeveloperName = 'PRM_PracticeLocation'
  AND PRM_IsErrorRecord__c = false
  AND (PRM_Active__c = true OR (PRM_Active__c = false AND PRM_EffectiveTo__c = null))
```

**Sample result / row count (if known):** QA 2026-11-11: 5,641 (5,636 at `187A Old Churchmans Rd`).
**Notes / gotchas:** Standard object — do not use `--use-tooling-api`. The typeahead caps the pool at 2,000.

---

## Query 15 — US-1 (CQ-3) / US-5: Practice name vs group name on the replay locations

**Object:** `HealthcareFacility`
**Use case:** See which replay locations would change from Confirmed to Probable under the CQ-3 practice-name rule.

```sql
SELECT Id, Name, PRM_PracticeName__c, Account.Name, PRM_IdentifierHealthcareFacility__r.Name
FROM HealthcareFacility
WHERE Id IN ('[sf-id]','[sf-id]','[sf-id]','[sf-id]',
             '[sf-id]','[sf-id]','[sf-id]','[sf-id]',
             '[sf-id]','[sf-id]','[sf-id]')
```

**Sample result / row count (if known):** QA 2026-11-11: Meridian = group name; HMHMG "HMHMG Complex Care" (same after legal-ending removal); AtlantiCare "AtlantiCare Physician Group" (81% vs group); R25 `[sf-id]` = "Ogletown-Stanton Road" vs "Mid-Atlantic Endoscopy Center" → would become Probable.
**Notes / gotchas:** The service compares `PRM_PracticeName__c`, falling back to `Name` when blank.

---

## Query 16 — US-7 / US-8: Active versions of Off-Cycle, Practitioner Creation and the Delegated address form

**Object:** `OmniProcess`
**Use case:** Find the active version (and its Id) of each host before building a new version.

```sql
SELECT Id, Type, SubType, Language, VersionNumber, IsActive, LastModifiedDate, LastModifiedBy.Name
FROM OmniProcess
WHERE Type = 'PRM'
  AND SubType IN ('OffCycleCredentialing','PractitionerCreation','DelegatedPractitionerAddressForm')
  AND IsActive = true
```

**Sample result / row count (if known):** QA 2026-11-11: OffCycleCredentialing English v64 `[sf-id]` (2026-10-08); PractitionerCreation English v27 `[sf-id]` (2026-08-11); DelegatedPractitionerAddressForm English v12 `[sf-id]` (2026-09-11). A PractitionerCreation row with Language `Procedure` v4 is the IP of the same name — ignore it.
**Notes / gotchas:** Filter on `Language = 'English'` if you only want OmniScripts.

---

## Query 17 — US-7 / US-8: Element tree of the three hosts (names, types, parents, repeat and conditions)

**Object:** `OmniProcessElement`
**Use case:** Ground element names, block nesting, repeat flags and LWC overrides for the group and address steps.

```sql
SELECT OmniProcessId, Name, Type, ParentElement.Name, Level, SequenceNumber, IsActive, PropertySetConfig
FROM OmniProcessElement
WHERE OmniProcessId IN ('[sf-id]','[sf-id]','[sf-id]')
ORDER BY OmniProcessId, Level, SequenceNumber
```

**Sample result / row count (if known):** QA 2026-11-11: 342 / 225 / 126 elements. Off-Cycle `PractitionerGroup` → `GroupInformation` (repeat false) with `TextElemOverrideForGroupSelection` → `prmGroupSelectionOffCycle`; inline `PractitionerAddress` → `GroupAddressBlock` (not repeat), `AdditionalAddress` (repeat). Practitioner Creation `PractionerGroup` → `GroupInformation` (repeat false) with `prmTextElementOverrideForDelegatedCred`. Delegated form `GroupAddressBlock` and `AdditionalAddress` both repeat; `DuplicateAddressCheck` inactive.
**Notes / gotchas:** Repeat, conditional view, `lwcComponentOverride` and Remote Action class/method live inside `PropertySetConfig` (JSON). Ids change with every new version — rerun Query 16 first.

---

## Query 18 — US-8: Which active OmniScripts embed the Delegated address form

**Object:** `OmniProcessElement`
**Use case:** Blast radius of activating a new Delegated address-form version.

```sql
SELECT OmniProcess.Type, OmniProcess.SubType, OmniProcess.VersionNumber, Name
FROM OmniProcessElement
WHERE Type = 'OmniScript'
  AND Name LIKE 'DelegatedPractitionerAddressForm%'
  AND OmniProcess.IsActive = true
```

**Sample result / row count (if known):** QA 2026-11-11: 1 row — PractitionerCreation v27.
**Notes / gotchas:** Matches on the element name; if an embed element was renamed, search `PropertySetConfig` for the Sub Type instead.

---

## Query 19 — US-8 (P-3): Delegated flag vs live Delegated info code on active practice locations

**Object:** `HealthcareFacility`, `PRM_InfoCodeAssignment__c`
**Use case:** Measure how often the stored delegated flag disagrees with the active Delegated info code the Delegated picker uses.

```sql
-- a) flagged delegated
SELECT COUNT() FROM HealthcareFacility
WHERE PRM_IsDelegated__c = true AND PRM_Active__c = true

-- b) active Delegated info code present
SELECT COUNT() FROM HealthcareFacility
WHERE PRM_Active__c = true
  AND Id IN (SELECT PRM_HealthcareFacility__c FROM PRM_InfoCodeAssignment__c
             WHERE PRM_InfoCode__r.PRM_Type__c = 'Delegated' AND PRM_Active__c = true)

-- c) code present, flag false
SELECT COUNT() FROM HealthcareFacility
WHERE PRM_Active__c = true AND PRM_IsDelegated__c = false
  AND Id IN (SELECT PRM_HealthcareFacility__c FROM PRM_InfoCodeAssignment__c
             WHERE PRM_InfoCode__r.PRM_Type__c = 'Delegated' AND PRM_Active__c = true)

-- d) flag true, no active code
SELECT COUNT() FROM HealthcareFacility
WHERE PRM_Active__c = true AND PRM_IsDelegated__c = true
  AND Id NOT IN (SELECT PRM_HealthcareFacility__c FROM PRM_InfoCodeAssignment__c
                 WHERE PRM_InfoCode__r.PRM_Type__c = 'Delegated' AND PRM_Active__c = true)

-- e) delegated Facility locations billed on the professional claim form
SELECT COUNT() FROM HealthcareFacility
WHERE PRM_Active__c = true AND PRM_IsDelegated__c = true
  AND PRM_PracticeClassification__c = 'Facility' AND PRM_BillingType__c = '1500'
```

**Sample result / row count (if known):** QA 2026-11-11: a) 101,349; b) 101,257; c) 19; d) 111; e) 9.
**Notes / gotchas:** These are the exact queries run in QA. The active field is `PRM_Active__c` on both objects (not `PRM_IsActive__c`). Large counts can time out — run each separately.

---

## Query 20 — US-7 / US-8: Active versions of the duplicate and address IPs on these hosts

**Object:** `OmniProcess`
**Use case:** Confirm which old duplicate checks and save IPs are live next to the new panels.

```sql
SELECT Type, SubType, Language, VersionNumber, IsActive
FROM OmniProcess
WHERE Type = 'PRM'
  AND SubType IN ('DuplicateAccountCheck','DuplicateAddCheck','PrepareOffCycleAddressScreen',
                  'OffCycleRecordCreation','DelegatedPractitionerCreation','ValidateTermedGroupAndPL')
  AND IsActive = true
```

**Sample result / row count (if known):** QA 2026-11-11: DuplicateAccountCheck v4, DuplicateAddCheck v4, PrepareOffCycleAddressScreen v1, OffCycleRecordCreation v22, DelegatedPractitionerCreation v8, ValidateTermedGroupAndPL v1.
**Notes / gotchas:** IPs have `Language = 'Procedure'`.

---
