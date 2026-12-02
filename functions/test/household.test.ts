// Pruebas contra el emulador de Firestore (proyecto demo-medfile). Solo datos ficticios.
import { afterAll, beforeEach, describe, expect, test } from 'vitest';
import { deleteApp, initializeApp } from 'firebase-admin/app';
import { getFirestore, Timestamp } from 'firebase-admin/firestore';

import { createDependent, createHousehold, recomputeAcl } from '../src/household.js';

const app = initializeApp({ projectId: 'demo-medfile' }, 'tests');
const db = getFirestore(app);
const now = new Date('2026-12-02T12:00:00Z');

async function clear() {
  await fetch(`http://${process.env.FIRESTORE_EMULATOR_HOST}/emulator/v1/projects/demo-medfile/databases/(default)/documents`,
    { method: 'DELETE' });
}

const papa = { fullName: 'Papá Prueba', birthDate: '1985-04-20', sexAtBirth: 'male' };
const hija = { fullName: 'Hija Prueba 1', birthDate: '2016-08-15', sexAtBirth: 'female' };

beforeEach(clear);
afterAll(async () => { await deleteApp(app); });

describe('createHousehold', () => {
  test('crea núcleo, persona propia como owner y vincula la cuenta', async () => {
    const { householdId, personId } = await createHousehold(db, 'uid-papa', { name: 'Familia Prueba', self: papa }, now);

    const person = (await db.doc(`persons/${personId}`).get()).data()!;
    expect(person.fullName).toBe('Papá Prueba');
    expect(person.linkedUid).toBe('uid-papa');
    expect(person.acl['uid-papa'].role).toBe('owner');
    expect(person.acl['uid-papa'].perms).toEqual(['manage', 'read', 'share', 'write']);

    const membership = (await db.doc(`households/${householdId}/memberships/${personId}`).get()).data()!;
    expect(membership).toMatchObject({ role: 'guardian', uid: 'uid-papa', status: 'active' });

    const user = (await db.doc('users/uid-papa').get()).data()!;
    expect(user).toMatchObject({ personId, householdIds: [householdId] });
  });

  test('no permite crear un segundo núcleo', async () => {
    await createHousehold(db, 'uid-papa', { name: 'Familia Prueba', self: papa }, now);
    await expect(createHousehold(db, 'uid-papa', { name: 'Otra', self: papa }, now))
      .rejects.toMatchObject({ code: 'failed-precondition' });
  });

  test('valida los datos de entrada', async () => {
    await expect(createHousehold(db, 'uid-papa', { name: '', self: papa }, now))
      .rejects.toMatchObject({ code: 'invalid-argument' });
    await expect(createHousehold(db, 'uid-papa', { name: 'F', self: { ...papa, birthDate: '20/04/1985' } }, now))
      .rejects.toMatchObject({ code: 'invalid-argument' });
  });
});

describe('createDependent', () => {
  test('agrega un menor con acceso de acudiente que vence a los 18', async () => {
    const { householdId } = await createHousehold(db, 'uid-papa', { name: 'Familia Prueba', self: papa }, now);
    const { personId } = await createDependent(db, 'uid-papa', { householdId, person: hija }, now);

    const person = (await db.doc(`persons/${personId}`).get()).data()!;
    expect(person.lifecycle).toBe('dependent');
    expect(person.acl['uid-papa'].role).toBe('guardian');
    expect((person.acl['uid-papa'].exp as Timestamp).toDate().toISOString()).toBe('2034-08-15T00:00:00.000Z');

    const consents = await db.collection(`persons/${personId}/consents`).get();
    expect(consents.size).toBe(1);
    expect(consents.docs[0].data()).toMatchObject({ basis: 'parental_authority', status: 'active' });
  });

  test('alguien ajeno al núcleo no puede agregar personas', async () => {
    const { householdId } = await createHousehold(db, 'uid-papa', { name: 'Familia Prueba', self: papa }, now);
    await expect(createDependent(db, 'uid-extrano', { householdId, person: hija }, now))
      .rejects.toMatchObject({ code: 'permission-denied' });
  });

  test('por ahora no admite adultos', async () => {
    const { householdId } = await createHousehold(db, 'uid-papa', { name: 'Familia Prueba', self: papa }, now);
    await expect(createDependent(db, 'uid-papa', { householdId, person: { ...hija, birthDate: '1950-01-01' } }, now))
      .rejects.toMatchObject({ code: 'failed-precondition' });
  });
});

describe('recomputeAcl', () => {
  test('al revocar un consentimiento, el acceso desaparece de la acl', async () => {
    const { householdId } = await createHousehold(db, 'uid-papa', { name: 'Familia Prueba', self: papa }, now);
    const { personId } = await createDependent(db, 'uid-papa', { householdId, person: hija }, now);
    const consent = (await db.collection(`persons/${personId}/consents`).get()).docs[0];

    await consent.ref.update({ status: 'revoked' });
    await recomputeAcl(db, personId, now);

    const person = (await db.doc(`persons/${personId}`).get()).data()!;
    expect(person.acl).toEqual({});
  });
});
