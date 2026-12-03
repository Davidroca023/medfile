// Historia de una persona → recursos FHIR R4 (D21/D22). Puro: sin Firebase.
// Mismo mapeo que la exportación de la app (lib/features/export/domain/fhir_bundle.dart) y que la
// página del médico (hosting/public/fhir.js). Aquí los ids son los de Firestore, para que un
// software que importe dos veces reconozca los mismos recursos.

export type Json = Record<string, unknown>;

/** Secciones que una familia puede autorizar a un software. */
export const SECTIONS = ['clinical', 'growth', 'labs', 'documents'] as const;
export type Section = (typeof SECTIONS)[number];

export interface FhirScope {
  sections: Section[];
  excludeSensitive: boolean;
  files: boolean;
}

export interface RecordDoc { id: string; [k: string]: unknown }

export interface HistoryData {
  personId: string;
  person: { fullName?: unknown; birthDate?: unknown; sexAtBirth?: unknown; identifier?: unknown };
  allergies: RecordDoc[];
  medications: RecordDoc[];
  conditions: RecordDoc[];
  immunizations: RecordDoc[];
  familyHistory: RecordDoc[];
  symptoms?: RecordDoc[]; // D26: síntomas (y su nota de voz si se autorizaron archivos)
  observations: RecordDoc[]; // category 'growth' | 'lab'
  documents: RecordDoc[];
}

const ICD10 = 'http://hl7.org/fhir/sid/icd-10';
const ATC = 'http://www.whocc.no/atc'; // D26: código ATC opcional del medicamento
const LOINC = 'http://loinc.org';
const UCUM = 'http://unitsofmeasure.org';

export const GROWTH_LOINC: Record<string, [string, string, string]> = {
  weight: ['29463-7', 'Peso corporal', 'kg'],
  height: ['8302-2', 'Talla', 'cm'],
  head: ['9843-4', 'Perímetro cefálico', 'cm'],
  bmi: ['39156-5', 'Índice de masa corporal', 'kg/m2'],
};

export const RELATIVE_CODES: Record<string, string> = {
  paternal_grandfather: 'PGRFTH', paternal_grandmother: 'PGRMTH',
  maternal_grandfather: 'MGRFTH', maternal_grandmother: 'MGRMTH',
  father: 'FTH', mother: 'MTH', sibling: 'SIB',
  paternal_uncle_aunt: 'EXT', maternal_uncle_aunt: 'EXT', other: 'FAMMEMB',
};

const RELATIVE_LABELS: Record<string, string> = {
  paternal_grandfather: 'Abuelo paterno', paternal_grandmother: 'Abuela paterna',
  maternal_grandfather: 'Abuelo materno', maternal_grandmother: 'Abuela materna',
  father: 'Padre', mother: 'Madre', sibling: 'Hermano o hermana',
  paternal_uncle_aunt: 'Tío o tía paterna', maternal_uncle_aunt: 'Tío o tía materna', other: 'Otro pariente',
};

export const CATEGORY_LABELS: Record<string, string> = {
  laboratorio: 'Laboratorio clínico', imagenes: 'Imágenes diagnósticas',
  patologia_genetica: 'Patología y genética', pruebas_funcionales: 'Pruebas funcionales',
  consulta: 'Consulta', urgencias: 'Urgencias', hospitalizacion: 'Hospitalización',
  cirugias_procedimientos: 'Cirugías y procedimientos', diagnosticos: 'Diagnósticos',
  medicamentos: 'Medicamentos', ordenes_autorizaciones: 'Órdenes y autorizaciones',
  vacunacion: 'Vacunación', crecimiento_desarrollo: 'Crecimiento y desarrollo',
  salud_oral: 'Salud oral', vision_audicion: 'Visión y audición', terapias: 'Terapias y rehabilitación',
  salud_mental: 'Salud mental', nutricion: 'Nutrición', certificados: 'Certificados e incapacidades',
  consentimientos_informados: 'Consentimientos informados', respaldo_cuidado: 'Respaldo de cuidado', otro: 'Otro',
};

/** Tipos de documento colombianos → código HL7 v2-0203 y nombre (D25). Los códigos propios de
 * HL7 Colombia Core se agregan con los perfiles del RDA (6.2). */
export const ID_TYPES: Record<string, [string, string]> = {
  RC: ['BCT', 'Registro civil'], TI: ['NI', 'Tarjeta de identidad'], CC: ['NI', 'Cédula de ciudadanía'],
  CE: ['PRC', 'Cédula de extranjería'], PA: ['PPN', 'Pasaporte'], PPT: ['PRC', 'Permiso por protección temporal'],
};

/** Patient.identifier a partir de { type, number } de la persona, o null. */
export function patientIdentifier(v: unknown): Json[] | null {
  const r = (v ?? {}) as { type?: unknown; number?: unknown };
  const t = typeof r.type === 'string' ? ID_TYPES[r.type] : undefined;
  const n = typeof r.number === 'string' ? r.number.trim() : '';
  if (!t || !n) return null;
  return [{
    use: 'official',
    type: { coding: [{ system: 'http://terminology.hl7.org/CodeSystem/v2-0203', code: t[0] }], text: t[1] },
    value: n,
  }];
}

const bogota = new Intl.DateTimeFormat('en-CA', { timeZone: 'America/Bogota', year: 'numeric', month: '2-digit', day: '2-digit' });

/** Fecha FHIR (AAAA-MM-DD) en hora de Colombia; acepta Date, Timestamp de Firestore o texto ISO. */
export function fhirDate(v: unknown): string | null {
  if (v == null) return null;
  if (typeof v === 'string') return /^\d{4}-\d{2}-\d{2}/.test(v) ? v.slice(0, 10) : null;
  const d = v instanceof Date ? v : typeof (v as { toDate?: unknown }).toDate === 'function'
    ? (v as { toDate: () => Date }).toDate() : null;
  return d && !Number.isNaN(d.getTime()) ? bogota.format(d) : null;
}

const txt = (v: unknown) => (typeof v === 'string' && v.trim() ? v.trim() : null);
const num = (v: unknown) => (typeof v === 'number' && Number.isFinite(v) ? v : null);

/** Quita las claves vacías (FHIR no admite null ni listas vacías). */
function clean<T extends Json>(o: T): T {
  return Object.fromEntries(Object.entries(o).filter(([, v]) => v !== null && v !== undefined
    && !(Array.isArray(v) && v.length === 0))) as T;
}

const note = (n: unknown) => (txt(n) ? [{ text: txt(n) }] : null);
const concept = (text: string | null, icd10: unknown) => clean({
  coding: txt(icd10) ? [{ system: ICD10, code: txt(icd10) }] : null,
  text: text ?? 'Sin nombre',
});
const category = (code: string) => [{
  coding: [{ system: 'http://terminology.hl7.org/CodeSystem/observation-category', code }],
}];

export const SEVERITY_LABELS: Record<string, string> = { mild: 'Leve', moderate: 'Moderada', severe: 'Fuerte' };

/** Síntoma reportado por la familia → Observation (categoría survey). D26. */
export function symptomObservation(s: RecordDoc, subject: Json, voiceRef: string | null): Json {
  const start = fhirDate(s.onset);
  const end = fhirDate(s.endDate);
  return {
    resourceType: 'Observation', id: s.id, status: 'final',
    category: [{ coding: [{ system: 'http://terminology.hl7.org/CodeSystem/observation-category', code: 'survey' }],
      text: 'Síntoma reportado por la familia' }],
    code: { text: txt(s.description) ?? 'Síntoma (nota de voz)' },
    subject,
    effectivePeriod: start ? clean({ start, end }) : null,
    valueString: SEVERITY_LABELS[String(s.severity)] ? `Intensidad: ${SEVERITY_LABELS[String(s.severity)]}` : null,
    derivedFrom: voiceRef ? [{ reference: voiceRef, display: 'Nota de voz' }] : null,
  };
}

export function isSensitiveDocument(d: RecordDoc): boolean {
  return d.sensitivity === 'high'; // la app lo guarda según el catálogo al subir el documento
}

export interface MappingOptions {
  /** URL absoluta de un archivo para DocumentReference (solo si se autorizaron archivos). */
  fileUrl?: (docId: string, index: number) => string;
  /** URL absoluta de la nota de voz de un síntoma (solo si se autorizaron archivos). */
  audioUrl?: (symptomId: string) => string;
}

/** Recursos FHIR de lo que el alcance permite. El primero siempre es la persona (Patient). */
export function buildResources(data: HistoryData, scope: FhirScope, opts: MappingOptions = {}): Json[] {
  const pid = data.personId;
  const p = data.person;
  const fullName = txt(p.fullName) ?? '';
  const subject = { reference: `Patient/${pid}`, display: fullName };
  const out: Json[] = [clean({
    resourceType: 'Patient', id: pid,
    identifier: patientIdentifier(p.identifier),
    name: [{ text: fullName }],
    gender: ['female', 'male', 'other'].includes(String(p.sexAtBirth)) ? p.sexAtBirth : null,
    birthDate: fhirDate(p.birthDate),
  })];
  const has = (s: Section) => scope.sections.includes(s);

  if (has('clinical')) {
    for (const a of data.allergies) {
      const severity = ['mild', 'moderate', 'severe'].includes(String(a.severity)) ? a.severity : null;
      out.push(clean({
        resourceType: 'AllergyIntolerance', id: a.id, patient: subject,
        code: { text: txt(a.substance) ?? 'Sin nombre' },
        onsetDateTime: fhirDate(a.notedAt),
        reaction: txt(a.reaction) || severity
          ? [clean({ manifestation: [{ text: txt(a.reaction) ?? 'No especificada' }], severity })] : null,
        note: note(a.notes),
      }));
    }
    for (const m of data.medications) {
      const active = m.active === true;
      const start = fhirDate(m.startDate);
      const end = active ? null : fhirDate(m.endDate);
      const dosage = [txt(m.dose), txt(m.frequency)].filter(Boolean).join(', ');
      out.push(clean({
        resourceType: 'MedicationStatement', id: m.id,
        status: active ? 'active' : (fhirDate(m.endDate) ? 'completed' : 'unknown'),
        medicationCodeableConcept: clean({
          coding: txt(m.atc) ? [{ system: ATC, code: txt(m.atc)!.toUpperCase() }] : null,
          text: txt(m.name) ?? 'Sin nombre',
        }),
        subject,
        effectivePeriod: start || end ? clean({ start, end }) : null,
        dosage: dosage ? [{ text: dosage }] : null,
        note: note(m.notes),
      }));
    }
    for (const c of data.conditions) {
      out.push(clean({
        resourceType: 'Condition', id: c.id,
        clinicalStatus: ['active', 'resolved'].includes(String(c.status))
          ? { coding: [{ system: 'http://terminology.hl7.org/CodeSystem/condition-clinical', code: c.status }] } : null,
        code: concept(txt(c.name), c.icd10),
        subject,
        onsetDateTime: fhirDate(c.onsetDate),
        note: note(c.notes),
      }));
    }
    for (const v of data.immunizations) {
      const date = fhirDate(v.date);
      out.push(clean({
        resourceType: 'Immunization', id: v.id, status: 'completed',
        vaccineCode: { text: txt(v.vaccine) ?? 'Sin nombre' },
        patient: subject,
        occurrenceDateTime: date,
        occurrenceString: date ? null : 'Fecha desconocida',
        lotNumber: txt(v.lot),
        protocolApplied: txt(v.doseNumber) ? [{ doseNumberString: txt(v.doseNumber) }] : null,
        note: note(v.notes),
      }));
    }
    for (const f of data.familyHistory) {
      const rel = String(f.relative ?? 'other');
      out.push(clean({
        resourceType: 'FamilyMemberHistory', id: f.id, status: 'completed', patient: subject,
        relationship: {
          coding: [{ system: 'http://terminology.hl7.org/CodeSystem/v3-RoleCode', code: RELATIVE_CODES[rel] ?? 'FAMMEMB' }],
          text: RELATIVE_LABELS[rel] ?? 'Pariente',
        },
        condition: [clean({ code: concept(txt(f.condition), f.icd10), onsetString: txt(f.ageAtOnset) })],
      }));
    }
    for (const s of data.symptoms ?? []) {
      const voice = scope.files && opts.audioUrl && txt(s.audioPath) ? opts.audioUrl(s.id) : null;
      if (voice) {
        out.push({
          resourceType: 'DocumentReference', id: `sym-${s.id}`, status: 'current',
          type: { text: 'Nota de voz de un síntoma' }, subject,
          content: [{ attachment: clean({ contentType: 'audio/mp4', url: voice, title: 'Nota de voz' }) }],
        });
      }
      out.push(clean(symptomObservation(s, subject, voice ? `DocumentReference/sym-${s.id}` : null)));
    }
  }

  if (has('growth')) {
    const growth = data.observations.filter((o) => o.category === 'growth' && GROWTH_LOINC[String(o.code)]);
    // IMC calculado con peso y talla del mismo día (como en la app).
    const byDay = new Map<string, Record<string, number>>();
    for (const o of growth) {
      const day = fhirDate(o.date);
      const value = num(o.value);
      if (!day || value === null) continue;
      (byDay.get(day) ?? byDay.set(day, {}).get(day)!)[String(o.code)] = value;
    }
    const growthObs = (id: string, code: string, day: string, value: number): Json => {
      const [loinc, display, unit] = GROWTH_LOINC[code];
      return {
        resourceType: 'Observation', id, status: 'final', category: category('vital-signs'),
        code: { coding: [{ system: LOINC, code: loinc, display }], text: display },
        subject, effectiveDateTime: day,
        valueQuantity: { value: Math.round(value * 100) / 100, unit, system: UCUM, code: unit },
      };
    };
    for (const o of growth) {
      const day = fhirDate(o.date);
      const value = num(o.value);
      if (day && value !== null) out.push(growthObs(o.id, String(o.code), day, value));
    }
    for (const [day, v] of [...byDay].sort()) {
      if (v.weight && v.height) out.push(growthObs(`bmi-${day}`, 'bmi', day, v.weight / (v.height / 100) ** 2));
    }
  }

  if (has('labs')) {
    for (const l of data.observations.filter((o) => o.category === 'lab')) {
      const unit = txt(l.unit);
      const value = num(l.value);
      const low = num(l.refLow);
      const high = num(l.refHigh);
      const qty = (v: number) => clean({ value: v, unit });
      const flag = value === null || (low === null && high === null) ? null
        : low !== null && value < low ? 'L' : high !== null && value > high ? 'H' : 'N';
      const flagText: Record<string, string> = { L: 'Bajo', N: 'En rango', H: 'Alto' };
      out.push(clean({
        resourceType: 'Observation', id: l.id, status: 'final', category: category('laboratory'),
        code: { text: txt(l.name) ?? 'Examen' },
        subject,
        effectiveDateTime: fhirDate(l.date ?? l.createdAt),
        valueQuantity: value !== null ? qty(value) : null,
        valueString: value === null ? txt(l.valueText) : null,
        interpretation: flag ? [{
          coding: [{ system: 'http://terminology.hl7.org/CodeSystem/v3-ObservationInterpretation', code: flag }],
          text: flagText[flag],
        }] : null,
        referenceRange: low !== null || high !== null || txt(l.refText)
          ? [clean({ low: low !== null ? qty(low) : null, high: high !== null ? qty(high) : null, text: txt(l.refText) })]
          : null,
      }));
    }
  }

  if (has('documents')) {
    for (const d of data.documents) {
      if (d.deletedAt || (d.status !== undefined && d.status !== 'ready')) continue;
      if (scope.excludeSensitive && isSensitiveDocument(d)) continue;
      const files = Array.isArray(d.files) ? d.files as { mimeType?: string }[] : [];
      const day = fhirDate(d.examDate);
      const title = txt(d.title) ?? 'Documento';
      const content = scope.files && opts.fileUrl && files.length > 0
        ? files.map((f, i) => ({ attachment: clean({ title, contentType: f.mimeType, url: opts.fileUrl!(d.id, i) }) }))
        : [{ attachment: clean({ title, contentType: files[0]?.mimeType }) }];
      out.push(clean({
        resourceType: 'DocumentReference', id: d.id, status: 'current',
        type: { text: txt(d.subtype) ?? CATEGORY_LABELS[String(d.category)] ?? String(d.category ?? 'Documento') },
        subject,
        date: day ? `${day}T12:00:00-05:00` : null,
        author: txt(d.institution) ? [{ display: txt(d.institution) }] : null,
        description: title,
        content,
      }));
    }
  }
  return out;
}

/** Bundle de resultados (searchset) con fullUrl absolutos. */
export function searchsetBundle(base: string, resources: Json[], id: string, now: Date): Json {
  return {
    resourceType: 'Bundle', id, type: 'searchset', timestamp: now.toISOString(),
    meta: { lastUpdated: now.toISOString() },
    total: resources.length,
    entry: resources.map((r) => ({ fullUrl: `${base}/${r.resourceType}/${r.id}`, resource: r, search: { mode: 'match' } })),
  };
}
