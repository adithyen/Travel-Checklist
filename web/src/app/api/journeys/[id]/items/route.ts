import crypto from 'node:crypto';
import { NextRequest, NextResponse } from 'next/server';
import { and, eq, isNull } from 'drizzle-orm';
import { borrowRecords, db, expenses, inventoryEvents, itemAllocations, journeyItems, journeys } from '@/db';
import { getAuthenticatedUser } from '@/lib/auth';
import { computeInventory, validateDispositionAction } from '@/lib/inventory';
import { canWriteJourney, getUserRoleForJourney } from '@/lib/rbac';

export async function POST(
  req: NextRequest,
  context: { params: Promise<{ id: string }> },
) {
  const user = await getAuthenticatedUser(req);
  if (!user) return NextResponse.json({ error: 'Unauthorized' }, { status: 401 });

  const { id: journeyId } = await context.params;
  const role = await getUserRoleForJourney(user.userId, journeyId);
  if (!canWriteJourney(role)) return NextResponse.json({ error: 'Forbidden' }, { status: 403 });

  const body = await req.json();
  const mode = String(body.mode ?? 'packing'); // packing | on_the_go | bulk_packing
  const [journey] = await db.select().from(journeys).where(eq(journeys.id, journeyId));
  if (!journey) return NextResponse.json({ error: 'Journey not found' }, { status: 404 });

  if (mode === 'bulk_packing' && Array.isArray(body.items)) {
    const created: unknown[] = [];
    for (const raw of body.items) {
      const name = String(raw.name ?? '').trim();
      if (!name) continue;
      const qty = Math.max(0.001, Number(raw.quantity ?? 1));
      const itemId = crypto.randomUUID();
      await db.insert(journeyItems).values({
        id: itemId,
        journeyId,
        name,
        categoryId: raw.categoryId ?? 'cat_misc',
        unit: String(raw.unit ?? 'pieces'),
        itemType: String(raw.itemType ?? 'reusable'),
        priority: String(raw.priority ?? 'normal'),
        source: 'home',
        returnRequirement: String(raw.returnRequirement ?? 'must_return'),
        isLastMinute: Boolean(raw.isLastMinute),
        plannedQty: qty,
      });
      await db.insert(inventoryEvents).values({
        id: crypto.randomUUID(),
        journeyId,
        journeyItemId: itemId,
        eventType: 'created',
        quantityDelta: qty,
        note: `Added ${qty} ${raw.unit ?? 'pieces'}`,
        actorName: user.name,
        idempotencyKey: crypto.randomUUID(),
      });
      created.push(itemId);
    }
    return NextResponse.json({ createdIds: created }, { status: 201 });
  }

  const name = String(body.name ?? '').trim();
  if (!name) return NextResponse.json({ error: 'Item name is required.' }, { status: 400 });

  const qty = Math.max(0.001, Number(body.quantity ?? 1));
  const itemId = crypto.randomUUID();
  const isOnTheGo = mode === 'on_the_go';
  const source = isOnTheGo ? String(body.source ?? 'purchased') : 'home';

  await db.insert(journeyItems).values({
    id: itemId,
    journeyId,
    name,
    categoryId: body.categoryId ?? (isOnTheGo ? 'cat_souvenirs' : 'cat_misc'),
    unit: String(body.unit ?? 'pieces'),
    itemType: String(body.itemType ?? 'reusable'),
    priority: String(body.priority ?? 'normal'),
    source,
    returnRequirement: String(body.returnRequirement ?? 'must_return'),
    ownerType: source === 'borrowed' ? 'other' : 'self',
    ownerName: body.ownerName ? String(body.ownerName) : null,
    isLastMinute: Boolean(body.isLastMinute),
    plannedQty: isOnTheGo ? 0 : qty,
    acquiredQty: isOnTheGo ? qty : 0,
    purchasePrice: body.purchasePrice != null ? Number(body.purchasePrice) : null,
    currency: body.currency ? String(body.currency) : journey.currency,
    acquiredAt: isOnTheGo ? new Date() : null,
    merchant: body.merchant ? String(body.merchant) : null,
    purchaseLocation: body.purchaseLocation ? String(body.purchaseLocation) : null,
    notes: body.notes ? String(body.notes) : null,
  });

  if (body.bagId) {
    await db.insert(itemAllocations).values({
      id: crypto.randomUUID(),
      journeyItemId: itemId,
      bagId: String(body.bagId),
      quantity: qty,
    });
  }

  if (source === 'borrowed') {
    await db.insert(borrowRecords).values({
      id: crypto.randomUUID(),
      journeyId,
      journeyItemId: itemId,
      direction: 'borrowed_from_other',
      personName: body.ownerName ? String(body.ownerName) : 'Someone',
      quantity: qty,
      currentHolder: user.name,
    });
  }

  if (isOnTheGo && body.recordExpense && Number(body.purchasePrice) > 0) {
    await db.insert(expenses).values({
      id: crypto.randomUUID(),
      journeyId,
      title: name,
      category: source === 'food_drink' ? 'Food & Drinks' : 'Shopping',
      phase: 'during_travel',
      amount: Number(body.purchasePrice),
      quantity: qty,
      unitPrice: Number(body.purchasePrice) / qty,
      currency: String(body.currency ?? journey.currency),
      merchant: body.merchant ? String(body.merchant) : null,
      linkedJourneyItemId: itemId,
    });
  }

  await db.insert(inventoryEvents).values({
    id: crypto.randomUUID(),
    journeyId,
    journeyItemId: itemId,
    eventType: isOnTheGo ? 'acquired' : 'created',
    quantityDelta: qty,
    note: isOnTheGo ? `Acquired (${source}): ${qty} ${body.unit ?? 'pieces'}` : `Added to packing list`,
    actorName: user.name,
    idempotencyKey: crypto.randomUUID(),
  });

  const [created] = await db.select().from(journeyItems).where(eq(journeyItems.id, itemId));
  return NextResponse.json({ item: created }, { status: 201 });
}

export async function PATCH(
  req: NextRequest,
  context: { params: Promise<{ id: string }> },
) {
  const user = await getAuthenticatedUser(req);
  if (!user) return NextResponse.json({ error: 'Unauthorized' }, { status: 401 });

  const { id: journeyId } = await context.params;
  const role = await getUserRoleForJourney(user.userId, journeyId);
  if (!canWriteJourney(role)) return NextResponse.json({ error: 'Forbidden' }, { status: 403 });

  const body = await req.json();
  const itemId = String(body.itemId ?? '');
  const action = String(body.action ?? '');

  const [item] = await db
    .select()
    .from(journeyItems)
    .where(and(eq(journeyItems.id, itemId), eq(journeyItems.journeyId, journeyId), isNull(journeyItems.deletedAt)));
  if (!item) return NextResponse.json({ error: 'Item not found' }, { status: 404 });

  const derived = computeInventory(item);
  const now = new Date();
  let patch: Record<string, unknown> = { version: item.version + 1, updatedAt: now };
  let eventType = action;
  let delta = Number(body.delta ?? 0);

  if (action === 'toggle_outbound') {
    const target = derived.isOutboundFullyPacked ? 0 : item.plannedQty;
    delta = target - item.packedOutboundQty;
    patch.packedOutboundQty = target;
    eventType = delta >= 0 ? 'packed_outbound' : 'unpacked_outbound';
  } else if (action === 'set_outbound_qty') {
    const target = Math.max(0, Math.min(Number(body.qty ?? 0), item.plannedQty));
    delta = target - item.packedOutboundQty;
    patch.packedOutboundQty = target;
    eventType = delta >= 0 ? 'packed_outbound' : 'unpacked_outbound';
  } else if (action === 'toggle_return_packed') {
    const target = derived.isReturnFullyPacked ? 0 : derived.returnChecklistQty;
    delta = target - item.packedReturnQty;
    patch.packedReturnQty = target;
    eventType = 'packed_return';
  } else if (action === 'toggle_verified_home') {
    const target = derived.isVerifiedHomeComplete ? 0 : derived.returnChecklistQty;
    delta = target - item.verifiedHomeQty;
    patch.verifiedHomeQty = target;
    eventType = 'verified_home';
  } else if (action === 'acquire_more') {
    if (delta <= 0) return NextResponse.json({ error: 'Quantity must be positive.' }, { status: 400 });
    patch.acquiredQty = item.acquiredQty + delta;
    patch.acquiredAt = now;
    eventType = 'acquired';
  } else if (
    [
      'consumed',
      'discarded',
      'gifted',
      'left_behind',
      'returned_to_owner',
      'lost',
      'recovered',
      'lent',
      'recovered_from_borrower',
      'damaged',
    ].includes(action)
  ) {
    const err = validateDispositionAction(item, action, delta);
    if (err) return NextResponse.json({ error: err }, { status: 400 });

    if (action === 'consumed') patch.consumedQty = item.consumedQty + delta;
    if (action === 'discarded') patch.discardedQty = item.discardedQty + delta;
    if (action === 'gifted') patch.giftedQty = item.giftedQty + delta;
    if (action === 'left_behind') patch.leftBehindQty = item.leftBehindQty + delta;
    if (action === 'returned_to_owner') patch.returnedToOwnerQty = item.returnedToOwnerQty + delta;
    if (action === 'lost') patch.lostQty = item.lostQty + delta;
    if (action === 'recovered') patch.lostQty = Math.max(0, item.lostQty - delta);
    if (action === 'lent') {
      patch.lentQty = item.lentQty + delta;
      await db.insert(borrowRecords).values({
        id: crypto.randomUUID(),
        journeyId,
        journeyItemId: item.id,
        direction: 'lent_to_other',
        personName: body.personName ? String(body.personName) : 'Companion',
        quantity: delta,
        currentHolder: body.personName ? String(body.personName) : 'Companion',
      });
    }
    if (action === 'recovered_from_borrower') patch.lentQty = Math.max(0, item.lentQty - delta);
    if (action === 'damaged') patch.damagedQty = item.damagedQty + delta;

    const nextDerived = computeInventory({ ...item, ...patch } as typeof item);
    patch.packedReturnQty = Math.min(item.packedReturnQty, nextDerived.returnChecklistQty);
    patch.verifiedHomeQty = Math.min(item.verifiedHomeQty, nextDerived.returnChecklistQty);
  } else if (action === 'undo_event') {
    const eventId = String(body.eventId ?? '');
    const [ev] = await db.select().from(inventoryEvents).where(eq(inventoryEvents.id, eventId));
    if (!ev || ev.isReversed) return NextResponse.json({ error: 'Cannot undo event' }, { status: 400 });
    const d = ev.quantityDelta;
    if (ev.eventType === 'consumed') patch.consumedQty = Math.max(0, item.consumedQty - d);
    if (ev.eventType === 'discarded') patch.discardedQty = Math.max(0, item.discardedQty - d);
    if (ev.eventType === 'gifted') patch.giftedQty = Math.max(0, item.giftedQty - d);
    if (ev.eventType === 'left_behind') patch.leftBehindQty = Math.max(0, item.leftBehindQty - d);
    if (ev.eventType === 'returned_to_owner') patch.returnedToOwnerQty = Math.max(0, item.returnedToOwnerQty - d);
    if (ev.eventType === 'lost') patch.lostQty = Math.max(0, item.lostQty - d);
    if (ev.eventType === 'recovered') patch.lostQty = item.lostQty + d;
    if (ev.eventType === 'lent') patch.lentQty = Math.max(0, item.lentQty - d);
    if (ev.eventType === 'recovered_from_borrower') patch.lentQty = item.lentQty + d;
    await db.update(inventoryEvents).set({ isReversed: true }).where(eq(inventoryEvents.id, eventId));
    eventType = 'undo';
    delta = -d;
  } else {
    return NextResponse.json({ error: 'Unknown action' }, { status: 400 });
  }

  await db.update(journeyItems).set(patch).where(eq(journeyItems.id, item.id));
  await db.insert(inventoryEvents).values({
    id: crypto.randomUUID(),
    journeyId,
    journeyItemId: item.id,
    eventType,
    quantityDelta: delta,
    note: body.note ? String(body.note) : `${eventType.replaceAll('_', ' ')} (${delta})`,
    actorName: user.name,
    idempotencyKey: crypto.randomUUID(),
  });

  const [updated] = await db.select().from(journeyItems).where(eq(journeyItems.id, item.id));
  return NextResponse.json({ item: updated });
}

export async function DELETE(
  req: NextRequest,
  context: { params: Promise<{ id: string }> },
) {
  const user = await getAuthenticatedUser(req);
  if (!user) return NextResponse.json({ error: 'Unauthorized' }, { status: 401 });

  const { id: journeyId } = await context.params;
  const role = await getUserRoleForJourney(user.userId, journeyId);
  if (!canWriteJourney(role)) return NextResponse.json({ error: 'Forbidden' }, { status: 403 });

  const itemId = req.nextUrl.searchParams.get('itemId');
  if (!itemId) return NextResponse.json({ error: 'itemId required' }, { status: 400 });

  const now = new Date();
  await db
    .update(journeyItems)
    .set({ deletedAt: now, updatedAt: now })
    .where(and(eq(journeyItems.id, itemId), eq(journeyItems.journeyId, journeyId)));

  return NextResponse.json({ ok: true });
}
