/**
 * @ClassName     : PRM_LocationDuplicateMatchService
 * @TestClassName : PRM_LocationDuplicateMatchServiceTest
 * @Description   : Screen-time practice-location duplicate check for one PAR address row.
 *                  Classifies current Practice Locations on the entered NPI as Confirmed,
 *                  Probable or other. Performs no DML except exception logging.
 */
public with sharing class PRM_LocationDuplicateMatchService {

    public static final String STATUS_INCOMPLETE = 'IDLE_INCOMPLETE';
    public static final String STATUS_PO_BOX = 'IDLE_PO_BOX';
    public static final String STATUS_CLEAR = 'CLEAR';
    public static final String STATUS_PROBABLE = 'PROBABLE';
    public static final String STATUS_CONFIRMED = 'CONFIRMED';
    public static final String STATUS_NOT_REUSABLE = 'CONFIRMED_NOT_REUSABLE';
    public static final String STATUS_ERROR = 'ERROR';
    public static final String CLASS_CONFIRMED = 'Confirmed';
    public static final String CLASS_PROBABLE = 'Probable';
    public static final String CLASS_OTHER = 'Other';
    public static final Integer MAX_PROBABLE = 5;
    public static final Integer DEFAULT_PAGE_SIZE = 25;
    public static final Integer MAX_PAGE_SIZE = 50;
    public static final String STATUS_NO_GROUP = 'IDLE_NO_GROUP';
    public static final Integer MAX_BROWSE_OPTIONS = 50;
    public static final Integer MAX_TYPED_OPTIONS = 20;
    public static final Integer MIN_TYPED_SCORE = 40;
    public static final Integer HOUSE_MISMATCH_CAP = 50;
    public static final Integer MIN_QUERY_LENGTH = 2;

    private static final String MESSAGE_CONFIRMED =
        'This location already exists for this NPI and group. Use the existing location or change the address.';
    private static final String MESSAGE_NOT_REUSABLE =
        'A matching location exists but can\'t be used for this group. Review it before continuing.';
    private static final String MESSAGE_UNUSABLE =
        'This location can no longer be used. The results were refreshed.';
    private static final String MESSAGE_ERROR =
        'We couldn\'t check for existing locations. You can continue, but a duplicate may still be created.';
    private static final String REASON_MULTI =
        'More than one current address on record — select it from the Group step';
    private static final String REASON_UNKNOWN = 'Current address could not be determined';
    private static final String REASON_NONE = 'No current address';
    private static final String MESSAGE_SEARCH_ERROR = 'Couldn\'t load existing locations';

    @TestVisible
    private static PRM_LocationCandidateSelector selector = new PRM_LocationCandidateSelector();

    public class OtherRow {
        @AuraEnabled public String facilityId { get; set; }
        @AuraEnabled public String label { get; set; }
        @AuraEnabled public String npi { get; set; }
        @AuraEnabled public String line1 { get; set; }
        @AuraEnabled public String line2 { get; set; }
        @AuraEnabled public String city { get; set; }
        @AuraEnabled public String state { get; set; }
        @AuraEnabled public String zip { get; set; }
    }

    public class LocationMatchRequest {
        @AuraEnabled public String rowKey { get; set; }
        @AuraEnabled public String rowType { get; set; }
        @AuraEnabled public Integer groupIndex { get; set; }
        @AuraEnabled public Integer additionalIndex { get; set; }
        @AuraEnabled public String npi { get; set; }
        @AuraEnabled public String groupNpi { get; set; }
        @AuraEnabled public String selectedGroupId { get; set; }
        @AuraEnabled public String line1 { get; set; }
        @AuraEnabled public String line2 { get; set; }
        @AuraEnabled public String city { get; set; }
        @AuraEnabled public String state { get; set; }
        @AuraEnabled public String zip { get; set; }
        @AuraEnabled public String zip4 { get; set; }
        @AuraEnabled public List<OtherRow> otherRows { get; set; }
        @AuraEnabled public Integer clientSequence { get; set; }
        @AuraEnabled public Integer pageSize { get; set; }
        @AuraEnabled public String cursor { get; set; }
        @AuraEnabled public String facilityId { get; set; }
        @AuraEnabled public String query { get; set; }
    }

    public class ComparisonLine {
        @AuraEnabled public String field;
        @AuraEnabled public String entered;
        @AuraEnabled public String existing;
        @AuraEnabled public Boolean same;
    }

    public class LocationCandidate {
        @AuraEnabled public String facilityId;
        @AuraEnabled public String practiceName;
        @AuraEnabled public String locationNumber;
        @AuraEnabled public String groupName;
        @AuraEnabled public String npi;
        @AuraEnabled public String status;
        @AuraEnabled public String classification;
        @AuraEnabled public Integer matchPercent;
        @AuraEnabled public List<String> reasons = new List<String>();
        @AuraEnabled public Boolean canUseExisting = false;
        @AuraEnabled public String notReusableReason;
        @AuraEnabled public String addressSummary;
        @AuraEnabled public List<ComparisonLine> comparison = new List<ComparisonLine>();
        @AuraEnabled public Boolean isPrimary;
        @AuraEnabled public Boolean selectable;
        @AuraEnabled public String statusLabel;
        @AuraEnabled public String fullAddress;
        @AuraEnabled public String line1;
        @AuraEnabled public String line2;
        @AuraEnabled public String city;
        @AuraEnabled public String state;
        @AuraEnabled public String zip;
    }

    public class GroupLocationSearchResponse {
        @AuraEnabled public String status;
        @AuraEnabled public String message;
        @AuraEnabled public List<LocationCandidate> options = new List<LocationCandidate>();
        @AuraEnabled public Integer totalCount = 0;
        @AuraEnabled public Integer matchCount = 0;
        @AuraEnabled public Boolean poolTruncated = false;
        @AuraEnabled public Integer clientSequence;
    }

    public class LocationMatchResponse {
        @AuraEnabled public String status;
        @AuraEnabled public Boolean blocksNext = false;
        @AuraEnabled public String message;
        @AuraEnabled public List<LocationCandidate> confirmed = new List<LocationCandidate>();
        @AuraEnabled public List<LocationCandidate> probable = new List<LocationCandidate>();
        @AuraEnabled public Integer probableTotalCount = 0;
        @AuraEnabled public Integer otherCount = 0;
        @AuraEnabled public Boolean otherCountCapped = false;
        @AuraEnabled public Boolean hasViewAll = false;
        @AuraEnabled public Boolean poolTruncated = false;
        @AuraEnabled public String inSubmissionDuplicateOf;
        @AuraEnabled public String requestFingerprint;
        @AuraEnabled public String resultFingerprint;
        @AuraEnabled public Integer clientSequence;
    }

    public class LocationPageResponse {
        @AuraEnabled public String status;
        @AuraEnabled public String message;
        @AuraEnabled public List<LocationCandidate> records = new List<LocationCandidate>();
        @AuraEnabled public Boolean hasMore = false;
        @AuraEnabled public String nextCursor;
    }

    public class LocationSelectionResponse {
        @AuraEnabled public String error;
        @AuraEnabled public Map<String, Object> addressRowValues;
        @AuraEnabled public Map<String, Object> groupBlockValues;
        @AuraEnabled public Map<String, Object> groupInformationValues;
    }

    /**
     * @param request Schema.Address row entered by the Credentialing Specialist
     * @return Confirmed and Probable locations for that NPI. blocksNext is true only for a reusable Confirmed match.
     */
    @AuraEnabled
    public static LocationMatchResponse findSimilarLocations(LocationMatchRequest request) {
        LocationMatchResponse response = new LocationMatchResponse();
        response.clientSequence = request == null ? null : request.clientSequence;
        try {
            MatchWork work = buildWork(request);
            response.status = work.status;
            response.message = work.message;
            response.blocksNext = work.blocksNext;
            response.poolTruncated = work.poolTruncated;
            response.otherCount = work.otherCount;
            response.otherCountCapped = work.otherCountCapped;
            response.hasViewAll = work.otherCount > 0;
            response.inSubmissionDuplicateOf = work.notice;
            response.requestFingerprint = work.requestFingerprint;
            response.resultFingerprint = fingerprintOf(work.confirmed, work.probable);
            response.confirmed = toCandidates(work.confirmed, work.entered, request);
            List<RankedLocation> shownProbable = new List<RankedLocation>();
            for (Integer i = 0; i < work.probable.size() && i < MAX_PROBABLE; i++) {
                shownProbable.add(work.probable[i]);
            }
            response.probable = toCandidates(shownProbable, work.entered, request);
            response.probableTotalCount = work.probable.size();
        } catch (Exception ex) {
            logError(ex, response.requestFingerprint);
            response = new LocationMatchResponse();
            response.status = STATUS_ERROR;
            response.message = MESSAGE_ERROR;
            response.clientSequence = request == null ? null : request.clientSequence;
        }
        return response;
    }

    /**
     * @param request Row values plus a page cursor
     * @return The next page of same-NPI locations that are not already Confirmed or Probable
     */
    @AuraEnabled
    public static LocationPageResponse viewAllLocations(LocationMatchRequest request) {
        LocationPageResponse page = new LocationPageResponse();
        try {
            MatchWork work = buildWork(request);
            if (work.status == STATUS_INCOMPLETE || work.status == STATUS_PO_BOX || work.status == STATUS_ERROR) {
                page.status = STATUS_ERROR;
                page.message = MESSAGE_ERROR;
                return page;
            }
            Integer pageSize = pageSize(request);
            Integer offset = 0;
            Id afterId;
            Boolean inOutside = false;
            if (request.cursor != null && request.cursor.startsWith('O:')) {
                inOutside = true;
                afterId = toId(request.cursor.substring(2));
            } else if (request.cursor != null && request.cursor.startsWith('S:')) {
                offset = Integer.valueOf(request.cursor.substring(2));
            }
            List<RankedLocation> records = new List<RankedLocation>();
            if (!inOutside) {
                while (offset < work.others.size() && records.size() < pageSize) {
                    records.add(work.others[offset]);
                    offset++;
                }
            }
            Boolean sliceRemains = !inOutside && offset < work.others.size();
            if (!sliceRemains && records.size() < pageSize) {
                Integer needed = pageSize - records.size();
                List<HealthcareFacility> outside = selector.selectOtherPage(
                    work.npiId, work.entered.zip5, work.housePrefix, afterId, needed + 1
                );
                Boolean moreOutside = outside.size() > needed;
                Integer take = Math.min(needed, outside.size());
                Map<Id, List<Schema.Address>> addresses = addressesFor(outside);
                for (Integer i = 0; i < take; i++) {
                    records.add(classifyFacility(outside[i], addresses, work, work.context));
                }
                page.hasMore = moreOutside;
                if (take > 0) {
                    page.nextCursor = 'O:' + String.valueOf(outside[take - 1].Id);
                }
            } else {
                page.hasMore = sliceRemains || work.otherCountCapped || work.outsideCount > 0;
                if (sliceRemains) {
                    page.nextCursor = 'S:' + String.valueOf(offset);
                } else if (page.hasMore) {
                    page.nextCursor = 'O:';
                }
            }
            page.records = toCandidates(records, work.entered, request);
            page.status = STATUS_CLEAR;
        } catch (Exception ex) {
            logError(ex, null);
            page.status = STATUS_ERROR;
            page.message = MESSAGE_ERROR;
        }
        return page;
    }

    /**
     * @param request Row context plus the facility the specialist chose
     * @return Row values that mark the address as an existing location, or an error when it cannot be reused
     */
    @AuraEnabled
    public static LocationSelectionResponse buildLocationSelection(LocationMatchRequest request) {
        LocationSelectionResponse response = new LocationSelectionResponse();
        try {
            Id facilityId = request == null ? null : toId(request.facilityId);
            HealthcareFacility facility = selector.selectFacility(facilityId);
            if (facility == null) {
                response.error = MESSAGE_UNUSABLE;
                return response;
            }
            Map<Id, List<Schema.Address>> addresses = addressesFor(new List<HealthcareFacility>{ facility });
            ResolvedAddress resolved = resolveAddress(facility, addresses.get(facility.LocationId));
            String reason = reuseReason(facility, resolved, requestContext(request));
            if (reason != null || resolved.current == null) {
                response.error = MESSAGE_UNUSABLE;
                return response;
            }
            response.addressRowValues = addressValues(facility, resolved.current, request);
            response.groupBlockValues = new Map<String, Object>{
                'ExistingGroupSelected' => true,
                'IsDeniedPrimaryLocation' => false
            };
            response.groupInformationValues = new Map<String, Object>{
                'ExistingGroupSelected' => true,
                'newPracLoc' => false,
                'IsPrimaryPracticeSelected' => facility.PRM_Primary__c == true,
                'IsDeniedPrimaryLocation' => false,
                'PrimaryFacilityDetails' => new List<Object>{ facilityDetails(facility, resolved.current) }
            };
        } catch (Exception ex) {
            logError(ex, null);
            response.error = MESSAGE_UNUSABLE;
        }
        return response;
    }

    /**
     * @param request Row context (selected group, row NPI, other rows) plus the text typed in Address Line 1
     * @return The selected group's current Practice Locations on that NPI as whole locations, best match first.
     *         Status IDLE_NO_GROUP when no existing group is selected.
     */
    @AuraEnabled
    public static GroupLocationSearchResponse searchGroupLocations(LocationMatchRequest request) {
        GroupLocationSearchResponse response = new GroupLocationSearchResponse();
        response.clientSequence = request == null ? null : request.clientSequence;
        String requestFingerprint;
        try {
            RequestContext context = requestContext(request);
            requestFingerprint = fingerprint(context.selectedGroupId + '|' + context.npi + '|' + context.groupNpi);
            String npi = context.npi.length() == 10 ? context.npi : context.groupNpi;
            if (context.selectedGroupId == null || npi.length() != 10) {
                response.status = STATUS_NO_GROUP;
                return response;
            }
            response.status = STATUS_CLEAR;
            HealthcareProviderNpi npiRow = selector.selectNpi(npi);
            if (npiRow == null) {
                return response;
            }
            List<HealthcareFacility> pool = selector.selectGroupLocations(context.selectedGroupId, npiRow.Id);
            response.poolTruncated = pool.size() == PRM_LocationCandidateSelector.GROUP_POOL_LIMIT;
            if (response.poolTruncated) {
                pool.remove(pool.size() - 1);
            }
            response.totalCount = pool.size();
            TypedQuery typed = new TypedQuery(request.query);
            List<GroupOption> ranked = rankGroupOptions(pool, typed, context);
            response.matchCount = ranked.size();
            Integer cap = typed.active ? MAX_TYPED_OPTIONS : MAX_BROWSE_OPTIONS;
            for (Integer i = 0; i < ranked.size() && i < cap; i++) {
                response.options.add(ranked[i].candidate);
            }
        } catch (Exception ex) {
            logError(ex, requestFingerprint);
            response = new GroupLocationSearchResponse();
            response.status = STATUS_ERROR;
            response.message = MESSAGE_SEARCH_ERROR;
            response.clientSequence = request == null ? null : request.clientSequence;
        }
        return response;
    }

    private class TypedQuery {
        public Boolean active = false;
        public String compact = '';
        public String house;
        public Boolean houseOnly = false;
        public List<String> tokens = new List<String>();

        public TypedQuery(String text) {
            String cleaned = PRM_AddressMatchNormalizer.clean(text);
            active = cleaned.length() >= PRM_LocationDuplicateMatchService.MIN_QUERY_LENGTH;
            if (!active) {
                return;
            }
            PRM_AddressMatchNormalizer.ParsedAddress parsed = PRM_AddressMatchNormalizer.parse(text, null, null, null, null, null);
            house = parsed.hasHouse ? parsed.house : null;
            compact = PRM_LocationDuplicateMatchService.compactOf(parsed, null);
            tokens = cleaned.split(' ');
            houseOnly = parsed.hasHouse && tokens.size() == 1;
        }
    }

    private class GroupOption implements Comparable {
        public LocationCandidate candidate;
        public Integer score;
        public Boolean active;
        public Boolean primary;
        public String locationNumber;

        public Integer compareTo(Object other) {
            GroupOption that = (GroupOption) other;
            Integer thisScore = score == null ? -1 : score;
            Integer thatScore = that.score == null ? -1 : that.score;
            if (thisScore != thatScore) {
                return thisScore > thatScore ? -1 : 1;
            }
            if (active != that.active) {
                return active ? -1 : 1;
            }
            if (primary != that.primary) {
                return primary ? -1 : 1;
            }
            String thisNumber = locationNumber == null ? '' : locationNumber;
            String thatNumber = that.locationNumber == null ? '' : that.locationNumber;
            if (thisNumber != thatNumber) {
                return thisNumber < thatNumber ? -1 : 1;
            }
            return candidate.facilityId < that.candidate.facilityId ? -1 : 1;
        }
    }

    private static List<GroupOption> rankGroupOptions(List<HealthcareFacility> pool, TypedQuery typed, RequestContext context) {
        Map<Id, List<Schema.Address>> addresses = addressesFor(pool);
        List<GroupOption> ranked = new List<GroupOption>();
        for (HealthcareFacility facility : pool) {
            ResolvedAddress resolved = resolveAddress(facility, addresses.get(facility.LocationId));
            GroupOption option = new GroupOption();
            option.active = facility.PRM_Active__c == true;
            option.primary = facility.PRM_Primary__c == true;
            option.locationNumber = facility.PRM_IdentifierHealthcareFacility__r == null ? null : facility.PRM_IdentifierHealthcareFacility__r.Name;
            option.score = typed.active ? scoreLocation(typed, resolved.current) : null;
            if (typed.active && option.score < MIN_TYPED_SCORE) {
                continue;
            }
            option.candidate = toGroupCandidate(facility, resolved, context, option);
            ranked.add(option);
        }
        ranked.sort();
        return ranked;
    }

    /**
     * Whole-location score for the typed text: the better of street similarity and token-prefix coverage,
     * so a partly typed street ("1945 Corl") still ranks its location first. A typed house number that
     * differs caps the score, because a different building is never the same location.
     */
    private static Integer scoreLocation(TypedQuery typed, Schema.Address addr) {
        if (addr == null) {
            return 0;
        }
        PRM_AddressMatchNormalizer.ParsedAddress existing = PRM_AddressMatchNormalizer.parse(
            addr.PRM_AddressLine1__c, addr.PRM_AddressLine2__c, addr.PRM_City__c,
            addr.PRM_State__c, addr.PRM_Zip__c, addr.PRM_Zip4__c
        );
        Integer score = Math.max(
            PRM_DuplicateMatchNormalizer.calculateSimilarity(typed.compact, compactOf(existing, null)),
            PRM_DuplicateMatchNormalizer.calculateSimilarity(typed.compact, compactOf(existing, existing.city))
        );
        List<String> candidateTokens = PRM_AddressMatchNormalizer.clean(
            String.join(new List<String>{
                nullToEmpty(addr.PRM_AddressLine1__c), nullToEmpty(addr.PRM_AddressLine2__c), nullToEmpty(addr.PRM_City__c)
            }, ' ')
        ).split(' ');
        Integer prefixHits = 0;
        for (String token : typed.tokens) {
            for (String candidateToken : candidateTokens) {
                if (candidateToken.startsWith(token)) {
                    prefixHits++;
                    break;
                }
            }
        }
        score = Math.max(score, (100 * prefixHits) / typed.tokens.size());
        // While only the house number is typed it is still incomplete, so a prefix of the house is not a mismatch.
        Boolean houseDiffers = typed.house != null && (
            typed.houseOnly
                ? (existing.house == null || !existing.house.startsWith(typed.house))
                : existing.house != typed.house
        );
        return houseDiffers ? Math.min(score, HOUSE_MISMATCH_CAP) : score;
    }

    private static String compactOf(PRM_AddressMatchNormalizer.ParsedAddress parsed, String city) {
        String raw = nullToEmpty(parsed.house) + parsed.streetCompact + parsed.unitKey + nullToEmpty(city);
        return raw.replaceAll('[^A-Z0-9]', '');
    }

    private static LocationCandidate toGroupCandidate(
        HealthcareFacility facility,
        ResolvedAddress resolved,
        RequestContext context,
        GroupOption option
    ) {
        LocationCandidate candidate = new LocationCandidate();
        Schema.Address addr = resolved.current;
        String reason = reuseReason(facility, resolved, context);
        candidate.facilityId = facility.Id;
        candidate.practiceName = String.isBlank(facility.PRM_PracticeName__c) ? facility.Name : facility.PRM_PracticeName__c;
        candidate.locationNumber = option.locationNumber;
        candidate.groupName = facility.Account == null ? null : facility.Account.Name;
        candidate.npi = facility.PRM_NpiId__r == null ? null : facility.PRM_NpiId__r.Npi;
        candidate.status = statusLabel(facility);
        candidate.statusLabel = candidate.status;
        candidate.isPrimary = option.primary;
        candidate.matchPercent = option.score;
        candidate.selectable = reason == null && addr != null;
        candidate.canUseExisting = candidate.selectable;
        candidate.notReusableReason = candidate.selectable ? null : reason;
        candidate.fullAddress = addr == null ? null : joinAddress(addr);
        candidate.addressSummary = candidate.fullAddress;
        if (addr != null) {
            candidate.line1 = addr.PRM_AddressLine1__c;
            candidate.line2 = addr.PRM_AddressLine2__c;
            candidate.city = addr.PRM_City__c;
            candidate.state = addr.PRM_State__c;
            candidate.zip = addr.PRM_Zip__c;
        }
        return candidate;
    }

    private static String nullToEmpty(String value) {
        return value == null ? '' : value;
    }

    private class ResolvedAddress {
        public Schema.Address current;
        public Boolean multipleDistinct = false;
        public Boolean ambiguous = false;
    }

    private class RequestContext {
        public String npi;
        public String groupNpi;
        public Id selectedGroupId;
        public Set<Id> usedFacilityIds = new Set<Id>();
        public PRM_AddressMatchNormalizer.ParsedAddress entered;
        public String notice;
    }

    private class MatchWork {
        public String status = STATUS_CLEAR;
        public String message;
        public Boolean blocksNext = false;
        public Boolean poolTruncated = false;
        public Boolean otherCountCapped = false;
        public Integer otherCount = 0;
        public Integer outsideCount = 0;
        public String notice;
        public String requestFingerprint;
        public Id npiId;
        public String housePrefix;
        public RequestContext context;
        public PRM_AddressMatchNormalizer.ParsedAddress entered;
        public List<RankedLocation> confirmed = new List<RankedLocation>();
        public List<RankedLocation> probable = new List<RankedLocation>();
        public List<RankedLocation> others = new List<RankedLocation>();
    }

    private class RankedLocation implements Comparable {
        public HealthcareFacility facility;
        public Schema.Address address;
        public String classification = CLASS_OTHER;
        public Integer matchPercent;
        public Boolean canUse = false;
        public String notReusableReason;
        public List<String> reasons = new List<String>();
        public String statusLabel;
        public Boolean sameGroup = false;

        public Integer compareTo(Object other) {
            RankedLocation that = (RankedLocation) other;
            Integer classDifference = classRank(classification) - classRank(that.classification);
            if (classDifference != 0) {
                return classDifference;
            }
            Integer thisPercent = matchPercent == null ? -1 : matchPercent;
            Integer thatPercent = that.matchPercent == null ? -1 : that.matchPercent;
            if (thisPercent != thatPercent) {
                return thisPercent > thatPercent ? -1 : 1;
            }
            if (canUse != that.canUse) {
                return canUse ? -1 : 1;
            }
            if (sameGroup != that.sameGroup) {
                return sameGroup ? -1 : 1;
            }
            Integer statusDifference = statusRank(statusLabel) - statusRank(that.statusLabel);
            if (statusDifference != 0) {
                return statusDifference;
            }
            Date thisFrom = facility.PRM_EffectiveFrom__c;
            Date thatFrom = that.facility.PRM_EffectiveFrom__c;
            if (thisFrom != thatFrom) {
                if (thisFrom == null || thatFrom == null) {
                    return thisFrom == null ? 1 : -1;
                }
                return thisFrom < thatFrom ? -1 : 1;
            }
            String thisId = String.valueOf(facility.Id);
            String thatId = String.valueOf(that.facility.Id);
            return thisId == thatId ? 0 : (thisId < thatId ? -1 : 1);
        }
    }

    private static MatchWork buildWork(LocationMatchRequest request) {
        MatchWork work = new MatchWork();
        RequestContext context = requestContext(request);
        work.context = context;
        work.entered = context.entered;
        work.notice = context.notice;
        work.requestFingerprint = fingerprint(context.entered.canonicalKey(context.npi) + '|' + context.groupNpi + '|' + context.selectedGroupId);
        if (context.entered.isPoBox) {
            work.status = STATUS_PO_BOX;
            return work;
        }
        if (context.npi.length() != 10 || !context.entered.hasHouse || String.isBlank(context.entered.state) || String.isBlank(context.entered.zip5)) {
            work.status = STATUS_INCOMPLETE;
            return work;
        }
        HealthcareProviderNpi npiRow = selector.selectNpi(context.npi);
        if (npiRow == null) {
            work.status = STATUS_CLEAR;
            return work;
        }
        work.npiId = npiRow.Id;
        work.housePrefix = context.entered.house + ' %';
        List<HealthcareFacility> slice = selector.selectSlice(work.npiId, context.entered.zip5, work.housePrefix);
        work.poolTruncated = slice.size() == PRM_LocationCandidateSelector.SLICE_LIMIT;
        if (work.poolTruncated) {
            slice.remove(slice.size() - 1);
        }
        Map<Id, List<Schema.Address>> addresses = addressesFor(slice);
        List<RankedLocation> ranked = new List<RankedLocation>();
        for (HealthcareFacility facility : slice) {
            ranked.add(classifyFacility(facility, addresses, work, context));
        }
        ranked.sort();
        for (RankedLocation row : ranked) {
            if (row.classification == CLASS_CONFIRMED) {
                work.confirmed.add(row);
            } else if (row.classification == CLASS_PROBABLE) {
                work.probable.add(row);
            } else {
                work.others.add(row);
            }
        }
        List<HealthcareFacility> outside = selector.selectOtherIds(work.npiId, context.entered.zip5, work.housePrefix);
        work.otherCountCapped = outside.size() == PRM_LocationCandidateSelector.OTHER_LIMIT;
        work.outsideCount = work.otherCountCapped ? PRM_LocationCandidateSelector.OTHER_LIMIT - 1 : outside.size();
        work.otherCount = work.outsideCount + work.others.size();
        work.blocksNext = false;
        for (RankedLocation row : work.confirmed) {
            if (row.canUse) {
                work.blocksNext = true;
                break;
            }
        }
        if (!work.confirmed.isEmpty() && work.blocksNext) {
            work.status = STATUS_CONFIRMED;
            work.message = MESSAGE_CONFIRMED;
        } else if (!work.confirmed.isEmpty()) {
            work.status = STATUS_NOT_REUSABLE;
            work.message = MESSAGE_NOT_REUSABLE;
        } else if (!work.probable.isEmpty()) {
            work.status = STATUS_PROBABLE;
        } else {
            work.status = STATUS_CLEAR;
        }
        return work;
    }

    private static RankedLocation classifyFacility(
        HealthcareFacility facility,
        Map<Id, List<Schema.Address>> addresses,
        MatchWork work,
        RequestContext context
    ) {
        RankedLocation ranked = new RankedLocation();
        ranked.facility = facility;
        ranked.statusLabel = statusLabel(facility);
        ranked.sameGroup = context.selectedGroupId != null && facility.AccountId == context.selectedGroupId;
        ResolvedAddress resolved = resolveAddress(facility, addresses.get(facility.LocationId));
        ranked.address = resolved.current;
        ranked.notReusableReason = reuseReason(facility, resolved, context);
        ranked.canUse = ranked.notReusableReason == null && resolved.current != null;
        if (resolved.ambiguous || resolved.current == null) {
            ranked.reasons.add(resolved.ambiguous ? REASON_UNKNOWN : REASON_NONE);
            return ranked;
        }
        PRM_AddressMatchNormalizer.ParsedAddress existing = PRM_AddressMatchNormalizer.parse(
            resolved.current.PRM_AddressLine1__c, resolved.current.PRM_AddressLine2__c,
            resolved.current.PRM_City__c, resolved.current.PRM_State__c,
            resolved.current.PRM_Zip__c, resolved.current.PRM_Zip4__c
        );
        Boolean gates = work.entered != null && work.entered.hasHouse && existing.hasHouse
            && work.entered.house == existing.house && work.entered.state == existing.state
            && work.entered.zip5 == existing.zip5 && existing.isPoBox == false;
        Integer score = gates
            ? PRM_DuplicateMatchNormalizer.calculateSimilarity(work.entered.streetCompact, existing.streetCompact)
            : 0;
        Boolean streetEqual = gates && work.entered.streetCompact == existing.streetCompact;
        Boolean cityEqual = gates && !String.isBlank(work.entered.city) && work.entered.city == existing.city;
        Boolean unitEqual = gates && work.entered.unitKey == existing.unitKey;
        if (gates && streetEqual && cityEqual && unitEqual) {
            ranked.classification = CLASS_CONFIRMED;
            ranked.matchPercent = 100;
            ranked.reasons.add('Same NPI, street number, street, city, state and ZIP');
        } else if (gates && (score >= PRM_DuplicateMatchNormalizer.NAME_SIMILARITY_THRESHOLD || (streetEqual && !unitEqual) || (streetEqual && !cityEqual))) {
            ranked.classification = CLASS_PROBABLE;
            ranked.matchPercent = Math.min(score, 99);
            if (streetEqual && !unitEqual) {
                ranked.reasons.add(suiteReason(work.entered.unitKey, existing.unitKey));
            }
            if (streetEqual && !cityEqual) {
                ranked.reasons.add('City differs');
            }
            if (!streetEqual) {
                ranked.reasons.add('Street is similar (' + score + '%)');
            }
        } else if (gates) {
            ranked.matchPercent = score;
            ranked.reasons.add('Different address');
        } else {
            ranked.reasons.add('Different address');
        }
        if (resolved.multipleDistinct) {
            ranked.canUse = false;
            ranked.notReusableReason = REASON_MULTI;
        }
        return ranked;
    }

    private static RequestContext requestContext(LocationMatchRequest request) {
        RequestContext context = new RequestContext();
        context.npi = PRM_AddressMatchNormalizer.normalizeNpi(request == null ? null : request.npi);
        context.groupNpi = PRM_AddressMatchNormalizer.normalizeNpi(request == null ? null : request.groupNpi);
        context.selectedGroupId = toId(request == null ? null : request.selectedGroupId);
        context.entered = PRM_AddressMatchNormalizer.parse(
            request == null ? null : request.line1, request == null ? null : request.line2,
            request == null ? null : request.city, request == null ? null : request.state,
            request == null ? null : request.zip, request == null ? null : request.zip4
        );
        if (request == null || request.otherRows == null) {
            return context;
        }
        for (OtherRow other : request.otherRows) {
            Id facilityId = toId(other.facilityId);
            if (facilityId != null) {
                context.usedFacilityIds.add(facilityId);
                continue;
            }
            if (context.notice != null) {
                continue;
            }
            PRM_AddressMatchNormalizer.ParsedAddress parsed = PRM_AddressMatchNormalizer.parse(
                other.line1, other.line2, other.city, other.state, other.zip, null
            );
            String otherNpi = PRM_AddressMatchNormalizer.normalizeNpi(other.npi);
            if (parsed.hasHouse && parsed.canonicalKey(otherNpi) == context.entered.canonicalKey(context.npi)) {
                context.notice = other.label;
            }
        }
        return context;
    }

    private static ResolvedAddress resolveAddress(HealthcareFacility facility, List<Schema.Address> children) {
        ResolvedAddress resolved = new ResolvedAddress();
        List<Schema.Address> currentChildren = new List<Schema.Address>();
        Set<String> keys = new Set<String>();
        for (Schema.Address child : children == null ? new List<Schema.Address>() : children) {
            if (!isCurrent(child, facility.LocationId)) {
                continue;
            }
            currentChildren.add(child);
            keys.add(addressKey(child));
        }
        Schema.Address main = facility.PRM_MainAddress__r;
        if (isCurrent(main, facility.LocationId)) {
            resolved.current = main;
            keys.add(addressKey(main));
            resolved.multipleDistinct = keys.size() > 1;
            return resolved;
        }
        if (keys.size() == 1) {
            resolved.current = currentChildren[0];
            return resolved;
        }
        resolved.ambiguous = keys.size() > 1;
        return resolved;
    }

    private static Boolean isCurrent(Schema.Address addr, Id locationId) {
        if (addr == null || locationId == null || addr.ParentId != locationId) {
            return false;
        }
        if (addr.PRM_Active__c != true || addr.PRM_IsErrorRecord__c == true) {
            return false;
        }
        Set<String> addressTypes = new Set<String>(String.isBlank(addr.PRM_AddressType__c) ? new List<String>() : addr.PRM_AddressType__c.split(';'));
        if (!addressTypes.contains('Primary') && !addressTypes.contains('Practice')) {
            return false;
        }
        Date today = Date.today();
        if (addr.PRM_EffectiveFrom__c != null && addr.PRM_EffectiveFrom__c > today) {
            return false;
        }
        return addr.PRM_EffectiveTo__c == null || addr.PRM_EffectiveTo__c >= today;
    }

    private static String reuseReason(HealthcareFacility facility, ResolvedAddress resolved, RequestContext context) {
        if (context.usedFacilityIds.contains(facility.Id)) {
            return 'Already on this request';
        }
        if (context.selectedGroupId == null) {
            return 'A new group has no location to reuse';
        }
        if (facility.AccountId != context.selectedGroupId) {
            return 'Belongs to another group: ' + facility.Account.Name;
        }
        String facilityNpi = facility.PRM_NpiId__r == null ? '' : PRM_AddressMatchNormalizer.normalizeNpi(facility.PRM_NpiId__r.Npi);
        if (facilityNpi != context.groupNpi) {
            return 'Facility NPI does not match the group NPI';
        }
        if (facility.PRM_IsDelegated__c == true) {
            return 'Delegated location — not available for this request';
        }
        if (facility.PRM_PracticeClassification__c == 'Facility') {
            return 'Facility classification — select it from the Group step';
        }
        if (statusLabel(facility) == 'Denied') {
            return 'Denied location — reapply from the Group step';
        }
        if (resolved != null && resolved.multipleDistinct) {
            return REASON_MULTI;
        }
        if (resolved == null || resolved.current == null || resolved.ambiguous) {
            return resolved != null && resolved.ambiguous ? REASON_UNKNOWN : REASON_NONE;
        }
        return null;
    }

    private static Map<String, Object> addressValues(HealthcareFacility facility, Schema.Address addr, LocationMatchRequest request) {
        String practiceName = String.isBlank(facility.PRM_PracticeName__c) ? facility.Name : facility.PRM_PracticeName__c;
        String stateName = String.isBlank(addr.PRM_StateCounty__c)
            ? PRM_AddressMatchNormalizer.stateName(addr.PRM_State__c)
            : addr.PRM_StateCounty__c;
        Boolean primary = request != null && request.rowType == 'PRIMARY';
        Map<String, Object> values = new Map<String, Object>{
            'FacilityId' => facility.Id,
            'AccountId' => facility.AccountId
        };
        if (primary) {
            values.putAll(new Map<String, Object>{
                'PrimaryOfficeAddressLine1' => addr.PRM_AddressLine1__c,
                'PrimaryOfficeAddressLine2' => addr.PRM_AddressLine2__c,
                'PrimaryOfficeAddressCity' => addr.PRM_City__c,
                'PrimaryOfficeAddressState' => stateName,
                'PrimaryOfficeAddressCountry' => addr.PRM_County__c,
                'PrimaryOfficeZip' => addr.PRM_Zip__c,
                'PrimaryOfficeZipFour' => addr.PRM_Zip4__c,
                'PrimaryOfficePhone' => addr.PRM_Phone__c,
                'PrimaryPhoneExtension' => addr.PRM_PhoneExtension__c,
                'PrimaryOfficeFax' => addr.PRM_Fax__c,
                'PrimaryPracticeName' => practiceName,
                'PrimaryPracticeNameReadOnly' => true,
                'DoingBusinessAsName' => facility.PRM_DoingBusinessAsName__c,
                'newPracticeLocationForExistingGroup' => false
            });
        } else {
            values.putAll(new Map<String, Object>{
                'IsAdditionalAddressSelected' => true,
                'IsDeniedAdditionalLocation' => false,
                'AdditionalAddressLine1' => addr.PRM_AddressLine1__c,
                'AdditionalAddressLine2' => addr.PRM_AddressLine2__c,
                'AdditionalAddressCity' => addr.PRM_City__c,
                'AdditionalAddressState' => stateName,
                'AdditionalAddressStateCode' => addr.PRM_State__c,
                'AdditionalAddressCounty' => addr.PRM_County__c,
                'AdditionalAddressZip' => addr.PRM_Zip__c,
                'AdditionalAddressZipPlusFour' => addr.PRM_Zip4__c,
                'AdditionalAddressPhone' => addr.PRM_Phone__c,
                'AdditionalAddressPhoneExtension' => addr.PRM_PhoneExtension__c,
                'AdditionalAddressFax' => addr.PRM_Fax__c,
                'AdditionalAddressNPI' => request == null ? null : request.npi,
                'AdditionalGroup' => facility.Account.Name,
                'AdditionalAddressPracticeName' => practiceName,
                'AdditionalAddrPracticeNameReadOnly' => true
            });
        }
        return values;
    }

    private static Map<String, Object> facilityDetails(HealthcareFacility facility, Schema.Address addr) {
        String practiceName = String.isBlank(facility.PRM_PracticeName__c) ? facility.Name : facility.PRM_PracticeName__c;
        return new Map<String, Object>{
            'FacilityId' => facility.Id,
            'LocationId' => facility.LocationId,
            'Name' => facility.Name,
            'AccountName' => facility.Account.Name,
            'PracticeNameFormula' => practiceName,
            'AddLine1' => addr.PRM_AddressLine1__c,
            'AddLine2' => addr.PRM_AddressLine2__c,
            'City' => addr.PRM_City__c,
            'State' => addr.PRM_State__c,
            'StateCounty' => addr.PRM_StateCounty__c,
            'County' => addr.PRM_County__c,
            'Zip' => addr.PRM_Zip__c,
            'Zip4' => addr.PRM_Zip4__c,
            'Phone' => addr.PRM_Phone__c,
            'PhoneExt' => addr.PRM_PhoneExtension__c,
            'Fax' => addr.PRM_Fax__c,
            'PrimaryPractice' => facility.PRM_Primary__c,
            'PLNumber' => facility.PRM_IdentifierHealthcareFacility__r == null ? null : facility.PRM_IdentifierHealthcareFacility__r.Name,
            'FullAddress' => joinAddress(addr),
            'IsDenied' => false,
            'ExistingAddAddressSelected' => true
        };
    }

    private static List<LocationCandidate> toCandidates(List<RankedLocation> rows, PRM_AddressMatchNormalizer.ParsedAddress entered, LocationMatchRequest request) {
        List<LocationCandidate> candidates = new List<LocationCandidate>();
        for (RankedLocation row : rows == null ? new List<RankedLocation>() : rows) {
            LocationCandidate candidate = new LocationCandidate();
            candidate.facilityId = row.facility.Id;
            candidate.practiceName = String.isBlank(row.facility.PRM_PracticeName__c) ? row.facility.Name : row.facility.PRM_PracticeName__c;
            candidate.locationNumber = row.facility.PRM_IdentifierHealthcareFacility__r == null ? null : row.facility.PRM_IdentifierHealthcareFacility__r.Name;
            candidate.groupName = row.facility.Account == null ? null : row.facility.Account.Name;
            candidate.npi = row.facility.PRM_NpiId__r == null ? null : row.facility.PRM_NpiId__r.Npi;
            candidate.status = row.statusLabel;
            candidate.classification = row.classification;
            candidate.matchPercent = row.matchPercent;
            candidate.reasons = row.reasons;
            candidate.canUseExisting = row.canUse && row.classification == CLASS_CONFIRMED;
            candidate.notReusableReason = row.canUse ? null : row.notReusableReason;
            candidate.addressSummary = row.address == null ? null : joinAddress(row.address);
            candidate.comparison = comparison(entered, row.address, request);
            candidates.add(candidate);
        }
        return candidates;
    }

    private static List<ComparisonLine> comparison(PRM_AddressMatchNormalizer.ParsedAddress entered, Schema.Address existing, LocationMatchRequest request) {
        List<ComparisonLine> lines = new List<ComparisonLine>();
        if (existing == null || request == null) {
            return lines;
        }
        lines.add(line('Street', request.line1, existing.PRM_AddressLine1__c));
        lines.add(line('Line 2', request.line2, existing.PRM_AddressLine2__c));
        lines.add(line('City', request.city, existing.PRM_City__c));
        lines.add(line('State', request.state, existing.PRM_State__c));
        lines.add(line('ZIP', request.zip, existing.PRM_Zip__c));
        lines.add(line('Phone', '', existing.PRM_Phone__c));
        return lines;
    }

    private static ComparisonLine line(String field, String entered, String existing) {
        ComparisonLine comparisonLine = new ComparisonLine();
        comparisonLine.field = field;
        comparisonLine.entered = entered;
        comparisonLine.existing = existing;
        comparisonLine.same = PRM_AddressMatchNormalizer.clean(entered) == PRM_AddressMatchNormalizer.clean(existing);
        return comparisonLine;
    }

    private static Map<Id, List<Schema.Address>> addressesFor(List<HealthcareFacility> facilities) {
        Set<Id> locationIds = new Set<Id>();
        for (HealthcareFacility facility : facilities) {
            if (facility.LocationId != null) {
                locationIds.add(facility.LocationId);
            }
        }
        Map<Id, List<Schema.Address>> byLocation = new Map<Id, List<Schema.Address>>();
        for (Schema.Address addr : selector.selectAddresses(locationIds)) {
            if (!byLocation.containsKey(addr.ParentId)) {
                byLocation.put(addr.ParentId, new List<Schema.Address>());
            }
            byLocation.get(addr.ParentId).add(addr);
        }
        return byLocation;
    }

    private static String suiteReason(String enteredUnit, String existingUnit) {
        if (String.isBlank(enteredUnit) && !String.isBlank(existingUnit)) {
            return 'Suite missing on the entered address';
        }
        if (!String.isBlank(enteredUnit) && String.isBlank(existingUnit)) {
            return 'Suite missing on the existing location';
        }
        return 'Street matches exactly; suite differs (' + enteredUnit + ' vs ' + existingUnit + ')';
    }

    private static String statusLabel(HealthcareFacility facility) {
        if (facility.PRM_Active__c == true) {
            return 'Active';
        }
        return facility.PRM_Pending__c == true ? 'Pending' : 'Denied';
    }

    private static Integer classRank(String classification) {
        if (classification == CLASS_CONFIRMED) {
            return 0;
        }
        return classification == CLASS_PROBABLE ? 1 : 2;
    }

    private static Integer statusRank(String status) {
        if (status == 'Active') {
            return 0;
        }
        return status == 'Pending' ? 1 : 2;
    }

    private static String addressKey(Schema.Address addr) {
        return PRM_AddressMatchNormalizer.parse(
            addr.PRM_AddressLine1__c, addr.PRM_AddressLine2__c, addr.PRM_City__c,
            addr.PRM_State__c, addr.PRM_Zip__c, addr.PRM_Zip4__c
        ).canonicalKey('');
    }

    private static String joinAddress(Schema.Address addr) {
        List<String> parts = new List<String>();
        for (String part : new List<String>{ addr.PRM_AddressLine1__c, addr.PRM_AddressLine2__c, addr.PRM_City__c, addr.PRM_State__c, addr.PRM_Zip__c }) {
            if (!String.isBlank(part)) {
                parts.add(part);
            }
        }
        return String.join(parts, ', ');
    }

    private static Integer pageSize(LocationMatchRequest request) {
        Integer requested = request == null ? null : request.pageSize;
        if (requested == null || requested < 1) {
            return DEFAULT_PAGE_SIZE;
        }
        return Math.min(requested, MAX_PAGE_SIZE);
    }

    private static Id toId(String value) {
        if (String.isBlank(value) || (value.length() != 15 && value.length() != 18)) {
            return null;
        }
        try {
            return Id.valueOf(value);
        } catch (Exception ex) {
            return null;
        }
    }

    private static String fingerprintOf(List<RankedLocation> confirmed, List<RankedLocation> probable) {
        List<String> entries = new List<String>();
        for (RankedLocation row : confirmed) {
            entries.add(row.facility.Id + '|Confirmed|' + row.matchPercent);
        }
        for (RankedLocation row : probable) {
            entries.add(row.facility.Id + '|Probable|' + row.matchPercent);
        }
        entries.sort();
        return fingerprint(String.join(entries, ','));
    }

    private static String fingerprint(String value) {
        return EncodingUtil.convertToHex(Crypto.generateDigest('SHA-256', Blob.valueOf(value == null ? '' : value)));
    }

    private static void logError(Exception ex, String requestFingerprint) {
        PRM_ExceptionLogger.logException(
            'PRM_LocationDuplicateMatchService', '', 'Error', ex.getStackTraceString(), ex.getMessage(),
            ex.getTypeName(), ex.getLineNumber(), '', '', 'Salesforce', '',
            requestFingerprint == null ? '' : requestFingerprint
        );
    }
}
