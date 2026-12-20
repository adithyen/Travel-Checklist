import { and, eq, isNull } from 'drizzle-orm';
import { db, journeys, tripMemberships } from '@/db';

export type TripRole = 'owner' | 'admin' | 'contributor' | 'viewer';

export async function getUserRoleForJourney(
  userId: string,
  journeyId: string,
): Promise<TripRole | null> {
  const [journey] = await db
    .select({ id: journeys.id, ownerUserId: journeys.ownerUserId })
    .from(journeys)
    .where(and(eq(journeys.id, journeyId), isNull(journeys.deletedAt)));

  if (!journey) return null;
  if (journey.ownerUserId === userId) return 'owner';

  const [membership] = await db
    .select({ role: tripMemberships.role })
    .from(tripMemberships)
    .where(and(eq(tripMemberships.journeyId, journeyId), eq(tripMemberships.userId, userId)));

  if (!membership) return null;
  return membership.role as TripRole;
}

export function canWriteJourney(role: TripRole | null): boolean {
  return role === 'owner' || role === 'admin' || role === 'contributor';
}

export function canAdminJourney(role: TripRole | null): boolean {
  return role === 'owner' || role === 'admin';
}
