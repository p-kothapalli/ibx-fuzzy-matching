/**
 * @description Jest tests for prmSimilarLocationsPanel: path parsing, per-row Next block,
 *              existing-location idle state, and Use this location writing only the target row.
 */
import { createElement } from "lwc";
import PrmSimilarLocationsPanel, {
  parseLocationPath,
  isPoBox,
  DEBOUNCE_MS,
  TIMEOUT_MS
} from "c/prmSimilarLocationsPanel";
import findSimilarLocations from "@salesforce/apex/PRM_LocationDuplicateMatchService.findSimilarLocations";
import viewAllLocations from "@salesforce/apex/PRM_LocationDuplicateMatchService.viewAllLocations";
import buildLocationSelection from "@salesforce/apex/PRM_LocationDuplicateMatchService.buildLocationSelection";
import { applyCalls } from "omnistudio/omniscriptBaseMixin";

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
  "omnistudio/omniscriptTextBlock",
  () => {
    const { LightningElement } = require("lwc");
    return { __esModule: true, default: class extends LightningElement {} };
  },
  { virtual: true }
);
jest.mock(
  "@salesforce/apex/PRM_LocationDuplicateMatchService.findSimilarLocations",
  () => ({ default: jest.fn() }),
  { virtual: true }
);
jest.mock(
  "@salesforce/apex/PRM_LocationDuplicateMatchService.viewAllLocations",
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
const FACILITY_ID = "0kl000000000001AAA";

function addressRow(overrides = {}) {
  return {
    AdditionalAddressNPI: NPI,
    AdditionalAddressLine1: "1945 Corlies Avenue",
    AdditionalAddressCity: "Neptune",
    AdditionalAddressState: "New Jersey",
    AdditionalAddressZip: "07753",
    IsAdditionalAddressSelected: false,
    ...overrides
  };
}

function buildData({ existing = false, secondGroup = true } = {}) {
  return {
    locationsToUpsert: [{ keep: true }],
    PractionerGroup: {
      GroupInformation: [
        { GroupNPI: NPI, "GroupTypeAhead-Block": { ExistingGroupId: GROUP_ID } },
        { GroupNPI: "1111111113", "GroupTypeAhead-Block": { ExistingGroupId: "001000000000002AAA" } }
      ]
    },
    PractitionerAddress: {
      GroupAddressBlock: [
        {
          ExistingGroupSelected: false,
          PrimaryOfficeAddressBlock: { PrimaryOfficeAddressLine1: "keep primary" }
        },
        {
          ExistingGroupSelected: existing,
          AdditionalAddressesBlock: {
            AdditionalAddress: [
              addressRow({ AdditionalAddressLine1: "sibling row" }),
              addressRow()
            ]
          }
        }
      ].slice(0, secondGroup ? 2 : 1)
    }
  };
}

function confirmedResponse(overrides = {}) {
  return {
    status: "CONFIRMED",
    blocksNext: true,
    message: "This location already exists for this NPI and group. Use the existing location or change the address.",
    confirmed: [
      {
        facilityId: FACILITY_ID,
        practiceName: "Meridian Surgical",
        classification: "Confirmed",
        matchPercent: 100,
        status: "Active",
        reasons: ["Same NPI, street number, street, city, state and ZIP"],
        canUseExisting: true,
        comparison: [{ field: "Street", entered: "1945 Corlies Avenue", existing: "1945 Corlies Ave", same: false }]
      }
    ],
    probable: [],
    requestFingerprint: "request-fp",
    resultFingerprint: "result-fp",
    clientSequence: 1,
    ...overrides
  };
}

function flushPromises() {
  return Promise.resolve().then(() => Promise.resolve());
}

async function createPanel(data, jsonPath) {
  const element = createElement("c-prm-similar-locations-panel", {
    is: PrmSimilarLocationsPanel
  });
  element.jsonDef = { JSONPath: jsonPath };
  element.jsonData = data;
  document.body.appendChild(element);
  await flushPromises();
  return element;
}

async function settleSearch() {
  jest.advanceTimersByTime(DEBOUNCE_MS);
  await flushPromises();
  await flushPromises();
}

function query(element, dataId) {
  return element.shadowRoot.querySelector(`[data-id="${dataId}"]`);
}

function findButton(element, label) {
  return (
    [...element.shadowRoot.querySelectorAll("lightning-button")].find(
      (button) => button.label === label
    ) || null
  );
}

const ADDITIONAL_PATH =
  "PractitionerAddress:GroupAddressBlock|2:AdditionalAddressesBlock:AdditionalAddress|2:SimilarAdditionalLocations";

describe("c-prm-similar-locations-panel", () => {
  beforeEach(() => {
    jest.useFakeTimers();
    applyCalls.length = 0;
    findSimilarLocations.mockReset();
    viewAllLocations.mockReset();
    buildLocationSelection.mockReset();
  });

  afterEach(() => {
    while (document.body.firstChild) {
      document.body.removeChild(document.body.firstChild);
    }
    jest.useRealTimers();
  });

  it("parses multi-digit group and additional indexes", () => {
    expect(parseLocationPath("GroupAddressBlock|1:PrimaryOfficeAddressBlock:SimilarPrimaryLocations")).toEqual({
      groupIndex: 1,
      additionalIndex: null,
      isPrimary: true
    });
    expect(parseLocationPath("GroupAddressBlock|9:AdditionalAddress|12:SimilarAdditionalLocations")).toEqual({
      groupIndex: 9,
      additionalIndex: 12,
      isPrimary: false
    });
    expect(isPoBox("P.O. Box 10")).toBe(true);
  });

  it("does not block or search while the address is incomplete", async () => {
    const data = buildData();
    data.PractitionerAddress.GroupAddressBlock[1].AdditionalAddressesBlock.AdditionalAddress[1].AdditionalAddressLine1 =
      "";
    const element = await createPanel(data, ADDITIONAL_PATH);
    jest.advanceTimersByTime(DEBOUNCE_MS);

    expect(findSimilarLocations).not.toHaveBeenCalled();
    expect(element.checkValidity()).toBe(true);
    expect(query(element, "incomplete-state")).not.toBeNull();
  });

  it("stays idle when the row is already an existing location", async () => {
    const data = buildData();
    data.PractitionerAddress.GroupAddressBlock[1].AdditionalAddressesBlock.AdditionalAddress[1].IsAdditionalAddressSelected = true;
    data.PractitionerAddress.GroupAddressBlock[1].AdditionalAddressesBlock.AdditionalAddress[1].FacilityId = FACILITY_ID;
    const element = await createPanel(data, ADDITIONAL_PATH);
    jest.advanceTimersByTime(DEBOUNCE_MS);

    expect(findSimilarLocations).not.toHaveBeenCalled();
    expect(element.checkValidity()).toBe(true);
    expect(query(element, "results")).toBeNull();
  });

  it("blocks Next for a reusable Confirmed match and not for Probable", async () => {
    findSimilarLocations.mockResolvedValue(confirmedResponse());
    const element = await createPanel(buildData(), ADDITIONAL_PATH);
    await settleSearch();

    expect(query(element, "confirmed-banner")).not.toBeNull();
    expect(findButton(element, "Use this location")).not.toBeNull();
    expect(element.checkValidity()).toBe(false);
    await flushPromises();
    expect(query(element, "inline-message").textContent).toContain("already exists");

    findSimilarLocations.mockResolvedValue(
      confirmedResponse({
        status: "PROBABLE",
        blocksNext: false,
        confirmed: [],
        probable: [
          {
            facilityId: "0kl000000000002AAA",
            practiceName: "Suite 453",
            classification: "Probable",
            matchPercent: 99,
            status: "Active",
            reasons: ["Suite missing on the entered address"],
            canUseExisting: false
          }
        ]
      })
    );
    const next = buildData();
    next.PractitionerAddress.GroupAddressBlock[1].AdditionalAddressesBlock.AdditionalAddress[1].AdditionalAddressLine2 =
      "Ste 1";
    element.jsonData = next;
    await settleSearch();

    expect(query(element, "probable-banner")).not.toBeNull();
    expect(findButton(element, "Use this location")).toBeNull();
    expect(element.checkValidity()).toBe(true);
  });

  it("writes only the chosen additional row", async () => {
    findSimilarLocations.mockResolvedValue(confirmedResponse());
    buildLocationSelection.mockResolvedValue({
      addressRowValues: {
        FacilityId: FACILITY_ID,
        IsAdditionalAddressSelected: true,
        AdditionalAddressLine1: "1945 Corlies Ave"
      },
      groupBlockValues: { ExistingGroupSelected: true },
      groupInformationValues: { ExistingGroupSelected: true, newPracLoc: false }
    });
    const element = await createPanel(buildData(), ADDITIONAL_PATH);
    await settleSearch();
    findButton(element, "Use this location").click();
    await flushPromises();

    const addressCall = applyCalls.find((call) => call.PractitionerAddress);
    const groups = addressCall.PractitionerAddress.GroupAddressBlock;
    expect(groups[0].PrimaryOfficeAddressBlock.PrimaryOfficeAddressLine1).toBe("keep primary");
    expect(groups[1].AdditionalAddressesBlock.AdditionalAddress[0].AdditionalAddressLine1).toBe("sibling row");
    expect(groups[1].AdditionalAddressesBlock.AdditionalAddress[1].FacilityId).toBe(FACILITY_ID);
    expect(groups[1].ExistingGroupSelected).toBe(false);
    expect(applyCalls.some((call) => call.locationsToUpsert)).toBe(false);
    expect(applyCalls.some((call) => call.PractionerGroup)).toBe(false);
  });

  it("releases Next when the check times out", async () => {
    findSimilarLocations.mockReturnValue(new Promise(() => {}));
    const element = await createPanel(buildData(), ADDITIONAL_PATH);
    jest.advanceTimersByTime(DEBOUNCE_MS);
    await flushPromises();
    expect(element.checkValidity()).toBe(false);

    jest.advanceTimersByTime(TIMEOUT_MS);
    await flushPromises();

    expect(element.checkValidity()).toBe(true);
    expect(query(element, "error-state")).not.toBeNull();
  });

  it("does not search a PO Box", async () => {
    const data = buildData();
    data.PractitionerAddress.GroupAddressBlock[1].AdditionalAddressesBlock.AdditionalAddress[1].AdditionalAddressLine1 =
      "P.O. Box 10";
    const element = await createPanel(data, ADDITIONAL_PATH);
    jest.advanceTimersByTime(DEBOUNCE_MS);

    expect(findSimilarLocations).not.toHaveBeenCalled();
    expect(query(element, "po-box-state")).not.toBeNull();
    expect(element.checkValidity()).toBe(true);
  });
});
