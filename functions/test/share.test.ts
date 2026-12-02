// Pruebas contra el emulador de Firestore (proyecto demo-medfile). Solo datos ficticios.
import { afterAll, beforeEach, describe, expect, test } from 'vitest';
import { deleteApp, initializeApp } from 'firebase-admin/app';
import { getFirestore, Timestamp } from 'firebase-admin/firestore';

import { createDependent, createHousehold } from '../src/household.js';
import { createShareLink, MAX_PIN_ATTEMPTS, openShareLink, revokeShareLink } from '../src/share.js';

const app = initializeApp({ projectId: 'demo-medfile' }, 'tests-share');
const db = getFirestore(app);
const now = new Date('2026-12-02T12:00:00Z');
const later = (h: number) => new Date(now.getTime() + h * 3600 * 1000);
const sign = async (p: string) => `https://firmado.example/${p}`;

beforeEach(async () => {
  await fetch(`http://${process.env.FIRESTORE_EMULATOR_HOST}/emulator/v1/projects/demo-medfile/databases/(default)/documents`,
    { method: 'DELETE' });
});
afterAll(async () => { await deleteApp(app); });

async function setup() {
  const { householdId } = await createHousehold(db, 'uid-papa',
    { name: 'Familia Prueba', self: { fullName: 'Papá Prueba', birthDate: '1985-04-20', sexAtBirth: 'male' } }, now);
  const { personId } = await createDependent(db, 'uid-papa',
    { householdId, person: { fullName: 'Hija Prueba 1', birthDate: '2016-08-15', sexAtBirth: 'female' } }, now);
  const docs = db.collection(`persons/${personId}/documents`);
  const base = { status: 'ready', examDate: Timestamp.fromDate(now), files: [{ storagePath: 'p/f.pdf', mimeType: 'application/pdf' }] };
  await docs.doc('lab').set({ ...base, title: 'Hemograma', category: 'laboratorio', sensitivity: 'normal' });
  await docs.doc('psico').set({ ...base, title: 'Psicología', category: 'salud_mental', sensitivity: 'high' });
  await docs.doc('rx').set({ ...base, title: 'Radiografía', category: 'imagenes', sensitivity: 'normal' });
  await docs.doc('borrado').set({ ...base, title: 'Viejo', category: 'laboratorio', sensitivity: 'normal', deletedAt: Timestamp.fromDate(now) });
  await db.collection(`persons/${personId}/allergies`).add({ substance: 'Maní', severity: 'severe', createdBy: 'uid-papa' });
  return personId;
}

describe('createShareLink', () => {
  test('solo quien puede compartir crea enlaces, y se guarda el hash, no el token', async () => {
    const pid = await setup();
    await expect(createShareLink(db, 'uid-extrano', { personId: pid, categories: ['all'], hours: 24 }, now))
      .rejects.toMatchObject({ code: 'permission-denied' });
    const { token, linkId } = await createShareLink(db, 'uid-papa', { personId: pid, categories: ['all'], hours: 24 }, now);
    const stored = (await db.doc(`persons/${pid}/shareLinks/${linkId}`).get()).data()!;
    expect(JSON.stringify(stored)).not.toContain(token);
    expect(stored.tokenHash).toBe(linkId);
  });

  test('valida vigencia, PIN y alcance', async () => {
    const pid = await setup();
    await expect(createShareLink(db, 'uid-papa', { personId: pid, categories: ['all'], hours: 0 }, now))
      .rejects.toMatchObject({ code: 'invalid-argument' });
    await expect(createShareLink(db, 'uid-papa', { personId: pid, categories: ['all'], hours: 24, pin: '12' }, now))
      .rejects.toMatchObject({ code: 'invalid-argument' });
    await expect(createShareLink(db, 'uid-papa', { personId: pid, categories: [], hours: 24 }, now))
      .rejects.toMatchObject({ code: 'invalid-argument' });
  });
});

describe('openShareLink', () => {
  test('entrega solo lo compartido: sin sensibles ni papelera, con URLs firmadas, y registra el acceso', async () => {
    const pid = await setup();
    const { token } = await createShareLink(db, 'uid-papa',
      { personId: pid, categories: ['laboratorio', 'salud_mental'], includeRecords: true, hours: 24 }, now);
    const res = await openShareLink(db, sign, { token }, now) as any;

    expect(res.person.fullName).toBe('Hija Prueba 1');
    expect(res.documents.map((d: any) => d.title)).toEqual(['Hemograma']);
    expect(res.documents[0].files[0].url).toBe('https://firmado.example/p/f.pdf');
    expect(res.records.allergies[0]).toMatchObject({ substance: 'Maní' });
    expect(res.records.allergies[0].createdBy).toBeUndefined();

    const log = await db.collection('accessLog').where('personId', '==', pid).get();
    expect(log.size).toBe(1);
  });

  test('sin registros clínicos si no se incluyeron', async () => {
    const pid = await setup();
    const { token } = await createShareLink(db, 'uid-papa', { personId: pid, categories: ['all'], hours: 1 }, now);
    const res = await openShareLink(db, sign, { token }, now) as any;
    expect(res.records).toEqual({});
    expect(res.documents.map((d: any) => d.title).sort()).toEqual(['Hemograma', 'Radiografía']);
  });

  test('vencido, revocado o token falso: mismo mensaje genérico', async () => {
    const pid = await setup();
    const { token, linkId } = await createShareLink(db, 'uid-papa', { personId: pid, categories: ['all'], hours: 1 }, now);
    await expect(openShareLink(db, sign, { token }, later(2))).rejects.toMatchObject({ code: 'not-found' });
    await expect(openShareLink(db, sign, { token: 'x'.repeat(43) }, now)).rejects.toMatchObject({ code: 'not-found' });
    await revokeShareLink(db, 'uid-papa', { personId: pid, linkId }, now);
    await expect(openShareLink(db, sign, { token }, now)).rejects.toMatchObject({ code: 'not-found' });
  });

  test('con PIN: lo pide, rechaza el incorrecto y bloquea tras varios intentos', async () => {
    const pid = await setup();
    const { token } = await createShareLink(db, 'uid-papa', { personId: pid, categories: ['all'], hours: 24, pin: '2468' }, now);
    expect(await openShareLink(db, sign, { token }, now)).toEqual({ needsPin: true });
    await expect(openShareLink(db, sign, { token, pin: '0000' }, now)).rejects.toMatchObject({ code: 'permission-denied' });
    const ok = await openShareLink(db, sign, { token, pin: '2468' }, now) as any;
    expect(ok.person.fullName).toBe('Hija Prueba 1');
    for (let i = 1; i < MAX_PIN_ATTEMPTS; i++) {
      await expect(openShareLink(db, sign, { token, pin: '0000' }, now)).rejects.toBeTruthy();
    }
    await expect(openShareLink(db, sign, { token, pin: '2468' }, now))
      .rejects.toMatchObject({ message: expect.stringContaining('Demasiados intentos') });
  });

  test('alguien sin permiso no puede revocar', async () => {
    const pid = await setup();
    const { linkId } = await createShareLink(db, 'uid-papa', { personId: pid, categories: ['all'], hours: 1 }, now);
    await expect(revokeShareLink(db, 'uid-extrano', { personId: pid, linkId }, now))
      .rejects.toMatchObject({ code: 'permission-denied' });
  });
});
