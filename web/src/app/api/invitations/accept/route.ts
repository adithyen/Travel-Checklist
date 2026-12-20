import crypto from 'node:crypto';
import { NextRequest, NextResponse } from 'next/server';
import { and, eq } from 'drizzle-orm';
import { db, tripInvitations, tripMemberships } from '@/db';
import { getAuthenticatedUser } from '@/lib/auth';

export async function POST(req: NextRequest) {
  const user = await getAuthenticatedUser(req);
  if (!user) return NextResponse.json({ error: 'Sign in required to accept trip invite.' }, { status: 401 });

  const body = await req.json();
  const token = String(body.token ?? '').trim();
  if (!token) return NextResponse.json({ error: 'Invitation token is required.' }, { status: 400 });

  const [invite] = await db.select().from(tripInvitations).where(eq(tripInvitations.token, token));
  if (!invite) return NextResponse.json({ error: 'Invalid invitation token.' }, { status: 404 });
  if (invite.expiresAt < new Date()) {
    return NextResponse.json({ error: 'This invitation link has expired.' }, { status: 410 });
  }
  if (invite.email && invite.email !== user.email.toLowerCase()) {
    return NextResponse.json({ error: 'This invitation is restricted to a different email.' }, { status: 403 });
  }

  const existing = await db
    .select()
    .from(tripMemberships)
    .where(and(eq(tripMemberships.journeyId, invite.journeyId), eq(tripMemberships.userId, user.userId)));

  if (existing.length === 0) {
    await db.insert(tripMemberships).values({
      id: crypto.randomUUID(),
      journeyId: invite.journeyId,
      userId: user.userId,
      role: invite.role,
    });
  }

  await db
    .update(tripInvitations)
    .set({ acceptedByUserId: user.userId, acceptedAt: new Date() })
    .where(eq(tripInvitations.id, invite.id));

  return NextResponse.json({ journeyId: invite.journeyId, role: invite.role });
}
