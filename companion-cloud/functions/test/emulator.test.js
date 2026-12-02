import { test } from 'node:test';
import assert from 'node:assert/strict';

// The explicit demo project prevents accidental production calls. No real user data.
const enabled = process.env.GCLOUD_PROJECT === 'demo-pulsetrack-companion' && !!process.env.FIRESTORE_EMULATOR_HOST;
const root = 'http://127.0.0.1:5001/demo-pulsetrack-companion/me-central2/companion';
async function call(path, method = 'GET', body, token) {
  const headers = { 'Content-Type': 'application/json' };
  if (token) headers.Authorization = `Bearer ${token}`;
  const response = await fetch(root + path, { method, headers, body: body === undefined ? undefined : JSON.stringify(body) });
  const data = response.status === 204 ? null : await response.json();
  return { status: response.status, data };
}

test('real Firebase emulator: link, scope isolation, upload, replay, revoke', { skip: !enabled }, async () => {
  const created = await call('/sessions', 'POST', {});
  assert.equal(created.status, 201);
  const phone = created.data;
  const id = phone.sessionId;
  const pending = await call(`/sessions/${id}`, 'GET', undefined, phone.readToken);
  assert.equal(pending.data.paired, false);

  const attempts = await Promise.all([1, 2].map(() => call('/pair', 'POST', { code: phone.pairingCode, device: 'Synthetic Watch7' })));
  assert.deepEqual(attempts.map(x => x.status).sort(), [200, 410]);
  const watch = attempts.find(x => x.status === 200).data;
  assert.equal((await call(`/sessions/${id}`, 'GET', undefined, watch.writeToken)).status, 401);
  const sample = { id: 'synthetic-reading', metric: 'heartRate', unit: 'bpm', value: 72, measuredAt: new Date().toISOString() };
  assert.equal((await call(`/sessions/${id}/samples`, 'POST', { samples: [sample] }, phone.readToken)).status, 401);
  assert.equal((await call(`/sessions/${id}/samples`, 'POST', { samples: [sample] }, watch.writeToken)).status, 204);
  const replay = { ...sample, id: 'older-reading', value: 60, measuredAt: new Date(Date.now() - 3600000).toISOString() };
  assert.equal((await call(`/sessions/${id}/samples`, 'POST', { samples: [replay] }, watch.writeToken)).status, 204);
  const read = await call(`/sessions/${id}`, 'GET', undefined, phone.readToken);
  assert.equal(read.data.latestHeartRate.value, 72);
  assert.equal(read.data.device, 'Synthetic Watch7');
  assert.equal(JSON.stringify(read.data).includes(watch.writeToken), false);
  assert.equal((await call(`/sessions/${id}/samples`, 'POST', { samples: [{ ...sample, metric: 'restingHeartRate' }] }, watch.writeToken)).status, 400);

  const other = (await call('/sessions', 'POST', {})).data;
  assert.equal((await call(`/sessions/${id}`, 'GET', undefined, other.readToken)).status, 401);
  assert.equal((await call(`/sessions/${id}`, 'DELETE', undefined, phone.readToken)).status, 204);
  assert.equal((await call(`/sessions/${id}/samples`, 'POST', { samples: [sample] }, watch.writeToken)).status, 401);
  await call(`/sessions/${other.sessionId}`, 'DELETE', undefined, other.readToken);
});
