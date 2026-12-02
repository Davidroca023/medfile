// Pruebas contra el emulador de Firestore (proyecto demo-medfile). Solo datos ficticios.
import { afterAll, beforeEach, describe, expect, test } from 'vitest';
import { deleteApp, initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';

import { createDependent, createHousehold } from '../src/household.js';
import { extractPdfText, foldText, saveDocumentText, type TextStorage } from '../src/text.js';

const app = initializeApp({ projectId: 'demo-medfile' }, 'tests-text');
const db = getFirestore(app);
const now = new Date('2026-12-02T12:00:00Z');

// PDF mínimo válido con el texto "Hemoglobina 13.5 g/dL" (generado a mano, ficticio).
function tinyPdf(text: string): Uint8Array {
  const stream = `BT /F1 12 Tf 72 720 Td (${text}) Tj ET`;
  const objs = [
    '<< /Type /Catalog /Pages 2 0 R >>',
    '<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
    '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >>',
    `<< /Length ${stream.length} >>\nstream\n${stream}\nendstream`,
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
  ];
  let out = '%PDF-1.4\n';
  const offsets: number[] = [];
  objs.forEach((o, i) => { offsets.push(out.length); out += `${i + 1} 0 obj\n${o}\nendobj\n`; });
  const xref = out.length;
  out += `xref\n0 ${objs.length + 1}\n0000000000 65535 f \n`;
  for (const off of offsets) out += `${String(off).padStart(10, '0')} 00000 n \n`;
  out += `trailer\n<< /Size ${objs.length + 1} /Root 1 0 R >>\nstartxref\n${xref}\n%%EOF`;
  return new TextEncoder().encode(out);
}

class MemoryStorage implements TextStorage {
  saved = new Map<string, string>();
  files = new Map<string, Uint8Array>();
  async saveText(path: string, json: string) { this.saved.set(path, json); }
  async readFile(path: string) { return this.files.get(path)!; }
}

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
  await db.doc(`persons/${personId}/documents/foto`).set({
    title: 'Foto', status: 'ready', files: [{ storagePath: `persons/${personId}/documents/foto/a.jpg`, mimeType: 'image/jpeg' }] });
  await db.doc(`persons/${personId}/documents/pdf`).set({
    title: 'PDF', status: 'ready', files: [{ storagePath: `persons/${personId}/documents/pdf/a.pdf`, mimeType: 'application/pdf' }] });
  return personId;
}

test('foldText normaliza para buscar', () => {
  expect(foldText('  Hemoglobina   ÁCIDO  Úrico\n')).toBe('hemoglobina acido urico');
});

describe('saveDocumentText (OCR desde la app)', () => {
  test('guarda el texto en Storage y el índice de búsqueda en el documento', async () => {
    const pid = await setup();
    const io = new MemoryStorage();
    await saveDocumentText(db, io, 'uid-papa', { personId: pid, documentId: 'foto', text: 'Glucosa 92 mg/dL' }, now);
    const d = (await db.doc(`persons/${pid}/documents/foto`).get()).data()!;
    expect(d.searchText).toBe('glucosa 92 mg/dl');
    expect(d.processing.text.source).toBe('ocr');
    expect(JSON.parse(io.saved.get(d.processing.text.path)!).text).toBe('Glucosa 92 mg/dL');
  });

  test('sin permiso de escritura no se guarda', async () => {
    const pid = await setup();
    await expect(saveDocumentText(db, new MemoryStorage(), 'uid-extrano', { personId: pid, documentId: 'foto', text: 'x' }, now))
      .rejects.toMatchObject({ code: 'permission-denied' });
  });
});

describe('extractPdfText', () => {
  test('extrae la capa de texto de un PDF real', async () => {
    const pid = await setup();
    const io = new MemoryStorage();
    io.files.set(`persons/${pid}/documents/pdf/a.pdf`, tinyPdf('Hemoglobina 13.5 g/dL'));
    const res = await extractPdfText(db, io, 'uid-papa', { personId: pid, documentId: 'pdf' }, now);
    expect(res.chars).toBeGreaterThan(0);
    const d = (await db.doc(`persons/${pid}/documents/pdf`).get()).data()!;
    expect(d.searchText).toContain('hemoglobina 13.5');
    expect(d.processing.text.source).toBe('pdf');
  });

  test('rechaza documentos sin PDF', async () => {
    const pid = await setup();
    await expect(extractPdfText(db, new MemoryStorage(), 'uid-papa', { personId: pid, documentId: 'foto' }, now))
      .rejects.toMatchObject({ code: 'failed-precondition' });
  });
});
