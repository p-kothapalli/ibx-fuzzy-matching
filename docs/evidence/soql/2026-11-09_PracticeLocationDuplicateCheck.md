# PAR Practice Location Duplicate Check — Phase 0 Evidence Queries

**Date:** 2026-11-09
**Context:** Phase 0 investigation for the PAR Practice Location duplicate-check POC
(`requirements/DuplicatePrevention/Practice_Location_Duplicate_Check_Solution_Design.md`). The queries confirm
the active OmniStudio versions, the existing Boolean duplicate check, the facility → NPI → Location → Address
data path, candidate-pool sizes, and the real QA records used in the replay matrix. All results are from QA
(`[org-alias]`) on 2026-11-09.

---

## Query 1 — Active PAR OmniScripts and address-related Integration Procedures

**Object:** `OmniProcess`
**Use case:** Which versions of the PAR host, the embedded address form, and the address IPs are live today.

```sql
SELECT Id, Type, SubType, Language, VersionNumber, IsActive, IsIntegrationProcedure,
       LastModifiedDate, LastModifiedBy.Name
FROM OmniProcess
WHERE Type = 'PRM'
  AND SubType IN ('PractitionerParticipationForm', 'PractitionerParticipationFormPOC',
                  'PractitionerParticipationAddressForm', 'DuplicateAddCheck',
                  'PrepareAddressScreenData', 'DuplicatePracticeLocationCheck')
  AND IsActive = true
ORDER BY SubType
```

**Sample result:** 6 rows — PAR host v118 (`[sf-id]`), address form v61 (`[sf-id]`, modified
2026-11-09 10:37 by Anil Kumar Thipireddy), POC host copy `PractitionerParticipationFormPOC` v1
(`[sf-id]`), `DuplicateAddCheck` v4 (`[sf-id]`), `PrepareAddressScreenData` v9,
`DuplicatePracticeLocationCheck` v1.
**Notes / gotchas:** The address form has later inactive versions (v62, v63). Drop `IsActive = true` to see
them. Re-run this query before any Designer work: v61 was edited on the day of the investigation.

---

## Query 2 — Element tree of an OmniScript or IP version

**Object:** `OmniProcessElement`
**Use case:** Retrieve element names, order and configuration (placement, conditions, extra payload).

```sql
SELECT Id, Name, Type, ParentElementId, SequenceNumber, Level, IsActive, PropertySetConfig
FROM OmniProcessElement
WHERE OmniProcessId = '[sf-id]'
ORDER BY Level, SequenceNumber
```

**Sample result:** 137 elements for address form v61; 248 for PAR host v118; 249 for the POC host copy.
**Notes / gotchas:** `PropertySetConfig` is a JSON string. Parse it for `extraPayload`, `show` conditions,
`lwcComponentOverride`, `repeatLimit` and embedded `Type`/`Sub Type`. Swap the Id for `[sf-id]` to read
the `DuplicateAddCheck` chain.

---

## Query 3 — Filters of the existing duplicate-address DataRaptors

**Object:** `OmniDataTransformItem`
**Use case:** Show the exact filters behind today's Boolean "same Address, Phone & NPI" check.

```sql
SELECT OmniDataTransformation.Name, InputObjectName, InputFieldName, FilterOperator, FilterValue
FROM OmniDataTransformItem
WHERE OmniDataTransformation.Name IN ('PRMDRGetHcfIdByAccNpi', 'PRMDRGetAddressDataForDupCheck',
                                       'PRMDRGetAddressDataForDupLine')
  AND FilterOperator != null
ORDER BY OmniDataTransformation.Name
```

**Sample result:** `PRMDRGetHcfIdByAccNpi` filters `HealthcareFacility` by `PRM_Active__c`, `PRM_NpiId__r.Name`
(the group NPI) and `AccountId` (the selected group). The two address extracts use exact `=` on Line 1, Line 2,
City, State/County, ZIP and Phone, plus `PRM_County__c LIKE`, `PRM_Active__c` and `PRM_AddressType__c INCLUDES`
(`Primary` or `Practice`), with `ParentId` = the facility's Location.
**Notes / gotchas:** All DataRaptors in this org show `IsActive = false` with one version. That is normal for
unversioned DataRaptors, so do not filter on `IsActive`. Field aliases are not allowed on non-aggregate SOQL.

---

## Query 4 — Practice Location candidate pool by eligibility class

**Object:** `HealthcareFacility`
**Use case:** How many Practice Locations the duplicate check can consider, and how many the established PAR
existing-location picker could ever list (not delegated and not classified `Facility`).

```sql
SELECT PRM_IsDelegated__c, PRM_PracticeClassification__c, COUNT(Id)
FROM HealthcareFacility
WHERE RecordType.DeveloperName = 'PRM_PracticeLocation'
  AND PRM_IsErrorRecord__c = false
  AND (PRM_Active__c = true OR (PRM_Active__c = false AND PRM_EffectiveTo__c = null))
GROUP BY PRM_IsDelegated__c, PRM_PracticeClassification__c
```

**Sample result:** 407,748 candidates. Professional and not delegated: 289,291. Professional and delegated:
101,326. Facility and not delegated: 17,047. Facility and delegated: 32. Blank classification: 52.
**Notes / gotchas:** The filter mirrors `PRM_DuplicateCandidateSelector.findAccountIdsByNpis` and
`PRM_ProviderSearchHelper.getPracticeLocation`. Only the not-delegated, non-`Facility` rows can be selected in the
established picker.

---

## Query 5 — Size of one NPI's candidate pool

**Object:** `HealthcareFacility`
**Use case:** Measure the pool a search starts from for a given facility NPI.

```sql
SELECT COUNT(Id)
FROM HealthcareFacility
WHERE PRM_NpiId__r.Npi = '[npi]'
  AND RecordType.DeveloperName = 'PRM_PracticeLocation'
  AND PRM_IsErrorRecord__c = false
  AND (PRM_Active__c = true OR (PRM_Active__c = false AND PRM_EffectiveTo__c = null))
```

**Sample result:** 2,136 (largest organic pool; LVPG Express Care, 23 accounts). The largest pool overall is NPI
`[npi]` with 47,890 rows, which is synthetic load-test data created 2026-10-20 to 2026-10-26.
**Notes / gotchas:** In Apex, aggregate rows count toward the 50,000 query-row limit, so never run an unbounded
`COUNT()` on the screen path for a pool this large.

---

## Query 6 — Address-narrowed slice of an NPI pool (proposed anchor query)

**Object:** `HealthcareFacility` (parent-relationship filter on `PRM_MainAddress__r`)
**Use case:** The proposed screen query: same NPI, same ZIP5, same house number, plus facilities whose main
address cannot be trusted (so their current address is resolved separately).

```sql
SELECT Id, Name, AccountId, Account.Name, LocationId, PRM_Active__c, PRM_Pending__c, PRM_Primary__c,
       PRM_IsDelegated__c, PRM_PracticeClassification__c, PRM_EffectiveFrom__c, PRM_EffectiveTo__c,
       PRM_PracticeName__c, PRM_DoingBusinessAsName__c, PRM_IdentifierHealthcareFacility__r.Name,
       PRM_MainAddress__c, PRM_MainAddress__r.ParentId, PRM_MainAddress__r.PRM_Active__c,
       PRM_MainAddress__r.PRM_AddressType__c, PRM_MainAddress__r.PRM_AddressLine1__c,
       PRM_MainAddress__r.PRM_AddressLine2__c, PRM_MainAddress__r.PRM_City__c,
       PRM_MainAddress__r.PRM_State__c, PRM_MainAddress__r.PRM_Zip__c,
       PRM_MainAddress__r.PRM_EffectiveFrom__c, PRM_MainAddress__r.PRM_EffectiveTo__c
FROM HealthcareFacility
WHERE PRM_NpiId__c = '[sf-id]'
  AND RecordType.DeveloperName = 'PRM_PracticeLocation'
  AND PRM_IsErrorRecord__c = false
  AND (PRM_Active__c = true OR (PRM_Active__c = false AND PRM_EffectiveTo__c = null))
  AND ((PRM_MainAddress__r.PRM_Zip__c = '19116' AND PRM_MainAddress__r.PRM_AddressLine1__c LIKE '10000 %')
       OR PRM_MainAddress__c = null
       OR PRM_MainAddress__r.PRM_Active__c = false)
ORDER BY Id
LIMIT 1001
```

**Sample result:** The query plan leads with the `PRM_NpiId__c` index (relative cost 0.0000134 of 499,280 rows).
For the synthetic NPI `[npi]`, the ZIP + house slice alone is 47,890 rows (all at 738 Pulaski Hwy 19701), so
the `LIMIT` is required.
**Notes / gotchas:** Resolve the NPI Id first (Query 7). ZIP and Address Line 1 are **not** indexed, so this query
is only safe with the NPI filter. A same-address search without NPI is non-selective (TableScan, cost 1.16).

---

## Query 7 — NPI record lookup

**Object:** `HealthcareProviderNpi`
**Use case:** Resolve a 10-digit NPI to its record Id before querying facilities.

```sql
SELECT Id, Npi, Name
FROM HealthcareProviderNpi
WHERE Npi = '[npi]'
```

**Sample result:** One row. The plan uses the `Npi` index (cost 0.0000119 of 558,022 rows).
**Notes / gotchas:** `HealthcareFacility.PRM_NpiId__c` is the authoritative facility NPI. The legacy DataRaptor
filters on `PRM_NpiId__r.Name`; the Group selector uses `Npi`. Both hold the 10 digits in QA.

---

## Query 8 — All Address children of a facility's Location

**Object:** `Address`
**Use case:** Diagnose a facility whose current address is unclear (multiple active Primary/Practice rows, or an
inactive main address).

```sql
SELECT Id, ParentId, PRM_Active__c, PRM_AddressType__c, PRM_AddressLine1__c, PRM_AddressLine2__c,
       PRM_City__c, PRM_State__c, PRM_Zip__c, PRM_Phone__c, PRM_EffectiveFrom__c, PRM_EffectiveTo__c,
       PRM_IsErrorRecord__c, PRM_Standardized__c, CreatedDate
FROM Address
WHERE ParentId IN (SELECT LocationId FROM HealthcareFacility WHERE Id = '[sf-id]')
ORDER BY PRM_Active__c DESC, CreatedDate
```

**Sample result:** 5 rows for `[sf-id]`. Two are active `Primary` rows (`2449 Golf Rd` 19131 and
`2929 Arch St Ste 1729` 19104); the facility's main address is the Arch St row.
**Notes / gotchas:** `Address.ParentId` is a Location Id, not a facility Id. The plan uses the `ParentId` index.

---

## Query 9 — Replay-matrix records

**Object:** `HealthcareFacility`
**Use case:** Re-check the state of the real QA records named in the solution design's replay matrix before each
test run.

```sql
SELECT Id, Name, AccountId, Account.Name, PRM_NpiId__r.Npi, PRM_IdentifierHealthcareFacility__r.Name,
       PRM_Active__c, PRM_Pending__c, PRM_Primary__c, PRM_EffectiveTo__c, PRM_IsDelegated__c,
       PRM_PracticeClassification__c, PRM_ExternalId__c,
       PRM_MainAddress__r.PRM_AddressLine1__c, PRM_MainAddress__r.PRM_AddressLine2__c,
       PRM_MainAddress__r.PRM_City__c, PRM_MainAddress__r.PRM_State__c, PRM_MainAddress__r.PRM_Zip__c,
       PRM_MainAddress__r.PRM_Active__c
FROM HealthcareFacility
WHERE Id IN ('[sf-id]', '[sf-id]', '[sf-id]', '[sf-id]',
             '[sf-id]', '[sf-id]', '[sf-id]', '[sf-id]',
             '[sf-id]', '[sf-id]', '[sf-id]', '[sf-id]',
             '[sf-id]', '[sf-id]', '[sf-id]', '[sf-id]',
             '[sf-id]', '[sf-id]', '[sf-id]', '[sf-id]',
             '[sf-id]', '[sf-id]')
```

**Sample result:** 22 rows on 2026-11-09. See the replay matrix in the solution design for the role of each one.
**Notes / gotchas:** QA data changes. If a record's status or main address has changed, pick a replacement with
the same pattern before you run the replay.

---

## Query 10 — Is the Group duplicate-check POC deployed?

**Object:** `ApexClass` (Tooling API: `LightningComponentBundle`)
**Use case:** Confirm which reusable Group POC components exist in QA.

```sql
SELECT Name, LastModifiedDate, ApiVersion
FROM ApexClass
WHERE Name IN ('PRM_DuplicateMatchService', 'PRM_DuplicateMatchNormalizer', 'PRM_DuplicateCandidateSelector',
               'PRM_DuplicateSubmitGuard', 'PRM_PARProviderSearch', 'PRM_ProviderSearchHelper')
```

```sql
-- Tooling API
SELECT DeveloperName, LastModifiedDate
FROM LightningComponentBundle
WHERE DeveloperName IN ('prmSimilarRecordsPanel', 'prmAddressComparisonParForm',
                        'prmTextElementOverrideForGroupSelection', 'prmClearNestedNodes')
```

**Sample result:** All present. `PRM_DuplicateMatchService`, `PRM_DuplicateMatchNormalizer` and
`prmSimilarRecordsPanel` were last deployed 2026-11-09 22:20 UTC. The deployed Apex bodies match the local source,
apart from the trailing newline.
**Notes / gotchas:** Run the second query with `--use-tooling-api`.

---

## Query 11 — Which permission sets grant the PAR Apex classes

**Object:** `SetupEntityAccess`
**Use case:** Find where a new screen Apex class must be granted so Credentialing Specialists can call it.

```sql
SELECT SetupEntityId, Parent.Name, Parent.Label
FROM SetupEntityAccess
WHERE SetupEntityId IN (SELECT Id FROM ApexClass
                        WHERE Name IN ('PRM_DuplicateMatchService', 'PRM_PARProviderSearch'))
```

**Sample result:** Both classes are granted through `PRM_CredentialingUser` (Credentialing User), the
`PRM_BusinessAdminPSG` group, and the System Administrator profile.
**Notes / gotchas:** `PRM_CredentialingUser` is a component of `PRM_BusinessAdminPSG`. The `PRM Credentialing`
profile itself does not grant these classes.

---

## Query 12 — Who submits PAR requests

**Object:** `IndividualApplication`
**Use case:** Confirm the persona and profiles behind PAR Case Managers.

```sql
SELECT CreatedBy.Profile.Name, COUNT(Id)
FROM IndividualApplication
WHERE CreatedDate = LAST_N_DAYS:180
  AND RecordType.DeveloperName = 'PRM_PractitionerParticipationRequest'
GROUP BY CreatedBy.Profile.Name
ORDER BY COUNT(Id) DESC
```

**Sample result:** 6,148 PAR Case Managers in 180 days. By creator profile: PRM Credentialing 4,379, PRM Business
Admin 1,601, System Administrator 168.
**Notes / gotchas:** `PRM_RequestType__c` is blank on these rows and cannot be grouped. Use the record type.

---

## Query plans

Run any query above with `explain` to see whether it is selective:

```bash
sf api request rest "/services/data/v66.0/query/?explain=<URL-encoded SOQL>" --target-org [org-alias]
```

| Query | Leading operation | Relative cost |
| --- | --- | --- |
| `HealthcareProviderNpi WHERE Npi = …` | Index `Npi` | 0.0000119 |
| `HealthcareFacility WHERE PRM_NpiId__c = …` | Index `PRM_NpiId__c` | 0.0000134 |
| `Address WHERE ParentId IN (…)` | Index `ParentId` | 0.0000039 |
| `HealthcareFacility WHERE PRM_MainAddress__r.PRM_Zip__c = … AND …Line1 LIKE …` (no NPI) | TableScan | 1.16 |
