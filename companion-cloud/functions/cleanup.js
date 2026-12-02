import { getFirestore, Timestamp } from 'firebase-admin/firestore';
import { onSchedule } from 'firebase-functions/v2/scheduler';

// Expiry also prevents access in protocol.js; cleanup removes retained server records.
export const purgeExpiredCompanions = onSchedule({ schedule: 'every 24 hours', region: 'me-central2', maxInstances: 1 }, async () => {
  const db = getFirestore();
  for (const collection of ['companionSessions', 'companionPairings', 'companionLimits']) {
    let more = true;
    while (more) {
      const expired = await db.collection(collection).where('purgeAt', '<=', Timestamp.now()).limit(400).get();
      if (expired.empty) break;
      const batch = db.batch();
      expired.docs.forEach(doc => batch.delete(doc.ref));
      await batch.commit();
      more = expired.size === 400;
    }
  }
});
