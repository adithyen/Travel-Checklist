export interface InventoryQuantitiesInput {
  plannedQty: number;
  packedOutboundQty: number;
  acquiredQty: number;
  consumedQty: number;
  discardedQty: number;
  giftedQty: number;
  leftBehindQty: number;
  returnedToOwnerQty: number;
  lostQty: number;
  damagedQty: number;
  lentQty: number;
  packedReturnQty: number;
  verifiedHomeQty: number;
  source: string;
  returnRequirement: string;
}

export interface DerivedInventory {
  totalAcquiredInventory: number;
  disposedOrGoneQty: number;
  availableActiveQty: number;
  inHandQty: number;
  returnChecklistQty: number;
  remainingToPackReturn: number;
  remainingToVerifyHome: number;
  isOutboundFullyPacked: boolean;
  isOutboundPartiallyPacked: boolean;
  isReturnFullyPacked: boolean;
  isVerifiedHomeComplete: boolean;
  isFullyDepletedInactive: boolean;
  hasUnresolvedObligations: boolean;
  lifecycleLabel: string;
}

const r = (n: number) => Math.round(n * 1000) / 1000;

export function computeInventory(item: InventoryQuantitiesInput): DerivedInventory {
  const totalAcquiredInventory = r(item.packedOutboundQty + item.acquiredQty);
  const disposedOrGoneQty = r(
    item.consumedQty +
      item.discardedQty +
      item.giftedQty +
      item.leftBehindQty +
      item.returnedToOwnerQty,
  );
  const availableActiveQty = r(
    Math.max(0, totalAcquiredInventory - disposedOrGoneQty - item.lostQty),
  );
  const inHandQty = r(Math.max(0, availableActiveQty - item.lentQty));
  const shouldReturn = item.returnRequirement !== 'not_required';
  const returnChecklistQty = shouldReturn ? availableActiveQty : 0;
  const remainingToPackReturn = r(Math.max(0, returnChecklistQty - item.packedReturnQty));
  const remainingToVerifyHome = r(Math.max(0, returnChecklistQty - item.verifiedHomeQty));

  const isOutboundFullyPacked =
    item.source === 'home' && item.plannedQty > 0 && item.packedOutboundQty >= item.plannedQty - 1e-6;
  const isOutboundPartiallyPacked =
    item.source === 'home' &&
    item.packedOutboundQty > 1e-6 &&
    item.packedOutboundQty < item.plannedQty - 1e-6;
  const isReturnFullyPacked =
    returnChecklistQty > 0 && item.packedReturnQty >= returnChecklistQty - 1e-6;
  const isVerifiedHomeComplete =
    returnChecklistQty > 0 && item.verifiedHomeQty >= returnChecklistQty - 1e-6;
  const isFullyDepletedInactive =
    totalAcquiredInventory > 1e-6 &&
    availableActiveQty <= 1e-6 &&
    item.lostQty <= 1e-6 &&
    item.lentQty <= 1e-6;
  const hasUnresolvedObligations = item.lostQty > 1e-6 || item.lentQty > 1e-6;

  let lifecycleLabel = 'Active';
  if (isVerifiedHomeComplete) lifecycleLabel = 'Returned home';
  else if (isReturnFullyPacked) lifecycleLabel = 'Packed for return';
  else if (isFullyDepletedInactive) {
    if (item.consumedQty > 0 && item.discardedQty === 0) lifecycleLabel = 'Consumed';
    else if (item.discardedQty > 0 && item.consumedQty === 0) lifecycleLabel = 'Discarded';
    else if (item.returnedToOwnerQty > 0) lifecycleLabel = 'Returned to owner';
    else if (item.giftedQty > 0) lifecycleLabel = 'Gifted';
    else lifecycleLabel = 'Cleared';
  } else if (item.lostQty > 1e-6 && availableActiveQty <= 1e-6) lifecycleLabel = 'Lost';
  else if (item.lostQty > 1e-6) lifecycleLabel = 'Partially lost';
  else if (item.lentQty > 1e-6) lifecycleLabel = 'Lent out';
  else if (item.source === 'borrowed' && totalAcquiredInventory > 0) lifecycleLabel = 'Borrowed';
  else if (item.source !== 'home' && item.acquiredQty > 0) lifecycleLabel = 'Acquired';
  else if (isOutboundFullyPacked) lifecycleLabel = 'Packed';
  else if (isOutboundPartiallyPacked) lifecycleLabel = 'Partially packed';
  else if (item.plannedQty > 0 && item.packedOutboundQty <= 1e-6) lifecycleLabel = 'To pack';

  return {
    totalAcquiredInventory,
    disposedOrGoneQty,
    availableActiveQty,
    inHandQty,
    returnChecklistQty,
    remainingToPackReturn,
    remainingToVerifyHome,
    isOutboundFullyPacked,
    isOutboundPartiallyPacked,
    isReturnFullyPacked,
    isVerifiedHomeComplete,
    isFullyDepletedInactive,
    hasUnresolvedObligations,
    lifecycleLabel,
  };
}

export function validateDispositionAction(
  item: InventoryQuantitiesInput,
  action: string,
  delta: number,
): string | null {
  if (!Number.isFinite(delta) || delta <= 0) {
    return 'Quantity must be greater than zero.';
  }
  const derived = computeInventory(item);
  switch (action) {
    case 'consumed':
    case 'discarded':
    case 'gifted':
    case 'left_behind':
    case 'returned_to_owner':
    case 'lost':
    case 'lent':
      if (delta > derived.inHandQty + 1e-6) {
        return `Cannot apply ${action} (${delta}) when only ${derived.inHandQty} is available in hand.`;
      }
      return null;
    case 'recovered':
      if (delta > item.lostQty + 1e-6) {
        return `Only ${item.lostQty} is currently marked lost.`;
      }
      return null;
    case 'recovered_from_borrower':
      if (delta > item.lentQty + 1e-6) {
        return `Only ${item.lentQty} is currently lent out.`;
      }
      return null;
    default:
      return null;
  }
}

export function formatQty(val: number, unit?: string): string {
  const rounded = Math.round(val * 1000) / 1000;
  const str = Number.isInteger(rounded)
    ? String(rounded)
    : rounded.toFixed(2).replace(/\.?0+$/, '');
  return unit ? `${str} ${unit}` : str;
}
