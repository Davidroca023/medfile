// Pruebas contra el emulador de Firestore (proyecto demo-medfile). Solo datos ficticios.
import { afterAll, beforeEach, describe, expect, test } from 'vitest';
import { deleteApp, initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';

import { createDependent, createHousehold } from '../src/household.js';
import { acceptInvitations, grantAccess, inviteSpouse, revokeConsent } from '../src/invitations.js';

const app = initializeApp({ projectId: 'demo-medfile' }, 'tests-invitations');
const db = getFirestore(app);
const now = new Date('2026-12-02T12:00:00Z');

const papa = { fullName: 'Papá Prueba', birthDate: '1985-04-20', sexAtBirth: 'male' };
const mama = { fullName: 'Mamá Prueba', birthDate: '1987-02-11', sexAtBirth: 'female' };
const hija = { fullName: 'Hija Prueba 1', birthDate: '2016-08-15', sexAtBirth: 'female' };
const EMAIL = 'mama.prueba@example.com';

async function clear() {
  await fetch(`http://${process.env.FIRESTORE_EMULATOR_HOST}/emulator/v1/projects/demo-medfile/databases/(default)/documents`,
    { method: 'DELETE' });
}

async function family() {
  const { householdId, personId: papaPid } = await createHousehold(db, 'uid-papa', { name: 'Familia Prueba', self: papa }, now);
  const { personId: hijaPid } = await createDependent(db, 'uid-papa', { householdId, person: hija }, now);
  return { householdId, papaPid, hijaPid };
}

const acl = async (pid: string) => (await db.doc(`persons/${pid}`).get()).data()!.acl;

beforeEach(clear);
afterAll(async () => { await deleteApp(app); });

describe('inviteSpouse', () => {
  test('crea la persona invitada y una invitación pendiente, sin dar accesos todavía', async () => {
    const { householdId } = await family();
    const { personId, invitationId } = await inviteSpouse(db, 'uid-papa', 'papa@example.com',
      { householdId, email: ' Mama.Prueba@Example.com ', spouse: mama }, now);

    const inv = (await db.doc(`households/${householdId}/invitations/${invitationId}`).get()).data()!;
    expect(inv).toMatchObject({ email: EMAIL, personId, status: 'pending' });
    expect(await acl(personId)).toEqual({});
    const m = (await db.doc(`households/${householdId}/memberships/${personId}`).get()).data()!;
    expect(m).toMatchObject({ role: 'guardian', status: 'invited' });
  });

  test('solo un acudiente puede invitar, y no dos veces al mismo correo', async () => {
    const { householdId } = await family();
    await expect(inviteSpouse(db, 'uid-extrano', undefined, { householdId, email: EMAIL, spouse: mama }, now))
      .rejects.toMatchObject({ code: 'permission-denied' });
    await inviteSpouse(db, 'uid-papa', undefined, { householdId, email: EMAIL, spouse: mama }, now);
    await expect(inviteSpouse(db, 'uid-papa', undefined, { householdId, email: EMAIL, spouse: mama }, now))
      .rejects.toMatchObject({ code: 'failed-precondition' });
  });
});

describe('acceptInvitations', () => {
  test('al aceptar: dueña de su historia, acudiente de las hijas y acceso mutuo entre cónyuges', async () => {
    const { householdId, papaPid, hijaPid } = await family();
    const { personId: mamaPid } = await inviteSpouse(db, 'uid-papa', undefined,
      { householdId, email: EMAIL, spouse: mama }, now);

    expect(await acceptInvitations(db, 'uid-mama', 'Mama.Prueba@example.com', true, now)).toEqual({ accepted: 1 });

    expect((await acl(mamaPid))['uid-mama'].role).toBe('owner');
    expect((await acl(mamaPid))['uid-papa'].role).toBe('guardian');
    expect((await acl(papaPid))['uid-mama'].role).toBe('guardian');
    expect((await acl(hijaPid))['uid-mama'].role).toBe('guardian');

    const user = (await db.doc('users/uid-mama').get()).data()!;
    expect(user).toMatchObject({ personId: mamaPid, householdIds: [householdId] });
    const m = (await db.doc(`households/${householdId}/memberships/${mamaPid}`).get()).data()!;
    expect(m).toMatchObject({ status: 'active', uid: 'uid-mama' });
  });

  test('no acepta si el correo no está verificado o no coincide', async () => {
    const { householdId } = await family();
    await inviteSpouse(db, 'uid-papa', undefined, { householdId, email: EMAIL, spouse: mama }, now);
    expect(await acceptInvitations(db, 'uid-x', EMAIL, false, now)).toEqual({ accepted: 0 });
    expect(await acceptInvitations(db, 'uid-x', 'otra@example.com', true, now)).toEqual({ accepted: 0 });
  });

  test('una invitación vencida no se acepta', async () => {
    const { householdId } = await family();
    await inviteSpouse(db, 'uid-papa', undefined, { householdId, email: EMAIL, spouse: mama }, now);
    const later = new Date(now.getTime() + 15 * 24 * 3600 * 1000);
    expect(await acceptInvitations(db, 'uid-mama', EMAIL, true, later)).toEqual({ accepted: 0 });
  });
});

describe('acceso entre adultos (D13)', () => {
  async function withSpouse() {
    const f = await family();
    const { personId: mamaPid } = await inviteSpouse(db, 'uid-papa', undefined,
      { householdId: f.householdId, email: EMAIL, spouse: mama }, now);
    await acceptInvitations(db, 'uid-mama', EMAIL, true, now);
    return { ...f, mamaPid };
  }

  test('entre adultos se puede ver y aportar, pero no administrar la historia del otro', async () => {
    const { papaPid, mamaPid, hijaPid } = await withSpouse();
    expect((await acl(mamaPid))['uid-papa'].perms).toEqual(['read', 'write']);
    expect((await acl(papaPid))['uid-mama'].perms).toEqual(['read', 'write']);
    // En los menores ambos acudientes sí administran.
    expect((await acl(hijaPid))['uid-mama'].perms).toContain('manage');
  });

  test('el otro adulto no puede quitarle accesos a la historia ajena', async () => {
    const { mamaPid } = await withSpouse();
    const own = (await db.collection(`persons/${mamaPid}/consents`).get()).docs
      .find((d) => d.data().basis === 'explicit_consent')!;
    // Papá puede renunciar a su propio acceso (es el beneficiario)...
    // ...pero no tocar otros consentimientos de la historia de mamá.
    await db.collection(`persons/${mamaPid}/consents`).add({
      grantee: { type: 'user', id: 'uid-otro' }, role: 'viewer', permissions: ['read'],
      scope: { categories: ['all'], excludeSensitive: true }, basis: 'explicit_consent', status: 'active',
    });
    const other = (await db.collection(`persons/${mamaPid}/consents`).get()).docs
      .find((d) => d.data().grantee.id === 'uid-otro')!;
    await expect(revokeConsent(db, 'uid-papa', { personId: mamaPid, consentId: other.id }, now))
      .rejects.toMatchObject({ code: 'permission-denied' });
    await revokeConsent(db, 'uid-papa', { personId: mamaPid, consentId: own.id }, now);
  });

  test('la dueña puede volver a dar acceso después de quitarlo', async () => {
    const { mamaPid } = await withSpouse();
    const papaConsent = (await db.collection(`persons/${mamaPid}/consents`).get()).docs
      .find((d) => d.data().grantee.id === 'uid-papa')!;
    await revokeConsent(db, 'uid-mama', { personId: mamaPid, consentId: papaConsent.id }, now);
    expect((await acl(mamaPid))['uid-papa']).toBeUndefined();

    // Papá no puede dárselo a sí mismo.
    await expect(grantAccess(db, 'uid-papa', { personId: mamaPid, granteeUid: 'uid-papa' }, now))
      .rejects.toMatchObject({ code: 'permission-denied' });

    await grantAccess(db, 'uid-mama', { personId: mamaPid, granteeUid: 'uid-papa' }, now);
    expect((await acl(mamaPid))['uid-papa'].perms).toEqual(['read', 'write']);

    await expect(grantAccess(db, 'uid-mama', { personId: mamaPid, granteeUid: 'uid-papa' }, now))
      .rejects.toMatchObject({ code: 'failed-precondition' });
    await expect(grantAccess(db, 'uid-mama', { personId: mamaPid, granteeUid: 'uid-extrano' }, now))
      .rejects.toMatchObject({ code: 'failed-precondition' });
  });
});

describe('revokeConsent', () => {
  test('la cónyuge puede quitarle al otro el acceso a su historia, y deja de estar en la acl', async () => {
    const { householdId } = await family();
    const { personId: mamaPid } = await inviteSpouse(db, 'uid-papa', undefined,
      { householdId, email: EMAIL, spouse: mama }, now);
    await acceptInvitations(db, 'uid-mama', EMAIL, true, now);

    const consents = await db.collection(`persons/${mamaPid}/consents`).get();
    const papaConsent = consents.docs.find((d) => d.data().grantee.id === 'uid-papa')!;

    // Papá no administra la historia de mamá... pero sí es el beneficiario: puede renunciar.
    // Aquí la revoca mamá, que es la dueña.
    await revokeConsent(db, 'uid-mama', { personId: mamaPid, consentId: papaConsent.id }, now);
    expect((await acl(mamaPid))['uid-papa']).toBeUndefined();
    expect((await acl(mamaPid))['uid-mama'].role).toBe('owner');
  });

  test('un extraño no puede revocar, y nadie revoca el acceso de la persona a sí misma', async () => {
    const { papaPid } = await family();
    const self = (await db.collection(`persons/${papaPid}/consents`).get()).docs[0];
    await expect(revokeConsent(db, 'uid-extrano', { personId: papaPid, consentId: self.id }, now))
      .rejects.toMatchObject({ code: 'failed-precondition' });

    const { householdId, hijaPid } = await (async () => {
      const hh = (await db.doc('users/uid-papa').get()).data()!.householdIds[0] as string;
      const { personId } = await createDependent(db, 'uid-papa',
        { householdId: hh, person: { ...hija, fullName: 'Hija Prueba 2' } }, now);
      return { householdId: hh, hijaPid: personId };
    })();
    expect(householdId).toBeTruthy();
    const c = (await db.collection(`persons/${hijaPid}/consents`).get()).docs[0];
    await expect(revokeConsent(db, 'uid-extrano', { personId: hijaPid, consentId: c.id }, now))
      .rejects.toMatchObject({ code: 'permission-denied' });
  });
});
