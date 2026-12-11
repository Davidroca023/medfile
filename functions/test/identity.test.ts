// Identidad y verificación (Fase 6.3, D25) contra el emulador de Firestore (demo-medfile).
// Solo datos ficticios (invariante 6). Storage se simula en memoria.
import { afterAll, beforeEach, describe, expect, test } from 'vitest';
import { deleteApp, initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';

import {
  nitCheckDigit, parseNit, purgeIdentityUploads, reviewIdentityCheck, setApiClientStatus, setOrganizationStatus,
  submitIdentityCheck, upsertOrganization, type IdentityFiles,
} from '../src/identity.js';
import { buildResources, patientIdentifier } from '../src/fhir/mapping.js';

const app = initializeApp({ projectId: 'demo-medfile' }, 'tests-identity');
const db = getFirestore(app);
const now = new Date('2026-12-03T15:00:00Z');
const DAY = 24 * 3600 * 1000;

const USER = 'uid-cuidadora';
const ADMIN = 'uid-admin';
const PID = 'persona-cuidadora';
const CARED = 'persona-abuelo';

/** Storage en memoria: ruta → fecha de creación. */
function memoryFiles(initial: Record<string, Date> = {}) {
  const files = new Map(Object.entries(initial));
  const api: IdentityFiles = {
    exists: async (p) => files.has(p),
    deletePrefix: async (prefix) => { for (const p of [...files.keys()]) if (p.startsWith(prefix)) files.delete(p); },
    list: async (prefix) => [...files].filter(([p]) => p.startsWith(prefix)).map(([path, created]) => ({ path, created })),
  };
  return { files, api };
}

const threePhotos = (uid: string, req: string, at = now) => Object.fromEntries(
  ['front.jpg', 'back.jpg', 'selfie.jpg'].map((f) => [`identityChecks/${uid}/${req}/${f}`, at]));

beforeEach(async () => {
  await fetch(`http://${process.env.FIRESTORE_EMULATOR_HOST}/emulator/v1/projects/demo-medfile/databases/(default)/documents`,
    { method: 'DELETE' });
  await db.doc(`admins/${ADMIN}`).set({ note: 'administrador ficticio' });
  await db.doc(`users/${USER}`).set({ personId: PID, householdIds: ['hogar-1'] });
  await db.doc(`persons/${PID}`).set({ fullName: 'Marta Ficticia', identifier: { type: 'CC', number: '52000111' } });
  await db.doc(`persons/${CARED}`).set({ fullName: 'Abuelo Ficticio' });
  for (const pid of [PID, CARED]) await db.doc(`households/hogar-1/memberships/${pid}`).set({ status: 'active' });
  await db.doc(`persons/${PID}/consents/self`).set({
    grantee: { type: 'user', id: USER }, role: 'owner', status: 'active', verification: { level: 1, method: 'google' },
  });
  await db.doc(`persons/${CARED}/consents/cuidado`).set({
    grantee: { type: 'user', id: USER }, role: 'caregiver', status: 'active', verification: { level: 0, method: 'family_trust' },
  });
  await db.doc(`persons/${CARED}/consents/otro`).set({
    grantee: { type: 'user', id: 'uid-otro' }, role: 'guardian', status: 'active', verification: { level: 1 },
  });
});
afterAll(async () => { await deleteApp(app); });

describe('solicitud de verificación', () => {
  test('exige las tres fotos y el documento de adulto en la ficha', async () => {
    const { api } = memoryFiles({ [`identityChecks/${USER}/sol12345/front.jpg`]: now });
    await expect(submitIdentityCheck(db, api, USER, { requestId: 'sol12345' }, now)).rejects.toThrow(/Faltan fotos/);

    await db.doc(`persons/${PID}`).update({ identifier: { type: 'TI', number: '1000111' } });
    const ok = memoryFiles(threePhotos(USER, 'sol12345'));
    await expect(submitIdentityCheck(db, ok.api, USER, { requestId: 'sol12345' }, now)).rejects.toThrow(/documento/);
  });

  test('queda pendiente con copia de nombre y documento, y borra fotos de intentos anteriores', async () => {
    const { files, api } = memoryFiles({ ...threePhotos(USER, 'viejo1234'), ...threePhotos(USER, 'sol12345') });
    await submitIdentityCheck(db, api, USER, { requestId: 'sol12345' }, now);
    const c = (await db.doc(`identityChecks/${USER}`).get()).data()!;
    expect(c).toMatchObject({ status: 'pending', level: 1, fullName: 'Marta Ficticia', identifier: { type: 'CC', number: '52000111' } });
    expect([...files.keys()].every((p) => p.includes('/sol12345/'))).toBe(true);
    expect(files.size).toBe(3);
  });
});

describe('revisión del administrador', () => {
  const submit = async () => {
    const m = memoryFiles(threePhotos(USER, 'sol12345'));
    await submitIdentityCheck(db, m.api, USER, { requestId: 'sol12345' }, now);
    return m;
  };

  test('solo el administrador revisa', async () => {
    const { api } = await submit();
    await expect(reviewIdentityCheck(db, api, USER, { uid: USER, approve: true }, now)).rejects.toThrow(/administrador/);
  });

  test('aprobar: nivel 2, fotos y copia borradas, consentimientos de la cuenta suben a nivel 2', async () => {
    const { files, api } = await submit();
    const r = await reviewIdentityCheck(db, api, ADMIN, { uid: USER, approve: true }, now);
    expect(r).toEqual({ status: 'approved', consentsUpdated: 2 });
    expect(files.size).toBe(0);
    const c = (await db.doc(`identityChecks/${USER}`).get()).data()!;
    expect(c).toMatchObject({ status: 'approved', level: 2, reviewedBy: ADMIN });
    expect(c.fullName).toBeUndefined();
    expect(c.identifier).toBeUndefined();
    expect((await db.doc(`persons/${CARED}/consents/cuidado`).get()).data()!.verification)
      .toMatchObject({ level: 2, method: 'id_selfie' });
    expect((await db.doc(`persons/${CARED}/consents/otro`).get()).data()!.verification.level).toBe(1); // otra cuenta
    await expect(reviewIdentityCheck(db, api, ADMIN, { uid: USER, approve: true }, now)).rejects.toThrow(/pendiente/);
  });

  test('rechazar exige motivo, borra las fotos y no cambia el nivel', async () => {
    const { files, api } = await submit();
    await expect(reviewIdentityCheck(db, api, ADMIN, { uid: USER, approve: false }, now)).rejects.toThrow(/motivo/);
    await reviewIdentityCheck(db, api, ADMIN, { uid: USER, approve: false, reason: 'unreadable' }, now);
    expect(files.size).toBe(0);
    expect((await db.doc(`identityChecks/${USER}`).get()).data()).toMatchObject({ status: 'rejected', level: 1, rejectReason: 'unreadable' });
    expect((await db.doc(`persons/${CARED}/consents/cuidado`).get()).data()!.verification.level).toBe(0);
  });
});

describe('limpieza diaria', () => {
  test('vence solicitudes de más de 30 días y borra fotos huérfanas', async () => {
    const old = new Date(now.getTime() - 31 * DAY);
    const m = memoryFiles(threePhotos(USER, 'sol12345', old));
    await submitIdentityCheck(db, m.api, USER, { requestId: 'sol12345' }, old);
    m.files.set('identityChecks/uid-otra/sinenviar/front.jpg', new Date(now.getTime() - 3 * DAY));
    m.files.set('identityChecks/uid-otra/reciente/front.jpg', now);
    await purgeIdentityUploads(db, m.api, now);
    expect((await db.doc(`identityChecks/${USER}`).get()).data()!.status).toBe('expired');
    expect([...m.files.keys()]).toEqual(['identityChecks/uid-otra/reciente/front.jpg']);
  });
});

describe('entidades y proveedores (nivel 3)', () => {
  test('dígito de verificación del NIT', () => {
    expect(nitCheckDigit('800197268')).toBe(4); // NIT público de la DIAN
    expect(parseNit('800.197.268-4')).toEqual({ base: '800197268', dv: 4 });
    expect(parseNit('800197268-5')).toBeNull();
  });

  test('el administrador registra y verifica una entidad; otros no', async () => {
    await expect(upsertOrganization(db, USER, { name: 'IPS Ficticia', nit: '800197268-4', type: 'IPS' }, now))
      .rejects.toThrow(/administrador/);
    const { id } = await upsertOrganization(db, ADMIN, { name: 'IPS Ficticia', nit: '800197268-4', type: 'IPS' }, now);
    expect((await db.doc(`organizations/${id}`).get()).data()).toMatchObject({ status: 'pending', nit: '800197268-4' });
    await setOrganizationStatus(db, ADMIN, { id, status: 'verified' }, now);
    expect((await db.doc(`organizations/${id}`).get()).data()!.verification).toMatchObject({ level: 3, method: 'rues' });
  });

  test('suspender un proveedor de software', async () => {
    await db.doc('apiClients/mf_1').set({ name: 'Software ficticio', status: 'verified' });
    await setApiClientStatus(db, ADMIN, { clientId: 'mf_1', status: 'suspended' }, now);
    expect((await db.doc('apiClients/mf_1').get()).data()!.status).toBe('suspended');
    await expect(setApiClientStatus(db, ADMIN, { clientId: 'mf_1', status: 'borrado' }, now)).rejects.toThrow(/Estado/);
  });
});

describe('registro de acciones del administrador (Fase 5.3)', () => {
  // Todas llevan la misma hora de prueba: se ordenan por acción para comparar.
  const actions = async () => (await db.collection('adminActions').get()).docs.map((d) => d.data())
    .sort((a, b) => String(a.action).localeCompare(String(b.action)));

  test('cada decisión deja quién, qué, cuándo y el resultado, sin nombres ni documentos', async () => {
    const m = memoryFiles(threePhotos(USER, 'sol12345'));
    await submitIdentityCheck(db, m.api, USER, { requestId: 'sol12345' }, now);
    await reviewIdentityCheck(db, m.api, ADMIN, { uid: USER, approve: false, reason: 'unreadable' }, now);
    const { id } = await upsertOrganization(db, ADMIN, { name: 'IPS Ficticia', nit: '800197268-4', type: 'IPS' }, now);
    await setOrganizationStatus(db, ADMIN, { id, status: 'verified' }, now);
    await db.doc('apiClients/mf_1').set({ name: 'Software ficticio', status: 'pending' });
    await setApiClientStatus(db, ADMIN, { clientId: 'mf_1', status: 'verified' }, now);

    const log = await actions();
    expect(log.map((a) => [a.action, a.targetId, a.result])).toEqual([
      ['apiClient.status', 'mf_1', 'verified'],
      ['identity.reject', USER, 'unreadable'],
      ['organization.status', '800197268', 'verified'],
      ['organization.upsert', '800197268', 'created'],
    ]);
    for (const a of log) {
      expect(a.actorUid).toBe(ADMIN);
      expect(a.at).toBeDefined();
      // Solo identificadores: ni el nombre de la persona ni el de la entidad.
      expect(JSON.stringify(a)).not.toMatch(/Ficticia|ficticio|1023/);
    }
  });

  test('una acción rechazada no deja registro', async () => {
    await expect(upsertOrganization(db, USER, { name: 'IPS Ficticia', nit: '800197268-4', type: 'IPS' }, now))
      .rejects.toThrow(/administrador/);
    expect(await actions()).toEqual([]);
  });
});

describe('documento en FHIR', () => {
  test('Patient.identifier con el tipo colombiano', () => {
    expect(patientIdentifier({ type: 'CC', number: '52000111' })).toEqual([{
      use: 'official',
      type: { coding: [{ system: 'http://terminology.hl7.org/CodeSystem/v2-0203', code: 'NI' }], text: 'Cédula de ciudadanía' },
      value: '52000111',
    }]);
    expect(patientIdentifier({ type: 'XX', number: '1' })).toBeNull();
    const [patient] = buildResources({
      personId: 'p1', person: { fullName: 'Ana', identifier: { type: 'RC', number: '1100222' } },
      allergies: [], medications: [], conditions: [], immunizations: [], familyHistory: [], observations: [], documents: [],
    }, { sections: [], excludeSensitive: true, files: false });
    expect(patient.identifier).toBeDefined();
  });
});
