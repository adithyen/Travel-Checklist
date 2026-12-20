import crypto from 'node:crypto';
import { NextRequest, NextResponse } from 'next/server';
import { and, eq, isNull } from 'drizzle-orm';
import {
  bags,
  checkpoints,
  checkpointVerifications,
  db,
  expenses,
  itemAllocations,
  journeyItems,
  journeys,
  journeyTasks,
  shoppingItems,
  tripInvitations,
} from '@/db';
import { getAuthenticatedUser } from '@/lib/auth';
import { computeInventory } from '@/lib/inventory';
import { canAdminJourney, canWriteJourney, getUserRoleForJourney } from '@/lib/rbac';

export async function POST(
  req: NextRequest,
  context: { params: Promise<{ id: string }> },
) {
  const user = await getAuthenticatedUser(req);
  if (!user) return NextResponse.json({ error: 'Unauthorized' }, { status: 401 });

  const { id: journeyId } = await context.params;
  const role = await getUserRoleForJourney(user.userId, journeyId);
  const body = await req.json();
  const moduleType = String(body.module ?? '');

  if (moduleType === 'invite') {
    if (!canAdminJourney(role)) {
      return NextResponse.json({ error: 'Only owners or admins can invite collaborators.' }, { status: 403 });
    }
    const token = crypto.randomBytes(20).toString('hex');
    const inviteRole = ['admin', 'contributor', 'viewer'].includes(body.role) ? body.role : 'contributor';
    const expiresAt = new Date(Date.now() + 7 * 24 * 60 * 60 * 1000);
    await db.insert(tripInvitations).values({
      id: crypto.randomUUID(),
      journeyId,
      token,
      role: inviteRole,
      email: body.email ? String(body.email).trim().toLowerCase() : null,
      invitedByUserId: user.userId,
      expiresAt,
    });
    await db.update(journeys).set({ isShared: true, updatedAt: new Date() }).where(eq(journeys.id, journeyId));
    return NextResponse.json({ token, expiresAt }, { status: 201 });
  }

  if (!canWriteJourney(role)) return NextResponse.json({ error: 'Forbidden' }, { status: 403 });

  if (moduleType === 'bag') {
    const id = crypto.randomUUID();
    await db.insert(bags).values({
      id,
      journeyId,
      name: String(body.name ?? 'Bag'),
      bagType: String(body.bagType ?? 'Backpack'),
      emptyWeightGrams: body.emptyWeightGrams != null ? Number(body.emptyWeightGrams) : null,
      maxWeightGrams: body.maxWeightGrams != null ? Number(body.maxWeightGrams) : null,
      isCabin: body.isCabin !== false,
      qrToken: `TC-BAG-${id}`,
    });
    return NextResponse.json({ id }, { status: 201 });
  }

  if (moduleType === 'allocate_bag') {
    const itemId = String(body.itemId ?? '');
    const bagId = String(body.bagId ?? '');
    const qty = Math.max(0.001, Number(body.quantity ?? 1));
    await db
      .update(itemAllocations)
      .set({ deletedAt: new Date(), updatedAt: new Date() })
      .where(and(eq(itemAllocations.journeyItemId, itemId), eq(itemAllocations.bagId, bagId)));
    await db.insert(itemAllocations).values({
      id: crypto.randomUUID(),
      journeyItemId: itemId,
      bagId,
      quantity: qty,
    });
    return NextResponse.json({ ok: true });
  }

  if (moduleType === 'checkpoint') {
    const cpId = crypto.randomUUID();
    const items = await db
      .select()
      .from(journeyItems)
      .where(and(eq(journeyItems.journeyId, journeyId), isNull(journeyItems.deletedAt)));
    const active = items.filter((i) => computeInventory(i).availableActiveQty > 1e-6);

    await db.insert(checkpoints).values({
      id: cpId,
      journeyId,
      name: String(body.name ?? 'Checkpoint'),
      location: body.location ? String(body.location) : null,
      totalExpectedItemsSnapshot: active.length,
      verifiedItemsSnapshot: 0,
      missingItemsSnapshot: 0,
    });

    for (const item of active) {
      await db.insert(checkpointVerifications).values({
        id: crypto.randomUUID(),
        checkpointId: cpId,
        journeyItemId: item.id,
        itemNameSnapshot: item.name,
        expectedQtySnapshot: computeInventory(item).availableActiveQty,
        status: 'pending',
      });
    }
    return NextResponse.json({ id: cpId }, { status: 201 });
  }

  if (moduleType === 'checkpoint_verify') {
    const verificationId = String(body.verificationId ?? '');
    const status = String(body.status ?? 'verified');
    const [v] = await db
      .select()
      .from(checkpointVerifications)
      .where(eq(checkpointVerifications.id, verificationId));
    if (!v) return NextResponse.json({ error: 'Not found' }, { status: 404 });

    await db
      .update(checkpointVerifications)
      .set({
        status,
        verifiedQty: status === 'verified' ? v.expectedQtySnapshot : 0,
        verifiedAt: status === 'pending' ? null : new Date(),
        updatedAt: new Date(),
      })
      .where(eq(checkpointVerifications.id, verificationId));

    const all = await db
      .select()
      .from(checkpointVerifications)
      .where(and(eq(checkpointVerifications.checkpointId, v.checkpointId), isNull(checkpointVerifications.deletedAt)));
    await db
      .update(checkpoints)
      .set({
        totalExpectedItemsSnapshot: all.length,
        verifiedItemsSnapshot: all.filter((x) => x.status === 'verified').length,
        missingItemsSnapshot: all.filter((x) => x.status === 'missing').length,
        completedAt: body.completeCheckpoint ? new Date() : undefined,
        updatedAt: new Date(),
      })
      .where(eq(checkpoints.id, v.checkpointId));

    return NextResponse.json({ ok: true });
  }

  if (moduleType === 'shopping') {
    const id = crypto.randomUUID();
    await db.insert(shoppingItems).values({
      id,
      journeyId,
      name: String(body.name ?? ''),
      quantity: Math.max(0.001, Number(body.quantity ?? 1)),
      unit: String(body.unit ?? 'pieces'),
      estimatedPrice: body.estimatedPrice != null ? Number(body.estimatedPrice) : null,
      currency: String(body.currency ?? 'INR'),
    });
    return NextResponse.json({ id }, { status: 201 });
  }

  if (moduleType === 'shopping_purchase') {
    const shoppingItemId = String(body.shoppingItemId ?? '');
    const [s] = await db.select().from(shoppingItems).where(eq(shoppingItems.id, shoppingItemId));
    if (!s) return NextResponse.json({ error: 'Not found' }, { status: 404 });

    let linkedItemId = s.linkedJourneyItemId;
    if (body.moveToPacking && !s.movedToPacking && !linkedItemId) {
      linkedItemId = crypto.randomUUID();
      await db.insert(journeyItems).values({
        id: linkedItemId,
        journeyId,
        name: s.name,
        categoryId: s.categoryId ?? 'cat_misc',
        unit: s.unit,
        source: 'home',
        plannedQty: s.quantity,
      });
    }
    await db
      .update(shoppingItems)
      .set({
        isPurchased: true,
        movedToPacking: Boolean(body.moveToPacking || s.movedToPacking),
        linkedJourneyItemId: linkedItemId,
        updatedAt: new Date(),
      })
      .where(eq(shoppingItems.id, s.id));

    return NextResponse.json({ ok: true });
  }

  if (moduleType === 'task') {
    const id = crypto.randomUUID();
    await db.insert(journeyTasks).values({
      id,
      journeyId,
      title: String(body.title ?? ''),
      phase: String(body.phase ?? 'pre_departure'),
    });
    return NextResponse.json({ id }, { status: 201 });
  }

  if (moduleType === 'task_toggle') {
    const taskId = String(body.taskId ?? '');
    const [t] = await db.select().from(journeyTasks).where(eq(journeyTasks.id, taskId));
    if (!t) return NextResponse.json({ error: 'Not found' }, { status: 404 });
    await db
      .update(journeyTasks)
      .set({
        isCompleted: !t.isCompleted,
        completedAt: !t.isCompleted ? new Date() : null,
        updatedAt: new Date(),
      })
      .where(eq(journeyTasks.id, taskId));
    return NextResponse.json({ ok: true });
  }

  if (moduleType === 'expense') {
    const id = crypto.randomUUID();
    await db.insert(expenses).values({
      id,
      journeyId,
      title: String(body.title ?? 'Expense'),
      category: String(body.category ?? 'Shopping'),
      phase: String(body.phase ?? 'during_travel'),
      amount: Number(body.amount ?? 0),
      currency: String(body.currency ?? 'INR'),
    });
    return NextResponse.json({ id }, { status: 201 });
  }

  return NextResponse.json({ error: 'Unsupported module action' }, { status: 400 });
}
