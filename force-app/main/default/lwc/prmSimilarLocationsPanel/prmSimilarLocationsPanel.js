import { api, track } from "lwc";
import tmpl from "./prmSimilarLocationsPanel.html";
import OmniscriptTextBlock from "omnistudio/omniscriptTextBlock";
import { OmniscriptBaseMixin } from "omnistudio/omniscriptBaseMixin";
import findSimilarLocations from "@salesforce/apex/PRM_LocationDuplicateMatchService.findSimilarLocations";
import viewAllLocations from "@salesforce/apex/PRM_LocationDuplicateMatchService.viewAllLocations";
import buildLocationSelection from "@salesforce/apex/PRM_LocationDuplicateMatchService.buildLocationSelection";
import {
  parseLocationPath,
  digitsOnly,
  readRowInputs,
  isExistingSelection,
  buildLocationRequest,
  selectionPatches
} from "c/prmLocationRowUtils";

/**
 * @description : Similar practice locations for one PAR address row. Checks the entered NPI and
 *                address as the specialist types, blocks Next only for a reusable Confirmed match,
 *                and hands the chosen location back to that row. Panel state stays in the component.
 *                The only data-JSON write is Use this location.
 * @usage       : LWC override of a Text Block inside PrimaryOfficeAddressBlock and AdditionalAddress.
 */

export const DEBOUNCE_MS = 400;
export const TIMEOUT_MS = 8000;
export const PAGE_SIZE = 25;

export const STATUS = {
  IDLE: "idle",
  INCOMPLETE: "incomplete",
  PO_BOX: "poBox",
  SEARCHING: "searching",
  CLEAR: "clear",
  PROBABLE: "probable",
  CONFIRMED_BLOCK: "confirmedBlock",
  CONFIRMED_ADVISORY: "confirmedAdvisory",
  ERROR: "error"
};

const BLOCKING = new Set([STATUS.SEARCHING, STATUS.CONFIRMED_BLOCK]);
const CLASSIFICATION_BADGES = {
  Confirmed: { label: "Confirmed", modifier: "confirmed" },
  Probable: { label: "Probable", modifier: "probable" },
  Other: { label: "Other", modifier: "different" }
};
const STATUS_PILL_MODIFIERS = {
  Active: "active",
  Pending: "pending",
  Denied: "terminated"
};
const MESSAGES = {
  [STATUS.INCOMPLETE]:
    "Enter the NPI, street number and street, state and ZIP to check for existing locations.",
  [STATUS.PO_BOX]: "PO Box addresses are not checked for duplicates.",
  [STATUS.SEARCHING]: "Checking for existing locations…",
  [STATUS.CONFIRMED_BLOCK]:
    "This location already exists for this NPI and group. Use the existing location or change the address.",
  [STATUS.ERROR]:
    "We couldn't check for existing locations. You can continue, but a duplicate may still be created.",
  unusable: "This location can no longer be used. The results were refreshed."
};

export { parseLocationPath };

function cleanLine(value) {
  return (value || "")
    .toUpperCase()
    .replace(/[.,'"]/g, "")
    .replace(/\s+/g, " ")
    .trim();
}

export function isPoBox(line1) {
  const cleaned = cleanLine(line1);
  return (
    cleaned.startsWith("PO BOX") ||
    cleaned.startsWith("P O BOX") ||
    cleaned.startsWith("POST OFFICE BOX") ||
    cleaned.startsWith("RR ") ||
    cleaned.startsWith("RURAL ROUTE") ||
    cleaned.startsWith("HC ")
  );
}

function hasHouse(line1) {
  return /^\s*\d/.test(line1 || "");
}

export default class PrmSimilarLocationsPanel extends OmniscriptBaseMixin(
  OmniscriptTextBlock
) {
  @track response;
  @track compareOpenIds = [];
  @track viewAll = {
    open: false,
    records: [],
    hasMore: false,
    loading: false,
    error: "",
    nextCursor: null
  };

  status;
  inlineMessage = "";
  _jsonData;
  _jsonDef;
  lastSignature;
  currentKey;
  requestSequence = 0;
  timedOutSequence = 0;
  debounceTimer;
  timeoutTimer;
  responseCache = new Map();
  bypassCache = true;

  @api
  get jsonDef() {
    return this._jsonDef;
  }
  set jsonDef(value) {
    this._jsonDef = value;
    this.evaluateRowIfChanged();
  }

  @api
  get jsonData() {
    return this._jsonData;
  }
  set jsonData(value) {
    this._jsonData = value;
    this.evaluateRowIfChanged();
  }

  render() {
    return tmpl;
  }

  connectedCallback() {
    if (super.connectedCallback) {
      super.connectedCallback();
    }
    this.bypassCache = true;
    this.evaluateRowIfChanged(true);
  }

  renderedCallback() {
    if (super.renderedCallback) {
      super.renderedCallback();
    }
    this.evaluateRowIfChanged();
  }

  disconnectedCallback() {
    if (super.disconnectedCallback) {
      super.disconnectedCallback();
    }
    clearTimeout(this.debounceTimer);
    clearTimeout(this.timeoutTimer);
  }

  @api
  checkValidity() {
    const isValid = !BLOCKING.has(this.status);
    this.inlineMessage = isValid ? "" : this.messageForStatus();
    return isValid;
  }

  get dataJson() {
    return this._jsonData || this.omniJsonData || {};
  }

  get location() {
    return parseLocationPath((this._jsonDef || this.omniJsonDef)?.JSONPath);
  }

  readInputs() {
    return readRowInputs(this.dataJson, this.location);
  }

  get rowSignature() {
    const inputs = this.readInputs();
    return [
      this.location.groupIndex,
      this.location.additionalIndex || "p",
      inputs.npi,
      cleanLine(inputs.line1),
      cleanLine(inputs.line2),
      cleanLine(inputs.city),
      cleanLine(inputs.state),
      digitsOnly(inputs.zip),
      inputs.selectedGroupId
    ].join("|");
  }

  isExistingSelection() {
    return isExistingSelection(this.dataJson, this.location);
  }

  evaluateRowIfChanged(forced = false) {
    const signature = this.rowSignature;
    if (!forced && signature === this.lastSignature) {
      return;
    }
    this.lastSignature = signature;
    this.evaluateRow();
  }

  evaluateRow() {
    if (this.isExistingSelection()) {
      this.cancelPendingSearch();
      this.clearResponse();
      this.setStatus(STATUS.IDLE);
      return;
    }
    const inputs = this.readInputs();
    if (isPoBox(inputs.line1)) {
      this.cancelPendingSearch();
      this.clearResponse();
      this.setStatus(STATUS.PO_BOX);
      return;
    }
    if (!this.inputsReady(inputs)) {
      this.cancelPendingSearch();
      this.clearResponse();
      this.setStatus(STATUS.INCOMPLETE);
      return;
    }
    const key = this.rowSignature;
    if (key !== this.currentKey && this.currentKey !== undefined) {
      this.compareOpenIds = [];
    }
    this.currentKey = key;
    if (!this.bypassCache && this.responseCache.has(key)) {
      this.applyResponse(this.responseCache.get(key));
      return;
    }
    this.bypassCache = false;
    this.scheduleSearch(key, inputs);
  }

  inputsReady(inputs) {
    return (
      inputs.npi.length === 10 &&
      hasHouse(inputs.line1) &&
      String(inputs.state).trim() &&
      digitsOnly(inputs.zip).length >= 5
    );
  }

  clearResponse() {
    if (this.response !== undefined) {
      this.response = undefined;
    }
  }

  scheduleSearch(key, inputs) {
    this.cancelPendingSearch();
    this.inlineMessage = "";
    this.setStatus(STATUS.SEARCHING);
    // eslint-disable-next-line @lwc/lwc/no-async-operation
    this.debounceTimer = setTimeout(
      () => this.runSearch(key, inputs),
      DEBOUNCE_MS
    );
  }

  cancelPendingSearch() {
    clearTimeout(this.debounceTimer);
    clearTimeout(this.timeoutTimer);
    this.requestSequence += 1;
  }

  buildRequest(inputs = this.readInputs()) {
    return {
      ...buildLocationRequest(this.dataJson, this.location, inputs),
      clientSequence: this.requestSequence
    };
  }

  async runSearch(key, inputs) {
    this.requestSequence += 1;
    const sequence = this.requestSequence;
    // eslint-disable-next-line @lwc/lwc/no-async-operation
    this.timeoutTimer = setTimeout(() => {
      if (sequence === this.requestSequence) {
        this.timedOutSequence = sequence;
        this.response = undefined;
        this.setStatus(STATUS.ERROR);
      }
    }, TIMEOUT_MS);
    let result;
    try {
      result = await findSimilarLocations({
        request: { ...this.buildRequest(inputs), clientSequence: sequence }
      });
    } catch {
      result = { status: "ERROR", clientSequence: sequence };
    }
    if (sequence !== this.requestSequence || sequence === this.timedOutSequence) {
      return;
    }
    clearTimeout(this.timeoutTimer);
    if (result?.status !== "ERROR") {
      this.responseCache.set(key, result);
    }
    this.applyResponse(result);
  }

  applyResponse(result) {
    this.response = result;
    const status = result?.status;
    if (!result || status === "ERROR") {
      this.setStatus(STATUS.ERROR);
    } else if (status === "IDLE_INCOMPLETE") {
      this.setStatus(STATUS.INCOMPLETE);
    } else if (status === "IDLE_PO_BOX") {
      this.setStatus(STATUS.PO_BOX);
    } else if (status === "CONFIRMED" && result.blocksNext) {
      this.setStatus(STATUS.CONFIRMED_BLOCK);
    } else if (status === "CONFIRMED" || status === "CONFIRMED_NOT_REUSABLE") {
      this.setStatus(STATUS.CONFIRMED_ADVISORY);
    } else if (status === "PROBABLE") {
      this.setStatus(STATUS.PROBABLE);
    } else {
      this.setStatus(STATUS.CLEAR);
    }
  }

  setStatus(status) {
    this.status = status;
    if (!BLOCKING.has(status)) {
      this.inlineMessage = "";
    }
  }

  async handleUse(event) {
    const facilityId = event.currentTarget.dataset.id;
    const candidate = this.findCandidate(facilityId);
    if (!candidate?.canUseExisting) {
      return;
    }
    let selection;
    try {
      selection = await buildLocationSelection({
        request: { ...this.buildRequest(), facilityId }
      });
    } catch {
      selection = { error: MESSAGES.unusable };
    }
    if (selection?.error || !selection?.addressRowValues) {
      this.bypassCache = true;
      this.evaluateRowIfChanged(true);
      this.inlineMessage = selection?.error || MESSAGES.unusable;
      return;
    }
    this.applySelection(selection);
    this.cancelPendingSearch();
    this.closeViewAll();
    this.clearResponse();
    this.setStatus(STATUS.IDLE);
    this.inlineMessage = "";
  }

  applySelection(selection) {
    if (typeof this.omniApplyCallResp !== "function") {
      return;
    }
    selectionPatches(this.dataJson, this.location, selection).forEach((patch) =>
      this.omniApplyCallResp(patch)
    );
  }

  findCandidate(facilityId) {
    const pools = [
      this.response?.confirmed,
      this.response?.probable,
      this.viewAll.records
    ];
    for (const pool of pools) {
      const match = (pool || []).find(
        (candidate) => candidate.facilityId === facilityId
      );
      if (match) {
        return match;
      }
    }
    return undefined;
  }

  handleRetry() {
    this.bypassCache = true;
    this.evaluateRowIfChanged(true);
  }

  handleToggleCompare(event) {
    const facilityId = event.currentTarget.dataset.id;
    this.compareOpenIds = this.compareOpenIds.includes(facilityId)
      ? this.compareOpenIds.filter((id) => id !== facilityId)
      : [...this.compareOpenIds, facilityId];
  }

  handleOpenViewAll() {
    this.viewAll = {
      open: true,
      records: [],
      hasMore: false,
      loading: false,
      error: "",
      nextCursor: null
    };
    this.loadViewAllPage();
  }

  handleLoadMore() {
    this.loadViewAllPage();
  }

  async loadViewAllPage() {
    const sequence = this.requestSequence;
    this.viewAll = { ...this.viewAll, loading: true, error: "" };
    try {
      const page = await viewAllLocations({
        request: {
          ...this.buildRequest(),
          pageSize: PAGE_SIZE,
          cursor: this.viewAll.nextCursor
        }
      });
      if (sequence !== this.requestSequence) {
        return;
      }
      if (page?.status === "ERROR") {
        this.viewAll = { ...this.viewAll, loading: false, error: MESSAGES[STATUS.ERROR] };
        return;
      }
      this.viewAll = {
        ...this.viewAll,
        loading: false,
        records: [...this.viewAll.records, ...(page.records || [])],
        hasMore: page.hasMore,
        nextCursor: page.nextCursor
      };
      this.focusModal();
    } catch {
      if (sequence === this.requestSequence) {
        this.viewAll = { ...this.viewAll, loading: false, error: MESSAGES[STATUS.ERROR] };
      }
    }
  }

  handleCloseViewAll() {
    this.closeViewAll();
    const link = this.template.querySelector('[data-id="view-all-link"]');
    if (link) {
      link.focus();
    }
  }

  closeViewAll() {
    this.viewAll = { ...this.viewAll, open: false };
  }

  focusModal() {
    Promise.resolve().then(() => {
      const heading = this.template.querySelector('[data-id="view-all-heading"]');
      if (heading) {
        heading.focus();
      }
    });
  }

  handleModalKeydown(event) {
    if (event.key === "Escape") {
      this.handleCloseViewAll();
      return;
    }
    if (event.key !== "Tab") {
      return;
    }
    const focusable = [...this.template.querySelectorAll("[data-modal-focusable]")];
    if (!focusable.length) {
      return;
    }
    const first = focusable[0];
    const last = focusable[focusable.length - 1];
    const active = this.template.activeElement;
    if (event.shiftKey && active === first) {
      event.preventDefault();
      last.focus();
    } else if (!event.shiftKey && active === last) {
      event.preventDefault();
      first.focus();
    }
  }

  messageForStatus() {
    if (this.status === STATUS.CONFIRMED_BLOCK) {
      return this.response?.message || MESSAGES[STATUS.CONFIRMED_BLOCK];
    }
    return MESSAGES[this.status] || "";
  }

  toCardView(candidate) {
    const badge =
      CLASSIFICATION_BADGES[candidate.classification] || CLASSIFICATION_BADGES.Other;
    const compareOpen = this.compareOpenIds.includes(candidate.facilityId);
    const metaItems = [
      candidate.locationNumber ? `Location ${candidate.locationNumber}` : "",
      candidate.groupName || "",
      candidate.npi ? `NPI ${candidate.npi}` : "",
      candidate.addressSummary || ""
    ]
      .filter(Boolean)
      .map((text, index) => ({ key: `meta-${index}`, text }));
    return {
      ...candidate,
      key: candidate.facilityId,
      cardClass: `c-card c-card_${badge.modifier}`,
      badgeClass: `c-badge c-badge_${badge.modifier}`,
      badgeLabel: badge.label,
      statusLabel: candidate.status || "",
      statusPillClass: `c-status-pill c-status-pill_${STATUS_PILL_MODIFIERS[candidate.status] || "inactive"}`,
      metaItems,
      reasonChips: (candidate.reasons || []).map((reason, index) => ({
        key: `${candidate.facilityId}-${index}`,
        text: reason,
        className: "c-signal c-signal_match"
      })),
      comparisonRows: (candidate.comparison || []).map((row, index) => ({
        ...row,
        key: `${candidate.facilityId}-cmp-${index}`
      })),
      hasReasons: (candidate.reasons || []).length > 0,
      similarityText:
        candidate.matchPercent != null ? `${candidate.matchPercent}% match` : "",
      useLabel: `Use this location: ${candidate.practiceName || "location"}`,
      compareLabel: `${compareOpen ? "Hide comparison" : "Compare"}: ${candidate.practiceName || "location"}`,
      compareButtonLabel: compareOpen ? "Hide comparison" : "Compare",
      compareOpen
    };
  }

  get confirmedCards() {
    return (this.response?.confirmed || []).map((candidate) => this.toCardView(candidate));
  }

  get probableCards() {
    return (this.response?.probable || []).map((candidate) => this.toCardView(candidate));
  }

  get viewAllCards() {
    return this.viewAll.records.map((candidate) => this.toCardView(candidate));
  }

  get hasConfirmed() {
    return this.confirmedCards.length > 0;
  }

  get hasProbable() {
    return this.probableCards.length > 0;
  }

  get showResults() {
    return (
      this.status === STATUS.CONFIRMED_BLOCK ||
      this.status === STATUS.CONFIRMED_ADVISORY ||
      this.status === STATUS.PROBABLE
    );
  }

  get isIdle() {
    return this.status === STATUS.IDLE || !this.status;
  }

  get isIncomplete() {
    return this.status === STATUS.INCOMPLETE;
  }

  get isPoBox() {
    return this.status === STATUS.PO_BOX;
  }

  get isSearching() {
    return this.status === STATUS.SEARCHING;
  }

  get isError() {
    return this.status === STATUS.ERROR;
  }

  get isClear() {
    return this.status === STATUS.CLEAR;
  }

  get showPanel() {
    return !this.isIdle;
  }

  get confirmedBannerText() {
    return this.response?.message || MESSAGES[STATUS.CONFIRMED_BLOCK];
  }

  get confirmedTitle() {
    return this.advisoryBanner
      ? "A matching location can't be used for this group"
      : "This location already exists";
  }

  get confirmedBannerClass() {
    return this.advisoryBanner
      ? "c-banner c-banner_warning"
      : "c-banner c-banner_error";
  }

  get showProbableBanner() {
    return this.hasProbable && !this.hasConfirmed;
  }

  get advisoryBanner() {
    return this.status === STATUS.CONFIRMED_ADVISORY;
  }

  get resultCountText() {
    if (this.hasConfirmed) {
      const count = this.confirmedCards.length;
      return `${count} confirmed location${count === 1 ? "" : "s"}`;
    }
    if (this.hasProbable) {
      const total = this.response?.probableTotalCount || this.probableCards.length;
      const shown = this.probableCards.length;
      return total > shown
        ? `Showing ${shown} of ${total} probable locations`
        : `${total} probable location${total === 1 ? "" : "s"}`;
    }
    return "";
  }

  get submissionNotice() {
    return this.response?.inSubmissionDuplicateOf
      ? `The same location is also entered in ${this.response.inSubmissionDuplicateOf}.`
      : "";
  }

  get poolTruncated() {
    return this.response?.poolTruncated === true;
  }

  get showDetails() {
    return !!(this.response?.requestFingerprint || this.response?.resultFingerprint);
  }

  get requestFingerprint() {
    return this.response?.requestFingerprint || "";
  }

  get resultFingerprint() {
    return this.response?.resultFingerprint || "";
  }

  get showViewAllLink() {
    return this.response?.hasViewAll === true && this.status !== STATUS.IDLE;
  }

  get viewAllLabel() {
    if (this.response?.otherCountCapped) {
      return "View all 2,000+ locations with this NPI";
    }
    const count = this.response?.otherCount || 0;
    return count > 0
      ? `View all ${count} locations with this NPI`
      : "View all locations with this NPI";
  }

  get noViewAllRecords() {
    return !this.viewAll.loading && !this.viewAll.error && this.viewAll.records.length === 0;
  }
}
