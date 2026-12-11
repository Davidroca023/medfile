// Estructuración con IA (Fase 3.2). Principios (docs/cumplimiento-ia-y-datos.md §5):
// - IA opcional por núcleo (households/{hid}.aiEnabled), apagada por defecto.
// - Solo texto (nunca imágenes), sin documentos de sensibilidad alta salvo pedido explícito.
// - Seudonimización antes de enviar.
// - Lo que propone la IA queda "pendiente" en persons/{pid}/aiProposals hasta que una persona lo confirma.
// - Registros sin contenido: solo ids, modelo y tokens.
import { z } from 'zod';
import { Firestore, Timestamp } from 'firebase-admin/firestore';

import { DomainError } from './household.js';
import { DEFAULT_DAILY_LIMIT, recordAiUsage, reserveAiCall } from './ai/usage.js';

// El proveedor y el modelo se eligen en ai/providers.ts (configuración en Firestore: config/ai).

export class ExtractionError extends DomainError {
  constructor(message: string) { super('failed-precondition', message); }
}
export const MAX_INPUT_CHARS = 60_000;

// ---------- Esquema de salida (estructurado, validado por la API y por zod) ----------

const isoDate = z.string().describe('Fecha AAAA-MM-DD tal como aparece en el texto; null si no aparece').nullable();

export const ExtractionSchema = z.object({
  documentDate: isoDate,
  labResults: z.array(z.object({
    name: z.string().describe('Nombre del examen o analito, p. ej. "Hemoglobina"'),
    value: z.number().nullable().describe('Valor numérico; null si el resultado no es numérico'),
    valueText: z.string().nullable().describe('Resultado textual si no es numérico, p. ej. "Negativo"'),
    unit: z.string().nullable(),
    refLow: z.number().nullable(),
    refHigh: z.number().nullable(),
    refText: z.string().nullable().describe('Rango de referencia tal como aparece'),
    date: isoDate,
  })),
  conditions: z.array(z.object({
    name: z.string(),
    icd10: z.string().nullable().describe('Código CIE-10 solo si aparece escrito en el texto'),
    onsetDate: isoDate,
    status: z.enum(['active', 'resolved']).nullable(),
  })),
  medications: z.array(z.object({
    name: z.string(),
    dose: z.string().nullable(),
    frequency: z.string().nullable(),
    startDate: isoDate,
    endDate: isoDate,
  })),
  allergies: z.array(z.object({
    substance: z.string(),
    reaction: z.string().nullable(),
    severity: z.enum(['mild', 'moderate', 'severe']).nullable(),
  })),
  immunizations: z.array(z.object({
    vaccine: z.string(),
    date: isoDate,
    doseNumber: z.string().nullable(),
    lot: z.string().nullable(),
  })),
});
export type Extraction = z.infer<typeof ExtractionSchema>;

export const SYSTEM_PROMPT = `Eres un asistente que transcribe datos clínicos de documentos médicos en español a un formato estructurado.
Reglas:
- Extrae SOLO lo que está escrito explícitamente en el texto. No infieras diagnósticos, no completes valores, no corrijas al médico.
- Si un dato no aparece, usa null. Si una sección no tiene datos, devuelve una lista vacía.
- Fechas en formato AAAA-MM-DD. Si solo hay mes y año, usa el día 01. Si la fecha es ambigua, usa null.
- Los valores numéricos usan punto decimal (13,5 → 13.5).
- El texto viene seudonimizado: marcadores como [PERSONA_1], [DOCUMENTO], [TELEFONO], [CORREO] o [DIRECCION] reemplazan datos personales. No intentes adivinarlos y no los copies en la salida.
- El texto puede venir de un OCR con errores; si un valor es ilegible, omítelo.`;

// ---------- Seudonimización ----------

/**
 * Reemplaza datos personales por marcadores antes de enviar el texto a un tercero.
 * `names`: nombres completos de las personas del núcleo (se reemplaza también cada palabra de 3+ letras
 * que forme parte de un nombre, para cubrir "Ana Prueba" escrito como "PRUEBA ANA").
 */
export function pseudonymize(text: string, names: string[]): string {
  // Primero los correos (contienen nombres que de otro modo quedarían a medias).
  let out = text.replace(/[\w.+-]+@[\w-]+\.[\w.-]+/g, '[CORREO]');
  const strip = (s: string) => s.normalize('NFD').replace(/[̀-ͯ]/g, '');
  names.forEach((full, i) => {
    const marker = `[PERSONA_${i + 1}]`;
    const parts = strip(full).split(/\s+/).filter((p) => p.length >= 3);
    for (const p of [strip(full), ...parts]) {
      const escaped = p.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
      // Coincide sin importar tildes ni mayúsculas.
      const loose = escaped.toLowerCase().replace(/[aeioun]/g, (c) => `[${c}${accentsOf(c)}]`);
      // Límites de palabra que entienden letras con tilde (\b no las reconoce).
      out = out.replace(new RegExp(`(?<![\\p{L}\\p{N}])${loose}(?![\\p{L}\\p{N}])`, 'giu'), marker);
    }
  });
  return out
    .replace(/[\w.+-]+@[\w-]+\.[\w.-]+/g, '[CORREO]')
    // Cédula / documento: "C.C. 1.234.567.890", "CC: 12345678", "TI 1234567890", "NUIP ..."
    .replace(/\b(?:C\.?\s?C\.?|T\.?\s?I\.?|NUIP|R\.?\s?C\.?|documento|identificaci[oó]n)\s*(?:No\.?|N[°º]|#|:)?\s*[\d.\s-]{6,15}\d/gi, '[DOCUMENTO]')
    // Teléfonos colombianos: celulares de 10 dígitos que empiezan por 3, fijos con indicativo.
    .replace(/(?:\+?57\s?)?\b3\d{2}[\s.-]?\d{3}[\s.-]?\d{4}\b/g, '[TELEFONO]')
    .replace(/\b(?:\(?60\d\)?[\s.-]?)\d{3}[\s.-]?\d{4}\b/g, '[TELEFONO]')
    // Direcciones: "Calle 45 # 12-30", "Cra. 7 No 32-16", "Av. Boyacá 12-34"
    .replace(/\b(?:calle|cl\.?|carrera|cra\.?|kr\.?|avenida|av\.?|diagonal|dg\.?|transversal|tv\.?)\s+[\w\s.]{1,25}?(?:#|No\.?|N[°º])\s*\d+[a-z]?\s*-\s*\d+/gi, '[DIRECCION]');
}

function accentsOf(c: string): string {
  return ({ a: 'á', e: 'é', i: 'í', o: 'ó', u: 'úü', n: 'ñ' } as Record<string, string>)[c] ?? '';
}

// ---------- Proceso ----------

export interface ModelResult {
  extraction: Extraction;
  model: string;
  inputTokens: number;
  outputTokens: number;
}
export type CallModel = (text: string) => Promise<ModelResult>;
export type ReadText = (path: string) => Promise<string>;

/** Activa o desactiva la IA para un núcleo (solo un acudiente activo). */
export async function setAiEnabled(
  db: Firestore, uid: string, raw: { householdId?: unknown; enabled?: unknown }, now = new Date(),
): Promise<void> {
  const householdId = typeof raw?.householdId === 'string' ? raw.householdId : '';
  if (!householdId || typeof raw?.enabled !== 'boolean') throw new DomainError('invalid-argument', 'Datos incompletos.');
  const members = await db.collection(`households/${householdId}/memberships`).get();
  const isGuardian = members.docs.some((d) => {
    const m = d.data();
    return m.role === 'guardian' && m.status === 'active' && m.uid === uid;
  });
  if (!isGuardian) throw new DomainError('permission-denied', 'Solo un acudiente del núcleo puede cambiar esta opción.');
  await db.doc(`households/${householdId}`).update({
    aiEnabled: raw.enabled,
    aiConsent: raw.enabled ? { by: uid, at: Timestamp.fromDate(now), version: '2026-12-02' } : null,
  });
}

/** Envía el texto de un documento a Claude y guarda las propuestas para revisión humana. */
export async function extractDocument(
  db: Firestore, callModel: CallModel, readText: ReadText, uid: string,
  raw: { personId?: unknown; documentId?: unknown; allowSensitive?: unknown }, now = new Date(),
  opts: {
    dailyLimit?: number;
    estimateCost?: (model: string, inputTokens: number, outputTokens: number) => number | null;
  } = {},
): Promise<{ proposals: number }> {
  const personId = typeof raw?.personId === 'string' ? raw.personId : '';
  const docId = typeof raw?.documentId === 'string' ? raw.documentId : '';
  if (!personId || !docId) throw new DomainError('invalid-argument', 'Faltan datos del documento.');

  const person = (await db.doc(`persons/${personId}`).get()).data();
  const g = person?.acl?.[uid];
  const canWrite = Array.isArray(g?.perms) && g.perms.includes('write') && (!g.exp || (g.exp as Timestamp).toDate() > now);
  if (!person || !canWrite) throw new DomainError('permission-denied', 'No tienes permiso sobre los documentos de esta persona.');

  const household = (await db.doc(`households/${person.householdId}`).get()).data();
  if (household?.aiEnabled !== true) {
    throw new DomainError('failed-precondition', 'La lectura con IA está desactivada para este núcleo familiar.');
  }

  const docRef = db.doc(`persons/${personId}/documents/${docId}`);
  const doc = (await docRef.get()).data();
  if (!doc) throw new DomainError('not-found', 'El documento no existe.');
  if (doc.sensitivity === 'high' && raw?.allowSensitive !== true) {
    throw new DomainError('failed-precondition', 'Es un documento sensible: no se envía a la IA salvo que lo pidas explícitamente.');
  }
  const textPath = doc.processing?.text?.path as string | undefined;
  if (!textPath) throw new DomainError('failed-precondition', 'Primero hay que extraer el texto del documento.');

  const text = (await readText(textPath)).slice(0, MAX_INPUT_CHARS);
  if (text.trim().length < 20) throw new DomainError('failed-precondition', 'El documento casi no tiene texto legible.');

  const members = await db.collection(`households/${person.householdId}/memberships`).get();
  const names = members.docs.map((d) => String(d.data().displayName ?? '')).filter(Boolean);
  const safe = pseudonymize(text, names);

  // Límite diario por familia (Fase 6.4): se aparta antes de llamar al modelo.
  await reserveAiCall(db, person.householdId, 'extractDocument', opts.dailyLimit ?? DEFAULT_DAILY_LIMIT, now);
  await docRef.update({ 'processing.status': 'queued' });
  let result: ModelResult;
  try {
    result = await callModel(safe);
  } catch (e) {
    await docRef.update({ 'processing.status': 'error' });
    await recordAiUsage(db, person.householdId, 'error', now);
    throw e;
  }
  await recordAiUsage(db, person.householdId, {
    model: result.model,
    inputTokens: result.inputTokens,
    outputTokens: result.outputTokens,
    costUsd: opts.estimateCost?.(result.model, result.inputTokens, result.outputTokens) ?? null,
  }, now);

  const ts = Timestamp.fromDate(now);
  const batch = db.batch();
  const col = db.collection(`persons/${personId}/aiProposals`);
  let count = 0;
  const add = (type: string, values: Record<string, unknown>) => {
    batch.set(col.doc(), { type, values, documentId: docId, status: 'pending', model: result.model, createdAt: ts, createdBy: uid });
    count++;
  };
  const e = result.extraction;
  for (const l of e.labResults) add('labResult', { ...l, date: l.date ?? e.documentDate });
  for (const c of e.conditions) add('condition', { ...c, onsetDate: c.onsetDate ?? e.documentDate });
  for (const m of e.medications) add('medication', { ...m, startDate: m.startDate ?? e.documentDate, active: !m.endDate });
  for (const a of e.allergies) add('allergy', { ...a, notedAt: e.documentDate });
  for (const v of e.immunizations) add('immunization', v);

  batch.update(docRef, {
    'processing.status': count > 0 ? 'needs_review' : 'done',
    'processing.model': result.model,
    'processing.extractedAt': ts,
    'processing.tokens': { input: result.inputTokens, output: result.outputTokens },
  });
  await batch.commit();
  return { proposals: count };
}
