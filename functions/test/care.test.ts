// Cuidadores de adultos (D19) contra el emulador de Firestore (demo-medfile). Solo datos ficticios.
import { afterAll, beforeEach, describe, expect, test } from 'vitest';
import { deleteApp, initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';

import { confirmCareEvidence, confirmCareReview, createCaredAdult, runCareReviews } from '../src/care.js';
import { createHousehold } from '../src/household.js';
import { acceptInvitations, grantAccess, inviteSpouse } from '../src/invitations.js';

const app = initializeApp({ projectId: 'demo-medfile' }, 'tests-care');
const db = getFirestore(app);
const now = new Date('2026-12-02T12:00:00Z');
const days = (n: number) => new Date(now.getTime() + n * 24 * 3600 * 1000);

const papa = { fullName: 'Papá Prueba', birthDate: '1985-04-20', sexAtBirth: 'male' };
const abuelo = { fullName: 'Abuelo Prueba', birthDate: '1948-06-10', sexAtBirth: 'male' };

async function clear() {
  await fetch(`http://${process.env.FIRESTORE_EMULATOR_HOST}/emulator/v1/projects/demo-medfile/databases/(default)/documents`,
    { method: 'DELETE' });
}
const person = async (pid: string) => (await db.doc(`persons/${pid}`).get()).data()!;

async function setup() {
  const { householdId } = await createHousehold(db, 'uid-papa', { name: 'Familia Prueba', self: papa }, now);
  const { personId } = await createCaredAdult(db, 'uid-papa',
    { householdId, person: abuelo, basis: 'legal_support' }, now);
  return { householdId, abueloPid: personId };
}

async function uploadEvidence(pid: string, category = 'respaldo_cuidado') {
  const ref = await db.collection(`persons/${pid}/documents`).add({ category, sensitivity: 'high', title: 'Acuerdo ficticio' });
  return ref.id;
}

beforeEach(clear);
afterAll(async () => { await deleteApp(app); });

describe('createCaredAdult', () => {
  test('crea la historia con el cuidador: ve y agrega, pero sin respaldo no comparte ni administra', async () => {
    const { householdId, abueloPid } = await setup();
    const acl = (await person(abueloPid)).acl['uid-papa'];
    expect(acl.role).toBe('caregiver');
    expect(acl.perms).toEqual(['read', 'write']);
    expect((await person(abueloPid)).care.status).toBe('evidence_pending');
    const m = (await db.doc(`households/${householdId}/memberships/${abueloPid}`).get()).data()!;
    expect(m).toMatchObject({ role: 'cared', status: 'active' });
  });

  test('valida respaldo, mayoría de edad y que quien lo crea sea adulto del núcleo', async () => {
    const { householdId } = await createHousehold(db, 'uid-papa', { name: 'F', self: papa }, now);
    await expect(createCaredAdult(db, 'uid-papa', { householdId, person: abuelo, basis: 'otro' }, now))
      .rejects.toMatchObject({ code: 'invalid-argument' });
    await expect(createCaredAdult(db, 'uid-papa',
      { householdId, person: { ...abuelo, birthDate: '2015-01-01' }, basis: 'explicit_consent' }, now))
      .rejects.toMatchObject({ code: 'failed-precondition' });
    await expect(createCaredAdult(db, 'uid-extrano', { householdId, person: abuelo, basis: 'explicit_consent' }, now))
      .rejects.toMatchObject({ code: 'permission-denied' });
  });
});

describe('respaldo y revisión anual', () => {
  test('con el respaldo puede compartir con el médico', async () => {
    const { abueloPid } = await setup();
    await expect(confirmCareEvidence(db, 'uid-papa', { personId: abueloPid, documentId: await uploadEvidence(abueloPid, 'laboratorio') }, now))
      .rejects.toMatchObject({ code: 'failed-precondition' });
    const docId = await uploadEvidence(abueloPid);
    await expect(confirmCareEvidence(db, 'uid-otro', { personId: abueloPid, documentId: docId }, now))
      .rejects.toMatchObject({ code: 'permission-denied' });
    await confirmCareEvidence(db, 'uid-papa', { personId: abueloPid, documentId: docId }, now);
    expect((await person(abueloPid)).acl['uid-papa'].perms).toEqual(['read', 'share', 'write']);
    expect((await person(abueloPid)).care).toMatchObject({ status: 'active', evidenceDocId: docId });
  });

  test('avisa 30 días antes; vencida sin confirmar queda en solo lectura; al confirmar se renueva', async () => {
    const { householdId, abueloPid } = await setup();
    await confirmCareEvidence(db, 'uid-papa', { personId: abueloPid, documentId: await uploadEvidence(abueloPid) }, now);

    expect((await runCareReviews(db, days(300))).notices).toBe(0);
    expect((await runCareReviews(db, days(340))).notices).toBe(1);
    expect((await runCareReviews(db, days(341))).notices).toBe(0); // no repite
    const r = await runCareReviews(db, days(366));
    expect(r).toEqual({ notices: 1, overdue: 1 });
    expect((await person(abueloPid)).acl['uid-papa'].perms).toEqual(['read']);
    expect((await db.collection(`households/${householdId}/notices`).get()).size).toBe(2);

    expect(await confirmCareReview(db, 'uid-papa', { personId: abueloPid }, days(370)))
      .toEqual({ reviewDueAt: days(370 + 365).toISOString().slice(0, 10) });
    const p = await person(abueloPid);
    expect(p.acl['uid-papa'].perms).toEqual(['read', 'share', 'write']);
    expect(p.care.status).toBe('active');
  });
});

describe('grantAccess como cuidador (adulto con cuenta propia)', () => {
  test('el dueño nombra a otro adulto del núcleo como cuidador', async () => {
    const { householdId, personId: papaPid } = await createHousehold(db, 'uid-papa', { name: 'F', self: papa }, now);
    await inviteSpouse(db, 'uid-papa', undefined,
      { householdId, email: 'mama.prueba@example.com', spouse: { fullName: 'Mamá Prueba', birthDate: '1987-02-11', sexAtBirth: 'female' } }, now);
    await acceptInvitations(db, 'uid-mama', 'mama.prueba@example.com', true, now);
    // Quita el acceso de pares para volver a darlo como cuidadora.
    const peer = (await db.collection(`persons/${papaPid}/consents`).where('grantee.id', '==', 'uid-mama').get()).docs[0];
    await peer.ref.update({ status: 'revoked' });
    await grantAccess(db, 'uid-papa', { personId: papaPid, granteeUid: 'uid-mama', role: 'caregiver' }, now);
    const acl = (await person(papaPid)).acl['uid-mama'];
    expect(acl.role).toBe('caregiver');
    expect(acl.perms).toEqual(['read', 'share', 'write']);
  });
});
