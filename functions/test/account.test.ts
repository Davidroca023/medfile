// Derechos del titular (Fase 6.5, D27): eliminar la cuenta. Emulador de Firestore (demo-medfile).
// Solo datos ficticios (invariante 6). Storage y Auth se simulan en memoria.
import { createHash } from 'node:crypto';

import { afterAll, beforeEach, describe, expect, test } from 'vitest';
import { deleteApp, initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';

import { deleteAccount, planAccountDeletion, type AccountServices } from '../src/account.js';
import { createDependent, createHousehold } from '../src/household.js';
import { acceptInvitations, inviteSpouse } from '../src/invitations.js';

const app = initializeApp({ projectId: 'demo-medfile' }, 'tests-account');
const db = getFirestore(app);
const now = new Date('2026-12-03T15:00:00Z');

const papa = { fullName: 'Papá Prueba', birthDate: '1985-05-20', sexAtBirth: 'male' };
const mama = { fullName: 'Mamá Prueba', birthDate: '1987-02-11', sexAtBirth: 'female' };
const hijo = { fullName: 'Hijo Prueba', birthDate: '2018-07-01', sexAtBirth: 'male' };

function fakeServices() {
  const deletedPrefixes: string[] = [];
  const deletedUsers: string[] = [];
  const services: AccountServices = {
    deletePrefix: async (p) => { deletedPrefixes.push(p); },
    deleteAuthUser: async (uid) => { deletedUsers.push(uid); },
  };
  return { services, deletedPrefixes, deletedUsers };
}

/** Papá crea el núcleo y un hijo; opcionalmente invita a mamá y ella acepta. */
async function family(withMama: boolean) {
  const { householdId, personId: papaId } = await createHousehold(db, 'uid-papa', { name: 'Familia Prueba', self: papa }, now);
  const { personId: hijoId } = await createDependent(db, 'uid-papa', { householdId, person: hijo }, now);
  let mamaId: string | undefined;
  if (withMama) {
    mamaId = (await inviteSpouse(db, 'uid-papa', 'papa@example.com',
      { householdId, email: 'mama.prueba@example.com', spouse: mama }, now)).personId;
    await acceptInvitations(db, 'uid-mama', 'mama.prueba@example.com', true, now);
  }
  // Datos ficticios en las historias.
  await db.collection(`persons/${papaId}/allergies`).doc('a1').set({ substance: 'Maní' });
  await db.collection(`persons/${hijoId}/conditions`).doc('c1').set({ name: 'Asma' });
  await db.collection('accessLog').add({ personId: papaId, at: now });
  await db.collection('apiTokens').doc('t1').set({ personId: papaId, kind: 'access' });
  await db.doc(`persons/${hijoId}`).update({ kinship: [{ personId: papaId, relation: 'father', biological: true }] });
  await db.doc('identityChecks/uid-papa').set({ status: 'approved', level: 2 });
  return { householdId, papaId, hijoId, mamaId };
}

beforeEach(async () => {
  await fetch(`http://${process.env.FIRESTORE_EMULATOR_HOST}/emulator/v1/projects/demo-medfile/databases/(default)/documents`,
    { method: 'DELETE' });
});
afterAll(async () => { await deleteApp(app); });

describe('eliminar la cuenta (D27)', () => {
  test('pide escribir ELIMINAR', async () => {
    await family(false);
    await expect(deleteAccount(db, fakeServices().services, 'uid-papa', { confirm: 'eliminar' }, now))
      .rejects.toThrow(/ELIMINAR/);
    expect((await db.doc('users/uid-papa').get()).exists).toBe(true);
  });

  test('único acudiente: se borra su historia, la del menor y el núcleo', async () => {
    const { householdId, papaId, hijoId } = await family(false);
    const plan = await planAccountDeletion(db, 'uid-papa', now);
    expect(plan.deleted.map((p) => [p.fullName, p.reason]).sort()).toEqual([['Hijo Prueba', 'dependent'], ['Papá Prueba', 'self']]);
    expect(plan.kept).toEqual([]);

    const fake = fakeServices();
    const r = await deleteAccount(db, fake.services, 'uid-papa', { confirm: 'ELIMINAR' }, now);
    expect(r).toEqual({ deleted: 2, kept: 0, households: 1 });

    for (const path of [`persons/${papaId}`, `persons/${papaId}/allergies/a1`, `persons/${hijoId}`,
      `persons/${hijoId}/conditions/c1`, `households/${householdId}`, 'users/uid-papa', 'identityChecks/uid-papa',
      'apiTokens/t1']) {
      expect((await db.doc(path).get()).exists, path).toBe(false);
    }
    expect((await db.collection(`households/${householdId}/memberships`).get()).empty).toBe(true);
    expect((await db.collection('accessLog').where('personId', '==', papaId).get()).empty).toBe(true);
    expect(fake.deletedPrefixes).toEqual(expect.arrayContaining([`persons/${papaId}/`, `persons/${hijoId}/`, 'identityChecks/uid-papa/']));
    expect(fake.deletedUsers).toEqual(['uid-papa']);

    // Registro mínimo: sin nombre ni uid en claro.
    const log = (await db.collection('deletionLog').get()).docs.map((d) => d.data());
    expect(log).toHaveLength(1);
    expect(log[0]).toMatchObject({
      accountHash: createHash('sha256').update('uid-papa').digest('hex'), personsDeleted: 2, personsKept: 0, householdsDeleted: 1,
    });
    expect(JSON.stringify(log[0])).not.toMatch(/Prueba|uid-papa/);
  });

  test('con otro acudiente: el menor y el núcleo siguen; solo se quita el acceso', async () => {
    const { householdId, papaId, hijoId, mamaId } = await family(true);
    const plan = await planAccountDeletion(db, 'uid-papa', now);
    expect(plan.deleted.map((p) => p.fullName)).toEqual(['Papá Prueba']);
    // Mamá tiene su propia cuenta y el hijo tiene otra acudiente: ambos siguen.
    expect(plan.kept.map((p) => p.fullName).sort()).toEqual(['Hijo Prueba', 'Mamá Prueba']);

    const r = await deleteAccount(db, fakeServices().services, 'uid-papa', { confirm: 'ELIMINAR' }, now);
    expect(r).toEqual({ deleted: 1, kept: 2, households: 0 });
    expect(Object.keys((await db.doc(`persons/${mamaId}`).get()).data()!.acl)).not.toContain('uid-papa');

    const child = (await db.doc(`persons/${hijoId}`).get()).data()!;
    expect(Object.keys(child.acl)).toEqual(['uid-mama']);
    expect(child.kinship).toEqual([]); // el parentesco con la persona borrada se quita
    expect((await db.collection(`persons/${hijoId}/consents`).where('grantee.id', '==', 'uid-papa').get()).empty).toBe(true);
    expect((await db.doc(`persons/${hijoId}/conditions/c1`).get()).exists).toBe(true);
    expect((await db.doc(`households/${householdId}`).get()).exists).toBe(true);
    expect((await db.doc(`households/${householdId}/memberships/${papaId}`).get()).exists).toBe(false);
    expect((await db.doc(`persons/${mamaId}`).get()).exists).toBe(true);
    expect((await db.doc(`persons/${papaId}`).get()).exists).toBe(false);
  });

  test('una historia con cuenta propia nunca se borra: solo se pierde el acceso', async () => {
    const { mamaId } = await family(true);
    const plan = await planAccountDeletion(db, 'uid-papa', now);
    expect(plan.deleted.map((p) => p.personId)).not.toContain(mamaId);
    expect(plan.kept.map((p) => p.personId)).toContain(mamaId);
    const before = await planAccountDeletion(db, 'uid-mama', now);
    expect(before.deleted.map((p) => p.fullName)).toEqual(['Mamá Prueba']);
  });
});
