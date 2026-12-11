import { api, track } from "lwc";
import tmpl from "./prmLocationAddressTypeahead.html";
import OmniscriptText from "omnistudio/omniscriptText";
import { OmniscriptBaseMixin } from "omnistudio/omniscriptBaseMixin";
import searchGroupLocations from "@salesforce/apex/PRM_LocationDuplicateMatchService.searchGroupLocations";
import buildLocationSelection from "@salesforce/apex/PRM_LocationDuplicateMatchService.buildLocationSelection";
import {
  parseLocationPath,
  readAddress,
  readRowInputs,
  isExistingSelection,
  buildLocationRequest,
  selectionPatches,
  captureRowSnapshot,
  restorePatches,
  line1Key
} from "c/prmLocationRowUtils";

/**
 * @description : Address Line 1 typeahead for one PAR address row. Once an existing group is selected it
 *                lists that group's practice locations on the row NPI as whole locations, best match
 *                first, with a pinned "add a new location" option. Choosing a location writes the row
 *                exactly like the Similar locations panel. Free typing writes Line 1 like the stock Text.
 * @usage       : lwcComponentOverride of the AdditionalAddressLine1 / PrimaryOfficeAddressLine1 Text elements.
 */

export const DEBOUNCE_MS = 300;
export const TIMEOUT_MS = 8000;
export const ADD_NEW_ID = "add-new";

const MESSAGES = {
  loadFailed: "Couldn't load existing locations",
  unusable: "This location can no longer be used. The results were refreshed.",
  required: "Complete this field.",
  addNew: "None of these — add a new location"
};
const STATUS_CLASSES = {
  Active: "c-status c-status_active",
  Pending: "c-status c-status_pending",
  Denied: "c-status c-status_denied"
};

export default class PrmLocationAddressTypeahead extends OmniscriptBaseMixin(
  OmniscriptText
) {
  @track options = [];
  query = "";
  hasFocus = false;
  isOpen = false;
  loading = false;
  loadFailed = false;
  activeIndex = -1;
  matchCount = 0;
  totalCount = 0;
  poolTruncated = false;
  typedSearch = false;
  requestSequence = 0;
  debounceTimer;
  timeoutTimer;
  snapshot;
  confirmation = "";
  selectionError = "";
  validityMessage = "";

  render() {
    return tmpl;
  }

  disconnectedCallback() {
    if (super.disconnectedCallback) {
      super.disconnectedCallback();
    }
    this.cancelSearch();
  }

  get dataJson() {
    return this.jsonData || this.omniJsonData || {};
  }

  get location() {
    return parseLocationPath(this.jsonDef?.JSONPath);
  }

  get props() {
    return this._propSetMap || this.jsonDef?.propSetMap || {};
  }

  get label() {
    return this.props.label || "Address Line 1";
  }

  get maxLength() {
    return this.props.maxLength || 255;
  }

  get isReadOnly() {
    return (
      this.props.readOnly === true ||
      isExistingSelection(this.dataJson, this.location)
    );
  }

  get isRequired() {
    return this.props.required === true && !this.isReadOnly;
  }

  get ariaRequired() {
    return this.isRequired ? "true" : "false";
  }

  get selectedGroupId() {
    return readRowInputs(this.dataJson, this.location).selectedGroupId;
  }

  get storedValue() {
    const row = readAddress(this.dataJson, this.location);
    const key = line1Key(this.location);
    if (Object.prototype.hasOwnProperty.call(row, key)) {
      return row[key] || "";
    }
    return this.elementValue || "";
  }

  get displayValue() {
    return this.hasFocus ? this.query : this.storedValue;
  }

  get searchEnabled() {
    return !this.isReadOnly && !!this.selectedGroupId && !this.loadFailed;
  }

  get placeholder() {
    if (this.searchEnabled) {
      return "Type to find this group's locations, or enter a new address";
    }
    return this.props.placeholder || "";
  }

  get comboboxClass() {
    return `slds-combobox slds-dropdown-trigger slds-dropdown-trigger_click c-combobox${
      this.isOpen ? " slds-is-open" : ""
    }`;
  }

  get formElementClass() {
    return `slds-form-element c-typeahead${this.validityMessage ? " slds-has-error" : ""}`;
  }

  get ariaExpanded() {
    return this.isOpen ? "true" : "false";
  }

  get optionViews() {
    const views = this.options.map((candidate, index) =>
      this.toOptionView(candidate, index)
    );
    const addIndex = views.length;
    views.push({
      id: ADD_NEW_ID,
      domId: `option-${ADD_NEW_ID}`,
      index: addIndex,
      isAddNew: true,
      navigable: true,
      label: MESSAGES.addNew,
      ariaSelected: addIndex === this.activeIndex ? "true" : "false",
      ariaDisabled: "false",
      className: `slds-media slds-listbox__option slds-listbox__option_plain c-option c-option_add${
        addIndex === this.activeIndex ? " slds-has-focus" : ""
      }`
    });
    return views;
  }

  toOptionView(candidate, index) {
    const selectable = candidate.selectable === true;
    const active = index === this.activeIndex;
    const cityLine = [candidate.city, [candidate.state, candidate.zip].filter(Boolean).join(" ")]
      .filter(Boolean)
      .join(", ");
    const status = candidate.statusLabel || candidate.status || "";
    return {
      id: candidate.facilityId,
      domId: `option-${index}`,
      index,
      isAddNew: false,
      navigable: selectable,
      candidate,
      practiceName: candidate.practiceName || "Practice location",
      streetLine:
        [candidate.line1, candidate.line2].filter(Boolean).join(", ") ||
        "No current address",
      cityLine,
      locationNumber: candidate.locationNumber ? `Location ${candidate.locationNumber}` : "",
      statusLabel: status,
      statusClass: STATUS_CLASSES[status] || "c-status",
      isPrimary: candidate.isPrimary === true,
      matchText:
        this.typedSearch && candidate.matchPercent != null
          ? `${candidate.matchPercent}% match`
          : "",
      reason: selectable ? "" : candidate.notReusableReason || "",
      ariaSelected: active ? "true" : "false",
      ariaDisabled: selectable ? "false" : "true",
      className: `slds-media slds-listbox__option slds-listbox__option_plain c-option${
        selectable ? "" : " c-option_disabled"
      }${active ? " slds-has-focus" : ""}`
    };
  }

  get activeDescendant() {
    const view = this.isOpen ? this.optionViews[this.activeIndex] : undefined;
    return view ? view.domId : undefined;
  }

  get listHeaderText() {
    const shown = this.options.length;
    if (this.loading && !shown) {
      return "Loading existing locations…";
    }
    if (this.typedSearch) {
      if (!this.matchCount) {
        return "No existing locations match";
      }
      return this.matchCount > shown
        ? `Showing ${shown} of ${this.matchCount} — keep typing`
        : `${this.matchCount} matching location${this.matchCount === 1 ? "" : "s"}`;
    }
    const suffix = this.poolTruncated ? " (first 2,000)" : "";
    if (this.totalCount > shown) {
      return `Showing ${shown} of ${this.totalCount} locations for this group${suffix} — type to narrow`;
    }
    return `${this.totalCount} existing location${this.totalCount === 1 ? "" : "s"} for this group${suffix}`;
  }

  get showClearSelection() {
    return !!this.snapshot && isExistingSelection(this.dataJson, this.location);
  }

  get showConfirmation() {
    return !!this.confirmation && this.showClearSelection;
  }

  get showLoadFailed() {
    return this.loadFailed && !this.isReadOnly;
  }

  @api
  checkValidity() {
    const value = this.hasFocus ? this.query : this.storedValue;
    const valid = !this.isRequired || String(value || "").trim().length > 0;
    this.validityMessage = valid ? "" : MESSAGES.required;
    return valid;
  }

  @api
  reportValidity() {
    return this.checkValidity();
  }

  handleFocus() {
    this.hasFocus = true;
    this.query = this.storedValue;
    this.loadFailed = false;
    this.selectionError = "";
    if (this.searchEnabled) {
      this.openList();
      this.scheduleSearch(0);
    }
  }

  handleInput(event) {
    this.query = event.target.value;
    this.selectionError = "";
    if (this.searchEnabled) {
      this.openList();
      this.scheduleSearch(DEBOUNCE_MS);
    }
  }

  handleBlur() {
    this.hasFocus = false;
    this.closeList();
    this.commit(this.query);
    if (this.validityMessage) {
      this.checkValidity();
    }
  }

  handleKeyDown(event) {
    switch (event.key) {
      case "ArrowDown":
      case "ArrowUp":
        event.preventDefault();
        if (!this.isOpen) {
          if (this.searchEnabled) {
            this.openList();
            this.scheduleSearch(0);
          }
          return;
        }
        this.moveActive(event.key === "ArrowDown" ? 1 : -1);
        break;
      case "Enter":
        if (this.isOpen && this.activeIndex >= 0) {
          event.preventDefault();
          this.choose(this.optionViews[this.activeIndex]);
        }
        break;
      case "Escape":
        if (this.isOpen) {
          event.preventDefault();
          event.stopPropagation();
          this.closeList();
        }
        break;
      default:
    }
  }

  handleOptionMouseDown(event) {
    // Keeps focus in the input so blur does not commit or close before the click lands.
    event.preventDefault();
  }

  handleOptionClick(event) {
    const index = parseInt(event.currentTarget.dataset.index, 10);
    this.choose(this.optionViews[index]);
  }

  moveActive(step) {
    const views = this.optionViews;
    let index = this.activeIndex;
    for (let i = 0; i < views.length; i++) {
      index = (index + step + views.length) % views.length;
      if (views[index].navigable) {
        this.activeIndex = index;
        return;
      }
    }
  }

  choose(view) {
    if (!view || !view.navigable) {
      return;
    }
    if (view.isAddNew) {
      this.closeList();
      this.cancelSearch();
      this.commit(this.query);
      return;
    }
    this.selectLocation(view.candidate);
  }

  commit(value) {
    const next = value || "";
    if (next === this.storedValue || typeof this.applyCallResp !== "function") {
      return;
    }
    this.applyCallResp(next);
  }

  async selectLocation(candidate) {
    this.closeList();
    this.cancelSearch();
    const data = this.dataJson;
    const location = this.location;
    let selection;
    try {
      selection = await buildLocationSelection({
        request: {
          ...buildLocationRequest(data, location),
          facilityId: candidate.facilityId
        }
      });
    } catch {
      selection = { error: MESSAGES.unusable };
    }
    if (selection?.error || !selection?.addressRowValues) {
      this.selectionError = selection?.error || MESSAGES.unusable;
      return;
    }
    const snapshot = captureRowSnapshot(data, location, selection);
    if (typeof this.omniApplyCallResp === "function") {
      selectionPatches(data, location, selection).forEach((patch) =>
        this.omniApplyCallResp(patch)
      );
    }
    this.snapshot = snapshot;
    this.query = selection.addressRowValues[line1Key(location)] || this.query;
    this.confirmation = `Using existing location ${
      candidate.locationNumber || candidate.practiceName || ""
    }`.trim();
    this.validityMessage = "";
    this.template.querySelector('[data-id="input"]')?.blur();
  }

  handleClearSelection() {
    if (!this.snapshot) {
      return;
    }
    if (typeof this.omniApplyCallResp === "function") {
      restorePatches(this.dataJson, this.location, this.snapshot).forEach(
        (patch) => this.omniApplyCallResp(patch)
      );
    }
    this.query = this.snapshot.row?.[line1Key(this.location)] || "";
    this.snapshot = undefined;
    this.confirmation = "";
  }

  openList() {
    this.isOpen = true;
  }

  closeList() {
    this.isOpen = false;
    this.activeIndex = -1;
  }

  cancelSearch() {
    clearTimeout(this.debounceTimer);
    clearTimeout(this.timeoutTimer);
    this.requestSequence += 1;
    this.loading = false;
  }

  scheduleSearch(delay) {
    clearTimeout(this.debounceTimer);
    this.loading = true;
    // eslint-disable-next-line @lwc/lwc/no-async-operation
    this.debounceTimer = setTimeout(() => this.runSearch(), delay);
  }

  async runSearch() {
    clearTimeout(this.timeoutTimer);
    this.requestSequence += 1;
    const sequence = this.requestSequence;
    const query = this.query;
    // eslint-disable-next-line @lwc/lwc/no-async-operation
    this.timeoutTimer = setTimeout(() => {
      if (sequence === this.requestSequence) {
        this.failOpen();
      }
    }, TIMEOUT_MS);
    let result;
    try {
      result = await searchGroupLocations({
        request: {
          ...buildLocationRequest(this.dataJson, this.location),
          query,
          clientSequence: sequence
        }
      });
    } catch {
      result = { status: "ERROR", clientSequence: sequence };
    }
    const staleSequence =
      result?.clientSequence != null && result.clientSequence !== sequence;
    if (sequence !== this.requestSequence || staleSequence) {
      return;
    }
    clearTimeout(this.timeoutTimer);
    if (!result || result.status === "ERROR") {
      this.failOpen();
      return;
    }
    this.loading = false;
    if (result.status === "IDLE_NO_GROUP") {
      this.options = [];
      this.closeList();
      return;
    }
    this.typedSearch = String(query || "").trim().length >= 2;
    this.options = result.options || [];
    this.matchCount = result.matchCount || 0;
    this.totalCount = result.totalCount || 0;
    this.poolTruncated = result.poolTruncated === true;
    this.activeIndex = -1;
  }

  failOpen() {
    this.cancelSearch();
    this.loadFailed = true;
    this.options = [];
    this.closeList();
  }
}
