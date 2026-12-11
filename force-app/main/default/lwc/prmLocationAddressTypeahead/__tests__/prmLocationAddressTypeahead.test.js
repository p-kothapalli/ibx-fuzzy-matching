/**
 * @description Jest tests for prmLocationAddressTypeahead: debounce search, keyboard selection, pinned
 *              add-new option, row write on selection, clear selection and fail-open.
 */
import { createElement } from "lwc";
import PrmLocationAddressTypeahead, {
  DEBOUNCE_MS,
  TIMEOUT_MS
} from "c/prmLocationAddressTypeahead";
import searchGroupLocations from "@salesforce/apex/PRM_LocationDuplicateMatchService.searchGroupLocations";
import buildLocationSelection from "@salesforce/apex/PRM_LocationDuplicateMatchService.buildLocationSelection";
import { applyCalls } from "omnistudio/omniscriptBaseMixin";
import { valueCalls } from "omnistudio/omniscriptText";

jest.mock(
  "omnistudio/omniscriptBaseMixin",
  () => {
    const recordedCalls = [];
    return {
      applyCalls: recordedCalls,
      OmniscriptBaseMixin: (Base) =>
        class extends Base {
          omniApplyCallResp(data) {
            recordedCalls.push(data);
          }
        }
    };
  },
  { virtual: true }
);
jest.mock(
  "omnistudio/omniscriptText",
  () => {
    const { LightningElement, registerDecorators } = require("lwc");
    const recordedValues = [];
    class OmniscriptText extends LightningElement {
      get _propSetMap() {
        return this.jsonDef?.propSetMap;
      }
      applyCallResp(value) {
        recordedValues.push(value);
      }
    }
    registerDecorators(OmniscriptText, {
      publicProps: { jsonDef: { config: 0 }, jsonData: { config: 0 } }
    });
    return { __esModule: true, default: OmniscriptText, valueCalls: recordedValues };
  },
  { virtual: true }
);
jest.mock(
  "@salesforce/apex/PRM_LocationDuplicateMatchService.searchGroupLocations",
  () => ({ default: jest.fn() }),
  { virtual: true }
);
jest.mock(
  "@salesforce/apex/PRM_LocationDuplicateMatchService.buildLocationSelection",
  () => ({ default: jest.fn() }),
  { virtual: true }
);

const NPI = "1111111112";
const GROUP_ID = "001000000000001AAA";
const CORLIES_ID = "0kl000000000001AAA";
const USED_ID = "0kl000000000002AAA";

const ADDITIONAL_DEF = {
  JSONPath: "PractitionerAddress:GroupAddressBlock|1:AdditionalAddressesBlock:AdditionalAddress|2:AdditionalAddressLine1",
  propSetMap: { label: "Additional Address Line 1", required: true, readOnly: false, maxLength: 60 }
};

function buildData({ groupId = GROUP_ID, selected = false, line1 = "", facilityId } = {}) {
  return {
    PractionerGroup: {
      GroupInformation: [{ GroupNPI: NPI, "GroupTypeAhead-Block": { ExistingGroupId: groupId } }]
    },
    PractitionerAddress: {
      GroupAddressBlock: [
        {
          ExistingGroupSelected: true,
          PrimaryOfficeAddressBlock: { PrimaryOfficeAddressLine1: "keep primary" },
          AdditionalAddressesBlock: {
            AdditionalAddress: [
              { AdditionalAddressLine1: "sibling row", IsAdditionalAddressSelected: true, FacilityId: USED_ID },
              {
                AdditionalAddressNPI: NPI,
                AdditionalAddressLine1: line1,
                IsAdditionalAddressSelected: selected,
                ...(facilityId ? { FacilityId: facilityId } : {})
              }
            ]
          }
        }
      ]
    }
  };
}

function searchResponse(overrides = {}) {
  return {
    status: "CLEAR",
    totalCount: 3,
    matchCount: 25,
    poolTruncated: false,
    options: [
      {
        facilityId: CORLIES_ID,
        practiceName: "Meridian Surgical - Neptune",
        line1: "1945 Corlies Ave",
        city: "Neptune",
        state: "NJ",
        zip: "07753",
        locationNumber: "PL-0001",
        statusLabel: "Active",
        isPrimary: true,
        matchPercent: 100,
        selectable: true
      },
      {
        facilityId: USED_ID,
        practiceName: "Meridian Surgical - Suite",
        line1: "1945 Corlies Ave",
        line2: "Ste 453",
        city: "Neptune",
        state: "NJ",
        zip: "07753",
        locationNumber: "PL-0002",
        statusLabel: "Active",
        isPrimary: false,
        matchPercent: 100,
        selectable: false,
        notReusableReason: "Already on this request"
      }
    ],
    ...overrides
  };
}

function render(data = buildData(), def = ADDITIONAL_DEF) {
  const element = createElement("c-prm-location-address-typeahead", {
    is: PrmLocationAddressTypeahead
  });
  element.jsonDef = def;
  element.jsonData = data;
  document.body.appendChild(element);
  return element;
}

const flush = () => new Promise((resolve) => Promise.resolve().then(resolve));

async function typeInto(element, value) {
  const input = element.shadowRoot.querySelector('[data-id="input"]');
  input.dispatchEvent(new CustomEvent("focus"));
  input.value = value;
  input.dispatchEvent(new CustomEvent("input"));
  jest.advanceTimersByTime(DEBOUNCE_MS);
  await flush();
  await flush();
  return input;
}

function options(element) {
  return [...element.shadowRoot.querySelectorAll('[role="option"]')];
}

describe("c-prm-location-address-typeahead", () => {
  beforeEach(() => {
    jest.useFakeTimers();
    applyCalls.length = 0;
    valueCalls.length = 0;
    searchGroupLocations.mockReset();
    buildLocationSelection.mockReset();
    searchGroupLocations.mockResolvedValue(searchResponse());
  });

  afterEach(() => {
    while (document.body.firstChild) {
      document.body.removeChild(document.body.firstChild);
    }
    jest.useRealTimers();
  });

  it("renders the element label, required marker and combobox ARIA", () => {
    const element = render();
    const input = element.shadowRoot.querySelector('[data-id="input"]');
    expect(element.shadowRoot.querySelector("label").textContent).toContain("Additional Address Line 1");
    expect(element.shadowRoot.querySelector("abbr.slds-required")).not.toBeNull();
    expect(input.getAttribute("role")).toBe("combobox");
    expect(input.getAttribute("aria-expanded")).toBe("false");
  });

  it("debounces the search and sends the typed text with row context", async () => {
    const element = render();
    await typeInto(element, "1945 Corl");

    expect(searchGroupLocations).toHaveBeenCalledTimes(1);
    const request = searchGroupLocations.mock.calls[0][0].request;
    expect(request.query).toBe("1945 Corl");
    expect(request.selectedGroupId).toBe(GROUP_ID);
    expect(request.npi).toBe(NPI);
    expect(request.otherRows.some((row) => row.facilityId === USED_ID)).toBe(true);

    const rows = options(element);
    expect(rows).toHaveLength(3);
    expect(rows[0].textContent).toContain("1945 Corlies Ave");
    expect(rows[0].textContent).toContain("Primary");
    expect(rows[0].textContent).toContain("100% match");
    expect(rows[1].getAttribute("aria-disabled")).toBe("true");
    expect(rows[1].textContent).toContain("Already on this request");
    expect(rows[2].textContent).toContain("None of these — add a new location");
    expect(element.shadowRoot.querySelector('[data-id="list-header"]').textContent).toContain(
      "Showing 2 of 25 — keep typing"
    );
    expect(element.shadowRoot.querySelector('[data-id="input"]').getAttribute("aria-expanded")).toBe("true");
  });

  it("ignores a stale response", async () => {
    searchGroupLocations.mockResolvedValue(searchResponse({ clientSequence: 999 }));
    const element = render();
    await typeInto(element, "1945 Corl");

    expect(options(element)).toHaveLength(1);
  });

  it("keyboard Enter on the first option writes only the target row and shows the confirmation", async () => {
    buildLocationSelection.mockResolvedValue({
      addressRowValues: {
        FacilityId: CORLIES_ID,
        IsAdditionalAddressSelected: true,
        AdditionalAddressLine1: "1945 Corlies Ave"
      }
    });
    const element = render();
    const input = await typeInto(element, "1945 Corl");

    input.dispatchEvent(new KeyboardEvent("keydown", { key: "ArrowDown" }));
    await flush();
    expect(input.getAttribute("aria-activedescendant")).toBeTruthy();
    input.dispatchEvent(new KeyboardEvent("keydown", { key: "ArrowDown" }));
    input.dispatchEvent(new KeyboardEvent("keydown", { key: "ArrowUp" }));
    input.dispatchEvent(new KeyboardEvent("keydown", { key: "Enter" }));
    await flush();
    await flush();

    expect(buildLocationSelection.mock.calls[0][0].request.facilityId).toBe(CORLIES_ID);
    expect(applyCalls).toHaveLength(1);
    const rows = applyCalls[0].PractitionerAddress.GroupAddressBlock[0].AdditionalAddressesBlock.AdditionalAddress;
    expect(rows[0].AdditionalAddressLine1).toBe("sibling row");
    expect(rows[1].FacilityId).toBe(CORLIES_ID);
    expect(rows[1].IsAdditionalAddressSelected).toBe(true);
    expect(applyCalls[0].PractitionerAddress.GroupAddressBlock[0].PrimaryOfficeAddressBlock.PrimaryOfficeAddressLine1).toBe(
      "keep primary"
    );

    element.jsonData = buildData({ selected: true, line1: "1945 Corlies Ave" });
    await flush();
    expect(element.shadowRoot.querySelector('[data-id="confirmation"]').textContent).toContain(
      "Using existing location PL-0001"
    );
    expect(element.shadowRoot.querySelector('[data-id="input"]').readOnly).toBe(true);
  });

  it("clear selection restores the row as it was before", async () => {
    buildLocationSelection.mockResolvedValue({
      addressRowValues: { FacilityId: CORLIES_ID, IsAdditionalAddressSelected: true, AdditionalAddressLine1: "1945 Corlies Ave" }
    });
    const element = render(buildData({ line1: "1945 Corl" }));
    await typeInto(element, "1945 Corl");
    options(element)[0].dispatchEvent(new CustomEvent("click"));
    await flush();
    await flush();
    element.jsonData = buildData({ selected: true, line1: "1945 Corlies Ave", facilityId: CORLIES_ID });
    await flush();

    element.shadowRoot.querySelector('[data-id="clear-selection"]').click();
    await flush();

    const restored = applyCalls[1].PractitionerAddress.GroupAddressBlock[0].AdditionalAddressesBlock.AdditionalAddress[1];
    expect(restored.AdditionalAddressLine1).toBe("1945 Corl");
    expect(restored.IsAdditionalAddressSelected).toBe(false);
    expect(restored.FacilityId).toBeNull();
  });

  it("pinned add-new keeps the typed text as Line 1 and closes the list", async () => {
    const element = render();
    await typeInto(element, "77 New Street");

    const addNew = options(element).pop();
    addNew.dispatchEvent(new CustomEvent("mousedown"));
    addNew.dispatchEvent(new CustomEvent("click"));
    await flush();

    expect(valueCalls).toEqual(["77 New Street"]);
    expect(options(element)).toHaveLength(0);
    expect(applyCalls).toHaveLength(0);
  });

  it("disabled options cannot be chosen", async () => {
    const element = render();
    await typeInto(element, "1945 Corl");

    options(element)[1].dispatchEvent(new CustomEvent("click"));
    await flush();

    expect(buildLocationSelection).not.toHaveBeenCalled();
  });

  it("behaves as a plain text field when no existing group is selected", async () => {
    const element = render(buildData({ groupId: "" }));
    const input = await typeInto(element, "12 Main St");
    input.dispatchEvent(new CustomEvent("blur"));
    await flush();

    expect(searchGroupLocations).not.toHaveBeenCalled();
    expect(options(element)).toHaveLength(0);
    expect(valueCalls).toEqual(["12 Main St"]);
  });

  it("fails open with a note when the search errors", async () => {
    searchGroupLocations.mockRejectedValue(new Error("boom"));
    const element = render();
    await typeInto(element, "1945");
    await flush();

    expect(options(element)).toHaveLength(0);
    expect(element.shadowRoot.querySelector('[data-id="load-failed"]').textContent).toContain(
      "Couldn't load existing locations"
    );
  });

  it("fails open when the search times out", async () => {
    searchGroupLocations.mockReturnValue(new Promise(() => {}));
    const element = render();
    await typeInto(element, "1945");
    jest.advanceTimersByTime(TIMEOUT_MS);
    await flush();

    expect(element.shadowRoot.querySelector('[data-id="load-failed"]')).not.toBeNull();
    expect(options(element)).toHaveLength(0);
  });

  it("reports a missing required value", async () => {
    const element = render();
    expect(element.checkValidity()).toBe(false);
    await flush();
    expect(element.shadowRoot.querySelector('[data-id="validity"]').textContent).toContain("Complete this field.");
  });

  it("Escape closes the list", async () => {
    const element = render();
    const input = await typeInto(element, "1945 Corl");
    input.dispatchEvent(new KeyboardEvent("keydown", { key: "Escape" }));
    await flush();

    expect(options(element)).toHaveLength(0);
  });
});
