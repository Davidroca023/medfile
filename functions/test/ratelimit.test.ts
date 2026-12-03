// Límite de solicitudes (Fase 6.4) contra el emulador de Firestore (demo-medfile).
import { afterAll, beforeEach, describe, expect, test } from 'vitest';
import { deleteApp, initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';

import { handleApi } from '../src/api/server.js';
import { allow, enforce, LIMITS, purgeRateLimits } from '../src/ratelimit.js';

const app = initializeApp({ projectId: 'demo-medfile' }, 'tests-ratelimit');
const db = getFirestore(app);
const now = new Date('2026-12-03T15:00:10Z');

beforeEach(async () => {
  await fetch(`http://${process.env.FIRESTORE_EMULATOR_HOST}/emulator/v1/projects/demo-medfile/databases/(default)/documents`,
    { method: 'DELETE' });
});
afterAll(async () => { await deleteApp(app); });

describe('allow', () => {
  test('deja pasar hasta el límite por minuto y se reinicia al minuto siguiente', async () => {
    for (let i = 0; i < 3; i++) expect(await allow(db, 'k', 3, now)).toBe(true);
    expect(await allow(db, 'k', 3, now)).toBe(false);
    expect(await allow(db, 'otra', 3, now)).toBe(true); // claves independientes
    expect(await allow(db, 'k', 3, new Date(now.getTime() + 60_000))).toBe(true);
  });

  test('la clave no se guarda en claro y los contadores viejos se borran', async () => {
    await allow(db, '203.0.113.7', 5, now);
    const docs = (await db.collection('rateLimits').get()).docs;
    expect(docs[0].id).not.toContain('203.0.113.7');
    expect(await purgeRateLimits(db, new Date(now.getTime() + 10 * 60_000))).toBe(1);
  });

  test('las callable reciben un error amable', async () => {
    for (let i = 0; i < LIMITS.codePerUser; i++) await enforce(db, 'code:uid', LIMITS.codePerUser, now);
    await expect(enforce(db, 'code:uid', LIMITS.codePerUser, now)).rejects.toThrow(/Espera un minuto/);
  });
});

describe('API', () => {
  test('OAuth por IP responde 429 con Retry-After al pasarse', async () => {
    const req = { method: 'POST', path: '/oauth/token', query: {}, headers: {}, body: {}, baseUrl: 'https://x', ip: '198.51.100.1' };
    for (let i = 0; i < LIMITS.oauthPerIp; i++) {
      expect((await handleApi(db, async (p) => p, req, now)).status).toBe(401); // credenciales inválidas, pero cuenta
    }
    const r = await handleApi(db, async (p) => p, req, now);
    expect(r.status).toBe(429);
    expect(r.headers['Retry-After']).toBe('60');
    expect(r.body).toMatchObject({ error: 'slow_down' });
    // Otra IP no se ve afectada.
    expect((await handleApi(db, async (p) => p, { ...req, ip: '198.51.100.2' }, now)).status).toBe(401);
  }, 60_000);
});
