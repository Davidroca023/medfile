// API FHIR para software médico (D23) contra el emulador de Firestore (demo-medfile). Solo datos ficticios.
import { afterAll, beforeEach, describe, expect, test } from 'vitest';
import { deleteApp, initializeApp } from 'firebase-admin/app';
import { getFirestore, Timestamp } from 'firebase-admin/firestore';

import {
  approveDeviceGrant, createApiClient, denyDeviceGrant, listAccessLog, listClientAccess, lookupDeviceGrant,
  normalizeUserCode, revokeClientAccess,
} from '../src/api/auth.js';
import { handleApi, type ApiRequest } from '../src/api/server.js';
import { buildResources, fhirDate } from '../src/fhir/mapping.js';
import { createHousehold } from '../src/household.js';

const app = initializeApp({ projectId: 'demo-medfile' }, 'tests-fhir-api');
const db = getFirestore(app);
const BASE = 'https://medfile-dev.web.app';
const now = new Date('2026-12-03T15:00:00Z');
const later = (s: number) => new Date(now.getTime() + s * 1000);
const signer = async (path: string) => `https://storage.example/${path}?firma`;

async function clear() {
  await fetch(`http://${process.env.FIRESTORE_EMULATOR_HOST}/emulator/v1/projects/demo-medfile/databases/(default)/documents`,
    { method: 'DELETE' });
}

const call = (r: Partial<ApiRequest>, at = now) => handleApi(db, signer, {
  method: 'GET', path: '/', query: {}, headers: {}, body: {}, baseUrl: BASE, ...r,
}, at);

const bogotaMidnight = (y: number, m: number, d: number) => Timestamp.fromDate(new Date(Date.UTC(y, m - 1, d, 5)));

async function setup() {
  const { personId } = await createHousehold(db, 'uid-mama', {
    name: 'Familia Prueba', self: { fullName: 'Mamá Prueba', birthDate: '1990-02-01', sexAtBirth: 'female' },
  }, now);
  const p = `persons/${personId}`;
  await db.collection(`${p}/allergies`).doc('al1').set({ substance: 'Maní', severity: 'severe', notedAt: bogotaMidnight(2020, 1, 2) });
  await db.collection(`${p}/conditions`).doc('co1').set({ name: 'Asma', icd10: 'J45.9', status: 'active' });
  await db.collection(`${p}/observations`).doc('ob1').set({ category: 'growth', code: 'weight', value: 60, unit: 'kg', date: bogotaMidnight(2026, 6, 1) });
  await db.collection(`${p}/observations`).doc('ob2').set({ category: 'growth', code: 'height', value: 165, unit: 'cm', date: bogotaMidnight(2026, 6, 1) });
  await db.collection(`${p}/observations`).doc('lab1').set({ category: 'lab', name: 'Glucosa', value: 108, unit: 'mg/dL', refLow: 70, refHigh: 100, date: bogotaMidnight(2026, 10, 3) });
  await db.collection(`${p}/documents`).doc('doc1').set({ title: 'Hemograma', category: 'laboratorio', sensitivity: 'normal', status: 'ready', examDate: bogotaMidnight(2026, 5, 1), files: [{ storagePath: `${p}/documents/doc1/a.pdf`, mimeType: 'application/pdf' }] });
  await db.collection(`${p}/documents`).doc('doc2').set({ title: 'Biopsia', category: 'patologia_genetica', sensitivity: 'high', status: 'ready', examDate: bogotaMidnight(2026, 5, 2), files: [{ storagePath: `${p}/documents/doc2/b.pdf`, mimeType: 'application/pdf' }] });
  await db.collection(`${p}/symptoms`).doc('sy1').set({ description: 'Tos seca', severity: 'moderate', onset: bogotaMidnight(2026, 11, 20), audioPath: `${p}/symptoms/sy1/audio.m4a` });
  const { clientId, clientSecret } = await createApiClient(db, { name: 'Software Clínico Ficticio', nit: '900000000-1', verified: true }, now);
  const basic = `Basic ${Buffer.from(`${clientId}:${clientSecret}`).toString('base64')}`;
  return { personId, clientId, clientSecret, basic };
}

/** Flujo completo: el software pide código, la familia aprueba, el software obtiene el token. */
async function connect(s: Awaited<ReturnType<typeof setup>>, approval: Record<string, unknown> = {}) {
  const start = await call({ method: 'POST', path: '/oauth/device_authorization', headers: { authorization: s.basic } });
  expect(start.status).toBe(200);
  const { device_code, user_code, verification_uri_complete } = start.body as Record<string, string>;
  const approved = await approveDeviceGrant(db, 'uid-mama', {
    userCode: verification_uri_complete, personId: s.personId, sections: ['clinical', 'growth', 'labs', 'documents'], days: 30, ...approval,
  }, later(10));
  const tok = await call({
    method: 'POST', path: '/oauth/token', headers: { authorization: s.basic },
    body: { grant_type: 'urn:ietf:params:oauth:grant-type:device_code', device_code },
  }, later(20));
  expect(tok.status).toBe(200);
  const body = tok.body as Record<string, string>;
  return { ...body, user_code, consentId: approved.consentId, bearer: `Bearer ${body.access_token}` };
}

beforeEach(clear);
afterAll(async () => { await deleteApp(app); });

describe('mapeo FHIR', () => {
  test('fechas en hora de Colombia', () => {
    expect(fhirDate(bogotaMidnight(2017, 3, 10))).toBe('2017-03-10');
    expect(fhirDate('2016-03-10')).toBe('2016-03-10');
    expect(fhirDate(null)).toBeNull();
  });

  test('respeta el alcance: secciones, sensibles y archivos', () => {
    const data = {
      personId: 'p1', person: { fullName: 'Ana Ficticia', birthDate: '2016-03-10', sexAtBirth: 'female' },
      allergies: [{ id: 'a', substance: 'Maní' }], medications: [], conditions: [], immunizations: [], familyHistory: [],
      observations: [{ id: 'g', category: 'growth', code: 'weight', value: 30, date: '2026-06-01' }],
      documents: [
        { id: 'd1', title: 'Hemograma', category: 'laboratorio', sensitivity: 'normal', files: [{ mimeType: 'application/pdf' }] },
        { id: 'd2', title: 'Biopsia', category: 'patologia_genetica', sensitivity: 'high', files: [] },
      ],
    };
    const only = buildResources(data, { sections: ['clinical'], excludeSensitive: true, files: false });
    expect(only.map((r) => r.resourceType)).toEqual(['Patient', 'AllergyIntolerance']);
    const docs = buildResources(data, { sections: ['documents'], excludeSensitive: true, files: true },
      { fileUrl: (id, i) => `${BASE}/fhir/Binary/${id}.${i}` });
    expect(docs.map((r) => r.id)).toEqual(['p1', 'd1']);
    expect(JSON.stringify(docs[1])).toContain('/fhir/Binary/d1.0');
  });
});

describe('código ATC (D26)', () => {
  test('el medicamento lleva su código ATC si la familia lo registró', () => {
    const data = {
      personId: 'p1', person: { fullName: 'Ana Ficticia', birthDate: '2016-03-10' },
      allergies: [], conditions: [], immunizations: [], familyHistory: [], observations: [], documents: [],
      medications: [{ id: 'm1', name: 'Salbutamol', atc: 'r03ac02', active: true }, { id: 'm2', name: 'Acetaminofén' }],
    };
    const [, m1, m2] = buildResources(data, { sections: ['clinical'], excludeSensitive: true, files: false });
    expect(m1.medicationCodeableConcept).toEqual({ coding: [{ system: 'http://www.whocc.no/atc', code: 'R03AC02' }], text: 'Salbutamol' });
    expect(m2.medicationCodeableConcept).toEqual({ text: 'Acetaminofén' });
  });
});

describe('autorización por código (RFC 8628)', () => {
  test('acepta el código solo, con guion o la URL del QR', () => {
    expect(normalizeUserCode('bcdf-ghjk')).toBe('BCDFGHJK');
    expect(normalizeUserCode('https://x/autorizar?code=BCDF-GHJK')).toBe('BCDFGHJK');
    expect(normalizeUserCode('AEIO-1234')).toBeNull();
  });

  test('flujo completo: pendiente → aprobado → token con la persona', async () => {
    const s = await setup();
    const start = await call({ method: 'POST', path: '/oauth/device_authorization', headers: { authorization: s.basic } });
    const { device_code, user_code } = start.body as Record<string, string>;
    const poll = () => call({
      method: 'POST', path: '/oauth/token', headers: { authorization: s.basic },
      body: { grant_type: 'urn:ietf:params:oauth:grant-type:device_code', device_code },
    }, later(30));
    expect((await poll()).body).toMatchObject({ error: 'authorization_pending' });
    expect((await lookupDeviceGrant(db, { userCode: user_code }, later(5))).clientName).toBe('Software Clínico Ficticio');

    await approveDeviceGrant(db, 'uid-mama', { userCode: user_code, personId: s.personId, sections: ['clinical'], days: 30 }, later(10));
    const tok = await call({
      method: 'POST', path: '/oauth/token', headers: { authorization: s.basic },
      body: { grant_type: 'urn:ietf:params:oauth:grant-type:device_code', device_code },
    }, later(60));
    expect(tok.status).toBe(200);
    expect(tok.body).toMatchObject({ token_type: 'Bearer', patient: s.personId });
    // El código no se puede usar dos veces.
    const again = await call({
      method: 'POST', path: '/oauth/token', headers: { authorization: s.basic },
      body: { grant_type: 'urn:ietf:params:oauth:grant-type:device_code', device_code },
    }, later(70));
    expect(again.body).toMatchObject({ error: 'invalid_grant' });
  });

  test('rechaza software sin verificar, secreto incorrecto, códigos vencidos y denegados', async () => {
    const s = await setup();
    const pending = await createApiClient(db, { name: 'Sin verificar' }, now);
    const r1 = await call({ method: 'POST', path: '/oauth/device_authorization', body: { client_id: pending.clientId, client_secret: pending.clientSecret } });
    expect(r1.body).toMatchObject({ error: 'unauthorized_client' });
    const r2 = await call({ method: 'POST', path: '/oauth/device_authorization', body: { client_id: s.clientId, client_secret: 'mal' } });
    expect(r2.status).toBe(401);

    const start = await call({ method: 'POST', path: '/oauth/device_authorization', headers: { authorization: s.basic } });
    const { user_code, device_code } = start.body as Record<string, string>;
    await expect(approveDeviceGrant(db, 'uid-mama', { userCode: user_code, personId: s.personId, sections: ['clinical'] }, later(11 * 60)))
      .rejects.toThrow(/venció/);
    await denyDeviceGrant(db, { userCode: user_code }, later(5));
    const tok = await call({
      method: 'POST', path: '/oauth/token', headers: { authorization: s.basic },
      body: { grant_type: 'urn:ietf:params:oauth:grant-type:device_code', device_code },
    }, later(20));
    expect(tok.body).toMatchObject({ error: 'access_denied' });
  });

  test('la entidad que usa el software queda como beneficiaria; su nombre solo si está verificada (D26)', async () => {
    const s = await setup();
    await db.doc('organizations/800197268').set({ name: 'Clínica Ficticia', nit: '800197268-4', status: 'verified' });
    await db.doc('organizations/900373913').set({ name: 'IPS Suspendida', nit: '900373913-4', status: 'suspended' });
    const start = (nit: unknown) => call({
      method: 'POST', path: '/oauth/device_authorization', headers: { authorization: s.basic }, body: { organization_nit: nit },
    });

    expect((await start('800197268-5')).body).toMatchObject({ error: 'invalid_request' });
    expect((await start('900373913-4')).status).toBe(401);

    const ok = await start('800.197.268-4');
    const code = (ok.body as Record<string, string>).user_code;
    expect((await lookupDeviceGrant(db, { userCode: code }, later(5))).organization)
      .toEqual({ nit: '800197268-4', name: 'Clínica Ficticia', verified: true });
    const { consentId } = await approveDeviceGrant(db, 'uid-mama',
      { userCode: code, personId: s.personId, sections: ['clinical'], days: 30 }, later(10));
    const consent = (await db.doc(`persons/${s.personId}/consents/${consentId}`).get()).data()!;
    expect(consent.grantee.organization).toEqual({ nit: '800197268-4', name: 'Clínica Ficticia', verified: true });
    const list = await listClientAccess(db, 'uid-mama', { personId: s.personId }, later(20));
    expect(list.accesses[0].organization).toMatchObject({ name: 'Clínica Ficticia' });

    // Entidad no registrada: se guarda el NIT declarado, sin nombre ni verificación.
    const unknown = await start('860002183-9');
    expect(unknown.status).toBe(200);
    expect((await lookupDeviceGrant(db, { userCode: (unknown.body as Record<string, string>).user_code }, later(5))).organization)
      .toEqual({ nit: '860002183-9', name: null, verified: false });
    // Sin NIT: como antes.
    const plain = await start(undefined);
    expect((await lookupDeviceGrant(db, { userCode: (plain.body as Record<string, string>).user_code }, later(5))).organization).toBeNull();
  });

  test('solo quien puede compartir la historia aprueba', async () => {
    const s = await setup();
    const start = await call({ method: 'POST', path: '/oauth/device_authorization', headers: { authorization: s.basic } });
    await expect(approveDeviceGrant(db, 'uid-extraño', {
      userCode: (start.body as Record<string, string>).user_code, personId: s.personId, sections: ['clinical'],
    }, later(5))).rejects.toThrow(/permiso/);
  });
});

describe('lectura FHIR', () => {
  test('$everything trae lo autorizado, sin sensibles, y queda en el registro de accesos', async () => {
    const s = await setup();
    const t = await connect(s);
    const r = await call({ path: `/fhir/Patient/${s.personId}/$everything`, headers: { authorization: t.bearer } }, later(30));
    expect(r.status).toBe(200);
    const bundle = r.body as { type: string; entry: { fullUrl: string; resource: Record<string, unknown> }[] };
    expect(bundle.type).toBe('searchset');
    const types = bundle.entry.map((e) => e.resource.resourceType);
    expect(types).toEqual(expect.arrayContaining(['Patient', 'AllergyIntolerance', 'Condition', 'Observation', 'DocumentReference']));
    expect(bundle.entry.map((e) => e.resource.id)).not.toContain('doc2'); // sensible excluido
    expect(bundle.entry.map((e) => e.resource.id)).toContain(`bmi-2026-06-01`); // IMC calculado
    expect(bundle.entry[0].fullUrl).toBe(`${BASE}/fhir/Patient/${s.personId}`);
    // Sin archivos autorizados, el documento no trae URL.
    expect(JSON.stringify(bundle)).not.toContain('/Binary/');

    const log = await listAccessLog(db, 'uid-mama', { personId: s.personId }, later(40));
    expect(log.entries[0]).toMatchObject({ who: 'Software Clínico Ficticio', kind: 'client' });
  });

  test('búsquedas por tipo y categoría; nunca otra persona', async () => {
    const s = await setup();
    const t = await connect(s);
    const labs = await call({ path: '/fhir/Observation', query: { patient: s.personId, category: 'laboratory' }, headers: { authorization: t.bearer } }, later(30));
    const entries = (labs.body as { entry: { resource: Record<string, unknown> }[] }).entry;
    expect(entries.map((e) => e.resource.id)).toEqual(['lab1']);
    const other = await call({ path: '/fhir/Patient/otra-persona', headers: { authorization: t.bearer } }, later(30));
    expect(other.status).toBe(404);
    const noPatient = await call({ path: '/fhir/Condition', headers: { authorization: t.bearer } }, later(30));
    expect(noPatient.status).toBe(400);
    const write = await call({ method: 'POST', path: '/fhir/Condition', headers: { authorization: t.bearer } }, later(30));
    expect(write.status).toBe(405);
  });

  test('archivos solo si la familia los autorizó (URL firmada)', async () => {
    const s = await setup();
    const t = await connect(s, { files: true });
    const ok = await call({ path: '/fhir/Binary/doc1.0', headers: { authorization: t.bearer } }, later(30));
    expect(ok.status).toBe(302);
    expect(ok.headers.Location).toContain('doc1/a.pdf');
    const sensitive = await call({ path: '/fhir/Binary/doc2.0', headers: { authorization: t.bearer } }, later(30));
    expect(sensitive.status).toBe(404);
  });

  test('síntomas como Observation (survey) y su nota de voz solo con archivos autorizados (D26)', async () => {
    const s = await setup();
    const t = await connect(s);
    const r = await call({ path: '/fhir/Observation', query: { patient: s.personId, category: 'survey' }, headers: { authorization: t.bearer } }, later(30));
    const obs = (r.body as { entry: { resource: Record<string, unknown> }[] }).entry.map((e) => e.resource);
    expect(obs).toHaveLength(1);
    expect(obs[0]).toMatchObject({ id: 'sy1', code: { text: 'Tos seca' }, valueString: 'Intensidad: Moderada', effectivePeriod: { start: '2026-11-20' } });
    expect(obs[0].derivedFrom).toBeUndefined();
    expect((await call({ path: '/fhir/Binary/sym-sy1', headers: { authorization: t.bearer } }, later(30))).status).toBe(404);

    const withFiles = await connect(s, { files: true });
    const audio = await call({ path: '/fhir/Binary/sym-sy1', headers: { authorization: withFiles.bearer } }, later(40));
    expect(audio.status).toBe(302);
    expect(audio.headers.Location).toContain('symptoms/sy1/audio.m4a');
    const doc = await call({ path: '/fhir/DocumentReference/sym-sy1', headers: { authorization: withFiles.bearer } }, later(40));
    expect(doc.status).toBe(200);
  });

  test('revocar o vencer corta el acceso de inmediato; el refresco también', async () => {
    const s = await setup();
    const t = await connect(s, { days: 1 });
    const read = (at: Date, bearer = t.bearer) => call({ path: `/fhir/Patient/${s.personId}`, headers: { authorization: bearer } }, at);
    expect((await read(later(30))).status).toBe(200);
    // El token de acceso dura 1 hora; el de refresco da uno nuevo mientras el consentimiento siga vigente.
    expect((await read(later(2 * 3600))).status).toBe(401);
    const refreshed = await call({
      method: 'POST', path: '/oauth/token', headers: { authorization: s.basic },
      body: { grant_type: 'refresh_token', refresh_token: t.refresh_token },
    }, later(2 * 3600));
    expect(refreshed.status).toBe(200);
    const bearer2 = `Bearer ${(refreshed.body as Record<string, string>).access_token}`;
    expect((await read(later(2 * 3600 + 10), bearer2)).status).toBe(200);

    expect((await listClientAccess(db, 'uid-mama', { personId: s.personId }, later(3 * 3600))).accesses).toHaveLength(1);
    await revokeClientAccess(db, 'uid-mama', { personId: s.personId, consentId: t.consentId }, later(3 * 3600));
    expect((await read(later(3 * 3600 + 5), bearer2)).status).toBe(401);
    const afterRevoke = await call({
      method: 'POST', path: '/oauth/token', headers: { authorization: s.basic },
      body: { grant_type: 'refresh_token', refresh_token: t.refresh_token },
    }, later(3 * 3600 + 10));
    expect(afterRevoke.body).toMatchObject({ error: 'invalid_grant' });
    expect((await listClientAccess(db, 'uid-mama', { personId: s.personId }, later(3 * 3600 + 20))).accesses).toHaveLength(0);
  });

  test('descubrimiento público: metadata y smart-configuration', async () => {
    const meta = await call({ path: '/fhir/metadata' });
    expect(meta.body).toMatchObject({ resourceType: 'CapabilityStatement', fhirVersion: '4.0.1' });
    const smart = await call({ path: '/.well-known/smart-configuration' });
    expect(smart.body).toMatchObject({ device_authorization_endpoint: `${BASE}/oauth/device_authorization` });
    const noToken = await call({ path: '/fhir/Patient/x' });
    expect(noToken.status).toBe(401);
  });
});
