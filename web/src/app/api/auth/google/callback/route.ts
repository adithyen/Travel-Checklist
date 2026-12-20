import crypto from 'node:crypto';
import { NextRequest, NextResponse } from 'next/server';
import { eq } from 'drizzle-orm';
import { jwtVerify } from 'jose';
import { db, users } from '@/db';
import { SESSION_COOKIE, signAuthToken } from '@/lib/auth';

function getStateSecret(): Uint8Array {
  const raw =
    process.env.JWT_SECRET ||
    process.env.AUTH_SECRET ||
    'dev-only-travel-checklist-secret-change-in-prod';
  return new TextEncoder().encode(raw);
}

export async function GET(req: NextRequest) {
  const code = req.nextUrl.searchParams.get('code');
  const stateToken = req.nextUrl.searchParams.get('state');
  const errorParam = req.nextUrl.searchParams.get('error');

  if (errorParam) {
    return NextResponse.redirect(new URL(`/?auth_error=${encodeURIComponent(errorParam)}`, req.url));
  }
  if (!code || !stateToken) {
    return NextResponse.redirect(new URL('/?auth_error=missing_code', req.url));
  }

  let platform = 'web';
  try {
    const { payload } = await jwtVerify(stateToken, getStateSecret());
    if (payload.platform === 'mobile') platform = 'mobile';
  } catch {
    return NextResponse.redirect(new URL('/?auth_error=invalid_state', req.url));
  }

  const clientId = process.env.GOOGLE_CLIENT_ID;
  const clientSecret = process.env.GOOGLE_CLIENT_SECRET;
  if (!clientId || !clientSecret) {
    return NextResponse.json({ error: 'Google OAuth credentials missing.' }, { status: 500 });
  }

  const redirectUri = `${req.nextUrl.origin}/api/auth/google/callback`;
  const tokenRes = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      code,
      client_id: clientId,
      client_secret: clientSecret,
      redirect_uri: redirectUri,
      grant_type: 'authorization_code',
    }),
  });

  if (!tokenRes.ok) {
    return NextResponse.redirect(new URL('/?auth_error=token_exchange_failed', req.url));
  }
  const tokenData = (await tokenRes.json()) as { access_token?: string };
  if (!tokenData.access_token) {
    return NextResponse.redirect(new URL('/?auth_error=no_access_token', req.url));
  }

  const profileRes = await fetch('https://openidconnect.googleapis.com/v1/userinfo', {
    headers: { Authorization: `Bearer ${tokenData.access_token}` },
  });
  if (!profileRes.ok) {
    return NextResponse.redirect(new URL('/?auth_error=userinfo_failed', req.url));
  }

  const profile = (await profileRes.json()) as {
    sub: string;
    email?: string;
    email_verified?: boolean;
    name?: string;
    picture?: string;
  };

  if (!profile.email || !profile.email_verified) {
    return NextResponse.redirect(new URL('/?auth_error=email_not_verified', req.url));
  }

  const email = profile.email.trim().toLowerCase();
  const displayName = (profile.name ?? email.split('@')[0] ?? 'Traveler').trim();

  let [user] = await db.select().from(users).where(eq(users.googleSub, profile.sub));
  if (!user) {
    [user] = await db.select().from(users).where(eq(users.email, email));
  }

  if (!user) {
    const id = crypto.randomUUID();
    const e2eeSalt = crypto.randomBytes(16).toString('base64');
    await db.insert(users).values({
      id,
      email,
      name: displayName,
      googleSub: profile.sub,
      avatarUrl: profile.picture ?? null,
      e2eeSalt,
    });
    [user] = await db.select().from(users).where(eq(users.id, id));
  } else {
    await db
      .update(users)
      .set({
        googleSub: user.googleSub ?? profile.sub,
        avatarUrl: profile.picture ?? user.avatarUrl,
        e2eeSalt: user.e2eeSalt ?? crypto.randomBytes(16).toString('base64'),
        updatedAt: new Date(),
      })
      .where(eq(users.id, user.id));
    [user] = await db.select().from(users).where(eq(users.id, user.id));
  }

  const appToken = await signAuthToken({
    userId: user.id,
    email: user.email,
    name: user.name,
  });

  if (platform === 'mobile') {
    const mobileParams = new URLSearchParams({
      token: appToken,
      email: user.email,
      name: user.name,
    });
    return NextResponse.redirect(`repack://auth?${mobileParams.toString()}`);
  }

  const res = NextResponse.redirect(new URL('/', req.url));
  res.cookies.set(SESSION_COOKIE, appToken, {
    httpOnly: true,
    sameSite: 'lax',
    secure: process.env.NODE_ENV === 'production',
    path: '/',
    maxAge: 60 * 60 * 24 * 30,
  });
  return res;
}
