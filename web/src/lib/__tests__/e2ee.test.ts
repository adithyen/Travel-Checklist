import assert from 'node:assert/strict';
import test from 'node:test';
import {
  createKeyVerifier,
  decryptString,
  deriveMasterKey,
  encryptString,
  generateSaltBase64,
  verifyKeyAgainstVerifier,
} from '../e2ee';

test('Zero-Knowledge E2EE encrypts/decrypts and rejects wrong passphrase', async () => {
  const salt = generateSaltBase64();
  const key = await deriveMasterKey('my-strong-passphrase', salt);
  const verifier = await createKeyVerifier(key);

  assert.equal(await verifyKeyAgainstVerifier(key, verifier), true);

  const secretTrip = JSON.stringify({ journeys: [{ name: 'Secret IV Tour', notes: 'Private' }] });
  const box = await encryptString(secretTrip, key);

  // Server only sees opaque base64 ciphertext, never plaintext
  assert.equal(box.ciphertext.includes('Secret IV Tour'), false);
  assert.equal(await decryptString(box.iv, box.ciphertext, key), secretTrip);

  // Wrong passphrase fails verification and decryption
  const wrongKey = await deriveMasterKey('wrong-passphrase', salt);
  assert.equal(await verifyKeyAgainstVerifier(wrongKey, verifier), false);
  await assert.rejects(() => decryptString(box.iv, box.ciphertext, wrongKey));
});
