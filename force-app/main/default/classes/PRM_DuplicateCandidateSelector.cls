/**
 * @ClassName     : PRM_DuplicateCandidateSelector
 * @TestClassName : PRM_DuplicateMatchServiceTest
 * @Description   : All SOQL for the PAR duplicate group check. Read-only and bulk-safe.
 *                  Screen-time callers pass AccessLevel.USER_MODE; the submit guard passes
 *                  AccessLevel.SYSTEM_MODE so the duplicate guarantee does not depend on sharing.
 */
public virtual inherited sharing class PRM_DuplicateCandidateSelector {

    private static final String NCPDP_RECORD_TYPE = 'PRM_NCPDP';

    private static final String CLASSIFICATION_FIELDS =
        'Id, Name, HealthCloudGA__SourceSystemId__c, IsActive, PRM_Pending__c, PRM_IsErrorRecord__c, ' +
        'PRM_EffectiveFrom__c, PRM_EffectiveTo__c';

    private static final String DISPLAY_FIELDS =
        CLASSIFICATION_FIELDS + ', PRM_ParticipationStatus__c, PRM_PNC__c, PRM_CaseManager__c, ' +
        'PRM_CaseManager__r.Name, PRM_DoingBusinessAsName__c, PRM_IdentifierVendor__r.Name, CreatedBy.Name, CreatedDate';

    private static final String VENDOR_FILTER =
        ' AND RecordTypeId = :vendorRecordTypeId AND PRM_ParticipationStatus__c != :administrativeStatus' +
        ' AND PRM_IsErrorRecord__c = false';

    /**
     * @param taxIds Nine-digit Tax IDs
     * @param accessLevel USER_MODE for screen calls, SYSTEM_MODE for the submit guard
     * @return Non-error EIN Identifier rows (active and historical) with a parent record
     */
    public virtual List<Identifier> findEinIdentifiersByTaxIds(Set<String> taxIds, System.AccessLevel accessLevel) {
        if (taxIds == null || taxIds.isEmpty()) {
            return new List<Identifier>();
        }
        String query =
            'SELECT Id, IdValue, ParentRecordId, PRM_Active__c, PRM_EffectiveFrom__c, PRM_EffectiveTo__c, PRM_IsErrorRecord__c ' +
            'FROM Identifier WHERE PRM_Type__c = :einType AND IdValue IN :taxIds AND ParentRecordId != null ' +
            'AND PRM_IsErrorRecord__c = false';
        return (List<Identifier>) Database.queryWithBinds(
            query,
            new Map<String, Object>{ 'einType' => PRM_GlobalConstant.EIN, 'taxIds' => taxIds },
            accessLevel
        );
    }

    /**
     * Resolves Accounts linked to the given NPIs through qualifying HealthcareFacility rows, in two indexed steps.
     * @param npis Ten-digit NPIs
     * @param accessLevel USER_MODE for screen calls, SYSTEM_MODE for the submit guard
     * @return NPI to linked Account IDs
     */
    public virtual Map<String, Set<Id>> findAccountIdsByNpis(Set<String> npis, System.AccessLevel accessLevel) {
        Map<String, Set<Id>> accountIdsByNpi = new Map<String, Set<Id>>();
        if (npis == null || npis.isEmpty()) {
            return accountIdsByNpi;
        }
        Map<Id, String> npiValueByRecordId = new Map<Id, String>();
        for (HealthcareProviderNpi npiRecord : (List<HealthcareProviderNpi>) Database.queryWithBinds(
            'SELECT Id, Npi FROM HealthcareProviderNpi WHERE Npi IN :npis',
            new Map<String, Object>{ 'npis' => npis },
            accessLevel
        )) {
            npiValueByRecordId.put(npiRecord.Id, npiRecord.Npi);
        }
        if (npiValueByRecordId.isEmpty()) {
            return accountIdsByNpi;
        }
        String facilityQuery =
            'SELECT AccountId, PRM_NpiId__c FROM HealthcareFacility WHERE PRM_NpiId__c IN :npiRecordIds ' +
            'AND AccountId != null AND RecordType.DeveloperName != :ncpdpRecordType ' +
            'AND ((PRM_Active__c = false AND PRM_EffectiveTo__c = null) OR PRM_Active__c = true) ' +
            'AND PRM_IsErrorRecord__c = false';
        for (HealthcareFacility facility : (List<HealthcareFacility>) Database.queryWithBinds(
            facilityQuery,
            new Map<String, Object>{ 'npiRecordIds' => npiValueByRecordId.keySet(), 'ncpdpRecordType' => NCPDP_RECORD_TYPE },
            accessLevel
        )) {
            String npi = npiValueByRecordId.get(facility.PRM_NpiId__c);
            if (!accountIdsByNpi.containsKey(npi)) {
                accountIdsByNpi.put(npi, new Set<Id>());
            }
            accountIdsByNpi.get(npi).add(facility.AccountId);
        }
        return accountIdsByNpi;
    }

    /**
     * Lean query for classifying a whole Tax-ID pool.
     * @param accountIds Candidate Account IDs
     * @param accessLevel USER_MODE for screen calls, SYSTEM_MODE for the submit guard
     * @return Vendor Accounts that are not Administrative and not error records
     */
    public virtual List<Account> findAccountsForClassification(Set<Id> accountIds, System.AccessLevel accessLevel) {
        return queryVendorAccounts(CLASSIFICATION_FIELDS, accountIds, accessLevel);
    }

    /**
     * Display query for shown candidates only.
     * @param accountIds Displayed candidate Account IDs
     * @param accessLevel USER_MODE for screen calls, SYSTEM_MODE for the submit guard
     * @return Vendor Accounts with card fields
     */
    public virtual List<Account> findVendorAccountsByIds(Set<Id> accountIds, System.AccessLevel accessLevel) {
        return queryVendorAccounts(DISPLAY_FIELDS, accountIds, accessLevel);
    }

    /**
     * Keyset page over the different-name Accounts, ordered by Name then Id.
     * @param accountIds Server-computed different-name Account IDs
     * @param afterName Name of the last row on the previous page; null for the first page
     * @param afterId Id of the last row on the previous page; null for the first page
     * @param rowLimit Page size plus one, used to detect a further page
     * @param accessLevel USER_MODE for screen calls
     * @return Ordered page of Accounts with card fields
     */
    public virtual List<Account> findAccountPage(Set<Id> accountIds, String afterName, Id afterId, Integer rowLimit, System.AccessLevel accessLevel) {
        if (accountIds == null || accountIds.isEmpty()) {
            return new List<Account>();
        }
        Map<String, Object> binds = buildVendorBinds(accountIds);
        String query = 'SELECT ' + DISPLAY_FIELDS + ' FROM Account WHERE Id IN :accountIds' + VENDOR_FILTER;
        if (afterId != null) {
            query += ' AND (Name > :afterName OR (Name = :afterName AND Id > :afterId))';
            binds.put('afterName', afterName);
            binds.put('afterId', afterId);
        }
        query += ' ORDER BY Name, Id LIMIT :rowLimit';
        binds.put('rowLimit', rowLimit);
        return (List<Account>) Database.queryWithBinds(query, binds, accessLevel);
    }

    /**
     * Finds any Account already holding a unique Source System ID, across all record types and error states.
     * Always runs in system mode because the database unique index is not subject to sharing.
     * @param sourceSystemIds Keys built exactly as the group DataRaptor writes them
     * @return Upper-cased Source System ID to Account Id
     */
    public virtual Map<String, Id> findAccountIdsBySourceSystemIds(Set<String> sourceSystemIds) {
        Map<String, Id> accountIdBySourceSystemId = new Map<String, Id>();
        if (sourceSystemIds == null || sourceSystemIds.isEmpty()) {
            return accountIdBySourceSystemId;
        }
        for (Account existing : (List<Account>) Database.queryWithBinds(
            'SELECT Id, HealthCloudGA__SourceSystemId__c FROM Account WHERE HealthCloudGA__SourceSystemId__c IN :sourceSystemIds',
            new Map<String, Object>{ 'sourceSystemIds' => sourceSystemIds },
            AccessLevel.SYSTEM_MODE
        )) {
            accountIdBySourceSystemId.put(existing.HealthCloudGA__SourceSystemId__c.toUpperCase(), existing.Id);
        }
        return accountIdBySourceSystemId;
    }

    private List<Account> queryVendorAccounts(String fields, Set<Id> accountIds, System.AccessLevel accessLevel) {
        if (accountIds == null || accountIds.isEmpty()) {
            return new List<Account>();
        }
        return (List<Account>) Database.queryWithBinds(
            'SELECT ' + fields + ' FROM Account WHERE Id IN :accountIds' + VENDOR_FILTER,
            buildVendorBinds(accountIds),
            accessLevel
        );
    }

    private Map<String, Object> buildVendorBinds(Set<Id> accountIds) {
        return new Map<String, Object>{
            'accountIds' => accountIds,
            'vendorRecordTypeId' => PRM_GlobalConstant.RECTYPEID_VENDOR,
            'administrativeStatus' => PRM_GlobalConstant.Administrative
        };
    }
}
