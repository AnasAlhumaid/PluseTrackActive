import { createHash, randomBytes, timingSafeEqual } from 'node:crypto';

export const PAIRING_TTL_MS = 10 * 60 * 1000;
export const SESSION_TTL_MS = 30 * 24 * 60 * 60 * 1000;
const ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

export class ProtocolError extends Error {
  constructor(status, code) { super(code); this.status = status; this.code = code; }
}

export const digest = value => createHash('sha256').update(value).digest('hex');
const token = () => randomBytes(32).toString('base64url');
const iso = ms => new Date(ms).toISOString();

export function createSession(now = Date.now()) {
  const readToken = token();
  const pairingCode = [...randomBytes(10)].map(b => ALPHABET[b % ALPHABET.length]).join('');
  const sessionId = randomBytes(16).toString('hex');
  return {
    sessionId, pairingCode, readToken,
    pairingExpiresAt: iso(now + PAIRING_TTL_MS),
    expiresAt: iso(now + SESSION_TTL_MS),
    record: {
      readHash: digest(readToken), writeHash: null, paired: false, device: null,
      createdAt: now, expiresAt: now + SESSION_TTL_MS, latestHeartRate: null,
    },
  };
}

export function validateCode(value) {
  if (typeof value !== 'string') throw new ProtocolError(400, 'invalid_pairing_code');
  const code = value.replace(/[\s-]/g, '').toUpperCase();
  if (!/^[A-HJ-NP-Z2-9]{10}$/.test(code)) throw new ProtocolError(400, 'invalid_pairing_code');
  return code;
}

export function authenticate(record, bearer, role, now = Date.now()) {
  if (!record || record.expiresAt <= now) throw new ProtocolError(401, 'session_expired');
  const expected = role === 'read' ? record.readHash : record.writeHash;
  if (!expected || typeof bearer !== 'string' || bearer.length > 200) throw new ProtocolError(401, 'unauthorized');
  const supplied = digest(bearer);
  if (!timingSafeEqual(Buffer.from(expected), Buffer.from(supplied))) throw new ProtocolError(401, 'unauthorized');
}

export function redeemPairing(session, pairing, device, now = Date.now()) {
  if (!session || !pairing || pairing.expiresAt <= now || session.expiresAt <= now || session.paired) {
    throw new ProtocolError(410, 'pairing_unavailable');
  }
  if (typeof device !== 'string' || !device.trim() || device.length > 100) throw new ProtocolError(400, 'invalid_device');
  const writeToken = token();
  return { writeToken, record: { ...session, paired: true, device: device.trim(), writeHash: digest(writeToken) } };
}

export function validateSamples(samples, now = Date.now()) {
  if (!Array.isArray(samples) || !samples.length || samples.length > 120) throw new ProtocolError(400, 'invalid_samples');
  return samples.map(sample => {
    if (!sample || typeof sample.id !== 'string' || !/^[a-zA-Z0-9-]{1,80}$/.test(sample.id)
      || sample.metric !== 'heartRate' || sample.unit !== 'bpm'
      || typeof sample.value !== 'number' || !Number.isFinite(sample.value) || sample.value < 20 || sample.value > 250
      || typeof sample.measuredAt !== 'string') throw new ProtocolError(400, 'invalid_sample');
    const measured = Date.parse(sample.measuredAt);
    if (!Number.isFinite(measured) || measured > now + 5 * 60 * 1000 || measured < now - 7 * 86400000) {
      throw new ProtocolError(400, 'invalid_sample_date');
    }
    return { id: sample.id, metric: 'heartRate', unit: 'bpm', value: sample.value, measuredAt: iso(measured) };
  });
}

export function applySamples(record, samples, now = Date.now()) {
  let latest = record.latestHeartRate;
  for (const sample of validateSamples(samples, now)) {
    if (!latest || Date.parse(sample.measuredAt) > Date.parse(latest.measuredAt)) latest = sample;
  }
  return { ...record, latestHeartRate: latest, lastUploadAt: iso(now) };
}

export function publicSnapshot(sessionId, record, now = Date.now()) {
  return {
    sessionId, paired: record.paired, device: record.device,
    latestHeartRate: record.latestHeartRate, lastUploadAt: record.lastUploadAt ?? null,
    expiresAt: iso(record.expiresAt), serverTime: iso(now),
  };
}
