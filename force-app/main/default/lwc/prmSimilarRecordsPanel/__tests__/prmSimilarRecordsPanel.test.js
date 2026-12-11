/**
 * @description Jest tests for prmSimilarRecordsPanel: required inputs, debounce, cache, timeout,
 *              stale responses, Confirmed/Probable blocking, review, hand-off, View all, resume.
 */
import { createElement } from "lwc";
import PrmSimilarRecordsPanel, {
  normalizeName,
  parseRowNumber,
  formatDate,
  DEBOUNCE_MS,
  TIMEOUT_MS
} from "c/prmSimilarRecordsPanel";
import findSimilar from "@salesforce/apex/PRM_DuplicateMatchService.findSimilar";
import viewDifferentAccounts from "@salesforce/apex/PRM_DuplicateMatchService.viewDifferentAccounts";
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
  "@salesforce/apex/PRM_DuplicateMatchService.findSimilar",
  () => ({ default: jest.fn() }),
  { virtual: true }
);
jest.mock(
  "@salesforce/apex/PRM_DuplicateMatchService.viewDifferentAccounts",
  () => ({ default: jest.fn() }),
  { virtual: true }
);

const TAX_ID = "111111111";
const NPI = "2222222222";

function buildData({
  taxId = TAX_ID,
  npi = NPI,
  name = "ABC Health LLC",
  existingGroupId,
  similarGroups
} = {}) {
  const row = {
    GroupTaxId: taxId,
    GroupNPI: npi,
    "GroupTypeAhead-Block": { GroupTypeAhead: name }
  };
  if (existingGroupId) {
    row["GroupTypeAhead-Block"].ExistingGroupId = existingGroupId;
  }
  if (similarGroups) {
    row.SimilarGroups = similarGroups;
  }
  return { PractionerGroup: { GroupInformation: [row] } };
}

function buildCandidate(overrides = {}) {
  return {
    recordId: "001000000000001AAA",
    name: "ABC Health LLC",
    classification: "Confirmed",
    similarityPercent: 100,
    sameNpi: true,
    reasons: ["Same Tax ID"],
    display: { vendorNumber: "V-1", taxId: TAX_ID, status: "Active" },
    canUseExisting: true,
    reuseType: "Standard",
    isTerminated: false,
    selectionPayload: {
      GroupTypeAhead: "ABC Health LLC",
      ExistingGroupId: "001000000000001AAA",
      TINID: "0ID000000000001"
    },
    ...overrides
  };
}

const CLEAR_RESPONSE = {
  status: "clear",
  confirmed: [],
  probable: [],
  probableTotalCount: 0,
  differentCount: 0,
  requestFingerprint: "rf",
  probableFingerprint: ""
};
const CONFIRMED_RESPONSE = {
  ...CLEAR_RESPONSE,
  status: "confirmed",
  confirmed: [buildCandidate()]
};
const PROBABLE_RESPONSE = {
  ...CLEAR_RESPONSE,
  status: "probable",
  probable: [
    buildCandidate({
      classification: "Probable",
      similarityPercent: 92,
      name: "ABC Health Inc",
      recordId: "001000000000002AAA"
    })
  ],
  probableTotalCount: 1,
  probableFingerprint: "pf"
};

function flushPromises() {
  return Promise.resolve().then(() => Promise.resolve());
}

async function createPanel(data, props = {}) {
  const element = createElement("c-prm-similar-records-panel", {
    is: PrmSimilarRecordsPanel
  });
  Object.assign(element, { ispnc: "false", ...props });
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

function lastStatus() {
  for (let i = applyCalls.length - 1; i >= 0; i--) {
    const rows = applyCalls[i].PractionerGroup.GroupInformation;
    const row = Array.isArray(rows) ? rows[0] : rows;
    if (row?.SimilarGroups) {
      return row.SimilarGroups;
    }
  }
  return undefined;
}

function findButton(element, label) {
  return (
    [...element.shadowRoot.querySelectorAll("lightning-button")].find(
      (button) => button.label === label
    ) || null
  );
}

function query(element, dataId) {
  return element.shadowRoot.querySelector(`[data-id="${dataId}"]`);
}

describe("c-prm-similar-records-panel", () => {
  beforeEach(() => {
    jest.useFakeTimers();
    applyCalls.length = 0;
    findSimilar.mockReset();
    viewDifferentAccounts.mockReset();
  });

  afterEach(() => {
    while (document.body.firstChild) {
      document.body.removeChild(document.body.firstChild);
    }
    jest.useRealTimers();
  });

  it("treats a selected existing group as usedExisting without calling Apex, even with a blank NPI", async () => {
    const element = await createPanel(
      buildData({ npi: "", existingGroupId: "001000000000001AAA" })
    );
    jest.advanceTimersByTime(DEBOUNCE_MS);

    expect(findSimilar).not.toHaveBeenCalled();
    expect(element.checkValidity()).toBe(true);
    expect(lastStatus().status).toBe("usedExisting");
  });

  it("blocks with an incomplete Tax ID and does not search", async () => {
    const element = await createPanel(buildData({ taxId: "1234" }));
    jest.advanceTimersByTime(DEBOUNCE_MS);

    expect(findSimilar).not.toHaveBeenCalled();
    expect(element.checkValidity()).toBe(false);
    await flushPromises();
    expect(query(element, "inline-message").textContent).toContain("Tax ID");
  });

  it("blocks with an incomplete NPI and does not search", async () => {
    const element = await createPanel(buildData({ npi: "12345" }));
    jest.advanceTimersByTime(DEBOUNCE_MS);

    expect(findSimilar).not.toHaveBeenCalled();
    expect(element.checkValidity()).toBe(false);
  });

  it("debounces the search by 400 ms", async () => {
    findSimilar.mockResolvedValue(CLEAR_RESPONSE);
    await createPanel(buildData());

    jest.advanceTimersByTime(DEBOUNCE_MS - 1);
    expect(findSimilar).not.toHaveBeenCalled();
    jest.advanceTimersByTime(1);
    expect(findSimilar).toHaveBeenCalledTimes(1);
    expect(findSimilar.mock.calls[0][0].request).toMatchObject({
      taxId: TAX_ID,
      npi: NPI,
      name: "ABC Health LLC",
      isPnc: false,
      rowNumber: 1
    });
  });

  it("keeps the row values when it writes its state to the data JSON", async () => {
    findSimilar.mockResolvedValue(CLEAR_RESPONSE);
    await createPanel(buildData());
    await settleSearch();

    const row =
      applyCalls[applyCalls.length - 1].PractionerGroup.GroupInformation[0];
    expect(row).toMatchObject({
      GroupTaxId: TAX_ID,
      GroupNPI: NPI,
      "GroupTypeAhead-Block": { GroupTypeAhead: "ABC Health LLC" }
    });
    expect(row.SimilarGroups.status).toBe("clear");
  });

  it("reads PNC from the step when no ispnc attribute is set", async () => {
    findSimilar.mockResolvedValue(CLEAR_RESPONSE);
    const data = buildData();
    data.PractionerGroup.IsPNCGroup = true;
    await createPanel(data, { ispnc: undefined });
    await settleSearch();

    expect(findSimilar.mock.calls[0][0].request.isPnc).toBe(true);
  });

  it("reuses a cached response for a key already answered", async () => {
    findSimilar.mockResolvedValue(CLEAR_RESPONSE);
    const element = await createPanel(buildData());
    await settleSearch();

    element.jsonData = buildData({ name: "Another Group" });
    await settleSearch();
    element.jsonData = buildData();
    await settleSearch();

    expect(findSimilar).toHaveBeenCalledTimes(2);
    expect(element.checkValidity()).toBe(true);
  });

  it("fails open to error after 8 seconds and ignores the late response", async () => {
    let resolveLate;
    findSimilar.mockReturnValue(
      new Promise((resolve) => {
        resolveLate = resolve;
      })
    );
    const element = await createPanel(buildData());

    jest.advanceTimersByTime(DEBOUNCE_MS + TIMEOUT_MS);
    await flushPromises();
    expect(lastStatus().status).toBe("error");
    expect(element.checkValidity()).toBe(true);

    resolveLate(CONFIRMED_RESPONSE);
    await flushPromises();
    expect(lastStatus().status).toBe("error");
  });

  it("ignores a stale response that arrives after a newer request", async () => {
    let resolveFirst;
    findSimilar
      .mockReturnValueOnce(
        new Promise((resolve) => {
          resolveFirst = resolve;
        })
      )
      .mockResolvedValueOnce(CLEAR_RESPONSE);
    const element = await createPanel(buildData());
    jest.advanceTimersByTime(DEBOUNCE_MS);

    element.jsonData = buildData({ name: "Another Group" });
    await settleSearch();
    resolveFirst(CONFIRMED_RESPONSE);
    await flushPromises();

    expect(lastStatus().status).toBe("clear");
    expect(element.checkValidity()).toBe(true);
  });

  it("blocks on a Confirmed match and offers Use this group", async () => {
    findSimilar.mockResolvedValue(CONFIRMED_RESPONSE);
    const element = await createPanel(buildData());
    await settleSearch();

    expect(element.checkValidity()).toBe(false);
    expect(query(element, "confirmed-banner")).not.toBeNull();
    const useButton = findButton(element, "Use this group");
    expect(useButton.dataset.id).toBe("001000000000001AAA");
    expect(useButton.title).toBe("Use this group: ABC Health LLC");
  });

  it("styles a Confirmed card with its badge, status and only the details that have values", async () => {
    const candidate = buildCandidate({
      reasons: ["Same Tax ID", "Same NPI"],
      display: {
        vendorNumber: "V-1",
        taxId: TAX_ID,
        status: "Active",
        effectiveFrom: "2020-01-05",
        sourceSystemId: "ABC Health LLC|111111111"
      }
    });
    findSimilar.mockResolvedValue({
      ...CONFIRMED_RESPONSE,
      confirmed: [candidate]
    });
    const element = await createPanel(buildData());
    await settleSearch();

    const card = query(element, "confirmed-card");
    expect(card.className).toBe("c-card c-card_confirmed");
    expect(card.querySelector(".c-badge_confirmed").textContent).toBe(
      "Confirmed"
    );
    expect(card.querySelector(".c-status-pill_active").textContent).toBe(
      "Active"
    );
    expect(
      [...card.querySelectorAll(".c-meta-item")].map((item) => item.textContent)
    ).toEqual([
      "Vendor # V-1",
      `Tax ID ${TAX_ID}`,
      `NPI ${NPI}`,
      "Since Jan 5, 2020"
    ]);
    expect(card.querySelector(".c-code").textContent).toBe(
      "ABC Health LLC|111111111"
    );
    expect(
      [...card.querySelectorAll(".c-signal_match")].map(
        (chip) => chip.textContent
      )
    ).toEqual(["Same Tax ID", "Same NPI"]);
    expect(query(element, "result-count").textContent).toBe(
      "1 existing group with this Tax ID and name"
    );
    expect(query(element, "confirmed-banner").textContent).toBe(
      "This group already existsUse the existing group below instead of creating a new one."
    );
  });

  it("shows a Probable card with the warning banner, similarity and a neutral NPI chip", async () => {
    const candidate = {
      ...PROBABLE_RESPONSE.probable[0],
      sameNpi: false,
      reasons: ["Same Tax ID", "Name is 92% similar", "NPI differs"]
    };
    findSimilar.mockResolvedValue({
      ...PROBABLE_RESPONSE,
      probable: [candidate]
    });
    const element = await createPanel(buildData());
    await settleSearch();

    const card = query(element, "probable-card");
    expect(query(element, "probable-banner")).not.toBeNull();
    expect(card.className).toBe("c-card c-card_probable");
    expect(card.querySelector(".c-card-score").textContent).toBe("92% similar");
    expect(card.querySelector(".c-signal_neutral").textContent).toBe(
      "NPI differs"
    );
    expect(
      [...card.querySelectorAll(".c-meta-item")].map((item) => item.textContent)
    ).toContain("NPI differs");
    expect(query(element, "result-count").textContent).toBe(
      "1 similar group found"
    );
  });

  it("marks a terminated candidate with a terminated status pill", async () => {
    const terminated = buildCandidate({
      canUseExisting: false,
      isTerminated: true,
      notReusableReason: "Terminated – not available for new requests",
      selectionPayload: null
    });
    findSimilar.mockResolvedValue({
      ...CONFIRMED_RESPONSE,
      confirmed: [terminated]
    });
    const element = await createPanel(buildData());
    await settleSearch();

    expect(
      query(element, "confirmed-card").querySelector(
        ".c-status-pill_terminated"
      ).textContent
    ).toBe("Terminated");
  });

  it("shows the incomplete hint before the row has a Tax ID, NPI and name", async () => {
    const element = await createPanel(buildData({ npi: "" }));

    expect(query(element, "incomplete-state")).not.toBeNull();
    expect(query(element, "result-count")).toBeNull();
  });

  it("shows the selected group name once an existing group is used", async () => {
    const element = await createPanel(
      buildData({ existingGroupId: "001000000000001AAA" })
    );

    expect(query(element, "used-existing-state").textContent).toContain(
      "Using existing group ABC Health LLC"
    );
  });

  it("shows the reason and no Use button for an unreusable candidate", async () => {
    const terminated = buildCandidate({
      canUseExisting: false,
      isTerminated: true,
      notReusableReason: "Terminated – not available for new requests",
      selectionPayload: null
    });
    findSimilar.mockResolvedValue({
      ...CONFIRMED_RESPONSE,
      confirmed: [terminated]
    });
    const element = await createPanel(buildData());
    await settleSearch();

    expect(query(element, "not-reusable").textContent).toContain("Terminated");
    expect(findButton(element, "Use this group")).toBeNull();
    expect(element.checkValidity()).toBe(false);
    await flushPromises();
    expect(query(element, "inline-message").textContent).toContain(
      "terminated"
    );
  });

  it("hands an existing group back to the type-ahead block", async () => {
    findSimilar.mockResolvedValue(CONFIRMED_RESPONSE);
    const element = await createPanel(buildData());
    await settleSearch();

    findButton(element, "Use this group").click();
    const lastWrite =
      applyCalls[applyCalls.length - 1].PractionerGroup.GroupInformation[0];

    expect(lastWrite["GroupTypeAhead-Block"]).toEqual(
      CONFIRMED_RESPONSE.confirmed[0].selectionPayload
    );
    expect(lastWrite.SimilarGroups.status).toBe("usedExisting");
    expect(element.checkValidity()).toBe(true);
  });

  it("blocks a Probable match until reviewed as not a duplicate", async () => {
    findSimilar.mockResolvedValue(PROBABLE_RESPONSE);
    const element = await createPanel(buildData());
    await settleSearch();
    expect(element.checkValidity()).toBe(false);

    query(element, "open-review").click();
    await flushPromises();
    element.shadowRoot.querySelector("lightning-combobox").dispatchEvent(
      new CustomEvent("change", {
        detail: { value: "Different legal entity under the same Tax ID" }
      })
    );
    query(element, "confirm-review").click();
    await flushPromises();

    expect(element.checkValidity()).toBe(true);
    const state = lastStatus();
    expect(state.status).toBe("probableReviewed");
    expect(state.review).toMatchObject({
      decision: "Not a Duplicate",
      reason: "Different legal entity under the same Tax ID",
      reviewedCandidateIds: ["001000000000002AAA"]
    });
    expect(state.probableFingerprint).toBe("pf");
  });

  it("requires a comment when the reason is Other", async () => {
    findSimilar.mockResolvedValue(PROBABLE_RESPONSE);
    const element = await createPanel(buildData());
    await settleSearch();

    query(element, "open-review").click();
    await flushPromises();
    element.shadowRoot
      .querySelector("lightning-combobox")
      .dispatchEvent(new CustomEvent("change", { detail: { value: "Other" } }));
    query(element, "confirm-review").click();
    await flushPromises();

    expect(element.checkValidity()).toBe(false);
    expect(query(element, "inline-message").textContent).toContain("comment");
  });

  it("restores a stored review on resume when fingerprints still match", async () => {
    findSimilar.mockResolvedValue(PROBABLE_RESPONSE);
    const stored = {
      status: "probableReviewed",
      requestFingerprint: "rf",
      probableFingerprint: "pf",
      review: {
        decision: "Not a Duplicate",
        reason: "Other",
        comment: "Separate clinic"
      }
    };
    const element = await createPanel(buildData({ similarGroups: stored }));
    await settleSearch();

    expect(findSimilar).toHaveBeenCalledTimes(1);
    expect(element.checkValidity()).toBe(true);
  });

  it("requires a new review on resume when fingerprints changed", async () => {
    findSimilar.mockResolvedValue({
      ...PROBABLE_RESPONSE,
      probableFingerprint: "changed"
    });
    const stored = {
      status: "probableReviewed",
      requestFingerprint: "rf",
      probableFingerprint: "pf",
      review: { decision: "Not a Duplicate", reason: "Other", comment: "x" }
    };
    const element = await createPanel(buildData({ similarGroups: stored }));
    await settleSearch();

    expect(element.checkValidity()).toBe(false);
  });

  it("opens View all, loads the first page and closes on Escape", async () => {
    findSimilar.mockResolvedValue({ ...CLEAR_RESPONSE, differentCount: 2 });
    viewDifferentAccounts
      .mockResolvedValueOnce({
        status: "clear",
        records: [
          buildCandidate({
            classification: "Different",
            name: "Zeta Orthopedics",
            recordId: "001000000000003AAA",
            similarityPercent: 17
          })
        ],
        hasMore: true,
        nextAfterName: "Zeta Orthopedics",
        nextAfterId: "001000000000003AAA",
        nextAfterSimilarity: 17
      })
      .mockResolvedValueOnce({
        status: "clear",
        records: [
          buildCandidate({
            classification: "Different",
            name: "Zulu Care",
            recordId: "001000000000004AAA"
          })
        ],
        hasMore: false
      });
    const element = await createPanel(buildData());
    await settleSearch();

    const link = query(element, "view-all-link");
    expect(link.textContent).toBe("View all 2 groups with this Tax ID and NPI");
    expect(viewDifferentAccounts).not.toHaveBeenCalled();
    link.click();
    await flushPromises();
    await flushPromises();

    expect(viewDifferentAccounts).toHaveBeenCalledTimes(1);
    expect(viewDifferentAccounts.mock.calls[0][0].request).toMatchObject({
      pageSize: 25,
      afterName: null,
      afterId: null,
      afterSimilarity: null
    });
    expect(
      element.shadowRoot.querySelectorAll('[data-id="view-all-card"]').length
    ).toBe(1);
    expect(
      element.shadowRoot.querySelector('[data-id="view-all-card"] .c-card-score')
        .textContent
    ).toBe("17% similar");
    expect(query(element, "load-more")).not.toBeNull();

    query(element, "load-more").click();
    await flushPromises();
    expect(viewDifferentAccounts.mock.calls[1][0].request).toMatchObject({
      afterName: "Zeta Orthopedics",
      afterId: "001000000000003AAA",
      afterSimilarity: 17
    });
    expect(
      element.shadowRoot.querySelectorAll('[data-id="view-all-card"]').length
    ).toBe(2);

    element.shadowRoot
      .querySelector('section[role="dialog"]')
      .dispatchEvent(new KeyboardEvent("keydown", { key: "Escape" }));
    await flushPromises();
    expect(
      element.shadowRoot.querySelector('section[role="dialog"]')
    ).toBeNull();
  });

  it("shows a retry option when the server check fails", async () => {
    findSimilar
      .mockResolvedValueOnce({ status: "error" })
      .mockResolvedValueOnce(CLEAR_RESPONSE);
    const element = await createPanel(buildData());
    await settleSearch();

    expect(query(element, "error-state")).not.toBeNull();
    expect(element.checkValidity()).toBe(true);
    element.shadowRoot
      .querySelector('[data-id="error-state"] lightning-button')
      .click();
    await settleSearch();

    expect(findSimilar).toHaveBeenCalledTimes(2);
    expect(lastStatus().status).toBe("clear");
  });

  it("marks the results region polite for screen readers", async () => {
    findSimilar.mockResolvedValue(CLEAR_RESPONSE);
    const element = await createPanel(buildData());
    await settleSearch();

    expect(query(element, "results").getAttribute("aria-live")).toBe("polite");
  });
});

describe("helpers", () => {
  it("parses multi-digit repeat-row numbers from the JSON path", () => {
    expect(
      parseRowNumber("PractionerGroup:GroupInformation|12:SimilarGroups")
    ).toBe(12);
    expect(parseRowNumber("PractionerGroup:GroupInformation|3")).toBe(3);
    expect(
      parseRowNumber("PractionerGroup:GroupInformation:SimilarGroups")
    ).toBe(1);
    expect(parseRowNumber(undefined)).toBe(1);
  });

  it("formats Apex dates and datetimes without a time-zone shift", () => {
    expect(formatDate("2020-01-05")).toBe("Jan 5, 2020");
    expect(formatDate("2024-05-01T03:00:00.000Z")).toBe("May 1, 2024");
    expect(formatDate("")).toBe("");
    expect(formatDate(undefined)).toBe("");
  });

  it("normalizes names for the cache key", () => {
    expect(normalizeName("  A&B  Health, L.L.C. ")).toBe("a and b health llc");
    expect(normalizeName("North-East/Care")).toBe("north east care");
    expect(normalizeName(null)).toBe("");
  });
});
