// Pruebas contra el emulador de Firestore (proyecto demo-medfile). Solo datos ficticios.
// No llaman a la API de Anthropic: el modelo se reemplaza por una función falsa.
import { afterAll, beforeEach, describe, expect, test } from 'vitest';
import { deleteApp, initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';

import { createDependent, createHousehold } from '../src/household.js';
import { extractDocument, pseudonymize, setAiEnabled, type CallModel, type Extraction } from '../src/extract.js';
import { dayKey, resolveDailyLimit, DEFAULT_DAILY_LIMIT } from '../src/ai/usage.js';

const app = initializeApp({ projectId: 'demo-medfile' }, 'tests-extract');
const db = getFirestore(app);
const now = new Date('2026-12-02T12:00:00Z');

const empty: Extraction = { documentDate: null, labResults: [], conditions: [], medications: [], allergies: [], immunizations: [] };

describe('pseudonymize', () => {
  test('quita nombres del núcleo (con o sin tildes y en cualquier orden), documento, teléfono, correo y dirección', () => {
    const text = 'Paciente: PRUEBA ÁNGELA. C.C. 1.234.567.890 Tel 310 555 1234 '
      + 'correo angela.prueba@example.com Dirección Calle 45 # 12-30. Acudiente Papá Prueba. Hemoglobina 13.5 g/dL';
    const out = pseudonymize(text, ['Ángela Prueba', 'Papá Prueba']);
    expect(out).not.toMatch(/ángela|angela/i);
    expect(out).not.toMatch(/prueba/i);
    expect(out).toContain('[DOCUMENTO]');
    expect(out).toContain('[TELEFONO]');
    expect(out).toContain('[CORREO]');
    expect(out).toContain('[DIRECCION]');
    expect(out).toContain('Hemoglobina 13.5 g/dL'); // el dato clínico se conserva
  });

  test('no toca palabras que solo contienen el nombre', () => {
    expect(pseudonymize('Anamnesis normal', ['Ana Prueba'])).toBe('Anamnesis normal');
  });
});

async function setup() {
  await fetch(`http://${process.env.FIRESTORE_EMULATOR_HOST}/emulator/v1/projects/demo-medfile/databases/(default)/documents`,
    { method: 'DELETE' });
  const { householdId } = await createHousehold(db, 'uid-papa',
    { name: 'Familia Prueba', self: { fullName: 'Papá Prueba', birthDate: '1985-04-20', sexAtBirth: 'male' } }, now);
  const { personId } = await createDependent(db, 'uid-papa',
    { householdId, person: { fullName: 'Hija Prueba', birthDate: '2016-08-15', sexAtBirth: 'female' } }, now);
  const docs = db.collection(`persons/${personId}/documents`);
  await docs.doc('lab').set({ title: 'Lab', sensitivity: 'normal', processing: { status: 'none', text: { path: 'p/lab.json' } } });
  await docs.doc('psico').set({ title: 'Psico', sensitivity: 'high', processing: { status: 'none', text: { path: 'p/psico.json' } } });
  await docs.doc('sintexto').set({ title: 'Foto', sensitivity: 'normal', processing: { status: 'none' } });
  return { householdId, personId };
}

const readText = async () => 'Laboratorio Ficticio. Paciente Hija Prueba. Fecha 2026-11-20. Hemoglobina 13.5 g/dL (12.0 - 15.5).';

beforeEach(async () => {});
afterAll(async () => { await deleteApp(app); });

describe('extractDocument', () => {
  test('con la IA desactivada (por defecto) no se envía nada', async () => {
    const { personId } = await setup();
    let called = false;
    const model: CallModel = async () => { called = true; return { extraction: empty, model: 'x', inputTokens: 0, outputTokens: 0 }; };
    await expect(extractDocument(db, model, readText, 'uid-papa', { personId, documentId: 'lab' }, now))
      .rejects.toMatchObject({ code: 'failed-precondition' });
    expect(called).toBe(false);
    expect((await db.collection('aiUsageDaily').get()).size).toBe(0);
  });

  test('solo un acudiente activa la IA, y queda registrado el consentimiento', async () => {
    const { householdId } = await setup();
    await expect(setAiEnabled(db, 'uid-extrano', { householdId, enabled: true }, now))
      .rejects.toMatchObject({ code: 'permission-denied' });
    await setAiEnabled(db, 'uid-papa', { householdId, enabled: true }, now);
    const h = (await db.doc(`households/${householdId}`).get()).data()!;
    expect(h.aiEnabled).toBe(true);
    expect(h.aiConsent.by).toBe('uid-papa');
  });

  test('envía texto seudonimizado y guarda propuestas pendientes de revisión', async () => {
    const { householdId, personId } = await setup();
    await setAiEnabled(db, 'uid-papa', { householdId, enabled: true }, now);
    let sent = '';
    const model: CallModel = async (t) => {
      sent = t;
      return {
        extraction: {
          ...empty,
          documentDate: '2026-11-20',
          labResults: [{ name: 'Hemoglobina', value: 13.5, valueText: null, unit: 'g/dL', refLow: 12, refHigh: 15.5, refText: '12.0 - 15.5', date: null }],
          allergies: [{ substance: 'Penicilina', reaction: null, severity: null }],
        },
        model: 'claude-opus-5-5', inputTokens: 100, outputTokens: 50,
      };
    };
    const res = await extractDocument(db, model, readText, 'uid-papa', { personId, documentId: 'lab' }, now);
    expect(res.proposals).toBe(2);
    expect(sent).not.toMatch(/prueba/i);
    expect(sent).toContain('Hemoglobina 13.5');

    const props = await db.collection(`persons/${personId}/aiProposals`).get();
    const lab = props.docs.map((d) => d.data()).find((p) => p.type === 'labResult')!;
    expect(lab).toMatchObject({ status: 'pending', documentId: 'lab' });
    expect(lab.values.date).toBe('2026-11-20'); // hereda la fecha del documento
    const doc = (await db.doc(`persons/${personId}/documents/lab`).get()).data()!;
    expect(doc.processing).toMatchObject({ status: 'needs_review', model: 'claude-opus-5-5', tokens: { input: 100, output: 50 } });
  });

  test('no envía documentos sensibles salvo pedido explícito, ni documentos sin texto', async () => {
    const { householdId, personId } = await setup();
    await setAiEnabled(db, 'uid-papa', { householdId, enabled: true }, now);
    const model: CallModel = async () => ({ extraction: empty, model: 'x', inputTokens: 1, outputTokens: 1 });
    await expect(extractDocument(db, model, readText, 'uid-papa', { personId, documentId: 'psico' }, now))
      .rejects.toMatchObject({ code: 'failed-precondition' });
    await expect(extractDocument(db, model, readText, 'uid-papa', { personId, documentId: 'psico', allowSensitive: true }, now))
      .resolves.toEqual({ proposals: 0 });
    await expect(extractDocument(db, model, readText, 'uid-papa', { personId, documentId: 'sintexto' }, now))
      .rejects.toMatchObject({ code: 'failed-precondition' });
  });

  test('alguien sin permiso de escritura no puede procesar', async () => {
    const { householdId, personId } = await setup();
    await setAiEnabled(db, 'uid-papa', { householdId, enabled: true }, now);
    const model: CallModel = async () => ({ extraction: empty, model: 'x', inputTokens: 1, outputTokens: 1 });
    await expect(extractDocument(db, model, readText, 'uid-extrano', { personId, documentId: 'lab' }, now))
      .rejects.toMatchObject({ code: 'permission-denied' });
  });
});

describe('uso y límite diario de IA (Fase 6.4)', () => {
  const ok: CallModel = async () => ({ extraction: empty, model: 'claude-haiku-5-5', inputTokens: 1000, outputTokens: 200 });
  const cost = (_m: string, i: number, o: number) => (i * 0.1 + o * 0.5) / 1_000_000;

  test('registra llamadas, tokens y costo por familia y día, sin datos de la persona', async () => {
    const { householdId, personId } = await setup();
    await setAiEnabled(db, 'uid-papa', { householdId, enabled: true }, now);
    await extractDocument(db, ok, readText, 'uid-papa', { personId, documentId: 'lab' }, now, { estimateCost: cost });
    await extractDocument(db, ok, readText, 'uid-papa', { personId, documentId: 'lab' }, now, { estimateCost: cost });

    const usage = (await db.doc(`aiUsageDaily/${householdId}_${dayKey(now)}`).get()).data()!;
    expect(usage).toMatchObject({
      householdId, date: '2026-12-02', calls: 2, inputTokens: 2000, outputTokens: 400, kinds: { extractDocument: 2 },
    });
    expect(usage.costUsd).toBeCloseTo(0.0004, 8);
    const text = JSON.stringify(usage);
    expect(text).not.toMatch(/prueba|hemoglobina/i);
    expect(text).not.toContain(personId);
  });

  test('sobre el límite el servidor rechaza sin llamar al modelo', async () => {
    const { householdId, personId } = await setup();
    await setAiEnabled(db, 'uid-papa', { householdId, enabled: true }, now);
    let calls = 0;
    const counted: CallModel = async (t) => { calls++; return ok(t); };
    await extractDocument(db, counted, readText, 'uid-papa', { personId, documentId: 'lab' }, now, { dailyLimit: 1 });
    await expect(extractDocument(db, counted, readText, 'uid-papa', { personId, documentId: 'lab' }, now, { dailyLimit: 1 }))
      .rejects.toMatchObject({ code: 'resource-exhausted' });
    expect(calls).toBe(1);

    // Al día siguiente (hora de Colombia) vuelve a poder.
    const tomorrow = new Date('2026-12-03T06:00:00Z');
    await expect(extractDocument(db, counted, readText, 'uid-papa', { personId, documentId: 'lab' }, tomorrow, { dailyLimit: 1 }))
      .resolves.toEqual({ proposals: 0 });
  });

  test('un error del modelo cuenta la llamada y el error', async () => {
    const { householdId, personId } = await setup();
    await setAiEnabled(db, 'uid-papa', { householdId, enabled: true }, now);
    const failing: CallModel = async () => { throw new Error('caída'); };
    await expect(extractDocument(db, failing, readText, 'uid-papa', { personId, documentId: 'lab' }, now)).rejects.toThrow();
    const usage = (await db.doc(`aiUsageDaily/${householdId}_${dayKey(now)}`).get()).data()!;
    expect(usage).toMatchObject({ calls: 1, errors: 1 });
  });

  test('límite configurable y día en hora de Colombia', () => {
    expect(resolveDailyLimit({ dailyLimitPerHousehold: 5 })).toBe(5);
    expect(resolveDailyLimit({ dailyLimitPerHousehold: -1 })).toBe(DEFAULT_DAILY_LIMIT);
    expect(resolveDailyLimit(undefined)).toBe(DEFAULT_DAILY_LIMIT);
    expect(dayKey(new Date('2026-12-03T04:59:00Z'))).toBe('2026-12-02');
    expect(dayKey(new Date('2026-12-03T05:00:00Z'))).toBe('2026-12-03');
  });
});
