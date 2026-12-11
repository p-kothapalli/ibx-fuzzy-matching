import { api, track } from "lwc";
import tmpl from "./prmSimilarRecordsPanel.html";
import OmniscriptTextBlock from "omnistudio/omniscriptTextBlock";
import { OmniscriptBaseMixin } from "omnistudio/omniscriptBaseMixin";
import findSimilar from "@salesforce/apex/PRM_DuplicateMatchService.findSimilar";
import viewDifferentAccounts from "@salesforce/apex/PRM_DuplicateMatchService.viewDifferentAccounts";

/**
 * @description : Similar groups panel for one PAR Group row. Checks the entered Tax ID, NPI and
 *                group name against existing groups, blocks Next on a Confirmed or unreviewed
 *                Probable match, and hands an existing group back to the row's type-ahead block.
 *                The submit-time guard (PRM_DuplicateSubmitGuard) remains authoritative.
 * @usage       : LWC override of a Text Block placed after GroupTypeAhead in each GroupInformation row.
 *                An override receives live jsonData and its row JSONPath; a Custom LWC element does not.
 */

export const DEBOUNCE_MS = 400;
export const TIMEOUT_MS = 8000;
export const PAGE_SIZE = 25;

export const STATUS = {
  USED_EXISTING: "usedExisting",
  INCOMPLETE: "incomplete",
  SEARCHING: "searching",
  CLEAR: "clear",
  CONFIRMED_OPEN: "confirmedOpen",
  PROBABLE_OPEN: "probableOpen",
  PROBABLE_REVIEWED: "probableReviewed",
  ERROR: "error"
};

const VALID_STATUSES = new Set([
  STATUS.USED_EXISTING,
  STATUS.CLEAR,
  STATUS.PROBABLE_REVIEWED,
  STATUS.ERROR
]);
const CLASSIFICATION_BADGES = {
  Confirmed: { label: "Confirmed", modifier: "confirmed" },
  Probable: { label: "Probable", modifier: "probable" },
  Different: { label: "Different name", modifier: "different" }
};
const STATUS_PILL_MODIFIERS = {
  Active: "active",
  Pending: "pending",
  Inactive: "inactive",
  Terminated: "terminated"
};
const NPI_DIFFERS_REASON = "NPI differs";
const DECISION_NOT_DUPLICATE = "Not a Duplicate";
const REASON_OTHER = "Other";
const REVIEW_REASONS = [
  "Different legal entity under the same Tax ID",
  "Name is similar but represents a different organization",
  REASON_OTHER
];
const TERMINATED_MESSAGE =
  "The following group(s) or practice location(s) have been terminated and are no longer available for new requests. Please select an active one to continue.";
const MESSAGES = {
  [STATUS.INCOMPLETE]:
    "Enter the group Tax ID (9 digits), NPI (10 digits) and name to check for existing groups.",
  [STATUS.SEARCHING]:
    "Checking for existing groups. Wait for the check to finish.",
  confirmedReusable:
    'This group already exists. Select "Use this group" to continue with the existing group.',
  confirmedUnavailable:
    "This group already exists and can't be used for a new request.",
  [STATUS.PROBABLE_OPEN]:
    "Similar groups were found. Use an existing group, or mark this group as not a duplicate.",
  [STATUS.ERROR]:
    "We couldn't check for similar groups. You can continue; the group will be checked again at submit.",
  reviewIncomplete:
    "Select a reason. A comment is required when the reason is Other."
};

export function normalizeName(value) {
  return (value || "")
    .toLowerCase()
    .replace(/&/g, " and ")
    .replace(/[.,'\u2018\u2019]/g, "")
    .replace(/[^\p{L}\p{N}]+/gu, " ")
    .trim();
}

export function parseRowNumber(jsonPath) {
  if (!jsonPath || jsonPath.lastIndexOf("|") < 0) {
    return 1;
  }
  const afterPipe = jsonPath.substring(jsonPath.lastIndexOf("|") + 1);
  const colon = afterPipe.indexOf(":");
  const parsed = parseInt(
    colon < 0 ? afterPipe : afterPipe.substring(0, colon),
    10
  );
  return Number.isNaN(parsed) || parsed < 1 ? 1 : parsed;
}

function digitsOnly(value) {
  return (value === undefined || value === null ? "" : String(value)).replace(
    /\D/g,
    ""
  );
}

function readPath(source, path) {
  return (path || "").split(":").reduce((node, key) => {
    return node === undefined || node === null ? undefined : node[key];
  }, source);
}

export function formatDate(value) {
  const parts = /^(\d{4})-(\d{2})-(\d{2})/.exec(value ? String(value) : "");
  if (!parts) {
    return value ? String(value) : "";
  }
  const date = new Date(
    Date.UTC(Number(parts[1]), Number(parts[2]) - 1, Number(parts[3]))
  );
  return date.toLocaleDateString("en-US", {
    month: "short",
    day: "numeric",
    year: "numeric",
    timeZone: "UTC"
  });
}

export default class PrmSimilarRecordsPanel extends OmniscriptBaseMixin(
  OmniscriptTextBlock
) {
  @api stepname = "PractionerGroup";
  @api blockname = "GroupInformation";
  @api taxidfield = "GroupTaxId";
  @api npifield = "GroupNPI";
  @api namefield = "GroupTypeAhead-Block:GroupTypeAhead";
  @api selectedidfield = "GroupTypeAhead-Block:ExistingGroupId";
  @api ispnc;
  @api sourceflow = "PRM/PractitionerParticipationForm/English";
  @api maxprobableresults = 5;

  @track response;
  @track reviewDraft = { open: false, reason: "", comment: "" };
  @track compareOpenIds = [];
  @track viewAll = {
    open: false,
    records: [],
    hasMore: false,
    loading: false,
    error: ""
  };

  status;
  inlineMessage = "";
  _jsonData;
  lastSignature;
  currentKey;
  requestSequence = 0;
  timedOutSequence = 0;
  debounceTimer;
  timeoutTimer;
  responseCache = new Map();
  bypassCache = true;
  storedReview;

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
    const isValid = VALID_STATUSES.has(this.status);
    this.inlineMessage = isValid ? "" : this.messageForStatus();
    return isValid;
  }

  // ---- Row resolution -------------------------------------------------

  get dataJson() {
    return this._jsonData || this.omniJsonData || {};
  }

  get rowNumber() {
    return parseRowNumber((this.jsonDef || this.omniJsonDef)?.JSONPath);
  }

  get isPncFlow() {
    const pnc =
      this.ispnc === undefined || this.ispnc === null
        ? this.dataJson?.[this.stepname]?.IsPNCGroup
        : this.ispnc;
    return pnc === true || String(pnc).toLowerCase() === "true";
  }

  get blockKey() {
    return (this.namefield || "").split(":")[0];
  }

  readRow() {
    const rows = this.dataJson?.[this.stepname]?.[this.blockname];
    if (Array.isArray(rows)) {
      return rows[this.rowNumber - 1] || {};
    }
    return rows && typeof rows === "object" ? rows : {};
  }

  readInputs() {
    const row = this.readRow();
    return {
      row,
      taxId: digitsOnly(readPath(row, this.taxidfield)),
      npi: digitsOnly(readPath(row, this.npifield)),
      name: (readPath(row, this.namefield) || "").toString(),
      selectedId: readPath(row, this.selectedidfield)
    };
  }

  get rowSignature() {
    const inputs = this.readInputs();
    return [
      inputs.taxId,
      inputs.npi,
      normalizeName(inputs.name),
      inputs.selectedId || ""
    ].join("|");
  }

  // ---- Search trigger --------------------------------------------------

  evaluateRowIfChanged(forced = false) {
    const signature = this.rowSignature;
    if (!forced && signature === this.lastSignature) {
      return;
    }
    this.lastSignature = signature;
    this.evaluateRow();
  }

  evaluateRow() {
    const inputs = this.readInputs();
    if (this.storedReview === undefined) {
      this.storedReview = inputs.row?.SimilarGroups || null;
    }
    if (inputs.selectedId) {
      this.cancelPendingSearch();
      this.clearResponse();
      this.setStatus(STATUS.USED_EXISTING);
      return;
    }
    const exactName = normalizeName(inputs.name);
    if (
      inputs.taxId.length !== 9 ||
      inputs.npi.length !== 10 ||
      exactName.length < 3
    ) {
      this.cancelPendingSearch();
      this.clearResponse();
      this.clearReview();
      this.setStatus(STATUS.INCOMPLETE);
      return;
    }
    const key = `${inputs.taxId}|${inputs.npi}|${exactName}`;
    if (key !== this.currentKey && this.currentKey !== undefined) {
      this.clearReview();
      this.storedReview = null;
    }
    this.currentKey = key;
    if (!this.bypassCache && this.responseCache.has(key)) {
      this.applyResponse(this.responseCache.get(key));
      return;
    }
    this.bypassCache = false;
    this.scheduleSearch(key, inputs);
  }

  clearResponse() {
    if (this.response !== undefined) {
      this.response = undefined;
    }
  }

  scheduleSearch(key, inputs) {
    this.cancelPendingSearch();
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
      result = await findSimilar({
        request: {
          taxId: inputs.taxId,
          npi: inputs.npi,
          name: inputs.name,
          isPnc: this.isPncFlow,
          rowNumber: this.rowNumber,
          sourceFlow: this.sourceflow
        }
      });
    } catch {
      result = { status: STATUS.ERROR };
    }
    if (
      sequence !== this.requestSequence ||
      sequence === this.timedOutSequence
    ) {
      return;
    }
    clearTimeout(this.timeoutTimer);
    if (result?.status !== STATUS.ERROR) {
      this.responseCache.set(key, result);
    }
    this.applyResponse(result);
  }

  applyResponse(result) {
    this.response = result;
    if (!result || result.status === STATUS.ERROR) {
      this.setStatus(STATUS.ERROR);
    } else if (result.confirmed?.length) {
      this.setStatus(STATUS.CONFIRMED_OPEN);
    } else if (result.probable?.length) {
      this.setStatus(
        this.isStoredReviewCurrent(result)
          ? STATUS.PROBABLE_REVIEWED
          : STATUS.PROBABLE_OPEN
      );
    } else {
      this.setStatus(STATUS.CLEAR);
    }
  }

  isStoredReviewCurrent(result) {
    const stored = this.storedReview;
    return (
      stored?.review?.decision === DECISION_NOT_DUPLICATE &&
      stored.requestFingerprint === result.requestFingerprint &&
      stored.probableFingerprint === result.probableFingerprint
    );
  }

  // ---- State and OmniScript writes ------------------------------------

  setStatus(status) {
    const changed = status !== this.status;
    this.status = status;
    if (VALID_STATUSES.has(status) || status === STATUS.SEARCHING) {
      this.inlineMessage = "";
    }
    if (changed || status === STATUS.PROBABLE_REVIEWED) {
      this.writeRowState();
    }
  }

  writeRowState(extraRowValues) {
    const similarGroups = {
      status: this.status,
      requestFingerprint: this.response?.requestFingerprint || "",
      probableFingerprint: this.response?.probableFingerprint || ""
    };
    if (this.status === STATUS.PROBABLE_REVIEWED && this.storedReview?.review) {
      similarGroups.review = this.storedReview.review;
    }
    this.applyRowValues({ SimilarGroups: similarGroups, ...extraRowValues });
  }

  applyRowValues(rowValues) {
    const rows = this.dataJson?.[this.stepname]?.[this.blockname];
    if (!rows || typeof rows !== "object") {
      return;
    }
    let block;
    if (Array.isArray(rows)) {
      block = JSON.parse(JSON.stringify(rows));
      block[this.rowNumber - 1] = {
        ...block[this.rowNumber - 1],
        ...rowValues
      };
    } else {
      block = { ...JSON.parse(JSON.stringify(rows)), ...rowValues };
    }
    if (typeof this.omniApplyCallResp === "function") {
      this.omniApplyCallResp({ [this.stepname]: { [this.blockname]: block } });
    }
  }

  // ---- Review ---------------------------------------------------------

  clearReview() {
    const draft = this.reviewDraft;
    if (draft.open || draft.reason || draft.comment) {
      this.reviewDraft = { open: false, reason: "", comment: "" };
    }
  }

  handleOpenReview() {
    this.reviewDraft = { ...this.reviewDraft, open: true };
  }

  handleCancelReview() {
    this.clearReview();
  }

  handleReasonChange(event) {
    this.reviewDraft = { ...this.reviewDraft, reason: event.detail.value };
  }

  handleCommentChange(event) {
    this.reviewDraft = { ...this.reviewDraft, comment: event.detail.value };
  }

  handleConfirmReview() {
    const { reason, comment } = this.reviewDraft;
    if (
      !REVIEW_REASONS.includes(reason) ||
      (reason === REASON_OTHER && !(comment || "").trim())
    ) {
      this.inlineMessage = MESSAGES.reviewIncomplete;
      return;
    }
    this.storedReview = {
      requestFingerprint: this.response.requestFingerprint,
      probableFingerprint: this.response.probableFingerprint,
      review: {
        decision: DECISION_NOT_DUPLICATE,
        reason,
        comment: reason === REASON_OTHER ? comment.trim() : "",
        reviewedCandidateIds: (this.response.probable || []).map(
          (candidate) => candidate.recordId
        )
      }
    };
    this.reviewDraft = { open: false, reason, comment };
    this.setStatus(STATUS.PROBABLE_REVIEWED);
  }

  // ---- Existing-group hand-off ----------------------------------------

  handleUseGroup(event) {
    const recordId = event.currentTarget.dataset.id;
    const candidate = this.findCandidate(recordId);
    if (!candidate?.canUseExisting || !candidate.selectionPayload) {
      return;
    }
    this.cancelPendingSearch();
    this.closeViewAll();
    this.status = STATUS.USED_EXISTING;
    this.inlineMessage = "";
    this.writeRowState({ [this.blockKey]: { ...candidate.selectionPayload } });
  }

  findCandidate(recordId) {
    const pools = [
      this.response?.confirmed,
      this.response?.probable,
      this.viewAll.records
    ];
    for (const pool of pools) {
      const match = (pool || []).find(
        (candidate) => candidate.recordId === recordId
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
    const recordId = event.currentTarget.dataset.id;
    this.compareOpenIds = this.compareOpenIds.includes(recordId)
      ? this.compareOpenIds.filter((id) => id !== recordId)
      : [...this.compareOpenIds, recordId];
  }

  // ---- View all -------------------------------------------------------

  handleOpenViewAll() {
    this.viewAll = {
      open: true,
      records: [],
      hasMore: false,
      loading: false,
      error: "",
      nextAfterName: null,
      nextAfterId: null,
      nextAfterSimilarity: null
    };
    this.loadViewAllPage();
  }

  handleLoadMore() {
    this.loadViewAllPage();
  }

  async loadViewAllPage() {
    const inputs = this.readInputs();
    this.viewAll = { ...this.viewAll, loading: true, error: "" };
    try {
      const page = await viewDifferentAccounts({
        request: {
          taxId: inputs.taxId,
          npi: inputs.npi,
          name: inputs.name,
          isPnc: this.isPncFlow,
          pageSize: PAGE_SIZE,
          afterName: this.viewAll.nextAfterName,
          afterId: this.viewAll.nextAfterId,
          afterSimilarity: this.viewAll.nextAfterSimilarity
        }
      });
      if (page?.status === STATUS.ERROR) {
        this.viewAll = {
          ...this.viewAll,
          loading: false,
          error: MESSAGES[STATUS.ERROR]
        };
        return;
      }
      this.viewAll = {
        ...this.viewAll,
        loading: false,
        records: [...this.viewAll.records, ...(page.records || [])],
        hasMore: page.hasMore,
        nextAfterName: page.nextAfterName,
        nextAfterId: page.nextAfterId,
        nextAfterSimilarity: page.nextAfterSimilarity
      };
      this.focusModal();
    } catch {
      this.viewAll = {
        ...this.viewAll,
        loading: false,
        error: MESSAGES[STATUS.ERROR]
      };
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
      const heading = this.template.querySelector(
        '[data-id="view-all-heading"]'
      );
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
    const focusable = [
      ...this.template.querySelectorAll("[data-modal-focusable]")
    ];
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

  // ---- View model -----------------------------------------------------

  messageForStatus() {
    if (this.status === STATUS.CONFIRMED_OPEN) {
      const confirmed = this.response?.confirmed || [];
      if (confirmed.some((candidate) => candidate.canUseExisting)) {
        return MESSAGES.confirmedReusable;
      }
      return confirmed.some((candidate) => candidate.isTerminated)
        ? TERMINATED_MESSAGE
        : MESSAGES.confirmedUnavailable;
    }
    return MESSAGES[this.status] || "";
  }

  toCardView(candidate, entered) {
    const display = candidate.display || {};
    const compareOpen = this.compareOpenIds.includes(candidate.recordId);
    const badge =
      CLASSIFICATION_BADGES[candidate.classification] ||
      CLASSIFICATION_BADGES.Different;
    const statusLabel = candidate.isTerminated
      ? "Terminated"
      : display.status || "";
    const createdText = [display.createdByName, formatDate(display.createdDate)]
      .filter(Boolean)
      .join(", ");
    const metaItems = [
      display.vendorNumber ? `Vendor # ${display.vendorNumber}` : "",
      display.taxId ? `Tax ID ${display.taxId}` : "",
      candidate.sameNpi ? `NPI ${entered.npi}` : NPI_DIFFERS_REASON,
      display.participationStatus || "",
      display.effectiveFrom ? `Since ${formatDate(display.effectiveFrom)}` : "",
      createdText ? `Created by ${createdText}` : ""
    ]
      .filter(Boolean)
      .map((text, index) => ({ key: `meta-${index}`, text }));
    return {
      ...candidate,
      key: candidate.recordId,
      cardClass: `c-card c-card_${badge.modifier}`,
      badgeClass: `c-badge c-badge_${badge.modifier}`,
      badgeLabel: badge.label,
      statusLabel,
      statusPillClass: `c-status-pill c-status-pill_${STATUS_PILL_MODIFIERS[statusLabel] || "inactive"}`,
      metaItems,
      sourceSystemId: display.sourceSystemId,
      reasonChips: (candidate.reasons || []).map((reason) => ({
        key: reason,
        text: reason,
        className:
          reason === NPI_DIFFERS_REASON
            ? "c-signal c-signal_neutral"
            : "c-signal c-signal_match"
      })),
      similarityText:
        candidate.similarityPercent != null &&
        candidate.similarityPercent > 0 &&
        (candidate.classification === "Probable" ||
          candidate.classification === "Different")
          ? `${candidate.similarityPercent}% similar`
          : "",
      useLabel: `Use this group: ${candidate.name}`,
      compareLabel: `${compareOpen ? "Hide comparison" : "Compare"}: ${candidate.name}`,
      compareButtonLabel: compareOpen ? "Hide comparison" : "Compare",
      compareOpen,
      enteredName: entered.name
    };
  }

  get entered() {
    const inputs = this.readInputs();
    return { name: inputs.name, npi: inputs.npi };
  }

  get confirmedCards() {
    const entered = this.entered;
    return (this.response?.confirmed || []).map((candidate) =>
      this.toCardView(candidate, entered)
    );
  }

  get probableCards() {
    const entered = this.entered;
    const limit = Number(this.maxprobableresults) || 5;
    return (this.response?.probable || [])
      .slice(0, limit)
      .map((candidate) => this.toCardView(candidate, entered));
  }

  get viewAllCards() {
    const entered = this.entered;
    return this.viewAll.records.map((candidate) =>
      this.toCardView(candidate, entered)
    );
  }

  get hasConfirmed() {
    return this.confirmedCards.length > 0;
  }

  get hasProbable() {
    return this.probableCards.length > 0;
  }

  get showProbable() {
    return this.hasProbable && !this.hasConfirmed;
  }

  get showReviewAction() {
    return this.status === STATUS.PROBABLE_OPEN && !this.reviewDraft.open;
  }

  get isReviewed() {
    return this.status === STATUS.PROBABLE_REVIEWED;
  }

  get reviewedReason() {
    return this.storedReview?.review?.reason;
  }

  get probableSummary() {
    const total = this.response?.probableTotalCount || 0;
    const shown = this.probableCards.length;
    return total > shown
      ? `Showing ${shown} of ${total} similar groups`
      : `${total} similar group${total === 1 ? "" : "s"} found`;
  }

  get resultCountText() {
    if (this.hasConfirmed) {
      const count = this.confirmedCards.length;
      return `${count} existing group${count === 1 ? "" : "s"} with this Tax ID and name`;
    }
    return this.showProbable ? this.probableSummary : "";
  }

  get isIncomplete() {
    return this.status === STATUS.INCOMPLETE;
  }

  get usedGroupName() {
    return this.readInputs().name;
  }

  get reasonOptions() {
    return REVIEW_REASONS.map((reason) => ({ label: reason, value: reason }));
  }

  get commentRequired() {
    return this.reviewDraft.reason === REASON_OTHER;
  }

  get showViewAllLink() {
    return (
      (this.response?.differentCount || 0) > 0 &&
      this.status !== STATUS.USED_EXISTING
    );
  }

  get viewAllLabel() {
    return `View all ${this.response?.differentCount} groups with this Tax ID and NPI`;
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

  get isUsedExisting() {
    return this.status === STATUS.USED_EXISTING;
  }

  get showResults() {
    return (
      this.status === STATUS.CONFIRMED_OPEN ||
      this.status === STATUS.PROBABLE_OPEN ||
      this.status === STATUS.PROBABLE_REVIEWED
    );
  }

  get confirmedBannerText() {
    if (this.status !== STATUS.CONFIRMED_OPEN) {
      return "";
    }
    const confirmed = this.response?.confirmed || [];
    if (confirmed.some((candidate) => candidate.canUseExisting)) {
      return "Use the existing group below instead of creating a new one.";
    }
    return confirmed.some((candidate) => candidate.isTerminated)
      ? TERMINATED_MESSAGE
      : "It can't be used for a new request.";
  }

  get noViewAllRecords() {
    return (
      !this.viewAll.loading &&
      !this.viewAll.error &&
      this.viewAll.records.length === 0
    );
  }
}
