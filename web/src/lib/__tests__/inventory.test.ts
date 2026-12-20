import assert from 'node:assert/strict';
import test from 'node:test';
import { computeInventory, validateDispositionAction } from '../inventory';

test('Noodles inventory lifecycle: 5 packed + 3 acquired - 4 consumed - 1 discarded = 3 return', () => {
  const base = {
    plannedQty: 5,
    packedOutboundQty: 0,
    acquiredQty: 0,
    consumedQty: 0,
    discardedQty: 0,
    giftedQty: 0,
    leftBehindQty: 0,
    returnedToOwnerQty: 0,
    lostQty: 0,
    damagedQty: 0,
    lentQty: 0,
    packedReturnQty: 0,
    verifiedHomeQty: 0,
    source: 'home',
    returnRequirement: 'must_return',
  };

  // Unpacked items are not in return checklist
  assert.equal(computeInventory(base).returnChecklistQty, 0);

  // Pack 5 + acquire 3
  const packed = { ...base, packedOutboundQty: 5, acquiredQty: 3 };
  assert.equal(computeInventory(packed).totalAcquiredInventory, 8);

  // Consume 4 + discard 1 -> 3 remaining for return
  const afterUse = { ...packed, consumedQty: 4, discardedQty: 1 };
  const derived = computeInventory(afterUse);
  assert.equal(derived.availableActiveQty, 3);
  assert.equal(derived.returnChecklistQty, 3);
  assert.equal(derived.isFullyDepletedInactive, false);

  // Guard against consuming more than available (3)
  assert.ok(validateDispositionAction(afterUse, 'consumed', 4) !== null);
  assert.equal(validateDispositionAction(afterUse, 'consumed', 3), null);

  // Fully consumed -> removed from active return checklist
  const depleted = { ...afterUse, consumedQty: 7 };
  assert.equal(computeInventory(depleted).returnChecklistQty, 0);
  assert.equal(computeInventory(depleted).isFullyDepletedInactive, true);
});

test('Lost items remain flagged as unresolved obligations and never silently disappear', () => {
  const item = {
    plannedQty: 1,
    packedOutboundQty: 1,
    acquiredQty: 0,
    consumedQty: 0,
    discardedQty: 0,
    giftedQty: 0,
    leftBehindQty: 0,
    returnedToOwnerQty: 0,
    lostQty: 1,
    damagedQty: 0,
    lentQty: 0,
    packedReturnQty: 0,
    verifiedHomeQty: 0,
    source: 'home',
    returnRequirement: 'must_return',
  };
  const d = computeInventory(item);
  assert.equal(d.hasUnresolvedObligations, true);
  assert.equal(d.isFullyDepletedInactive, false);
  assert.equal(d.lifecycleLabel, 'Lost');
});
