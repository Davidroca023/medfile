// Avisos al teléfono (D20) contra el emulador de Firestore (demo-medfile). Solo datos ficticios.
import { afterAll, beforeEach, describe, expect, test } from 'vitest';
import { deleteApp, initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';

import { messageFor, notifyNotice, recipientsFor, type PushMessage, type PushTargets } from '../src/notify.js';

const app = initializeApp({ projectId: 'demo-medfile' }, 'tests-notify');
const db = getFirestore(app);

async function clear() {
  await fetch(`http://${process.env.FIRESTORE_EMULATOR_HOST}/emulator/v1/projects/demo-medfile/databases/(default)/documents`,
    { method: 'DELETE' });
}

const consent = (uid: string, role: string, status = 'active') =>
  db.collection('persons/p1/consents').add({ grantee: { type: 'user', id: uid }, role, status });

beforeEach(clear);
afterAll(async () => { await deleteApp(app); });

describe('messageFor', () => {
  test('el texto nunca lleva nombres ni datos de la persona', () => {
    for (const n of [{ type: 'coming_of_age', milestone: 30 }, { type: 'coming_of_age', milestone: 0 }, { type: 'care_review' }]) {
      const m = messageFor(n)!;
      expect(m.body).not.toMatch(/p1|Prueba/);
      expect(m.title).toBe('MedFile');
    }
    expect(messageFor({ type: 'otro' })).toBeNull();
  });
});

describe('recipientsFor', () => {
  test('mayoría de edad: solo acudientes activos; revisión: solo cuidadores activos', async () => {
    await consent('uid-mama', 'guardian');
    await consent('uid-papa', 'guardian', 'revoked');
    await consent('uid-cuidador', 'caregiver');
    await consent('uid-joven', 'owner');
    expect(await recipientsFor(db, { type: 'coming_of_age', personId: 'p1' })).toEqual(['uid-mama']);
    expect(await recipientsFor(db, { type: 'care_review', personId: 'p1' })).toEqual(['uid-cuidador']);
  });
});

describe('notifyNotice', () => {
  test('envía a los teléfonos de los acudientes y limpia los tokens que ya no sirven', async () => {
    await consent('uid-mama', 'guardian');
    await db.doc('users/uid-mama').set({ fcmTokens: ['tok-bueno', 'tok-viejo'] });
    const sent: { targets: PushTargets; message: PushMessage; data: Record<string, string> }[] = [];
    const r = await notifyNotice(db, async (targets, message, data) => {
      sent.push({ targets, message, data });
      return { fids: [], tokens: ['tok-viejo'] };
    }, { type: 'coming_of_age', personId: 'p1', milestone: 30 });

    expect(r).toEqual({ recipients: 1, sent: 1, removed: 1 });
    expect(sent[0].targets.tokens.sort()).toEqual(['tok-bueno', 'tok-viejo']);
    expect(sent[0].targets.fids).toEqual([]);
    expect(sent[0].data).toEqual({ type: 'coming_of_age', personId: 'p1' });
    expect((await db.doc('users/uid-mama').get()).data()!.fcmTokens).toEqual(['tok-bueno']);
  });

  test('registro nuevo (FID) y clásico conviven: envía a ambos y limpia cada uno en su campo (D41)', async () => {
    await consent('uid-mama', 'guardian');
    await consent('uid-papa', 'guardian');
    await db.doc('users/uid-mama').set({ fcmFids: ['fid-nuevo', 'fid-borrado'] });
    await db.doc('users/uid-papa').set({ fcmTokens: ['tok-antiguo'] });
    let seen: PushTargets | undefined;
    const r = await notifyNotice(db, async (targets) => {
      seen = targets;
      return { fids: ['fid-borrado'], tokens: [] };
    }, { type: 'coming_of_age', personId: 'p1', milestone: 30 });

    expect(seen!.fids.sort()).toEqual(['fid-borrado', 'fid-nuevo']);
    expect(seen!.tokens).toEqual(['tok-antiguo']);
    expect(r).toEqual({ recipients: 2, sent: 2, removed: 1 });
    expect((await db.doc('users/uid-mama').get()).data()!.fcmFids).toEqual(['fid-nuevo']);
    expect((await db.doc('users/uid-papa').get()).data()!.fcmTokens).toEqual(['tok-antiguo']);
  });

  test('sin teléfonos registrados no envía nada', async () => {
    await consent('uid-mama', 'guardian');
    let called = false;
    const r = await notifyNotice(db, async () => { called = true; return { fids: [], tokens: [] }; },
      { type: 'coming_of_age', personId: 'p1', milestone: 5 });
    expect(called).toBe(false);
    expect(r.sent).toBe(0);
  });
});
