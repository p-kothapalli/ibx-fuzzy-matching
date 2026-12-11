/**
 * @ClassName     : PRM_DuplicateSubmitGuard
 * @TestClassName : PRM_DuplicateMatchServiceTest
 * @Description   : Submit-time duplicate group guard for the PAR form, called through
 *                  PRM_DuplicateMatchService.call('checkDuplicateGroups'). Re-checks every new group
 *                  row in system mode and blocks the submission before any record is created.
 *                  Rows with an ExistingGroupId reuse an existing group and are skipped.
 *                  Technical failures are logged and returned as blocked (not thrown) so the log
 *                  survives and the Integration Procedure stops on its blocked response action.
 */
public with sharing class PRM_DuplicateSubmitGuard {

    public static final String REASON_OTHER = 'Other';
    public static final Set<String> REVIEW_REASONS = new Set<String>{
        'Different legal entity under the same Tax ID',
        'Name is similar but represents a different organization',
        REASON_OTHER
    };
    public static final String DECISION_NOT_DUPLICATE = 'Not a Duplicate';
    private static final String TYPE_AHEAD_BLOCK = 'GroupTypeAhead-Block';
    private static final String TECHNICAL_FAILURE_MESSAGE = 'We couldn\'t verify the groups. No records were created. Try again.';

    /**
     * @param input Integration Procedure input; expects PractionerGroup.GroupInformation (object or list)
     * @return success, blocked, errorMessage and blockedRows (row number to reason)
     */
    public Map<String, Object> checkDuplicateGroups(Map<String, Object> input) {
        try {
            List<Map<String, Object>> groupRows = extractGroupRows(input);
            Map<Integer, String> blockedRows = new Map<Integer, String>();
            List<PRM_DuplicateMatchService.RowInput> rowsToClassify = new List<PRM_DuplicateMatchService.RowInput>();
            Map<Integer, Map<String, Object>> rawRowByNumber = new Map<Integer, Map<String, Object>>();
            Map<String, Integer> firstRowByKey = new Map<String, Integer>();

            for (Integer index = 0; index < groupRows.size(); index++) {
                Map<String, Object> groupRow = groupRows[index];
                Integer rowNumber = index + 1;
                if (String.isNotBlank(readTypeAheadValue(groupRow, 'ExistingGroupId'))) {
                    continue;
                }
                PRM_DuplicateMatchService.RowInput row = new PRM_DuplicateMatchService.RowInput(
                    rowNumber, asString(groupRow.get('GroupTaxId')), asString(groupRow.get('GroupNPI')), readTypeAheadValue(groupRow, 'GroupTypeAhead'), false
                );
                if (!row.isValid()) {
                    blockedRows.put(rowNumber, 'Group ' + rowNumber + ' needs a 9-digit Tax ID, a 10-digit NPI and a group name.');
                    continue;
                }
                String submissionKey = row.taxId + '|' + row.exactName;
                if (firstRowByKey.containsKey(submissionKey)) {
                    blockedRows.put(rowNumber, 'Groups ' + firstRowByKey.get(submissionKey) + ' and ' + rowNumber + ' have the same Tax ID and group name. Keep only one of them.');
                    continue;
                }
                firstRowByKey.put(submissionKey, rowNumber);
                rowsToClassify.add(row);
                rawRowByNumber.put(rowNumber, groupRow);
            }

            if (!rowsToClassify.isEmpty()) {
                checkClassifiedRows(rowsToClassify, rawRowByNumber, blockedRows);
            }
            return buildResult(blockedRows);
        } catch (Exception ex) {
            PRM_DuplicateMatchService.logError('PRM_DuplicateSubmitGuard.checkDuplicateGroups', ex, null, 'PAR');
            return new Map<String, Object>{
                'success' => false,
                'blocked' => true,
                'technicalFailure' => true,
                'errorMessage' => TECHNICAL_FAILURE_MESSAGE,
                'blockedRows' => new Map<String, Object>()
            };
        }
    }

    private void checkClassifiedRows(List<PRM_DuplicateMatchService.RowInput> rows, Map<Integer, Map<String, Object>> rawRowByNumber, Map<Integer, String> blockedRows) {
        Map<Integer, String> sourceSystemIdByRow = new Map<Integer, String>();
        for (PRM_DuplicateMatchService.RowInput row : rows) {
            Map<String, Object> groupRow = rawRowByNumber.get(row.rowNumber);
            sourceSystemIdByRow.put(row.rowNumber, asString(groupRow.get('GroupTaxId')) + '-' + readTypeAheadValue(groupRow, 'GroupTypeAhead'));
        }
        Map<String, Id> collisionBySourceSystemId = PRM_DuplicateMatchService.getSelector()
            .findAccountIdsBySourceSystemIds(new Set<String>(sourceSystemIdByRow.values()));

        for (PRM_DuplicateMatchService.ClassificationResult result : PRM_DuplicateMatchService.classifyRows(rows, AccessLevel.SYSTEM_MODE)) {
            Integer rowNumber = result.row.rowNumber;
            String rowName = result.row.rawName.trim();
            if (!result.confirmed.isEmpty()) {
                blockedRows.put(rowNumber, 'Group ' + rowNumber + ', "' + rowName + '," already exists. Go back and use the existing group.');
                continue;
            }
            if (collisionBySourceSystemId.containsKey(sourceSystemIdByRow.get(rowNumber).toUpperCase())) {
                blockedRows.put(rowNumber, 'Group ' + rowNumber + ', "' + rowName + ',"' +
                    ' matches an existing record that can\'t be used for this request. No records were created. Contact your administrator before submitting.');
                continue;
            }
            if (!result.probable.isEmpty() && !isReviewCurrent(result, rawRowByNumber.get(rowNumber))) {
                blockedRows.put(rowNumber, 'Group ' + rowNumber + ' has new or changed similar groups. Go back and review the Similar groups section.');
            }
        }
    }

    private Boolean isReviewCurrent(PRM_DuplicateMatchService.ClassificationResult result, Map<String, Object> groupRow) {
        Map<String, Object> similarGroups = asMap(groupRow.get('SimilarGroups'));
        Map<String, Object> review = asMap(similarGroups.get('review'));
        String expectedProbableFingerprint = PRM_DuplicateMatchNormalizer.buildProbableFingerprint(result.getProbableSimilarity());
        String reason = asString(review.get('reason'));
        return asString(review.get('decision')) == DECISION_NOT_DUPLICATE
            && REVIEW_REASONS.contains(reason)
            && (reason != REASON_OTHER || String.isNotBlank(asString(review.get('comment'))))
            && asString(similarGroups.get('requestFingerprint')) == result.getRequestFingerprint()
            && asString(similarGroups.get('probableFingerprint')) == expectedProbableFingerprint;
    }

    private Map<String, Object> buildResult(Map<Integer, String> blockedRows) {
        if (blockedRows.isEmpty()) {
            return new Map<String, Object>{ 'success' => true, 'blocked' => false };
        }
        List<Integer> rowNumbers = new List<Integer>(blockedRows.keySet());
        rowNumbers.sort();
        List<String> messages = new List<String>();
        Map<String, Object> blockedRowsOut = new Map<String, Object>();
        for (Integer rowNumber : rowNumbers) {
            messages.add(blockedRows.get(rowNumber));
            blockedRowsOut.put(String.valueOf(rowNumber), blockedRows.get(rowNumber));
        }
        return new Map<String, Object>{
            'success' => false,
            'blocked' => true,
            'errorMessage' => String.join(messages, ' '),
            'blockedRows' => blockedRowsOut
        };
    }

    private List<Map<String, Object>> extractGroupRows(Map<String, Object> input) {
        List<Map<String, Object>> rows = new List<Map<String, Object>>();
        Object groupInformation = asMap(input?.get('PractionerGroup')).get('GroupInformation');
        if (groupInformation instanceof List<Object>) {
            for (Object entry : (List<Object>) groupInformation) {
                rows.add(asMap(entry));
            }
        } else if (groupInformation != null) {
            rows.add(asMap(groupInformation));
        }
        return rows;
    }

    /**
     * The OmniScript stores the typed name and the selected group under the type-ahead block node
     * (GroupTypeAhead-Block); the row-level key is only a fallback.
     */
    private static String readTypeAheadValue(Map<String, Object> groupRow, String key) {
        String blockValue = asString(asMap(groupRow.get(TYPE_AHEAD_BLOCK)).get(key));
        return String.isNotBlank(blockValue) ? blockValue : asString(groupRow.get(key));
    }

    private static Map<String, Object> asMap(Object value) {
        return value instanceof Map<String, Object> ? (Map<String, Object>) value : new Map<String, Object>();
    }

    private static String asString(Object value) {
        return value == null ? null : String.valueOf(value);
    }
}
