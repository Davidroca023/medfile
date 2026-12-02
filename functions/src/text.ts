// Texto de los documentos (Fase 3.1), sin IA:
// - Fotos: OCR en el teléfono (ML Kit); la app envía solo el texto.
// - PDF: el servidor extrae la capa de texto (unpdf / PDF.js).
// El texto completo va a Storage (derived/text.json) y una versión normalizada y
// recortada queda en el documento (searchText) para buscar por contenido.
import { FieldValue, Firestore, Timestamp } from 'firebase-admin/firestore';

import { DomainError } from './household.js';

export const MAX_TEXT_CHARS = 200_000;
export const MAX_SEARCH_CHARS = 20_000;

/** Minúsculas, sin tildes y con espacios simples (igual que la búsqueda de la app). */
export function foldText(s: string): string {
  return s
    .normalize('NFD')
    .replace(/[̀-ͯ]/g, '')
    .toLowerCase()
    .replace(/\s+/g, ' ')
    .trim();
}

export interface TextStorage {
  saveText(path: string, json: string): Promise<void>;
  readFile(path: string): Promise<Uint8Array>;
}

async function checkWrite(db: Firestore, uid: string, personId: string, docId: string, now: Date) {
  const person = await db.doc(`persons/${personId}`).get();
  const g = person.data()?.acl?.[uid];
  const ok = Array.isArray(g?.perms) && g.perms.includes('write') && (!g.exp || (g.exp as Timestamp).toDate() > now);
  if (!ok) throw new DomainError('permission-denied', 'No tienes permiso sobre los documentos de esta persona.');
  const doc = await db.doc(`persons/${personId}/documents/${docId}`).get();
  if (!doc.exists) throw new DomainError('not-found', 'El documento no existe.');
  return doc;
}

async function store(db: Firestore, io: TextStorage, personId: string, docId: string, text: string,
                     source: 'ocr' | 'pdf', now: Date) {
  const clean = text.slice(0, MAX_TEXT_CHARS);
  const path = `persons/${personId}/documents/${docId}/derived/text.json`;
  await io.saveText(path, JSON.stringify({ source, extractedAt: now.toISOString(), text: clean }));
  await db.doc(`persons/${personId}/documents/${docId}`).update({
    'processing.text': { path, source, chars: clean.length, extractedAt: Timestamp.fromDate(now) },
    searchText: foldText(clean).slice(0, MAX_SEARCH_CHARS),
    updatedAt: FieldValue.serverTimestamp(),
  });
  return { chars: clean.length };
}

/** Guarda el texto que la app reconoció en el teléfono (OCR de una foto). */
export async function saveDocumentText(
  db: Firestore, io: TextStorage, uid: string,
  raw: { personId?: unknown; documentId?: unknown; text?: unknown }, now = new Date(),
): Promise<{ chars: number }> {
  const personId = typeof raw?.personId === 'string' ? raw.personId : '';
  const docId = typeof raw?.documentId === 'string' ? raw.documentId : '';
  const text = typeof raw?.text === 'string' ? raw.text : '';
  if (!personId || !docId) throw new DomainError('invalid-argument', 'Faltan datos del documento.');
  if (text.length > MAX_TEXT_CHARS) throw new DomainError('invalid-argument', 'El texto es demasiado largo.');
  await checkWrite(db, uid, personId, docId, now);
  return store(db, io, personId, docId, text, 'ocr', now);
}

/** Extrae en el servidor la capa de texto de un documento PDF. */
export async function extractPdfText(
  db: Firestore, io: TextStorage, uid: string,
  raw: { personId?: unknown; documentId?: unknown }, now = new Date(),
  parse: (bytes: Uint8Array) => Promise<string> = parsePdf,
): Promise<{ chars: number }> {
  const personId = typeof raw?.personId === 'string' ? raw.personId : '';
  const docId = typeof raw?.documentId === 'string' ? raw.documentId : '';
  if (!personId || !docId) throw new DomainError('invalid-argument', 'Faltan datos del documento.');
  const doc = await checkWrite(db, uid, personId, docId, now);
  const files = (doc.data()!.files as { storagePath: string; mimeType: string }[] | undefined) ?? [];
  const pdf = files.find((f) => f.mimeType === 'application/pdf');
  if (!pdf) throw new DomainError('failed-precondition', 'El documento no tiene un PDF.');
  if (!pdf.storagePath.startsWith(`persons/${personId}/documents/${docId}/`)) {
    throw new DomainError('failed-precondition', 'Ruta de archivo no válida.');
  }
  const text = await parse(await io.readFile(pdf.storagePath));
  return store(db, io, personId, docId, text, 'pdf', now);
}

async function parsePdf(bytes: Uint8Array): Promise<string> {
  const { extractText, getDocumentProxy } = await import('unpdf');
  const pdf = await getDocumentProxy(bytes);
  const { text } = await extractText(pdf, { mergePages: true });
  return Array.isArray(text) ? text.join('\n') : text;
}
