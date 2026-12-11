# Duplicate Group Check — Design Evidence (QA)

**Date:** 2026-11-04
**Context:** Evidence queries behind the [Duplicate Group Check solution design](../DuplicatePrevention/Duplicate_Group_Check_Solution_Design.md):
why the existing PAR duplicate warning never fires, how big Tax ID pools get, how many duplicate groups exist,
and which filters are index-backed. All run against the QA sandbox (`[org-alias]`).
Related: [2026-10-28_DuplicateGroupPrevention.md](./2026-10-28_DuplicateGroupPrevention.md),
[2026-10-28_DuplicateGroupReplayCheck.md](./2026-10-28_DuplicateGroupReplayCheck.md),
[2026-10-21_DuplicateAccountAndPracticeLocation.md](./2026-10-21_DuplicateAccountAndPracticeLocation.md).

---

## Query 1 — Exact-name check misses a leading space

**Object:** `Account`
**Use case:** Reproduces what `PRM_ExistingAccountService` does with a typed name that has a leading space.

```sql
SELECT Id, Name, HealthCloudGA__SourceSystemId__c, CreatedDate
FROM Account
WHERE RecordType.DeveloperName = 'PRM_Vendor'
  AND Name = ' [individual-provider] LLC'
```

**Sample result / row count (if known):** 0 rows.
**Notes / gotchas:** Run Query 2 next for comparison. SOQL `=` ignores case but not leading, trailing or internal whitespace.

---

## Query 2 — The same group with exact and lower-case names

**Object:** `Account`
**Use case:** Shows the two Accounts for the screenshot group and proves equality ignores case.

```sql
SELECT Id, Name, HealthCloudGA__SourceSystemId__c, CreatedDate, CreatedBy.Name
FROM Account
WHERE RecordType.DeveloperName = 'PRM_Vendor'
  AND Name = 'john trzesniowski llc'
```

**Sample result / row count (if known):** 2 rows — `[sf-id]` (SSID `[tax-id]-[individual-provider] LLC`, 2025-05-28) and
`[sf-id]` (SSID `[tax-id]- [individual-provider] LLC`, 2025-10-21). The exact-case name returns the same 2.
**Notes / gotchas:** The two SSIDs differ only by a space after the hyphen, which the case-insensitive unique index allows.

---

## Query 3 — Source System IDs with a space after the Tax ID prefix

**Object:** `Account`
**Use case:** Finds the exact defect pattern: a typed name with a leading space.

```sql
SELECT Id, Name, HealthCloudGA__SourceSystemId__c, CreatedBy.Name, CreatedDate
FROM Account
WHERE RecordType.DeveloperName = 'PRM_Vendor'
  AND HealthCloudGA__SourceSystemId__c LIKE '_________- %'
ORDER BY CreatedDate
```

**Sample result / row count (if known):** 20 rows; 18 have a twin with the trimmed SSID. 14 created in 2025, 4 in 2026.
Creators: Pratik Kambli 9, Jowanda Goldsmith-Clayton 7, Kamali DharshiniArulraj 1, Heather Tiska 1.
**Notes / gotchas:** `_` is a single-character wildcard in SOQL `LIKE`, so nine of them match the 9-digit Tax ID.

---

## Query 4 — Largest Tax ID pools (groups per EIN)

**Object:** `Identifier`
**Use case:** Sizes the candidate pool the duplicate check must scan for one Tax ID.

```sql
SELECT IdValue, COUNT(Id) groupCount
FROM Identifier
WHERE PRM_Type__c = 'EIN'
  AND ParentRecordId != null
GROUP BY IdValue
HAVING COUNT(Id) > 200
ORDER BY COUNT(Id) DESC
```

**Sample result / row count (if known):** 43 Tax IDs above 200. Top: [tax-id] → 6,284; [tax-id] → 2,806; [tax-id] → 1,266.
**Notes / gotchas:** 401,807 EIN Identifiers in total. An aggregate over this many rows can time out in the UI; run it from the CLI
(`sf data query -o [org-alias] -q "…"`). It counts Identifier rows, which is a close proxy for groups.

---

## Query 5 — Vendor Account export for format and collision analysis

**Object:** `Account`
**Use case:** Exports every vendor group so the Tax ID + normalized-name duplicates can be counted offline.

```sql
SELECT Id, Name, HealthCloudGA__SourceSystemId__c, IsActive, PRM_ParticipationStatus__c,
       PRM_IsErrorRecord__c, PRM_EffectiveFrom__c, PRM_EffectiveTo__c, CreatedDate, CreatedBy.Name
FROM Account
WHERE RecordType.DeveloperName = 'PRM_Vendor'
```

**Sample result / row count (if known):** 314,336 vendor Accounts. Among the non-error, non-Administrative ones, SSID formats are
`TaxId-Name` 314,084, `TaxId-NPI` 96, other 54, blank 28. Using the design's normalization: 1,585 duplicate groups covering
1,821 extra Accounts. 768 were created by a person when a matching group already existed; of those, 694 had an active
earlier twin and 74 only inactive twins, and 62 differed by whitespace only.
**Notes / gotchas:** Use the Bulk API (`sf data export bulk -o [org-alias] --query "…" --output-file vendors.csv`). The export
contains vendor data, so keep it out of the repo. Normalization rule: design doc §7.3.

---

## Query 6 — Account organization-wide default

**Object:** `Organization`
**Use case:** Confirms whether user-mode and system-mode reads see the same Accounts.

```sql
SELECT DefaultAccountAccess
FROM Organization
```

**Sample result / row count (if known):** `Edit` (Public Read/Write).
**Notes / gotchas:** `DefaultAccountAndContactAccess` is not a valid field; query `DefaultAccountAccess` alone.

---

## Query 7 — Index checks for the candidate probes (query plan)

**Object:** `Identifier`, `Account`, `HealthcareProviderNpi`
**Use case:** Proves each candidate lookup is index-backed before it goes into the selector.

```sql
SELECT Id, ParentRecordId FROM Identifier WHERE PRM_Type__c = 'EIN' AND IdValue = '[tax-id]'

SELECT Id, Name FROM Account WHERE HealthCloudGA__SourceSystemId__c LIKE '[tax-id]-%'

SELECT AccountId FROM HealthcareProviderNpi WHERE Npi = '[npi]'
```

**Sample result / row count (if known):** All three use an index with relative cost 0. Table sizes: Identifier 2,213,617;
Account 688,677; HealthcareProviderNpi 557,986.
**Notes / gotchas:** Run each with the query plan, not as a data query, for example
`sf api request rest "/services/data/v66.0/query?explain=SELECT+Id+FROM+Account+WHERE+HealthCloudGA__SourceSystemId__c+LIKE+'[tax-id]-%25'" -o [org-alias]`.

---

## Query 8 — Vendor number shown on the candidate card

**Object:** `Account`
**Use case:** Resolves the "Vendor #" value on the Similar groups card.

```sql
SELECT Id, Name, PRM_IdentifierVendor__r.Name
FROM Account
WHERE Id = '[sf-id]'
```

**Sample result / row count (if known):** 1 row — `PRM_IdentifierVendor__r.Name = [vendor/location-no]`.
**Notes / gotchas:** `PRM_IdentifierVendor__c` is a lookup labelled "Vendor Number" to the custom object `PRM_IdentifierVendor__c`;
the number is that record's Name. `AccountNumber` is blank.

---

## Query 9 — View-all keyset page (POC spec §3.6)

**Object:** `Account`
**Use case:** Returns one page of different-name groups that share the entered Tax ID and NPI, without OFFSET.

```sql
SELECT Id, Name, HealthCloudGA__SourceSystemId__c, IsActive, PRM_Pending__c, PRM_IdentifierVendor__r.Name
FROM Account
WHERE Id IN :differentIds
  AND (Name > :afterName OR (Name = :afterName AND Id > :afterId))
ORDER BY Name, Id
LIMIT :pageSizePlusOne
```

**Sample result / row count (if known):** Not yet run; Apex template with bind variables.
**Notes / gotchas:** Omit the keyset clause on the first page. SOQL string comparison and `ORDER BY Name` are both
case-insensitive, so they agree; `Id` breaks ties. Query `pageSize + 1` rows to compute `hasMore`.

---

## Query 10 — Raw Source System ID collision (POC spec §3.3a)

**Object:** `Account`
**Use case:** Finds any Account, including Administrative and error records, already holding the unique key the new
group row would write.

```sql
SELECT Id, Name, RecordType.DeveloperName, PRM_IsErrorRecord__c
FROM Account
WHERE HealthCloudGA__SourceSystemId__c IN ('[tax-id]-[individual-provider] LLC')
```

**Sample result / row count (if known):** Not yet run.
**Notes / gotchas:** `HealthCloudGA__SourceSystemId__c` is a unique, case-insensitive External ID. Build the key exactly
as the DataRaptor does: raw `GroupTaxId + "-" + GroupTypeAhead`, untrimmed. Run in system mode in the submit guard.

---

## Query 11 — NPI to Account in two indexed steps (POC spec §3.2)

**Object:** `HealthcareProviderNpi`, `HealthcareFacility`
**Use case:** Finds Accounts linked to the entered group NPI without a relationship filter.

```sql
SELECT Id FROM HealthcareProviderNpi WHERE Npi = '[npi]'

SELECT AccountId, PRM_NpiId__c
FROM HealthcareFacility
WHERE PRM_NpiId__c IN :npiRecordIds
  AND AccountId != null
  AND RecordType.DeveloperName != 'PRM_NCPDP'
  AND ((PRM_Active__c = false AND PRM_EffectiveTo__c = null) OR PRM_Active__c = true)
  AND PRM_IsErrorRecord__c = false
```

**Sample result / row count (if known):** Not yet run against QA data; covered by `PRM_DuplicateMatchServiceTest`.
**Notes / gotchas:** `PRM_NpiId__c` is a lookup to `HealthcareProviderNpi`, so it is indexed. Corrected in place to
add the `PRM_NCPDP` exclusion and the facility-state filters from `PRM_RecordQueryServiceUtils.getAccountForNPI`; this
is the form shipped in `PRM_DuplicateCandidateSelector.findAccountIdsByNpis`. Confirm both query plans in Gate 4.

---

## Query 12 — EIN identifiers for the entered Tax ID (POC spec §3.1)

**Object:** `Identifier`
**Use case:** Finds every group Account that holds the entered Tax ID, with the dates used for reuse eligibility.

```sql
SELECT Id, IdValue, ParentRecordId, PRM_Active__c, PRM_EffectiveFrom__c, PRM_EffectiveTo__c, PRM_IsErrorRecord__c
FROM Identifier
WHERE PRM_Type__c = 'EIN'
  AND IdValue IN ('[tax-id]')
  AND ParentRecordId != null
  AND PRM_IsErrorRecord__c = false
```

**Sample result / row count (if known):** Not yet run against QA data.
**Notes / gotchas:** Shipped as `PRM_DuplicateCandidateSelector.findEinIdentifiersByTaxIds`. Expired identifiers are
returned on purpose: they still count for matching, and the service decides whether the group can be reused
("No current Tax ID record").

---

## Query 13 — Candidate Accounts with vendor filter (POC spec §3.4)

**Object:** `Account`
**Use case:** Loads candidate groups for classification and the card display, excluding Administrative and error records.

```sql
SELECT Id, Name, HealthCloudGA__SourceSystemId__c, IsActive, PRM_Pending__c, PRM_IsErrorRecord__c,
       PRM_EffectiveFrom__c, PRM_EffectiveTo__c, PRM_ParticipationStatus__c, PRM_PNC__c, PRM_CaseManager__c,
       PRM_CaseManager__r.Name, PRM_DoingBusinessAsName__c, PRM_IdentifierVendor__r.Name, CreatedBy.Name, CreatedDate
FROM Account
WHERE Id IN :accountIds
  AND RecordTypeId = :vendorRecordTypeId
  AND PRM_ParticipationStatus__c != 'Administrative'
  AND PRM_IsErrorRecord__c = false
```

**Sample result / row count (if known):** Not yet run against QA data.
**Notes / gotchas:** Account's active flag is the standard `IsActive` field — `PRM_Active__c` does not exist on
Account (it exists on `Identifier` and `HealthcareFacility`); corrected in place. Shipped as `findVendorAccountsByIds` / `findAccountsForClassification`. Resolve
`vendorRecordTypeId` at runtime (`PRM_GlobalConstant.RECTYPEID_VENDOR`); never hard-code it. See Query 9 for the paged
View-all form.

---

## Query 14 — Active OmniStudio versions touched by the POC (Phase 0 baseline)

**Object:** `OmniProcess`
**Use case:** Records which PAR OmniScript and IP versions are live before new inactive versions are created.

```sql
SELECT Type, SubType, VersionNumber, IsIntegrationProcedure, LastModifiedDate
FROM OmniProcess
WHERE IsActive = true
  AND Type = 'PRM'
  AND SubType IN ('PractitionerParticipationForm', 'CreateParFormRecords')
```

**Sample result / row count (if known):** At baseline: PAR v118 and `PRM_CreateParFormRecords` v31 active.
**Notes / gotchas:** Re-run before activating v119 / v32 to confirm nobody activated another version in between.

---

## Query 15 — Credentialing User can call the duplicate service

**Object:** `SetupEntityAccess`
**Use case:** Confirms the `PRM_CredentialingUser` permission set grants access to `PRM_DuplicateMatchService`.

```sql
SELECT Id, SetupEntityId
FROM SetupEntityAccess
WHERE Parent.Name = 'PRM_CredentialingUser'
  AND SetupEntityId IN (SELECT Id FROM ApexClass WHERE Name = 'PRM_DuplicateMatchService')
```

**Sample result / row count (if known):** 1 row in QA (`[org-alias]`) on 2026-11-04 after deploy `[sf-id]`.
**Notes / gotchas:** `ApexClassOrPage.Name` is not filterable through the CLI here; use the semi-join on `ApexClass`.
Users count: `SELECT COUNT() FROM PermissionSetAssignment WHERE PermissionSet.Name = 'PRM_CredentialingUser' AND Assignee.IsActive = true`.

---

## Query 16 — Pick a real active QA group for gate testing

**Object:** `Identifier`
**Use case:** Finds recent active group Tax IDs and their Account names to use in Gate 1–5 test inputs.

```sql
SELECT IdValue, ParentRecordId, ParentRecord.Name
FROM Identifier
WHERE PRM_Type__c = 'EIN'
  AND PRM_Active__c = true
  AND PRM_IsErrorRecord__c = false
  AND ParentRecordId != null
ORDER BY CreatedDate DESC
LIMIT 3
```

**Sample result / row count (if known):** QA on 2026-11-04: `[tax-id]` → Union General Surgery and Trinity Health
Mid Atlantic Medical Group; `[tax-id]` → AI IMAGING.
**Notes / gotchas:** Used for the Gate 5a Preview payload in `Duplicate_Group_Check_POC_Designer_Steps.md`. The result
is not filtered to vendor, non-Administrative Accounts; confirm the outcome with the guard before relying on it.

---

## Query 17 — Why a known duplicate is missing from the POC candidate pool

**Object:** `Account`, `Identifier`
**Use case:** For a known duplicate that the POC did not return, shows whether it is excluded (record type,
Administrative, error record) or simply has no EIN identifier under the entered Tax ID.

```sql
SELECT Id, Name, RecordType.DeveloperName, PRM_ParticipationStatus__c, PRM_IsErrorRecord__c
FROM Account
WHERE Id IN ('[sf-id]', '[sf-id]')

SELECT ParentRecordId, IdValue, PRM_Type__c, PRM_Active__c, PRM_IsErrorRecord__c
FROM Identifier
WHERE ParentRecordId IN ('[sf-id]', '[sf-id]')
```

**Sample result / row count (if known):** QA on 2026-11-04, from the `Duplicate_Account_1102` sheet replay:
`A to Z Total Health Care LLC` is an error record (excluded); `MVP Medical Associates ll LLC` has EIN `[tax-id]`,
which differs from the Tax ID prefix of its Source System ID.
**Notes / gotchas:** The POC pools by EIN `Identifier`, not by the Source System ID prefix, so a stale prefix hides
the record. The Account-level relationship name for identifiers is not `Identifiers__r`; query `Identifier` directly.
