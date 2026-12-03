// Convierte lo que la familia compartió por el enlace en un Bundle FHIR R4 (D21/D22),
// para que el médico lo importe en su software. Mismo mapeo que la exportación de la app
// (lib/features/export/domain/fhir_bundle.dart). Se arma en el navegador con los datos ya
// recibidos: no hay otra llamada al servidor. Los documentos van solo como ficha (sin archivo).
'use strict';

const FHIR_ICD10 = 'http://hl7.org/fhir/sid/icd-10';
// Tipo de documento → código HL7 v2-0203 y nombre (D25).
const FHIR_ID_TYPES = {
  RC: ['BCT', 'Registro civil'], TI: ['NI', 'Tarjeta de identidad'], CC: ['NI', 'Cédula de ciudadanía'],
  CE: ['PRC', 'Cédula de extranjería'], PA: ['PPN', 'Pasaporte'], PPT: ['PRC', 'Permiso por protección temporal'],
};

// eslint-disable-next-line no-unused-vars
function buildFhirBundle(data, categoryLabels) {
  const uuid = () => crypto.randomUUID();
  const day = (iso) => (iso ? String(iso).slice(0, 10) : null);
  const txt = (v) => (typeof v === 'string' && v.trim() ? v.trim() : null);
  const entries = [];
  const add = (resource) => {
    const id = uuid();
    entries.push({ fullUrl: `urn:uuid:${id}`, resource: { resourceType: resource.resourceType, id, ...resource } });
  };
  const clean = (o) => Object.fromEntries(Object.entries(o).filter(([, v]) => v !== null && v !== undefined));
  const note = (n) => (txt(n) ? [{ text: txt(n) }] : null);
  const concept = (text, icd10) => clean({
    coding: txt(icd10) ? [{ system: FHIR_ICD10, code: txt(icd10) }] : null,
    text: text || 'Sin nombre',
  });

  const p = data.person;
  const idType = p.identifier && FHIR_ID_TYPES[p.identifier.type];
  const idNumber = p.identifier && txt(p.identifier.number);
  const patientId = uuid();
  entries.push({
    fullUrl: `urn:uuid:${patientId}`,
    resource: clean({
      resourceType: 'Patient', id: patientId,
      identifier: idType && idNumber ? [{
        use: 'official',
        type: { coding: [{ system: 'http://terminology.hl7.org/CodeSystem/v2-0203', code: idType[0] }], text: idType[1] },
        value: idNumber,
      }] : null,
      name: [{ text: p.fullName }],
      gender: ['female', 'male', 'other'].includes(p.sexAtBirth) ? p.sexAtBirth : null,
      birthDate: day(p.birthDate),
    }),
  });
  const patient = { reference: `urn:uuid:${patientId}`, display: p.fullName };
  const r = data.records || {};

  for (const a of r.allergies || []) {
    const severity = ['mild', 'moderate', 'severe'].includes(a.severity) ? a.severity : null;
    add(clean({
      resourceType: 'AllergyIntolerance', patient,
      code: { text: txt(a.substance) || 'Sin nombre' },
      onsetDateTime: day(a.notedAt),
      reaction: txt(a.reaction) || severity
        ? [clean({ manifestation: [{ text: txt(a.reaction) || 'No especificada' }], severity })] : null,
      note: note(a.notes),
    }));
  }
  for (const m of r.medications || []) {
    const end = day(m.endDate);
    const start = day(m.startDate);
    const dosage = [txt(m.dose), txt(m.frequency)].filter(Boolean).join(', ');
    add(clean({
      resourceType: 'MedicationStatement',
      status: m.active ? 'active' : (end ? 'completed' : 'unknown'),
      medicationCodeableConcept: clean({
        coding: txt(m.atc) ? [{ system: 'http://www.whocc.no/atc', code: txt(m.atc).toUpperCase() }] : null,
        text: txt(m.name) || 'Sin nombre',
      }),
      subject: patient,
      effectivePeriod: start || (end && !m.active) ? clean({ start, end: m.active ? null : end }) : null,
      dosage: dosage ? [{ text: dosage }] : null,
      note: note(m.notes),
    }));
  }
  for (const c of r.conditions || []) {
    add(clean({
      resourceType: 'Condition',
      clinicalStatus: ['active', 'resolved'].includes(c.status)
        ? { coding: [{ system: 'http://terminology.hl7.org/CodeSystem/condition-clinical', code: c.status }] } : null,
      code: concept(txt(c.name), c.icd10),
      subject: patient,
      onsetDateTime: day(c.onsetDate),
      note: note(c.notes),
    }));
  }
  for (const v of r.immunizations || []) {
    const date = day(v.date);
    add(clean({
      resourceType: 'Immunization', status: 'completed',
      vaccineCode: { text: txt(v.vaccine) || 'Sin nombre' },
      patient,
      occurrenceDateTime: date,
      occurrenceString: date ? null : 'Fecha desconocida',
      lotNumber: txt(v.lot),
      protocolApplied: txt(v.doseNumber) ? [{ doseNumberString: txt(v.doseNumber) }] : null,
      note: note(v.notes),
    }));
  }
  // Síntomas reportados por la familia (D26). Sin nota de voz: esta página no la entrega.
  const severity = { mild: 'Leve', moderate: 'Moderada', severe: 'Fuerte' };
  for (const s of r.symptoms || []) {
    const start = day(s.onset);
    add(clean({
      resourceType: 'Observation', status: 'final',
      category: [{ coding: [{ system: 'http://terminology.hl7.org/CodeSystem/observation-category', code: 'survey' }],
        text: 'Síntoma reportado por la familia' }],
      code: { text: txt(s.description) || 'Síntoma (nota de voz)' },
      subject: patient,
      effectivePeriod: start ? clean({ start, end: day(s.endDate) }) : null,
      valueString: severity[s.severity] ? `Intensidad: ${severity[s.severity]}` : null,
    }));
  }
  for (const d of data.documents || []) {
    const date = day(d.examDate);
    add(clean({
      resourceType: 'DocumentReference', status: 'current',
      type: { text: d.subtype || categoryLabels[d.category] || d.category },
      subject: patient,
      date: date ? `${date}T12:00:00.000Z` : null,
      author: txt(d.institution) ? [{ display: txt(d.institution) }] : null,
      description: d.title,
      // Solo la ficha: los enlaces a los archivos vencen en 15 minutos y no se incluyen.
      content: [{ attachment: clean({ title: d.title, contentType: d.files?.[0]?.mimeType }) }],
    }));
  }

  const now = new Date().toISOString();
  return { resourceType: 'Bundle', id: uuid(), meta: { lastUpdated: now }, type: 'collection', timestamp: now, entry: entries };
}
