import crypto from 'node:crypto';
import { NextRequest, NextResponse } from 'next/server';
import { and, eq, inArray, isNull, or } from 'drizzle-orm';
import {
  bags,
  borrowRecords,
  checkpoints,
  checkpointVerifications,
  compartments,
  db,
  expenses,
  inventoryEvents,
  itemAllocations,
  journeyDestinations,
  journeyItems,
  journeys,
  journeyTasks,
  shoppingItems,
  syncOutboxRecords,
  travelCompanions,
  tripMemberships,
} from '@/db';
import { getAuthenticatedUser } from '@/lib/auth';

/**
 * Bidirectional Conflict-Aware Sync Endpoint (Mobile <-> Neon PostgreSQL <-> Web).
 * - Deduplicates outbox retries by `(userId, idempotencyKey)`.
 * - Preserves existing remote records when versions diverge with a conflict report instead of silent overwrites.
 */
export async function POST(req: NextRequest) {
  const user = await getAuthenticatedUser(req);
  if (!user) return NextResponse.json({ error: 'Unauthorized' }, { status: 401 });

  try {
    const body = await req.json();
    const deviceId = String(body.deviceId ?? 'unknown-device');
    const outbox = Array.isArray(body.outbox) ? body.outbox : [];
    const snapshot = body.snapshot as Record<string, unknown[]> | undefined;
    const conflicts: Array<Record<string, unknown>> = [];

    // 1. Record idempotent outbox operations
    for (const op of outbox) {
      const idemKey = String(op.idempotencyKey ?? '');
      if (!idemKey) continue;
      await db
        .insert(syncOutboxRecords)
        .values({
          id: crypto.randomUUID(),
          userId: user.userId,
          deviceId,
          idempotencyKey: idemKey,
          entityType: String(op.entityType ?? 'unknown'),
          entityId: String(op.entityId ?? ''),
          operation: String(op.operation ?? 'upsert'),
        })
        .onConflictDoNothing();
    }

    // 2. Merge client snapshot journeys & nested items safely into Neon PostgreSQL
    if (snapshot && Array.isArray(snapshot.journeys)) {
      for (const rawJ of snapshot.journeys as Array<Record<string, unknown>>) {
        const jId = String(rawJ.id ?? '');
        if (!jId) continue;
        const [existingJ] = await db.select().from(journeys).where(eq(journeys.id, jId));
        const clientVer = Number(rawJ.version ?? 1);

        if (!existingJ) {
          await db.insert(journeys).values({
            id: jId,
            ownerUserId: user.userId,
            name: String(rawJ.name ?? 'Journey'),
            tripType: String(rawJ.tripType ?? 'vacation'),
            customTripType: rawJ.customTripType ? String(rawJ.customTripType) : null,
            description: rawJ.description ? String(rawJ.description) : null,
            startAt: rawJ.startAt ? new Date(String(rawJ.startAt)) : new Date(),
            expectedReturnAt: rawJ.expectedReturnAt ? new Date(String(rawJ.expectedReturnAt)) : null,
            status: String(rawJ.status ?? 'planning'),
            notes: rawJ.notes ? String(rawJ.notes) : null,
            expenseTrackingEnabled: rawJ.expenseTrackingEnabled !== false,
            budgetAmount: rawJ.budgetAmount != null ? Number(rawJ.budgetAmount) : null,
            currency: String(rawJ.currency ?? 'INR'),
            version: clientVer,
            deletedAt: rawJ.deletedAt ? new Date(String(rawJ.deletedAt)) : null,
          });
        } else if (existingJ.ownerUserId === user.userId && clientVer > existingJ.version) {
          await db
            .update(journeys)
            .set({
              name: String(rawJ.name ?? existingJ.name),
              status: String(rawJ.status ?? existingJ.status),
              notes: rawJ.notes != null ? String(rawJ.notes) : existingJ.notes,
              version: clientVer,
              updatedAt: new Date(),
              deletedAt: rawJ.deletedAt ? new Date(String(rawJ.deletedAt)) : existingJ.deletedAt,
            })
            .where(eq(journeys.id, jId));
        }
      }

      // Upsert bags
      for (const rawB of (snapshot.bags ?? []) as Array<Record<string, unknown>>) {
        const bId = String(rawB.id ?? '');
        if (!bId) continue;
        await db
          .insert(bags)
          .values({
            id: bId,
            journeyId: String(rawB.journeyId),
            name: String(rawB.name ?? 'Bag'),
            bagType: String(rawB.bagType ?? 'Backpack'),
            emptyWeightGrams: rawB.emptyWeightGrams != null ? Number(rawB.emptyWeightGrams) : null,
            maxWeightGrams: rawB.maxWeightGrams != null ? Number(rawB.maxWeightGrams) : null,
            isCabin: rawB.isCabin !== false,
            ownership: String(rawB.ownership ?? 'owned'),
            status: String(rawB.status ?? 'ok'),
            qrToken: String(rawB.qrToken ?? `TC-BAG-${bId}`),
          })
          .onConflictDoNothing();
      }

      // Upsert journeyItems with conflict detection
      for (const rawI of (snapshot.journeyItems ?? []) as Array<Record<string, unknown>>) {
        const itemId = String(rawI.id ?? '');
        if (!itemId) continue;
        const [existingI] = await db.select().from(journeyItems).where(eq(journeyItems.id, itemId));
        const clientVer = Number(rawI.version ?? 1);

        if (!existingI) {
          await db.insert(journeyItems).values({
            id: itemId,
            journeyId: String(rawI.journeyId),
            name: String(rawI.name ?? 'Item'),
            categoryId: rawI.categoryId ? String(rawI.categoryId) : 'cat_misc',
            unit: String(rawI.unit ?? 'pieces'),
            itemType: String(rawI.itemType ?? 'reusable'),
            priority: String(rawI.priority ?? 'normal'),
            source: String(rawI.source ?? 'home'),
            returnRequirement: String(rawI.returnRequirement ?? 'must_return'),
            ownerType: String(rawI.ownerType ?? 'self'),
            ownerName: rawI.ownerName ? String(rawI.ownerName) : null,
            isLastMinute: Boolean(rawI.isLastMinute),
            plannedQty: Number(rawI.plannedQty ?? 1),
            packedOutboundQty: Number(rawI.packedOutboundQty ?? 0),
            acquiredQty: Number(rawI.acquiredQty ?? 0),
            consumedQty: Number(rawI.consumedQty ?? 0),
            discardedQty: Number(rawI.discardedQty ?? 0),
            giftedQty: Number(rawI.giftedQty ?? 0),
            leftBehindQty: Number(rawI.leftBehindQty ?? 0),
            returnedToOwnerQty: Number(rawI.returnedToOwnerQty ?? 0),
            lostQty: Number(rawI.lostQty ?? 0),
            damagedQty: Number(rawI.damagedQty ?? 0),
            lentQty: Number(rawI.lentQty ?? 0),
            packedReturnQty: Number(rawI.packedReturnQty ?? 0),
            verifiedHomeQty: Number(rawI.verifiedHomeQty ?? 0),
            version: clientVer,
          });
        } else if (existingI.deletedAt && !rawI.deletedAt && clientVer > existingI.version) {
          conflicts.push({
            id: crypto.randomUUID(),
            entityType: 'journey_item',
            entityId: itemId,
            title: existingI.name,
            local: rawI,
            remote: existingI,
            reason: 'Item was deleted on another device while modified offline.',
          });
        } else if (clientVer > existingI.version) {
          await db
            .update(journeyItems)
            .set({
              name: String(rawI.name ?? existingI.name),
              plannedQty: Number(rawI.plannedQty ?? existingI.plannedQty),
              packedOutboundQty: Number(rawI.packedOutboundQty ?? existingI.packedOutboundQty),
              acquiredQty: Number(rawI.acquiredQty ?? existingI.acquiredQty),
              consumedQty: Number(rawI.consumedQty ?? existingI.consumedQty),
              discardedQty: Number(rawI.discardedQty ?? existingI.discardedQty),
              giftedQty: Number(rawI.giftedQty ?? existingI.giftedQty),
              leftBehindQty: Number(rawI.leftBehindQty ?? existingI.leftBehindQty),
              returnedToOwnerQty: Number(rawI.returnedToOwnerQty ?? existingI.returnedToOwnerQty),
              lostQty: Number(rawI.lostQty ?? existingI.lostQty),
              damagedQty: Number(rawI.damagedQty ?? existingI.damagedQty),
              lentQty: Number(rawI.lentQty ?? existingI.lentQty),
              packedReturnQty: Number(rawI.packedReturnQty ?? existingI.packedReturnQty),
              verifiedHomeQty: Number(rawI.verifiedHomeQty ?? existingI.verifiedHomeQty),
              version: clientVer,
              updatedAt: new Date(),
            })
            .where(eq(journeyItems.id, itemId));
        }
      }

      // Idempotent inventoryEvents append
      for (const rawEv of (snapshot.inventoryEvents ?? []) as Array<Record<string, unknown>>) {
        const idem = String(rawEv.idempotencyKey ?? '');
        if (!idem) continue;
        await db
          .insert(inventoryEvents)
          .values({
            id: String(rawEv.id ?? crypto.randomUUID()),
            journeyId: String(rawEv.journeyId),
            journeyItemId: String(rawEv.journeyItemId),
            eventType: String(rawEv.eventType ?? 'event'),
            quantityDelta: Number(rawEv.quantityDelta ?? 0),
            note: rawEv.note ? String(rawEv.note) : null,
            idempotencyKey: idem,
            isReversed: Boolean(rawEv.isReversed),
          })
          .onConflictDoNothing();
      }
    }

    // 3. Build authoritative remoteSnapshot for the mobile client
    const memberships = await db
      .select({ journeyId: tripMemberships.journeyId })
      .from(tripMemberships)
      .where(eq(tripMemberships.userId, user.userId));
    const sharedIds = memberships.map((m) => m.journeyId);

    const userJourneys = await db
      .select()
      .from(journeys)
      .where(
        and(
          isNull(journeys.deletedAt),
          sharedIds.length > 0
            ? or(eq(journeys.ownerUserId, user.userId), inArray(journeys.id, sharedIds))
            : eq(journeys.ownerUserId, user.userId),
        ),
      );

    const jIds = userJourneys.map((j) => j.id);
    const [dests, comps, bagRows, items, cpRows, shopRows, taskRows, expRows, borRows, evRows] =
      jIds.length > 0
        ? await Promise.all([
            db.select().from(journeyDestinations).where(inArray(journeyDestinations.journeyId, jIds)),
            db.select().from(travelCompanions).where(inArray(travelCompanions.journeyId, jIds)),
            db.select().from(bags).where(inArray(bags.journeyId, jIds)),
            db.select().from(journeyItems).where(inArray(journeyItems.journeyId, jIds)),
            db.select().from(checkpoints).where(inArray(checkpoints.journeyId, jIds)),
            db.select().from(shoppingItems).where(inArray(shoppingItems.journeyId, jIds)),
            db.select().from(journeyTasks).where(inArray(journeyTasks.journeyId, jIds)),
            db.select().from(expenses).where(inArray(expenses.journeyId, jIds)),
            db.select().from(borrowRecords).where(inArray(borrowRecords.journeyId, jIds)),
            db.select().from(inventoryEvents).where(inArray(inventoryEvents.journeyId, jIds)),
          ])
        : [[], [], [], [], [], [], [], [], [], []];

    const bagIds = bagRows.map((b) => b.id);
    const compRows = bagIds.length > 0 ? await db.select().from(compartments).where(inArray(compartments.bagId, bagIds)) : [];
    const itemIds = items.map((i) => i.id);
    const allocRows = itemIds.length > 0 ? await db.select().from(itemAllocations).where(inArray(itemAllocations.journeyItemId, itemIds)) : [];
    const cpIds = cpRows.map((c) => c.id);
    const verifRows = cpIds.length > 0 ? await db.select().from(checkpointVerifications).where(inArray(checkpointVerifications.checkpointId, cpIds)) : [];

    return NextResponse.json({
      nextCursor: new Date().toISOString(),
      conflicts,
      remoteSnapshot: {
        app: 'TravelChecklist',
        schemaVersion: 1,
        exportedAt: new Date().toISOString(),
        journeys: userJourneys,
        destinations: dests,
        companions: comps,
        bags: bagRows,
        compartments: compRows,
        journeyItems: items,
        itemAllocations: allocRows,
        inventoryEvents: evRows,
        checkpoints: cpRows,
        checkpointVerifications: verifRows,
        shoppingItems: shopRows,
        journeyTasks: taskRows,
        expenses: expRows,
        borrowRecords: borRows,
      },
    });
  } catch (err) {
    return NextResponse.json(
      { error: err instanceof Error ? err.message : 'Sync error' },
      { status: 500 },
    );
  }
}
