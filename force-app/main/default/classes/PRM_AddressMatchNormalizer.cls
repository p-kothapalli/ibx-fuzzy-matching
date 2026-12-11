/**
 * @ClassName     : PRM_AddressMatchNormalizer
 * @TestClassName : PRM_AddressMatchNormalizerTest
 * @Description   : Address parsing for the practice-location duplicate check. Produces the canonical
 *                  house, street, unit, city, state and ZIP used to classify a location. No SOQL
 *                  or DML. Street similarity is PRM_DuplicateMatchNormalizer.calculateSimilarity.
 */
public inherited sharing class PRM_AddressMatchNormalizer {

    private static final Map<String, String> STATE_CODES = new Map<String, String>{
        'DELAWARE' => 'DE',
        'MARYLAND' => 'MD',
        'NEW JERSEY' => 'NJ',
        'PENNSYLVANIA' => 'PA'
    };
    private static final Map<String, String> STATE_NAMES = new Map<String, String>{
        'DE' => 'Delaware',
        'MD' => 'Maryland',
        'NJ' => 'New Jersey',
        'PA' => 'Pennsylvania'
    };
    private static final Map<String, String> DESIGNATORS = new Map<String, String>{
        'STE' => 'UNIT', 'SUITE' => 'UNIT', 'UNIT' => 'UNIT', 'APT' => 'UNIT',
        'APARTMENT' => 'UNIT', 'RM' => 'UNIT', 'ROOM' => 'UNIT', 'NO' => 'UNIT',
        'SPC' => 'UNIT', 'SPACE' => 'UNIT', '#' => 'UNIT',
        'FL' => 'FL', 'FLOOR' => 'FL',
        'BLDG' => 'BLDG', 'BUILDING' => 'BLDG',
        'DEPT' => 'DEPT', 'LOWR' => 'LOWR', 'UPPR' => 'UPPR'
    };
    private static final Map<String, String> DIRECTIONALS = new Map<String, String>{
        'NORTH' => 'N', 'SOUTH' => 'S', 'EAST' => 'E', 'WEST' => 'W',
        'NORTHEAST' => 'NE', 'NORTHWEST' => 'NW', 'SOUTHEAST' => 'SE', 'SOUTHWEST' => 'SW'
    };
    private static final Set<String> SHORT_DIRECTIONALS = new Set<String>{
        'N', 'S', 'E', 'W', 'NE', 'NW', 'SE', 'SW'
    };
    private static final Map<String, String> SUFFIXES = new Map<String, String>{
        'STREET' => 'ST', 'AVENUE' => 'AVE', 'AV' => 'AVE', 'ROAD' => 'RD', 'DRIVE' => 'DR',
        'BOULEVARD' => 'BLVD', 'LANE' => 'LN', 'COURT' => 'CT', 'PLACE' => 'PL',
        'PARKWAY' => 'PKWY', 'PKY' => 'PKWY', 'HIGHWAY' => 'HWY', 'CIRCLE' => 'CIR',
        'TERRACE' => 'TER', 'SQUARE' => 'SQ', 'TURNPIKE' => 'TPKE', 'TRAIL' => 'TRL',
        'PLAZA' => 'PLZ', 'CENTER' => 'CTR', 'CENTRE' => 'CTR'
    };
    private static final Pattern HOUSE_PATTERN = Pattern.compile(
        '^(\\d+)([A-Z])?(?:-(\\d+)([A-Z])?)?(?: (\\d)/(\\d))?'
    );
    private static final Pattern ORDINAL_PATTERN = Pattern.compile('^(\\d+)(?:ST|ND|RD|TH)$');

    private PRM_AddressMatchNormalizer() {}

    /** House, street, unit, city, state and ZIP extracted from one address. */
    public class ParsedAddress {
        public String house;
        public String streetCompact = '';
        public String city = '';
        public String state = '';
        public String zip5 = '';
        public String zip4 = '';
        public String unitKey = '';
        public Boolean isPoBox = false;
        public Boolean hasHouse = false;

        public String canonicalKey(String npi) {
            return String.join(new List<String>{
                npi == null ? '' : npi,
                house == null ? '' : house,
                streetCompact,
                city,
                state,
                zip5,
                unitKey
            }, '|');
        }
    }

    /**
     * @param line1 Street line
     * @param line2 Secondary line
     * @param city City
     * @param state Full state name or code
     * @param zip ZIP or ZIP+4
     * @param zip4 Separate ZIP+4, ignored for matching
     * @return Parsed address. A missing house leaves hasHouse false.
     */
    public static ParsedAddress parse(String line1, String line2, String city, String state, String zip, String zip4) {
        ParsedAddress parsed = new ParsedAddress();
        String cleanedLine1 = clean(line1);
        String cleanedLine2 = clean(line2);
        parsed.isPoBox = startsPoBox(cleanedLine1);
        parsed.city = normalizeCity(city);
        parsed.state = normalizeState(state);
        parsed.zip5 = zip5(zip);
        parsed.zip4 = zip4(zip, zip4);
        if (parsed.isPoBox || String.isBlank(cleanedLine1)) {
            parsed.unitKey = unitKey(unitsFromLine2(cleanedLine2));
            return parsed;
        }
        Matcher houseMatcher = HOUSE_PATTERN.matcher(cleanedLine1);
        String streetSource = cleanedLine1;
        if (houseMatcher.lookingAt()) {
            parsed.house = formatHouse(houseMatcher);
            parsed.hasHouse = true;
            streetSource = cleanedLine1.substring(houseMatcher.end()).trim();
        }
        List<String> units = new List<String>();
        List<String> streetTokens = consumeUnits(streetSource, units);
        units.addAll(unitsFromLine2(cleanedLine2));
        parsed.unitKey = unitKey(units);
        parsed.streetCompact = normalizeStreet(streetTokens);
        return parsed;
    }

    /**
     * @param value Raw NPI
     * @return Digits only
     */
    public static String normalizeNpi(String value) {
        return PRM_DuplicateMatchNormalizer.toDigits(value);
    }

    /**
     * @param code Two-letter state code
     * @return Full name for DE, MD, NJ and PA; the code otherwise
     */
    public static String stateName(String code) {
        String normalized = normalizeState(code);
        return STATE_NAMES.containsKey(normalized) ? STATE_NAMES.get(normalized) : normalized;
    }

    /**
     * Uppercases and removes punctuation. # becomes a spaced token so suite markers stay visible.
     * @param value Raw address text
     * @return Cleaned text, or an empty string
     */
    public static String clean(String value) {
        if (value == null) {
            return '';
        }
        String cleaned = value.toUpperCase().replace('\u00A0', ' ');
        cleaned = cleaned.replaceAll('[.,\'"]', '');
        cleaned = cleaned.replace('#', ' # ');
        cleaned = cleaned.replaceAll('[^A-Z0-9\\-/ ]', ' ');
        return cleaned.replaceAll('\\s+', ' ').trim();
    }

    private static Boolean startsPoBox(String cleanedLine1) {
        return cleanedLine1.startsWith('PO BOX')
            || cleanedLine1.startsWith('P O BOX')
            || cleanedLine1.startsWith('POST OFFICE BOX')
            || cleanedLine1.startsWith('RR ')
            || cleanedLine1.startsWith('RURAL ROUTE')
            || cleanedLine1.startsWith('HC ');
    }

    private static String formatHouse(Matcher houseMatcher) {
        String house = stripLeadingZeros(houseMatcher.group(1)) + nullToEmpty(houseMatcher.group(2));
        if (houseMatcher.group(3) != null) {
            house += '-' + stripLeadingZeros(houseMatcher.group(3)) + nullToEmpty(houseMatcher.group(4));
        }
        if (houseMatcher.group(5) != null) {
            house += ' ' + houseMatcher.group(5) + '/' + houseMatcher.group(6);
        }
        return house;
    }

    private static List<String> consumeUnits(String source, List<String> units) {
        List<String> streetTokens = new List<String>();
        List<String> tokens = tokenize(source.replace('-', ' '));
        for (Integer i = 0; i < tokens.size(); i++) {
            String token = tokens[i];
            if (i + 1 < tokens.size() && ORDINAL_PATTERN.matcher(token).matches() && isFloor(tokens[i + 1])) {
                units.add('FL:' + normalizeUnitValue(token.replaceAll('[^0-9]', '')));
                i++;
                continue;
            }
            if (DESIGNATORS.containsKey(token)) {
                String unitValue = '';
                if (i + 1 < tokens.size() && !DESIGNATORS.containsKey(tokens[i + 1]) && !isFloor(tokens[i + 1])) {
                    unitValue = normalizeUnitValue(tokens[i + 1]);
                    i++;
                }
                if (!String.isBlank(unitValue)) {
                    units.add(DESIGNATORS.get(token) + ':' + unitValue);
                }
                continue;
            }
            streetTokens.add(token);
        }
        return streetTokens;
    }

    private static List<String> unitsFromLine2(String cleanedLine2) {
        List<String> units = new List<String>();
        if (String.isBlank(cleanedLine2)) {
            return units;
        }
        List<String> tokens = tokenize(cleanedLine2);
        if (!tokens.isEmpty() && (DESIGNATORS.containsKey(tokens[0]) || isFloor(tokens[0]))) {
            consumeUnits(cleanedLine2, units);
            return units;
        }
        String compact = cleanedLine2.replace(' ', '');
        if (compact.length() <= 6 && compact.replaceAll('[^0-9]', '') != '') {
            units.add('UNIT:' + normalizeUnitValue(compact));
            return units;
        }
        units.add('OTHER:' + cleanedLine2);
        return units;
    }

    private static Boolean isFloor(String token) {
        return token == 'FL' || token == 'FLOOR';
    }

    private static String normalizeStreet(List<String> tokens) {
        List<String> normalized = new List<String>();
        for (String token : tokens) {
            normalized.add(DIRECTIONALS.containsKey(token) ? DIRECTIONALS.get(token) : token);
        }
        if (!normalized.isEmpty()) {
            Integer suffixAt = normalized.size() - 1;
            if (SHORT_DIRECTIONALS.contains(normalized[suffixAt]) && normalized.size() > 1) {
                suffixAt = normalized.size() - 2;
            }
            String suffix = SUFFIXES.get(normalized[suffixAt]);
            if (suffix != null) {
                normalized[suffixAt] = suffix;
            }
        }
        return String.join(normalized, '').replace('-', '');
    }

    private static String normalizeCity(String city) {
        return clean(city).replaceAll('[^A-Z ]', '').replaceAll('\\s+', ' ').trim();
    }

    private static String normalizeState(String state) {
        String cleaned = clean(state);
        if (STATE_CODES.containsKey(cleaned)) {
            return STATE_CODES.get(cleaned);
        }
        return cleaned.length() == 2 ? cleaned : cleaned;
    }

    private static String zip5(String zip) {
        String digits = PRM_DuplicateMatchNormalizer.toDigits(zip);
        return digits.length() >= 5 ? digits.substring(0, 5) : '';
    }

    private static String zip4(String zip, String separateZip4) {
        String fromZip = PRM_DuplicateMatchNormalizer.toDigits(zip);
        if (fromZip.length() > 5) {
            return fromZip.substring(5, Math.min(9, fromZip.length()));
        }
        String digits = PRM_DuplicateMatchNormalizer.toDigits(separateZip4);
        return digits.length() >= 4 ? digits.substring(0, 4) : digits;
    }

    private static String unitKey(List<String> units) {
        List<String> sorted = new List<String>(units);
        sorted.sort();
        return String.join(sorted, '|');
    }

    private static String normalizeUnitValue(String value) {
        String compact = value == null ? '' : value.replaceAll('[^A-Z0-9]', '');
        if (compact.replaceAll('[0-9]', '') == '') {
            String stripped = compact.replaceFirst('^0+', '');
            return String.isBlank(stripped) ? '0' : stripped;
        }
        return compact;
    }

    private static String stripLeadingZeros(String digits) {
        String stripped = digits.replaceFirst('^0+', '');
        return String.isBlank(stripped) ? '0' : stripped;
    }

    private static List<String> tokenize(String value) {
        List<String> tokens = new List<String>();
        if (String.isBlank(value)) {
            return tokens;
        }
        for (String token : value.trim().split('\\s+')) {
            tokens.add(token);
        }
        return tokens;
    }

    private static String nullToEmpty(String value) {
        return value == null ? '' : value;
    }
}
