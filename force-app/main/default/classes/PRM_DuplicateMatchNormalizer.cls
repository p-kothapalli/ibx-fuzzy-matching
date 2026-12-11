/**
 * @ClassName     : PRM_DuplicateMatchNormalizer
 * @TestClassName : PRM_DuplicateMatchNormalizerTest
 * @Description   : Pure matching logic for the PAR duplicate group check: exact-name normalization,
 *                  legal-suffix core, Sorensen-Dice bigram similarity, Source System ID name part
 *                  and stale-state fingerprints. No SOQL or DML.
 */
public inherited sharing class PRM_DuplicateMatchNormalizer {

    public static final Integer NAME_SIMILARITY_THRESHOLD = 80;

    private static final Set<String> LEGAL_SUFFIXES = new Set<String>{
        'llc', 'inc', 'incorporated', 'pc', 'pllc', 'corp', 'corporation',
        'co', 'company', 'ltd', 'lp', 'llp', 'pa'
    };
    private static final String SEPARATOR_PATTERN = '[^\\p{L}\\p{N}]+';
    private static final String WHITESPACE_PATTERN = '\\s+';
    private static final String SOURCE_SYSTEM_ID_SEPARATOR = '-';
    private static final Integer TAX_ID_LENGTH = 9;
    private static final String NON_BREAKING_SPACE = String.fromCharArray(new List<Integer>{ 160 });
    private static final String LEFT_SINGLE_QUOTE = String.fromCharArray(new List<Integer>{ 8216 });
    private static final String RIGHT_SINGLE_QUOTE = String.fromCharArray(new List<Integer>{ 8217 });

    private PRM_DuplicateMatchNormalizer() {}

    /**
     * Normalizes a legal name for exact comparison. Legal suffixes are retained.
     * @param value Raw group name
     * @return Lower-case name with punctuation removed and whitespace collapsed; empty string for null
     */
    public static String normalizeExactName(String value) {
        if (value == null) {
            return '';
        }
        String normalized = value.replace(NON_BREAKING_SPACE, ' ').replace('\t', ' ').replace('\r', ' ').replace('\n', ' ');
        normalized = normalized.toLowerCase();
        normalized = normalized.replace('&', ' and ');
        normalized = normalized.replace('.', '').replace(',', '').replace('\'', '').replace(RIGHT_SINGLE_QUOTE, '').replace(LEFT_SINGLE_QUOTE, '');
        normalized = normalized.replaceAll(SEPARATOR_PATTERN, ' ');
        return normalized.replaceAll(WHITESPACE_PATTERN, ' ').trim();
    }

    /**
     * Removes trailing legal-suffix tokens for fuzzy comparison. Never removes the last remaining token.
     * @param value Raw group name
     * @return Fuzzy core name
     */
    public static String normalizeCoreName(String value) {
        String exact = normalizeExactName(value);
        if (String.isBlank(exact)) {
            return '';
        }
        List<String> tokens = exact.split(' ');
        while (tokens.size() > 1 && LEGAL_SUFFIXES.contains(tokens[tokens.size() - 1])) {
            tokens.remove(tokens.size() - 1);
        }
        return String.join(tokens, ' ');
    }

    /**
     * Returns the name part of an Account Source System ID built as {TaxId}-{Name}.
     * @param sourceSystemId HealthCloudGA__SourceSystemId__c value
     * @param taxId Nine-digit Tax ID the Account was matched under
     * @return Raw name part, or null when the value does not start with the Tax ID and a hyphen
     */
    public static String getSourceSystemNamePart(String sourceSystemId, String taxId) {
        if (String.isBlank(sourceSystemId) || String.isBlank(taxId)) {
            return null;
        }
        String prefix = taxId + SOURCE_SYSTEM_ID_SEPARATOR;
        if (taxId.length() != TAX_ID_LENGTH || !sourceSystemId.startsWith(prefix)) {
            return null;
        }
        return sourceSystemId.substring(prefix.length());
    }

    /**
     * Returns the Dice similarity of two fuzzy cores when it meets the threshold.
     * Applies an exact length pre-filter first, so most dissimilar names skip bigram construction.
     * @param coreA First fuzzy core
     * @param coreB Second fuzzy core
     * @return Integer similarity percentage (floored) when at or above the threshold; otherwise null
     */
    public static Integer scoreIfSimilar(String coreA, String coreB) {
        if (String.isBlank(coreA) || String.isBlank(coreB)) {
            return null;
        }
        if (coreA == coreB) {
            return 100;
        }
        String compactA = coreA.deleteWhitespace();
        String compactB = coreB.deleteWhitespace();
        Integer bigramCountA = Math.max(compactA.length() - 1, 0);
        Integer bigramCountB = Math.max(compactB.length() - 1, 0);
        Integer bigramTotal = bigramCountA + bigramCountB;
        if (bigramTotal == 0) {
            return null;
        }
        if (200 * Math.min(bigramCountA, bigramCountB) < NAME_SIMILARITY_THRESHOLD * bigramTotal) {
            return null;
        }
        Integer similarity = calculateDice(compactA, compactB, bigramTotal);
        return similarity >= NAME_SIMILARITY_THRESHOLD ? similarity : null;
    }

    /**
     * Returns the Dice similarity of two fuzzy cores without applying the threshold.
     * @param coreA First fuzzy core
     * @param coreB Second fuzzy core
     * @return Integer percentage from 0 through 100
     */
    public static Integer calculateSimilarity(String coreA, String coreB) {
        if (String.isBlank(coreA) || String.isBlank(coreB)) {
            return 0;
        }
        if (coreA == coreB) {
            return 100;
        }
        String compactA = coreA.deleteWhitespace();
        String compactB = coreB.deleteWhitespace();
        Integer bigramTotal = Math.max(compactA.length() - 1, 0) + Math.max(compactB.length() - 1, 0);
        return bigramTotal == 0 ? 0 : calculateDice(compactA, compactB, bigramTotal);
    }

    /**
     * Removes every non-digit character.
     * @param value Raw Tax ID or NPI
     * @return Digits only; empty string for null
     */
    public static String toDigits(String value) {
        return value == null ? '' : value.replaceAll('[^0-9]', '');
    }

    /**
     * @param taxId Normalized Tax ID
     * @param npi Normalized NPI
     * @param exactName Exact-normalized entered name
     * @return SHA-256 hex fingerprint of the request
     */
    public static String buildRequestFingerprint(String taxId, String npi, String exactName) {
        return sha256(taxId + '|' + npi + '|' + exactName);
    }

    /**
     * @param similarityByAccountId Current Probable candidates and their similarity
     * @return SHA-256 hex fingerprint of the sorted {AccountId}:{similarity} strings; empty string when none
     */
    public static String buildProbableFingerprint(Map<Id, Integer> similarityByAccountId) {
        if (similarityByAccountId == null || similarityByAccountId.isEmpty()) {
            return '';
        }
        List<String> entries = new List<String>();
        for (Id accountId : similarityByAccountId.keySet()) {
            entries.add(String.valueOf(accountId) + ':' + similarityByAccountId.get(accountId));
        }
        entries.sort();
        return sha256(String.join(entries, ','));
    }

    private static Integer calculateDice(String compactA, String compactB, Integer bigramTotal) {
        Map<String, Integer> bigramCounts = new Map<String, Integer>();
        for (Integer i = 0; i < compactA.length() - 1; i++) {
            String bigram = compactA.substring(i, i + 2);
            Integer count = bigramCounts.get(bigram);
            bigramCounts.put(bigram, count == null ? 1 : count + 1);
        }
        Integer shared = 0;
        for (Integer i = 0; i < compactB.length() - 1; i++) {
            String bigram = compactB.substring(i, i + 2);
            Integer count = bigramCounts.get(bigram);
            if (count != null && count > 0) {
                shared++;
                bigramCounts.put(bigram, count - 1);
            }
        }
        return (200 * shared) / bigramTotal;
    }

    private static String sha256(String value) {
        return EncodingUtil.convertToHex(Crypto.generateDigest('SHA-256', Blob.valueOf(value)));
    }
}
