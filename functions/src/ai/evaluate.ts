// Calificación de una extracción contra lo esperado (banco de pruebas de la Fase 3.5).
// Solo se usa con documentos FICTICIOS.
import type { Extraction } from '../extract.js';

type Section = keyof Omit<Extraction, 'documentDate'>;
export const SECTIONS: Section[] = ['labResults', 'conditions', 'medications', 'allergies', 'immunizations'];

const KEY: Record<Section, string> = {
  labResults: 'name', conditions: 'name', medications: 'name', allergies: 'substance', immunizations: 'vaccine',
};
/** Campos que, si están mal, cuentan como error grave (cambian el significado clínico). */
const CRITICAL: Record<Section, string[]> = {
  labResults: ['value', 'unit'],
  conditions: ['icd10'],
  medications: ['dose'],
  allergies: [],
  immunizations: ['date'],
};

export const fold = (s: unknown) =>
  String(s ?? '').normalize('NFD').replace(/[̀-ͯ]/g, '').toLowerCase().replace(/[^a-z0-9.]+/g, ' ').trim();

function same(a: unknown, b: unknown): boolean {
  if (typeof a === 'number' || typeof b === 'number') return Number(a) === Number(b);
  return fold(a) === fold(b);
}

export interface Score {
  expected: number;
  found: number;
  missing: string[];
  extra: string[];
  fieldsChecked: number;
  fieldsCorrect: number;
  seriousErrors: string[];
}

/**
 * Empareja cada elemento esperado con uno extraído por su nombre (contenido uno en el otro,
 * sin tildes ni mayúsculas) y compara los campos que el caso define (los demás se ignoran).
 */
export function scoreExtraction(expected: Partial<Extraction>, actual: Extraction): Score {
  const s: Score = { expected: 0, found: 0, missing: [], extra: [], fieldsChecked: 0, fieldsCorrect: 0, seriousErrors: [] };
  for (const sec of SECTIONS) {
    const exp = (expected[sec] ?? []) as Record<string, unknown>[];
    const act = [...((actual[sec] ?? []) as Record<string, unknown>[])];
    for (const e of exp) {
      s.expected++;
      const name = fold(e[KEY[sec]]);
      const i = act.findIndex((a) => {
        const n = fold(a[KEY[sec]]);
        return n.length > 0 && (n.includes(name) || name.includes(n));
      });
      if (i < 0) {
        s.missing.push(`${sec}: ${e[KEY[sec]]}`);
        continue;
      }
      s.found++;
      const a = act.splice(i, 1)[0];
      for (const [k, v] of Object.entries(e)) {
        if (k === KEY[sec]) continue;
        s.fieldsChecked++;
        if (same(v, a[k])) s.fieldsCorrect++;
        else if (CRITICAL[sec].includes(k)) s.seriousErrors.push(`${sec}: ${e[KEY[sec]]}.${k} esperado ${v}, obtenido ${a[k]}`);
      }
    }
    for (const a of act) s.extra.push(`${sec}: ${a[KEY[sec]]}`);
  }
  return s;
}
