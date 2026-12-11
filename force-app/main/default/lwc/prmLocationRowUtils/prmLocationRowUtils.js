/**
 * @description : Shared read/write helpers for one PAR address row (primary or additional) in the
 *                PractitionerAddress step. Used by prmSimilarLocationsPanel and
 *                prmLocationAddressTypeahead so both read the row and apply an existing-location
 *                selection the same way. Pure functions; callers pass the patches to omniApplyCallResp.
 */

export function parseLocationPath(jsonPath) {
  const path = jsonPath || "";
  const groupMatch = path.match(/GroupAddressBlock\|(\d+)/);
  const additionalMatch = path.match(/AdditionalAddress\|(\d+)/);
  const groupIndex = groupMatch ? parseInt(groupMatch[1], 10) : 1;
  const additionalIndex = additionalMatch
    ? parseInt(additionalMatch[1], 10)
    : null;
  return {
    groupIndex: Number.isNaN(groupIndex) || groupIndex < 1 ? 1 : groupIndex,
    additionalIndex:
      additionalIndex == null ||
      Number.isNaN(additionalIndex) ||
      additionalIndex < 1
        ? null
        : additionalIndex,
    isPrimary: !additionalMatch
  };
}

export function asArray(value) {
  if (Array.isArray(value)) {
    return value;
  }
  return value && typeof value === "object" ? [value] : [];
}

export function isTrue(value) {
  return value === true || String(value).toLowerCase() === "true";
}

export function digitsOnly(value) {
  return (value === undefined || value === null ? "" : String(value)).replace(
    /\D/g,
    ""
  );
}

function clone(value) {
  return value === undefined ? undefined : JSON.parse(JSON.stringify(value));
}

export function line1Key(location) {
  return location.isPrimary
    ? "PrimaryOfficeAddressLine1"
    : "AdditionalAddressLine1";
}

export function readGroups(data) {
  return asArray(data?.PractitionerAddress?.GroupAddressBlock);
}

export function readGroupInfo(data, location) {
  return (
    asArray(data?.PractionerGroup?.GroupInformation)[location.groupIndex - 1] ||
    {}
  );
}

export function readAddress(data, location) {
  const group = readGroups(data)[location.groupIndex - 1] || {};
  if (location.isPrimary) {
    return group.PrimaryOfficeAddressBlock || {};
  }
  return (
    asArray(group.AdditionalAddressesBlock?.AdditionalAddress)[
      location.additionalIndex - 1
    ] || {}
  );
}

export function readRowInputs(data, location) {
  const group = readGroups(data)[location.groupIndex - 1] || {};
  const primary = group.PrimaryOfficeAddressBlock || {};
  const address = readAddress(data, location);
  const groupInfo = readGroupInfo(data, location);
  const prefix = location.isPrimary ? "PrimaryOffice" : "Additional";
  const npi = location.isPrimary
    ? address.PrimaryOfficeAddressNPI || groupInfo.GroupNPI
    : address.AdditionalAddressNPI ||
      primary.PrimaryOfficeAddressNPI ||
      groupInfo.GroupNPI;
  return {
    group,
    address,
    npi: digitsOnly(npi),
    groupNpi: digitsOnly(groupInfo.GroupNPI),
    selectedGroupId:
      groupInfo["GroupTypeAhead-Block"]?.ExistingGroupId ||
      groupInfo.ExistingGroupId ||
      "",
    line1: address[`${prefix}AddressLine1`] || "",
    line2: address[`${prefix}AddressLine2`] || "",
    city: address[`${prefix}AddressCity`] || "",
    state: address[`${prefix}AddressState`] || "",
    zip:
      address[location.isPrimary ? "PrimaryOfficeZip" : "AdditionalAddressZip"] ||
      "",
    zip4:
      address[
        location.isPrimary ? "PrimaryOfficeZipFour" : "AdditionalAddressZipPlusFour"
      ] || ""
  };
}

export function isExistingSelection(data, location) {
  const inputs = readRowInputs(data, location);
  if (location.isPrimary) {
    return (
      isTrue(inputs.group.ExistingGroupSelected) &&
      !isTrue(inputs.group.IsDeniedPrimaryLocation)
    );
  }
  return (
    isTrue(inputs.address.IsAdditionalAddressSelected) &&
    !isTrue(inputs.address.IsDeniedAdditionalLocation)
  );
}

function describeRow(location, row) {
  const { groupNumber, additionalIndex, address, primary, info, existing } = row;
  const prefix = primary ? "PrimaryOffice" : "Additional";
  const npi = primary
    ? address.PrimaryOfficeAddressNPI || info.GroupNPI
    : address.AdditionalAddressNPI || info.GroupNPI;
  return {
    isSelf:
      groupNumber === location.groupIndex &&
      (primary ? location.isPrimary : additionalIndex === location.additionalIndex),
    facilityId: existing ? address.FacilityId || null : null,
    label: primary
      ? `Group ${groupNumber}, primary location`
      : `Group ${groupNumber}, additional location ${additionalIndex}`,
    npi: digitsOnly(npi),
    line1: address[`${prefix}AddressLine1`] || "",
    line2: address[`${prefix}AddressLine2`] || "",
    city: address[`${prefix}AddressCity`] || "",
    state: address[`${prefix}AddressState`] || "",
    zip: address[primary ? "PrimaryOfficeZip" : "AdditionalAddressZip"] || ""
  };
}

export function buildOtherRows(data, location) {
  const rows = [];
  const infos = asArray(data?.PractionerGroup?.GroupInformation);
  readGroups(data).forEach((group, groupOffset) => {
    const groupNumber = groupOffset + 1;
    const info = infos[groupOffset] || {};
    rows.push(
      describeRow(location, {
        groupNumber,
        additionalIndex: null,
        address: group.PrimaryOfficeAddressBlock || {},
        primary: true,
        info,
        existing: isTrue(group.ExistingGroupSelected)
      })
    );
    asArray(group.AdditionalAddressesBlock?.AdditionalAddress).forEach(
      (address, index) => {
        rows.push(
          describeRow(location, {
            groupNumber,
            additionalIndex: index + 1,
            address,
            primary: false,
            info,
            existing: isTrue(address.IsAdditionalAddressSelected)
          })
        );
      }
    );
  });
  return rows
    .filter((row) => !row.isSelf)
    .map((row) => {
      const copy = { ...row };
      delete copy.isSelf;
      return copy;
    });
}

export function buildLocationRequest(data, location, inputs = readRowInputs(data, location)) {
  return {
    rowKey: `g${location.groupIndex}:${location.isPrimary ? "p" : "a" + location.additionalIndex}`,
    rowType: location.isPrimary ? "PRIMARY" : "ADDITIONAL",
    groupIndex: location.groupIndex,
    additionalIndex: location.additionalIndex,
    npi: inputs.npi,
    groupNpi: inputs.groupNpi,
    selectedGroupId: inputs.selectedGroupId || null,
    line1: inputs.line1,
    line2: inputs.line2,
    city: inputs.city,
    state: inputs.state,
    zip: inputs.zip,
    zip4: inputs.zip4,
    otherRows: buildOtherRows(data, location)
  };
}

function withRow(data, location, mutateGroup, mutateRow) {
  const source = data?.PractitionerAddress?.GroupAddressBlock;
  const copy = clone(asArray(source));
  const group = copy[location.groupIndex - 1];
  if (!group) {
    return null;
  }
  if (location.isPrimary) {
    mutateGroup(group);
    group.PrimaryOfficeAddressBlock = mutateRow(group.PrimaryOfficeAddressBlock || {});
  } else {
    const sourceRows = group.AdditionalAddressesBlock?.AdditionalAddress;
    const rowCopy = clone(asArray(sourceRows));
    const index = location.additionalIndex - 1;
    rowCopy[index] = mutateRow(rowCopy[index] || {});
    group.AdditionalAddressesBlock = {
      ...(group.AdditionalAddressesBlock || {}),
      AdditionalAddress: Array.isArray(sourceRows) ? rowCopy : rowCopy[0]
    };
  }
  return {
    PractitionerAddress: {
      GroupAddressBlock: Array.isArray(source) ? copy : copy[0]
    }
  };
}

function groupInfoPatch(data, location, mutateInfo) {
  const sourceGroups = data?.PractionerGroup?.GroupInformation;
  const infoCopy = clone(asArray(sourceGroups));
  const index = location.groupIndex - 1;
  infoCopy[index] = mutateInfo({ ...(infoCopy[index] || {}) });
  return {
    PractionerGroup: {
      GroupInformation: Array.isArray(sourceGroups) ? infoCopy : infoCopy[0]
    }
  };
}

/**
 * @returns The omniApplyCallResp patches that mark the row as the chosen existing location.
 *          Only the target row (and, for a primary row, its group flags and GroupInformation) change.
 */
export function selectionPatches(data, location, selection) {
  const rowPatch = withRow(
    data,
    location,
    (group) => Object.assign(group, selection.groupBlockValues || {}),
    (row) => ({ ...row, ...(selection.addressRowValues || {}) })
  );
  if (!rowPatch) {
    return [];
  }
  const patches = [rowPatch];
  if (location.isPrimary && selection.groupInformationValues) {
    patches.push(
      groupInfoPatch(data, location, (info) => ({
        ...info,
        ...selection.groupInformationValues
      }))
    );
  }
  return patches;
}

/**
 * @returns What restorePatches needs to undo this selection on the row.
 */
export function captureRowSnapshot(data, location, selection) {
  const group = readGroups(data)[location.groupIndex - 1] || {};
  const info = readGroupInfo(data, location);
  const pick = (source, keys) =>
    Object.fromEntries(keys.map((key) => [key, clone(source[key])]));
  return {
    row: clone(readAddress(data, location)),
    groupValues: pick(group, Object.keys(selection?.groupBlockValues || {})),
    infoValues: pick(info, Object.keys(selection?.groupInformationValues || {}))
  };
}

function restoreValues(current, saved) {
  const restored = {};
  Object.keys(current || {}).forEach((key) => {
    restored[key] = null;
  });
  Object.entries(saved || {}).forEach(([key, value]) => {
    restored[key] = value === undefined ? null : value;
  });
  return restored;
}

/**
 * Data JSON merges on apply, so keys the selection added are written back as null rather than removed.
 */
export function restorePatches(data, location, snapshot) {
  const rowPatch = withRow(
    data,
    location,
    (group) => Object.assign(group, restoreValues({}, snapshot.groupValues)),
    (row) => restoreValues(row, snapshot.row)
  );
  if (!rowPatch) {
    return [];
  }
  const patches = [rowPatch];
  if (location.isPrimary && Object.keys(snapshot.infoValues || {}).length) {
    patches.push(
      groupInfoPatch(data, location, (info) => ({
        ...info,
        ...restoreValues({}, snapshot.infoValues)
      }))
    );
  }
  return patches;
}
