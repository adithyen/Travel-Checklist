import crypto from 'node:crypto';
import { NextRequest, NextResponse } from 'next/server';
import { eq } from 'drizzle-orm';
import { db, encryptedVaults, users } from '@/db';
import { getAuthenticatedUser } from '@/lib/auth';

/**
 * Zero-Knowledge E2EE Vault Endpoint.
 * Stores ONLY client-encrypted AES-256-GCM ciphertext (`iv`, `ciphertext`) + PBKDF2 salt & encrypted key verifier.
 * The server operator NEVER receives the encryption passphrase, raw AES key, or plaintext travel data.
 */
export async function GET(req: NextRequest) {
  const auth = await getAuthenticatedUser(req);
  if (!auth) return NextResponse.json({ error: 'Unauthorized' }, { status: 401 });

  const [user] = await db
    .select({
      id: users.id,
      email: users.email,
      name: users.name,
      e2eeSalt: users.e2eeSalt,
      e2eeVerifier: users.e2eeVerifier,
    })
    .from(users)
    .where(eq(users.id, auth.userId));

  if (!user) return NextResponse.json({ error: 'User not found' }, { status: 404 });

  // Ensure user always has a PBKDF2 salt
  let salt = user.e2eeSalt;
  if (!salt) {
    salt = crypto.randomBytes(16).toString('base64');
    await db.update(users).set({ e2eeSalt: salt }).where(eq(users.id, user.id));
  }

  const [vault] = await db
    .select()
    .from(encryptedVaults)
    .where(eq(encryptedVaults.userId, user.id));

  return NextResponse.json({
    e2eeSalt: salt,
    e2eeVerifier: user.e2eeVerifier,
    vault: vault
      ? {
          iv: vault.iv,
          ciphertext: vault.ciphertext,
          alg: vault.alg,
          kdf: vault.kdf,
          version: vault.version,
          updatedAt: vault.updatedAt,
        }
      : null,
  });
}

export async function PUT(req: NextRequest) {
  const auth = await getAuthenticatedUser(req);
  if (!auth) return NextResponse.json({ error: 'Unauthorized' }, { status: 401 });

  const body = (await req.json()) as {
    iv?: string;
    ciphertext?: string;
    e2eeVerifier?: string;
    e2eeSalt?: string;
    expectedVersion?: number;
  };

  if (!body.iv || !body.ciphertext) {
    return NextResponse.json({ error: 'Encrypted iv and ciphertext are required.' }, { status: 400 });
  }

  // Reject any attempt to store unencrypted JSON objects as ciphertext
  if (body.ciphertext.trim().startsWith('{') || body.ciphertext.trim().startsWith('[')) {
    return NextResponse.json(
      { error: 'Plaintext JSON rejected. Client-side AES-256-GCM ciphertext is required.' },
      { status: 400 },
    );
  }

  if (body.e2eeVerifier || body.e2eeSalt) {
    const [existingUser] = await db.select().from(users).where(eq(users.id, auth.userId));
    await db
      .update(users)
      .set({
        e2eeSalt: body.e2eeSalt ?? existingUser?.e2eeSalt,
        e2eeVerifier: body.e2eeVerifier ?? existingUser?.e2eeVerifier,
        updatedAt: new Date(),
      })
      .where(eq(users.id, auth.userId));
  }

  const [existing] = await db
    .select()
    .from(encryptedVaults)
    .where(eq(encryptedVaults.userId, auth.userId));

  const now = new Date();
  if (!existing) {
    await db.insert(encryptedVaults).values({
      id: crypto.randomUUID(),
      userId: auth.userId,
      iv: body.iv,
      ciphertext: body.ciphertext,
      version: 1,
      updatedAt: now,
    });
    return NextResponse.json({ version: 1, updatedAt: now });
  }

  if (body.expectedVersion != null && existing.version > body.expectedVersion) {
    return NextResponse.json(
      {
        error: 'Vault version conflict. Pull and merge the latest encrypted vault first.',
        serverVersion: existing.version,
        vault: existing,
      },
      { status: 409 },
    );
  }

  const nextVersion = existing.version + 1;
  await db
    .update(encryptedVaults)
    .set({
      iv: body.iv,
      ciphertext: body.ciphertext,
      version: nextVersion,
      updatedAt: now,
    })
    .where(eq(encryptedVaults.userId, auth.userId));

  return NextResponse.json({ version: nextVersion, updatedAt: now });
}
