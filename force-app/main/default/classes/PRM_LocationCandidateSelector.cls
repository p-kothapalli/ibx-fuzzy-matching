/**
 * @ClassName     : PRM_LocationCandidateSelector
 * @TestClassName : PRM_LocationDuplicateMatchServiceTest
 * @Description   : Read-only HealthcareFacility and Address queries for the practice-location
 *                  duplicate check. Every query is user-mode and uses bind variables.
 */
public inherited sharing virtual class PRM_LocationCandidateSelector {

    public static final Integer SLICE_LIMIT = 1001;
    public static final Integer OTHER_LIMIT = 2001;
    public static final Integer GROUP_POOL_LIMIT = 2001;
    public static final String PRACTICE_LOCATION = 'PRM_PracticeLocation';

    private static final String FACILITY_FIELDS =
        'Id, Name, AccountId, Account.Name, LocationId, PRM_Active__c, PRM_Pending__c, PRM_Primary__c, ' +
        'PRM_IsDelegated__c, PRM_PracticeClassification__c, PRM_EffectiveFrom__c, PRM_EffectiveTo__c, ' +
        'PRM_PracticeName__c, PRM_DoingBusinessAsName__c, PRM_IdentifierHealthcareFacility__r.Name, ' +
        'PRM_NpiId__r.Npi, PRM_MainAddress__c, PRM_MainAddress__r.ParentId, PRM_MainAddress__r.PRM_Active__c, ' +
        'PRM_MainAddress__r.PRM_IsErrorRecord__c, PRM_MainAddress__r.PRM_AddressType__c, ' +
        'PRM_MainAddress__r.PRM_AddressLine1__c, PRM_MainAddress__r.PRM_AddressLine2__c, ' +
        'PRM_MainAddress__r.PRM_City__c, PRM_MainAddress__r.PRM_State__c, PRM_MainAddress__r.PRM_StateCounty__c, ' +
        'PRM_MainAddress__r.PRM_Zip__c, PRM_MainAddress__r.PRM_Zip4__c, PRM_MainAddress__r.PRM_County__c, ' +
        'PRM_MainAddress__r.PRM_Phone__c, PRM_MainAddress__r.PRM_PhoneExtension__c, PRM_MainAddress__r.PRM_Fax__c, ' +
        'PRM_MainAddress__r.PRM_EffectiveFrom__c, PRM_MainAddress__r.PRM_EffectiveTo__c';

    /**
     * @param npi Ten-digit NPI
     * @return The HealthcareProviderNpi row, or null
     */
    public virtual HealthcareProviderNpi selectNpi(String npi) {
        List<HealthcareProviderNpi> rows = Database.queryWithBinds(
            'SELECT Id, Npi FROM HealthcareProviderNpi WHERE Npi = :npi LIMIT 1',
            new Map<String, Object>{ 'npi' => npi },
            AccessLevel.USER_MODE
        );
        return rows.isEmpty() ? null : rows[0];
    }

    /**
     * @param accountId Group Account Id
     * @return The Account when the running user can see it; null otherwise
     */
    public virtual Account selectAccount(Id accountId) {
        if (accountId == null) {
            return null;
        }
        List<Account> rows = Database.queryWithBinds(
            'SELECT Id, Name FROM Account WHERE Id = :accountId',
            new Map<String, Object>{ 'accountId' => accountId },
            AccessLevel.USER_MODE
        );
        return rows.isEmpty() ? null : rows[0];
    }

    /**
     * Facilities on this NPI whose main address is in the house and ZIP slice, or whose main
     * address cannot be trusted. Ordered by Id so the 1,000-row cap is stable.
     * @param npiId HealthcareProviderNpi Id
     * @param zip5 Five-digit ZIP
     * @param housePrefix House token followed by a space, for a LIKE filter
     * @return Up to 1,001 facilities
     */
    public virtual List<HealthcareFacility> selectSlice(Id npiId, String zip5, String housePrefix) {
        Map<String, Object> binds = new Map<String, Object>{
            'npiId' => npiId,
            'recordType' => PRACTICE_LOCATION,
            'zip5' => zip5,
            'housePrefix' => housePrefix
        };
        return Database.queryWithBinds(
            'SELECT ' + FACILITY_FIELDS + ' FROM HealthcareFacility WHERE ' + candidateFilter() +
            ' AND ((PRM_MainAddress__r.PRM_Zip__c = :zip5 AND PRM_MainAddress__r.PRM_AddressLine1__c LIKE :housePrefix)' +
            ' OR PRM_MainAddress__c = null OR PRM_MainAddress__r.PRM_Active__c = false)' +
            ' ORDER BY Id LIMIT ' + SLICE_LIMIT,
            binds,
            AccessLevel.USER_MODE
        );
    }

    /**
     * @param npiId HealthcareProviderNpi Id
     * @param zip5 Five-digit ZIP of the entered address
     * @param housePrefix House LIKE prefix
     * @return Up to 2,001 Ids of same-NPI locations outside the address slice
     */
    public virtual List<HealthcareFacility> selectOtherIds(Id npiId, String zip5, String housePrefix) {
        return selectOthers(npiId, zip5, housePrefix, null, OTHER_LIMIT, 'Id');
    }

    /**
     * @param npiId HealthcareProviderNpi Id
     * @param zip5 Five-digit ZIP
     * @param housePrefix House LIKE prefix
     * @param afterId Keyset cursor; null starts at the first Id
     * @param rowLimit Page size
     * @return The next page of locations outside the address slice
     */
    public virtual List<HealthcareFacility> selectOtherPage(Id npiId, String zip5, String housePrefix, Id afterId, Integer rowLimit) {
        return selectOthers(npiId, zip5, housePrefix, afterId, rowLimit, FACILITY_FIELDS);
    }

    /**
     * Current Practice Locations of one group on one NPI, for the address typeahead.
     * Ordered by Id so the 2,000-row cap is stable.
     * @param accountId Selected group Account Id
     * @param npiId HealthcareProviderNpi Id of the row (or the group)
     * @return Up to 2,001 facilities; the 2,001st only signals truncation
     */
    public virtual List<HealthcareFacility> selectGroupLocations(Id accountId, Id npiId) {
        if (accountId == null || npiId == null) {
            return new List<HealthcareFacility>();
        }
        return Database.queryWithBinds(
            'SELECT ' + FACILITY_FIELDS + ' FROM HealthcareFacility WHERE ' + candidateFilter() +
            ' AND AccountId = :accountId ORDER BY Id LIMIT ' + GROUP_POOL_LIMIT,
            new Map<String, Object>{
                'accountId' => accountId,
                'npiId' => npiId,
                'recordType' => PRACTICE_LOCATION
            },
            AccessLevel.USER_MODE
        );
    }

    /**
     * @param facilityId Practice Location to hand back
     * @return The facility with its main address, or null when the user cannot see it
     */
    public virtual HealthcareFacility selectFacility(Id facilityId) {
        if (facilityId == null) {
            return null;
        }
        List<HealthcareFacility> rows = Database.queryWithBinds(
            'SELECT ' + FACILITY_FIELDS + ' FROM HealthcareFacility WHERE Id = :facilityId',
            new Map<String, Object>{ 'facilityId' => facilityId },
            AccessLevel.USER_MODE
        );
        return rows.isEmpty() ? null : rows[0];
    }

    /**
     * @param locationIds Location Ids from the candidate facilities
     * @return Active, non-error Address children of those Locations
     */
    public virtual List<Schema.Address> selectAddresses(Set<Id> locationIds) {
        if (locationIds == null || locationIds.isEmpty()) {
            return new List<Schema.Address>();
        }
        return (List<Schema.Address>) Database.queryWithBinds(
            'SELECT Id, ParentId, PRM_Active__c, PRM_IsErrorRecord__c, PRM_AddressType__c, ' +
            'PRM_AddressLine1__c, PRM_AddressLine2__c, PRM_City__c, PRM_State__c, PRM_StateCounty__c, ' +
            'PRM_Zip__c, PRM_Zip4__c, PRM_County__c, PRM_Phone__c, PRM_PhoneExtension__c, PRM_Fax__c, ' +
            'PRM_EffectiveFrom__c, PRM_EffectiveTo__c ' +
            'FROM Address WHERE ParentId IN :locationIds AND PRM_Active__c = true AND PRM_IsErrorRecord__c = false',
            new Map<String, Object>{ 'locationIds' => locationIds },
            AccessLevel.USER_MODE
        );
    }

    private List<HealthcareFacility> selectOthers(Id npiId, String zip5, String housePrefix, Id afterId, Integer rowLimit, String fields) {
        String afterClause = afterId == null ? '' : ' AND Id > :afterId';
        return Database.queryWithBinds(
            'SELECT ' + fields + ' FROM HealthcareFacility WHERE ' + candidateFilter() +
            ' AND PRM_MainAddress__r.PRM_Active__c = true AND PRM_MainAddress__r.PRM_IsErrorRecord__c = false' +
            ' AND (PRM_MainAddress__r.PRM_Zip__c != :zip5 OR (NOT PRM_MainAddress__r.PRM_AddressLine1__c LIKE :housePrefix))' +
            afterClause + ' ORDER BY Id LIMIT ' + rowLimit,
            new Map<String, Object>{
                'npiId' => npiId,
                'recordType' => PRACTICE_LOCATION,
                'zip5' => zip5,
                'housePrefix' => housePrefix,
                'afterId' => afterId
            },
            AccessLevel.USER_MODE
        );
    }

    private static String candidateFilter() {
        return 'PRM_NpiId__c = :npiId AND RecordType.DeveloperName = :recordType AND PRM_IsErrorRecord__c = false' +
            ' AND (PRM_Active__c = true OR (PRM_Active__c = false AND PRM_EffectiveTo__c = null))';
    }
}
