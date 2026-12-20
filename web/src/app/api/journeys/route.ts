import crypto from 'node:crypto';
import { NextRequest, NextResponse } from 'next/server';
import { and, desc, eq, inArray, isNull, or } from 'drizzle-orm';
import {
  db,
  journeyDestinations,
  journeyItems,
  journeys,
  travelCompanions,
  tripMemberships,
} from '@/db';
import { getAuthenticatedUser } from '@/lib/auth';

export async function GET(req: NextRequest) {
  const user = await getAuthenticatedUser(req);
  if (!user) {
    return NextResponse.json({ error: 'Unauthorized' }, { status: 401 });
  }

  const memberships = await db
    .select({ journeyId: tripMemberships.journeyId, role: tripMemberships.role })
    .from(tripMemberships)
    .where(eq(tripMemberships.userId, user.userId));

  const sharedIds = memberships.map((m) => m.journeyId);
  const rows = await db
    .select()
    .from(journeys)
    .where(
      and(
        isNull(journeys.deletedAt),
        sharedIds.length > 0
          ? or(eq(journeys.ownerUserId, user.userId), inArray(journeys.id, sharedIds))
          : eq(journeys.ownerUserId, user.userId),
      ),
    )
    .orderBy(desc(journeys.startAt));

  const journeyIds = rows.map((r) => r.id);
  const items =
    journeyIds.length > 0
      ? await db
          .select({
            journeyId: journeyItems.journeyId,
            source: journeyItems.source,
            plannedQty: journeyItems.plannedQty,
            packedOutboundQty: journeyItems.packedOutboundQty,
            acquiredQty: journeyItems.acquiredQty,
            verifiedHomeQty: journeyItems.verifiedHomeQty,
          })
          .from(journeyItems)
          .where(and(inArray(journeyItems.journeyId, journeyIds), isNull(journeyItems.deletedAt)))
      : [];

  const roleByJourney = new Map(memberships.map((m) => [m.journeyId, m.role]));
  const enriched = rows.map((j) => {
    const jItems = items.filter((i) => i.journeyId === j.id);
    const homeItems = jItems.filter((i) => i.source === 'home');
    const packedCount = homeItems.filter((i) => i.packedOutboundQty >= i.plannedQty && i.plannedQty > 0).length;
    const acquiredCount = jItems.filter((i) => i.acquiredQty > 0).length;
    return {
      ...j,
      role: j.ownerUserId === user.userId ? 'owner' : (roleByJourney.get(j.id) ?? 'viewer'),
      stats: {
        homeCount: homeItems.length,
        packedCount,
        acquiredCount,
      },
    };
  });

  return NextResponse.json({ journeys: enriched });
}

export async function POST(req: NextRequest) {
  const user = await getAuthenticatedUser(req);
  if (!user) {
    return NextResponse.json({ error: 'Unauthorized' }, { status: 401 });
  }

  try {
    const body = await req.json();
    const id = typeof body.id === 'string' && body.id ? body.id : crypto.randomUUID();
    const name = String(body.name ?? '').trim();
    if (!name) {
      return NextResponse.json({ error: 'Journey name is required.' }, { status: 400 });
    }

    const startAt = body.startAt ? new Date(body.startAt) : new Date();
    const expectedReturnAt = body.expectedReturnAt ? new Date(body.expectedReturnAt) : null;

    await db.insert(journeys).values({
      id,
      ownerUserId: user.userId,
      name,
      tripType: String(body.tripType ?? 'vacation'),
      customTripType: body.customTripType ? String(body.customTripType) : null,
      description: body.description ? String(body.description) : null,
      startAt,
      expectedReturnAt,
      status: String(body.status ?? 'upcoming'),
      notes: body.notes ? String(body.notes) : null,
      expenseTrackingEnabled: body.expenseTrackingEnabled !== false,
      budgetAmount: body.budgetAmount != null ? Number(body.budgetAmount) : null,
      currency: String(body.currency ?? 'INR'),
    });

    const dests = Array.isArray(body.destinations) ? body.destinations : [];
    for (let i = 0; i < dests.length; i++) {
      const d = String(dests[i]).trim();
      if (!d) continue;
      await db.insert(journeyDestinations).values({
        id: crypto.randomUUID(),
        journeyId: id,
        name: d,
        sortOrder: i,
      });
    }

    const comps = Array.isArray(body.companions) ? body.companions : [];
    for (const c of comps) {
      const compName = String(c).trim();
      if (!compName) continue;
      await db.insert(travelCompanions).values({
        id: crypto.randomUUID(),
        journeyId: id,
        name: compName,
      });
    }

    const [created] = await db.select().from(journeys).where(eq(journeys.id, id));
    return NextResponse.json({ journey: created }, { status: 201 });
  } catch (err) {
    return NextResponse.json(
      { error: err instanceof Error ? err.message : 'Failed to create journey' },
      { status: 500 },
    );
  }
}
