// Mayoría de edad (D18) contra el emulador de Firestore (demo-medfile). Solo datos ficticios.
import { afterAll, beforeEach, describe, expect, test } from 'vitest';
import { deleteApp, initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';

import { createDependent, createHousehold } from '../src/household.js';
import { acceptInvitations } from '../src/invitations.js';
import {
  daysUntilAdult, inviteToOwnHistory, milestoneFor, runComingOfAge, setParentsAccess,
} from '../src/lifecycle.js';

const app = initializeApp({ projectId: 'demo-medfile' }, 'tests-lifecycle');
const db = getFirestore(app);

const papa = { fullName: 'Papá Prueba', birthDate: '1985-04-20', sexAtBirth: 'male' };
// Cumple 18 el 2027-01-31.
const hija = { fullName: 'Hija Mayor Prueba', birthDate: '2009-01-31', sexAtBirth: 'female' };
const EMAIL = 'hija.prueba@example.com';
const at = (iso: string) => new Date(`${iso}T12:00:00Z`);

async function clear() {
  await fetch(`http://${process.env.FIRESTORE_EMULATOR_HOST}/emulator/v1/projects/demo-medfile/databases/(default)/documents`,
    { method: 'DELETE' });
}

async function family(now: Date) {
  const { householdId } = await createHousehold(db, 'uid-papa', { name: 'Familia Prueba', self: papa }, now);
  const { personId } = await createDependent(db, 'uid-papa', { householdId, person: hija }, now);
  return { householdId, hijaPid: personId };
}
const person = async (pid: string) => (await db.doc(`persons/${pid}`).get()).data()!;
const notices = async (hid: string) =>
  (await db.collection(`households/${hid}/notices`).get()).docs.map((d) => d.data().milestone).sort((a, b) => b - a);

beforeEach(clear);
afterAll(async () => { await deleteApp(app); });

describe('cálculo de fechas', () => {
  test('días que faltan e hitos de aviso', () => {
    expect(daysUntilAdult('2009-01-31', at('2027-01-31'))).toBe(0);
    expect(daysUntilAdult('2009-01-31', at('2027-01-01'))).toBe(30);
    expect(milestoneFor(120)).toBeNull();
    expect(milestoneFor(90)).toBe(90);
    expect(milestoneFor(40)).toBe(60);
    expect(milestoneFor(5)).toBe(5);
    expect(milestoneFor(3)).toBe(5);
    expect(milestoneFor(0)).toBe(0);
    expect(milestoneFor(-10)).toBe(0);
  });
});

describe('runComingOfAge', () => {
  test('avisa una sola vez por hito y marca la transición', async () => {
    const { householdId, hijaPid } = await family(at('2026-10-01'));
    expect((await runComingOfAge(db, at('2026-10-01'))).notices).toBe(0); // 122 días: aún no
    await runComingOfAge(db, at('2026-11-02')); // 90 días
    await runComingOfAge(db, at('2026-11-03')); // 89: mismo hito, no repite
    expect((await person(hijaPid)).lifecycle).toBe('transition_pending');
    await runComingOfAge(db, at('2026-12-02')); // 60
    await runComingOfAge(db, at('2027-01-01')); // 30
    await runComingOfAge(db, at('2027-01-27')); // 4: hito 5 (el día exacto se perdió)
    expect(await notices(householdId)).toEqual([90, 60, 30, 5]);
  });

  test('al cumplir 18 sin cuenta propia: el acudiente queda con solo lectura por 90 días', async () => {
    const { hijaPid } = await family(at('2026-12-02'));
    expect((await person(hijaPid)).acl['uid-papa'].perms).toContain('manage');

    const r = await runComingOfAge(db, at('2027-01-31'));
    expect(r.custody).toBe(1);
    await runComingOfAge(db, at('2027-02-01')); // idempotente
    const acl = (await person(hijaPid)).acl['uid-papa'];
    expect(acl.role).toBe('viewer');
    expect(acl.perms).toEqual(['read']);
    expect(acl.exp.toDate().toISOString().slice(0, 10)).toBe('2027-05-01');
    const consents = await db.collection(`persons/${hijaPid}/consents`).where('basis', '==', 'custody_transition').get();
    expect(consents.size).toBe(1);
  });
});

describe('inviteToOwnHistory + acceptInvitations + setParentsAccess', () => {
  test('solo desde 90 días antes y solo un acudiente', async () => {
    const { hijaPid } = await family(at('2026-10-01'));
    await expect(inviteToOwnHistory(db, 'uid-papa', undefined, { personId: hijaPid, email: EMAIL }, at('2026-10-01')))
      .rejects.toMatchObject({ code: 'failed-precondition' });
    await expect(inviteToOwnHistory(db, 'uid-extrano', undefined, { personId: hijaPid, email: EMAIL }, at('2026-12-02')))
      .rejects.toMatchObject({ code: 'permission-denied' });
    await expect(inviteToOwnHistory(db, 'uid-papa', 'papa@example.com',
      { personId: hijaPid, email: 'papa@example.com' }, at('2026-12-02'))).rejects.toMatchObject({ code: 'invalid-argument' });
  });

  test('ella toma el control de la misma historia y decide mantener a su papá', async () => {
    const now = at('2026-12-02');
    const { householdId, hijaPid } = await family(now);
    await db.collection(`persons/${hijaPid}/allergies`).add({ substance: 'Ficticia' });
    await inviteToOwnHistory(db, 'uid-papa', undefined, { personId: hijaPid, email: EMAIL }, now);

    expect(await acceptInvitations(db, 'uid-hija', EMAIL, true, now)).toEqual({ accepted: 1 });
    const p = await person(hijaPid);
    expect(p).toMatchObject({ linkedUid: 'uid-hija', lifecycle: 'independent', comingOfAge: { parentsDecision: 'pending' } });
    expect(p.acl['uid-hija'].role).toBe('owner');
    expect(p.acl['uid-papa'].perms).toContain('manage'); // patria potestad hasta los 18
    expect((await db.collection(`persons/${hijaPid}/allergies`).get()).size).toBe(1); // no se copia
    const m = (await db.doc(`households/${householdId}/memberships/${hijaPid}`).get()).data()!;
    expect(m).toMatchObject({ role: 'adult', uid: 'uid-hija', status: 'active' });

    await expect(setParentsAccess(db, 'uid-papa', { personId: hijaPid, keep: true }, now))
      .rejects.toMatchObject({ code: 'permission-denied' });
    expect(await setParentsAccess(db, 'uid-hija', { personId: hijaPid, keep: true }, now))
      .toEqual({ parents: 1, minorUntil: '2027-01-31' });

    // Después de los 18 el papá conserva ver y editar, sin administrar (D13).
    const { recomputeAcl } = await import('../src/household.js');
    await recomputeAcl(db, hijaPid, at('2027-02-15'));
    const after = (await person(hijaPid)).acl['uid-papa'];
    expect(after.perms).toEqual(['read', 'write']);
    expect(after.exp).toBeNull();
  });

  test('si entra durante los 90 días de solo lectura y no los mantiene, el acudiente pierde el acceso', async () => {
    const { hijaPid } = await family(at('2026-12-02'));
    await runComingOfAge(db, at('2027-01-31'));
    const later = at('2027-02-10');
    await inviteToOwnHistory(db, 'uid-papa', undefined, { personId: hijaPid, email: EMAIL }, later);
    await acceptInvitations(db, 'uid-hija', EMAIL, true, later);
    expect(await setParentsAccess(db, 'uid-hija', { personId: hijaPid, keep: false }, later))
      .toEqual({ parents: 1, minorUntil: null });
    const acl = (await person(hijaPid)).acl;
    expect(acl['uid-papa']).toBeUndefined();
    expect(acl['uid-hija'].role).toBe('owner');
    expect((await person(hijaPid)).comingOfAge.parentsDecision).toBe('revoke');
  });
});
