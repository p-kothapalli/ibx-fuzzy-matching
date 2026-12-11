# Duplicate Group Replay Check ([individual-provider] LLC)

**Date:** 2026-10-28
**Context:** Grounds the duplicate-prevention prototype's Group step against QA (`[org-alias]`). It checks whether the existing
`PRM_ExistingAccountService.extractExistingAccount` lookup (EIN Identifier + exact Account Name) could see the original group when the duplicate was entered.

---

## Query 1 — EIN Identifiers for the replay Tax ID

**Object:** `Identifier`
**Use case:** Which Accounts carry Tax ID [tax-id] as an active EIN Identifier (the candidate pool `PRM_ExistingAccountService` reads).

```sql
SELECT Id, ParentRecordId, IdValue, PRM_Type__c, PRM_Active__c, PRM_EffectiveFrom__c,
       PRM_EffectiveTo__c, PRM_IsErrorRecord__c, CreatedDate
FROM Identifier
WHERE IdValue = '[tax-id]'
```

**Sample result (QA, 2026-10-28):** 2 rows, both `PRM_Type__c = EIN`, active, not error records:
`[sf-id]` → original `[sf-id]` (effective 2017-01-01, created 2025-05-28) and
`[sf-id]` → duplicate `[sf-id]` (effective 2025-10-08, created 2025-10-21).
**Notes / gotchas:** Tax ID lives on `Identifier` (EIN), not `HealthCloudGA__TaxId__c` (null in QA). The duplicate now also has its own EIN row, so
any later check by Tax ID returns two groups.

## Query 2 — State of the original and duplicate Accounts

**Object:** `Account`
**Use case:** Confirms both Accounts pass the filters `extractExistingAccount` applies (Vendor record type, not Administrative, not error) and shows the stored names.

```sql
SELECT Id, Name, IsActive, PRM_Pending__c, PRM_IsErrorRecord__c, PRM_ParticipationStatus__c, RecordType.DeveloperName
FROM Account
WHERE Id IN ('[sf-id]', '[sf-id]')
```

**Sample result (QA, 2026-10-28):** both `'[individual-provider] LLC'`, `IsActive = true`, `PRM_Pending__c = false`, `Participating`, `PRM_Vendor`.
**Notes / gotchas:** The duplicate's `Name` was stored trimmed even though its Source System ID kept the leading space
(see `requirements/DuplicatePrevention/`). Name equality alone therefore cannot tell the two apart; the normalized Source System ID can.
