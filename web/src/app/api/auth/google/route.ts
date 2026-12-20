import crypto from 'node:crypto';
import { NextRequest, NextResponse } from 'next/server';
import { SignJWT } from 'jose';

function getStateSecret(): Uint8Array {
  const raw =
    process.env.JWT_SECRET ||
    process.env.AUTH_SECRET ||
    'dev-only-travel-checklist-secret-change-in-prod';
  return new TextEncoder().encode(raw);
}

export async function GET(req: NextRequest) {
  const clientId = process.env.GOOGLE_CLIENT_ID;
  if (!clientId) {
    return NextResponse.json(
      { error: 'Google OAuth is not configured on this server (missing GOOGLE_CLIENT_ID).' },
      { status: 500 },
    );
  }

  const platform = req.nextUrl.searchParams.get('platform') === 'mobile' ? 'mobile' : 'web';
  const origin = req.nextUrl.origin;
  const redirectUri = `${origin}/api/auth/google/callback`;

  const state = await new SignJWT({
    platform,
    nonce: crypto.randomUUID(),
  })
    .setProtectedHeader({ alg: 'HS256' })
    .setIssuedAt()
    .setExpirationTime('10m')
    .sign(getStateSecret());

  const params = new URLSearchParams({
    client_id: clientId,
    redirect_uri: redirectUri,
    response_type: 'code',
    scope: 'openid email profile',
    prompt: 'select_account',
    state,
  });

  return NextResponse.redirect(`https://accounts.google.com/o/oauth2/v2/auth?${params.toString()}`);
}
