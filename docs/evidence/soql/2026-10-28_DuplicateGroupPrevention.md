# Duplicate Group Prevention — QA Verification Queries

**Date:** 2026-10-28
**Context:** Verification queries for the Duplicate Group Prevention epic ([`../DuplicatePrevention/Duplicate_Group_Prevention_User_Stories.md`](../DuplicatePrevention/Duplicate_Group_Prevention_User_Stories.md)): the existing-group check bug fix (US-1), the decision log (US-3/US-5), and confirming that no second group is created for a Tax ID. Related: [`2026-10-28_DuplicateGroupReplayCheck.md`](./2026-10-28_DuplicateGroupReplayCheck.md), [`2026-10-21_DuplicateAccountAndPracticeLocation.md`](./2026-10-21_DuplicateAccountAndPracticeLocation.md).

---

## Query 1 — Existing-group check exception-log baseline (US-1)

**Object:** `PRM_ExceptionLog__c`
**Use case:** How often does the existing-group check fail today? Run before and after the US-1 fix; after the fix, no new rows should appear for the "different name under a known Tax ID" case.

```sql
SELECT PRM_ErrorMessage__c, COUNT(Id) total, MIN(CreatedDate) firstSeen, MAX(CreatedDate) lastSeen
FROM PRM_ExceptionLog__c
WHERE PRM_ProcessName__c = 'PRM_ExistingAccountService.extractExistingAccount'
GROUP BY PRM_ErrorMessage__c
```

**Sample result / row count (if known):** Not yet run (tool error on 2026-10-28). The expected dominant message is "List has no rows for assignment to SObject".
**Notes / gotchas:** The process name is the literal string passed to `PRM_ExceptionLogger.logException` in the class.

---

## Query 2 — Groups holding a Tax ID (no second group created)

**Object:** `Identifier`
**Use case:** After a replay test, confirm that no new group was created for the Tax ID (the count of distinct parent Accounts stays the same).

```sql
SELECT ParentRecordId, ParentRecord.Name, IdValue, PRM_Active__c, PRM_EffectiveFrom__c, PRM_IsErrorRecord__c, CreatedDate, CreatedBy.Name
FROM Identifier
WHERE PRM_Type__c = 'EIN' AND IdValue = '[tax-id]'
ORDER BY CreatedDate DESC
```

**Sample result / row count (if known):** 2 rows in QA on 2026-10-28 (`[sf-id]`, `[sf-id]`).
**Notes / gotchas:** The Tax ID lives on `Identifier` (EIN), not `Account.HealthCloudGA__TaxId__c` (null in QA).

---

## Query 3 — Decision log for a submission (US-3 / US-5)

**Object:** `PRM_DuplicateDecision__c` (new in US-3)
**Use case:** Check every decision field against the Pattern E tables after a submit.

```sql
SELECT Name, PRM_Decision__c, PRM_MatchClass__c, PRM_MatchScore__c, PRM_MatchReasons__c,
       PRM_Reason__c, PRM_Comment__c, PRM_EnteredGroupName__c, PRM_EnteredTaxId__c, PRM_EnteredNpi__c,
       PRM_SourceFlow__c, PRM_RowNumber__c, PRM_Status__c,
       PRM_ExistingRecord__r.Name, PRM_CreatedRecord__r.Name, PRM_CaseManager__r.Name,
       Owner.Name, CreatedDate
FROM PRM_DuplicateDecision__c
WHERE PRM_CaseManager__c = '<IndividualApplication Id>'
ORDER BY PRM_RowNumber__c, CreatedDate
```

**Sample result / row count (if known):** The object doesn't exist until US-3 is deployed.
**Notes / gotchas:** Pending decisions (not yet submitted) have no Case Manager. To see them, filter by `OwnerId` and `PRM_Status__c = 'Pending'` instead.

---

## Query 4 — Active versions of the Group-step OmniScripts and save IPs

**Object:** `OmniProcess`
**Use case:** Confirm which versions are active before building the next versions (US-4 to US-6).

```sql
SELECT Name, Type, SubType, VersionNumber, IsIntegrationProcedure
FROM OmniProcess
WHERE IsActive = true AND Type = 'PRM'
  AND SubType IN ('PractitionerParticipationForm','AddAdditionalGroups','OffCycleCredentialing','PractitionerCreation','AncillaryProviderForm',
                  'CreateParFormRecords','CreateAdditionalGroups','CreateGroupScreenRecord','OffCycleRecordCreation',
                  'AncillaryFormRecordsCreation','AncillaryFormRecordsCreationParent','DelegatedPractitionerCreation','DuplicateAccountCheck')
```

**Sample result / row count (if known):** QA, 2026-10-28:
- OmniScripts: PAR v118, Add Additional Groups v7, Off-Cycle v64, Practitioner Creation v27, Ancillary v44.
- Save IPs: CreateParFormRecords v31, CreateAdditionalGroups v3, CreateGroupScreenRecord v8, OffCycleRecordCreation v22, AncillaryFormRecordsCreation v18, AncillaryFormRecordsCreationParent v2, DelegatedPractitionerCreation v8.
- Other IPs: DuplicateAccountCheck v4; the PractitionerCreation IP is also v4.

**Notes / gotchas:** `OmniProcess.Name` holds a display label (e.g. "Off-Cycling Credentialing"), not the API name, so filter on `Type`/`SubType`. The repo copy of Off-Cycle is v63, one behind QA.
