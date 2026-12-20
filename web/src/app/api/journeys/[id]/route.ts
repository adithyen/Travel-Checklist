import { NextRequest, NextResponse } from 'next/server';
import { and, asc, desc, eq, inArray, isNull } from 'drizzle-orm';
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
  travelCompanions,
  tripMemberships,
  users,
} from '@/db';
import { getAuthenticatedUser } from '@/lib/auth';
import { canAdminJourney, canWriteJourney, getUserRoleForJourney } from '@/lib/rbac';

export async function GET(
  req: NextRequest,
  context: { params: Promise<{ id: string }> },
) {
  const user = await getAuthenticatedUser(req);
  if (!user) return NextResponse.json({ error: 'Unauthorized' }, { status: 401 });

  const { id } = await context.params;
  const role = await getUserRoleForJourney(user.userId, id);
  if (!role) return NextResponse.json({ error: 'Not found or forbidden' }, { status: 404 });

  const [journey] = await db.select().from(journeys).where(eq(journeys.id, id));
  const [
    destinations,
    companions,
    bagRows,
    items,
    checkpointRows,
    shopping,
    tasks,
    expenseRows,
    borrows,
    events,
    memberships,
  ] = await Promise.all([
    db.select().from(journeyDestinations).where(and(eq(journeyDestinations.journeyId, id), isNull(journeyDestinations.deletedAt))).orderBy(asc(journeyDestinations.sortOrder)),
    db.select().from(travelCompanions).where(and(eq(travelCompanions.journeyId, id), isNull(travelCompanions.deletedAt))),
    db.select().from(bags).where(and(eq(bags.journeyId, id), isNull(bags.deletedAt))).orderBy(asc(bags.sortOrder)),
    db.select().from(journeyItems).where(and(eq(journeyItems.journeyId, id), isNull(journeyItems.deletedAt))).orderBy(asc(journeyItems.sortOrder), asc(journeyItems.createdAt)),
    db.select().from(checkpoints).where(and(eq(checkpoints.journeyId, id), isNull(checkpoints.deletedAt))).orderBy(asc(checkpoints.sortOrder)),
    db.select().from(shoppingItems).where(and(eq(shoppingItems.journeyId, id), isNull(shoppingItems.deletedAt))),
    db.select().from(journeyTasks).where(and(eq(journeyTasks.journeyId, id), isNull(journeyTasks.deletedAt))),
    db.select().from(expenses).where(and(eq(expenses.journeyId, id), isNull(expenses.deletedAt))).orderBy(desc(expenses.spentAt)),
    db.select().from(borrowRecords).where(and(eq(borrowRecords.journeyId, id), isNull(borrowRecords.deletedAt))),
    db.select().from(inventoryEvents).where(eq(inventoryEvents.journeyId, id)).orderBy(desc(inventoryEvents.occurredAt)).limit(100),
    db
      .select({
        id: tripMemberships.id,
        userId: tripMemberships.userId,
        role: tripMemberships.role,
        name: users.name,
        email: users.email,
      })
      .from(tripMemberships)
      .innerJoin(users, eq(users.id, tripMemberships.userId))
      .where(eq(tripMemberships.journeyId, id)),
  ]);

  const bagIds = bagRows.map((b) => b.id);
  const compartmentRows =
    bagIds.length > 0
      ? await db.select().from(compartments).where(and(inArray(compartments.bagId, bagIds), isNull(compartments.deletedAt)))
      : [];
  const itemIds = items.map((i) => i.id);
  const allocations =
    itemIds.length > 0
      ? await db.select().from(itemAllocations).where(and(inArray(itemAllocations.journeyItemId, itemIds), isNull(itemAllocations.deletedAt)))
      : [];
  const cpIds = checkpointRows.map((c) => c.id);
  const verifications =
    cpIds.length > 0
      ? await db.select().from(checkpointVerifications).where(and(inArray(checkpointVerifications.checkpointId, cpIds), isNull(checkpointVerifications.deletedAt)))
      : [];

  return NextResponse.json({
    role,
    journey,
    destinations,
    companions,
    bags: bagRows,
    compartments: compartmentRows,
    items,
    allocations,
    checkpoints: checkpointRows,
    checkpointVerifications: verifications,
    shoppingItems: shopping,
    tasks,
    expenses: expenseRows,
    borrowRecords: borrows,
    events,
    memberships,
  });
}

export async function PATCH(
  req: NextRequest,
  context: { params: Promise<{ id: string }> },
) {
  const user = await getAuthenticatedUser(req);
  if (!user) return NextResponse.json({ error: 'Unauthorized' }, { status: 401 });

  const { id } = await context.params;
  const role = await getUserRoleForJourney(user.userId, id);
  if (!canWriteJourney(role)) return NextResponse.json({ error: 'Forbidden' }, { status: 403 });

  const body = await req.json();
  const [existing] = await db.select().from(journeys).where(eq(journeys.id, id));
  if (!existing) return NextResponse.json({ error: 'Not found' }, { status: 404 });

  await db
    .update(journeys)
    .set({
      name: body.name != null ? String(body.name) : existing.name,
      status: body.status != null ? String(body.status) : existing.status,
      notes: body.notes !== undefined ? (body.notes ? String(body.notes) : null) : existing.notes,
      isShared: body.isShared !== undefined ? Boolean(body.isShared) : existing.isShared,
      version: existing.version + 1,
      updatedAt: new Date(),
    })
    .where(eq(journeys.id, id));

  const [updated] = await db.select().from(journeys).where(eq(journeys.id, id));
  return NextResponse.json({ journey: updated });
}

export async function DELETE(
  req: NextRequest,
  context: { params: Promise<{ id: string }> },
) {
  const user = await getAuthenticatedUser(req);
  if (!user) return NextResponse.json({ error: 'Unauthorized' }, { status: 401 });

  const { id } = await context.params;
  const role = await getUserRoleForJourney(user.userId, id);
  if (!canAdminJourney(role)) return NextResponse.json({ error: 'Only owner or admin can delete a journey.' }, { status: 403 });

  const now = new Date();
  await db.update(journeys).set({ deletedAt: now, updatedAt: now }).where(eq(journeys.id, id));
  return NextResponse.json({ ok: true });
}
