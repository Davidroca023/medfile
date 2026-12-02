import { readFileSync } from 'node:fs';

import { expect, test } from 'vitest';

import { scoreExtraction } from '../src/ai/evaluate.js';
import { ExtractionSchema, type Extraction } from '../src/extract.js';

const empty: Extraction = { documentDate: null, labResults: [], conditions: [], medications: [], allergies: [], immunizations: [] };
const lab = (name: string, value: number | null, unit: string | null) =>
  ({ name, value, valueText: null, unit, refLow: null, refHigh: null, refText: null, date: null });

test('cuenta encontrados, faltantes, de más y errores graves', () => {
  const s = scoreExtraction(
    { labResults: [{ name: 'Hemoglobina', value: 13.5, unit: 'g/dL' }, { name: 'Plaquetas', value: 265000, unit: '/mm3' }] } as never,
    { ...empty, labResults: [lab('HEMOGLOBINA', 135, 'g/dL'), lab('Glucosa', 90, 'mg/dL')] },
  );
  expect(s.expected).toBe(2);
  expect(s.found).toBe(1);
  expect(s.missing).toEqual(['labResults: Plaquetas']);
  expect(s.extra).toEqual(['labResults: Glucosa']);
  expect(s.seriousErrors).toHaveLength(1); // 135 en vez de 13.5
  expect(s.fieldsCorrect).toBe(1); // la unidad sí
});

test('un caso sin datos esperados penaliza lo inventado', () => {
  const s = scoreExtraction({}, { ...empty, conditions: [{ name: 'Inventado', icd10: null, onsetDate: null, status: null }] });
  expect(s.expected).toBe(0);
  expect(s.extra).toHaveLength(1);
});

test('los casos de prueba son válidos y la extracción perfecta saca 100 %', () => {
  const casos = JSON.parse(readFileSync('eval/casos.json', 'utf8')) as { id: string; texto: string; esperado: Partial<Extraction> }[];
  expect(casos.length).toBeGreaterThanOrEqual(10);
  for (const c of casos) {
    expect(c.texto).not.toMatch(/\b\d{7,10}\b/); // sin números de documento reales
    // Construye una "extracción perfecta" desde lo esperado, completando con null.
    const fill = <T extends object>(xs: unknown[] | undefined, keys: string[]) =>
      (xs ?? []).map((x) => Object.fromEntries(keys.map((k) => [k, (x as Record<string, unknown>)[k] ?? null]))) as T[];
    const perfect = ExtractionSchema.parse({
      documentDate: null,
      labResults: fill(c.esperado.labResults, ['name', 'value', 'valueText', 'unit', 'refLow', 'refHigh', 'refText', 'date']),
      conditions: fill(c.esperado.conditions, ['name', 'icd10', 'onsetDate', 'status']),
      medications: fill(c.esperado.medications, ['name', 'dose', 'frequency', 'startDate', 'endDate']),
      allergies: fill(c.esperado.allergies, ['substance', 'reaction', 'severity']),
      immunizations: fill(c.esperado.immunizations, ['vaccine', 'date', 'doseNumber', 'lot']),
    });
    const s = scoreExtraction(c.esperado, perfect);
    expect(s.found, c.id).toBe(s.expected);
    expect(s.seriousErrors, c.id).toEqual([]);
    expect(s.fieldsCorrect, c.id).toBe(s.fieldsChecked);
  }
});
