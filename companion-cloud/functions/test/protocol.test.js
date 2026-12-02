import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createSession, validateCode, authenticate, redeemPairing, applySamples, publicSnapshot, PAIRING_TTL_MS, SESSION_TTL_MS } from '../protocol.js';

const now = Date.parse('2026-10-19T12:00:00Z');
function pair() {
  const s = createSession(now);
  return { ...s, ...redeemPairing(s.record, { expiresAt: now + PAIRING_TTL_MS }, 'Galaxy Watch7', now) };
}
const sample = (value = 72, at = now) => ({ id: 'sample-1', metric: 'heartRate', unit: 'bpm', value, measuredAt: new Date(at).toISOString() });

test('iPhone enrolls, watch pairs, uploads, iPhone reads: credentials are role-separated', () => {
  const s = pair();
  authenticate(s.record, s.readToken, 'read', now);
  authenticate(s.record, s.writeToken, 'write', now);
  assert.throws(() => authenticate(s.record, s.readToken, 'write', now));
  assert.throws(() => authenticate(s.record, s.writeToken, 'read', now));
  const snapshot = publicSnapshot(s.sessionId, applySamples(s.record, [sample()], now), now);
  assert.equal(snapshot.latestHeartRate.value, 72);
  assert.equal(snapshot.device, 'Galaxy Watch7');
  assert.equal(JSON.stringify(snapshot).includes(s.readToken), false);
  assert.equal(JSON.stringify(snapshot).includes('Hash'), false);
});

test('pairing codes expire, cannot be reused, and are normalized', () => {
  const s = pair();
  assert.equal(validateCode(s.pairingCode.toLowerCase()), s.pairingCode);
  assert.throws(() => redeemPairing(s.record, { expiresAt: now + PAIRING_TTL_MS }, 'watch', now));
  assert.throws(() => redeemPairing(createSession(now).record, { expiresAt: now }, 'watch', now));
  assert.throws(() => validateCode('../../anything'));
});

test('offline retries and delayed batches do not move latest measurement backwards', () => {
  const s = pair();
  const first = applySamples(s.record, [sample(80)], now);
  const replayed = applySamples(first, [sample(80)], now);
  const delayed = applySamples(replayed, [sample(60, now - 3600000)], now);
  assert.deepEqual(delayed.latestHeartRate, first.latestHeartRate);
});

test('rejects malformed, future, stale and wrong-metric samples atomically', () => {
  const s = pair();
  for (const bad of [sample(NaN), sample(0), sample(300), sample(70, now + 600000), sample(70, now - 8 * 86400000),
    { ...sample(), metric: 'restingHeartRate' }, { ...sample(), unit: 'ms' }, null]) {
    assert.throws(() => applySamples(s.record, [sample(), bad], now));
    assert.equal(s.record.latestHeartRate, null);
  }
});

test('expired and deleted sessions cannot read or upload', () => {
  const s = pair();
  assert.throws(() => authenticate(s.record, s.writeToken, 'write', now + SESSION_TTL_MS));
  assert.throws(() => authenticate(undefined, s.readToken, 'read', now));
});
