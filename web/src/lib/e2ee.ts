// Client-side Zero-Knowledge End-to-End Encryption (Web Crypto API)
// Format matches Dart `cryptography` package byte-for-byte:
// - KDF: PBKDF2-HMAC-SHA256, 100,000 iterations, 256-bit key
// - Cipher: AES-256-GCM with 12-byte random IV; ciphertext includes 16-byte GCM tag at end

const VERIFY_PLAINTEXT = 'REPACK_KEY_OK';
const ITERATIONS = 100_000;

function toBase64(bytes: Uint8Array): string {
  let binary = '';
  for (let i = 0; i < bytes.length; i++) {
    binary += String.fromCharCode(bytes[i]);
  }
  return btoa(binary);
}

function fromBase64(b64: string): Uint8Array {
  const binary = atob(b64);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) {
    bytes[i] = binary.charCodeAt(i);
  }
  return bytes;
}

export function generateSaltBase64(): string {
  const salt = new Uint8Array(16);
  crypto.getRandomValues(salt);
  return toBase64(salt);
}

export async function deriveMasterKey(passphrase: string, saltBase64: string): Promise<CryptoKey> {
  const enc = new TextEncoder();
  const baseKey = await crypto.subtle.importKey(
    'raw',
    enc.encode(passphrase),
    'PBKDF2',
    false,
    ['deriveKey'],
  );
  const saltBytes = fromBase64(saltBase64);
  return crypto.subtle.deriveKey(
    {
      name: 'PBKDF2',
      salt: saltBytes.buffer as ArrayBuffer,
      iterations: ITERATIONS,
      hash: 'SHA-256',
    },
    baseKey,
    { name: 'AES-GCM', length: 256 },
    false,
    ['encrypt', 'decrypt'],
  );
}

export async function encryptString(
  plaintext: string,
  key: CryptoKey,
): Promise<{ iv: string; ciphertext: string }> {
  const iv = new Uint8Array(12);
  crypto.getRandomValues(iv);
  const enc = new TextEncoder();
  const cipherBuf = await crypto.subtle.encrypt(
    { name: 'AES-GCM', iv: iv.buffer as ArrayBuffer },
    key,
    enc.encode(plaintext),
  );
  return {
    iv: toBase64(iv),
    ciphertext: toBase64(new Uint8Array(cipherBuf)),
  };
}

export async function decryptString(
  ivBase64: string,
  ciphertextBase64: string,
  key: CryptoKey,
): Promise<string> {
  const iv = fromBase64(ivBase64);
  const cipher = fromBase64(ciphertextBase64);
  const plainBuf = await crypto.subtle.decrypt(
    { name: 'AES-GCM', iv: iv.buffer as ArrayBuffer },
    key,
    cipher.buffer as ArrayBuffer,
  );
  return new TextDecoder().decode(plainBuf);
}

export async function createKeyVerifier(key: CryptoKey): Promise<string> {
  const box = await encryptString(VERIFY_PLAINTEXT, key);
  return JSON.stringify(box);
}

export async function verifyKeyAgainstVerifier(
  key: CryptoKey,
  verifierJson: string,
): Promise<boolean> {
  try {
    const parsed = JSON.parse(verifierJson) as { iv: string; ciphertext: string };
    const decrypted = await decryptString(parsed.iv, parsed.ciphertext, key);
    return decrypted === VERIFY_PLAINTEXT;
  } catch {
    return false;
  }
}
