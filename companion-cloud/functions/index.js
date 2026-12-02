import { initializeApp } from 'firebase-admin/app';
import { getFirestore, Timestamp } from 'firebase-admin/firestore';
import { onRequest } from 'firebase-functions/v2/https';
import { ProtocolError, PAIRING_TTL_MS, digest, createSession, validateCode, authenticate, redeemPairing, applySamples, publicSnapshot } from './protocol.js';

export { purgeExpiredCompanions } from './cleanup.js';

initializeApp();
const db = getFirestore();
const sessions = db.collection('companionSessions');
const pairings = db.collection('companionPairings');

// Distributed throttle for the two unauthenticated enrollment endpoints.
async function throttle(ip, action) {
  const hour = Math.floor(Date.now() / 3600000);
  const ref = db.collection('companionLimits').doc(digest(`${action}:${ip}:${hour}`));
  await db.runTransaction(async tx => {
    const old = await tx.get(ref);
    const count = old.data()?.count ?? 0;
    if (count >= 30) throw new ProtocolError(429, 'too_many_requests');
    tx.set(ref, { count: count + 1, purgeAt: Timestamp.fromMillis((hour + 2) * 3600000) });
  });
}

export const companion = onRequest({ region: 'me-central2', maxInstances: 2, concurrency: 20, timeoutSeconds: 30 }, async (req, res) => {
  res.set('Cache-Control', 'no-store');
  res.set('X-Content-Type-Options', 'nosniff');
  try {
    if ((req.rawBody?.length ?? 0) > 32768) throw new ProtocolError(413, 'payload_too_large');
    const path = req.path.replace(/\/+$/, '') || '/';
    if (req.method === 'POST' && path === '/sessions') {
      await throttle(req.ip ?? 'unknown', 'create');
      const created = createSession();
      await db.runTransaction(async tx => {
        tx.create(sessions.doc(created.sessionId), { ...created.record, purgeAt: Timestamp.fromMillis(created.record.expiresAt) });
        tx.create(pairings.doc(digest(created.pairingCode)), {
          sessionId: created.sessionId, expiresAt: Date.now() + PAIRING_TTL_MS,
          purgeAt: Timestamp.fromMillis(Date.now() + PAIRING_TTL_MS),
        });
      });
      const { record, ...reply } = created;
      res.status(201).json(reply);
      return;
    }
    if (req.method === 'POST' && path === '/pair') {
      await throttle(req.ip ?? 'unknown', 'pair');
      const code = validateCode(req.body?.code);
      const pairRef = pairings.doc(digest(code));
      const reply = await db.runTransaction(async tx => {
        const pairing = (await tx.get(pairRef)).data();
        if (!pairing) throw new ProtocolError(410, 'pairing_unavailable');
        const sessionRef = sessions.doc(pairing.sessionId);
        const session = (await tx.get(sessionRef)).data();
        const result = redeemPairing(session, pairing, req.body?.device);
        tx.update(sessionRef, result.record);
        tx.delete(pairRef);
        return { sessionId: pairing.sessionId, writeToken: result.writeToken, expiresAt: new Date(session.expiresAt).toISOString() };
      });
      res.json(reply);
      return;
    }
    const match = /^\/sessions\/([a-f0-9]{32})(\/samples)?$/.exec(path);
    if (!match) throw new ProtocolError(404, 'not_found');
    const bearer = /^Bearer ([A-Za-z0-9_-]+)$/.exec(req.get('Authorization') ?? '')?.[1];
    const ref = sessions.doc(match[1]);
    if (req.method === 'GET' && !match[2]) {
      const session = (await ref.get()).data();
      authenticate(session, bearer, 'read');
      res.json(publicSnapshot(match[1], session));
    } else if (req.method === 'POST' && match[2]) {
      await db.runTransaction(async tx => {
        const session = (await tx.get(ref)).data();
        authenticate(session, bearer, 'write');
        const updated = applySamples(session, req.body?.samples);
        tx.update(ref, { latestHeartRate: updated.latestHeartRate, lastUploadAt: updated.lastUploadAt });
      });
      res.status(204).end();
    } else if (req.method === 'DELETE' && !match[2]) {
      await db.runTransaction(async tx => {
        const session = (await tx.get(ref)).data();
        authenticate(session, bearer, 'read');
        tx.delete(ref);
      });
      // Unredeemed codes cannot be used after their session has been deleted.
      res.status(204).end();
    } else throw new ProtocolError(405, 'method_not_allowed');
  } catch (error) {
    if (error instanceof ProtocolError) res.status(error.status).json({ error: error.code });
    else res.status(500).json({ error: 'server_error' });
  }
});
