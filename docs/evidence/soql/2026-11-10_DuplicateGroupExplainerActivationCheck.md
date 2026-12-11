# Duplicate Group Check — Activation Check for the Explainer

**Date:** 2026-11-10
**Context:** Before the Group Name Fuzzy Match explainer can call the duplicate-group check "live", it must show that the active PAR form hosts the Similar Records panel and that the active submit procedure calls the duplicate guard. These queries answer that against QA (`[org-alias]`).

---

## Query 1 — Active PAR OmniScript and submit procedures

**Object:** `OmniProcess`
**Use case:** Which versions of the PAR form and its record-creation procedures are active right now.

```sql
SELECT Type, SubType, Language, VersionNumber, IsIntegrationProcedure, LastModifiedDate
FROM OmniProcess
WHERE IsActive = true
  AND Type = 'PRM'
  AND (SubType = 'PractitionerParticipationForm' OR SubType LIKE '%CreateParForm%')
```

**Sample result / row count (if known):** QA 2026-11-10, 3 rows: `PRM/PractitionerParticipationForm/English` v118 (modified 2026-10-08), `PRM_CreateParFormRecords` v31 (2026-09-09), `PRM_CreateParFormRecordsContainer` v1 (2026-08-29). All predate the duplicate-group POC.
**Notes / gotchas:** Many versions exist per asset; only `IsActive = true` is live.

---

## Query 2 — Elements of those active versions

**Object:** `OmniProcessElement`
**Use case:** Pull every element of the active versions so their configuration can be searched for `prmSimilarRecordsPanel`, `checkDuplicateGroups`, `PRM_DuplicateMatchService` and `PRM_DuplicateSubmitGuard`.

```sql
SELECT OmniProcess.SubType, Name, Type, PropertySetConfig
FROM OmniProcessElement
WHERE OmniProcess.IsActive = true
  AND OmniProcess.Type = 'PRM'
  AND OmniProcess.SubType IN ('PractitionerParticipationForm', 'CreateParFormRecords', 'CreateParFormRecordsContainer')
```

**Sample result / row count (if known):** QA 2026-11-10, 262 elements. None reference the panel, the guard action, or either Apex class. The only duplicate-related elements are the legacy `DuplicateAccountError` (Validation) and `ValidateDuplicateAccount` (Integration Procedure Action).
**Notes / gotchas:** `PropertySetConfig` is a long text field and cannot be filtered with `LIKE`, so export the rows (`--result-format json`) and search locally. `MetadataComponentDependency` does not see LWC references inside OmniScript JSON, so `sf_deps.py callers prmSimilarRecordsPanel` returns nothing even when an OmniScript embeds it.
