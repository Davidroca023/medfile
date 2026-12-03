// Página del médico: abre un enlace temporal de MedFile (Fase 2.6).
// El token viaja en el fragmento (#...) para que no quede en registros de servidores.
'use strict';

const CATEGORY = {
  laboratorio: 'Laboratorio clínico', imagenes: 'Imágenes diagnósticas',
  patologia_genetica: 'Patología y genética', pruebas_funcionales: 'Pruebas funcionales',
  consulta: 'Consulta', urgencias: 'Urgencias', hospitalizacion: 'Hospitalización',
  cirugias_procedimientos: 'Cirugías y procedimientos', diagnosticos: 'Diagnósticos',
  medicamentos: 'Medicamentos', ordenes_autorizaciones: 'Órdenes y autorizaciones',
  vacunacion: 'Vacunación', crecimiento_desarrollo: 'Crecimiento y desarrollo',
  salud_oral: 'Salud oral', vision_audicion: 'Visión y audición', terapias: 'Terapias y rehabilitación',
  salud_mental: 'Salud mental', nutricion: 'Nutrición', certificados: 'Certificados e incapacidades',
  consentimientos_informados: 'Consentimientos informados', otro: 'Otro',
};
const SEVERITY = { mild: 'Leve', moderate: 'Moderada', severe: 'Grave' };
const STATUS = { active: 'Activo', resolved: 'Resuelto' };
const SYMPTOM_SEVERITY = { mild: 'Leve', moderate: 'Moderada', severe: 'Fuerte' };
const SEX = { female: 'Femenino', male: 'Masculino', other: 'Otro' };

const $ = (id) => document.getElementById(id);
const show = (id) => { for (const s of ['loading', 'pin', 'error', 'content']) $(s).hidden = s !== id; };
const fmtDate = (iso) => (iso ? new Date(iso).toLocaleDateString('es-CO', { year: 'numeric', month: 'short', day: 'numeric' }) : '');

function el(tag, text, cls) {
  const e = document.createElement(tag);
  if (text != null) e.textContent = text; // siempre texto: nunca HTML de los datos
  if (cls) e.className = cls;
  return e;
}

function ageFrom(birth) {
  if (!birth) return '';
  const b = new Date(birth + 'T00:00:00');
  const n = new Date();
  let years = n.getFullYear() - b.getFullYear();
  if (n < new Date(n.getFullYear(), b.getMonth(), b.getDate())) years--;
  return years >= 2 ? `${years} años` : `${Math.max(0, (n.getFullYear() - b.getFullYear()) * 12 + n.getMonth() - b.getMonth())} meses`;
}

async function open(token, pin) {
  const res = await fetch('/api/open', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ data: { token, pin } }),
    cache: 'no-store',
    referrerPolicy: 'no-referrer',
  });
  const body = await res.json().catch(() => ({}));
  if (body.error) throw new Error(body.error.message || 'No se pudo abrir el enlace.');
  return body.result;
}

function recordSection(title, items, render) {
  if (!items || items.length === 0) return null;
  const card = el('div', null, 'card');
  card.append(el('h2', title));
  const ul = el('ul', null, 'list');
  for (const it of items) {
    const [main, meta] = render(it);
    const li = el('li');
    li.append(el('div', main));
    if (meta) li.append(el('div', meta, 'meta'));
    ul.append(li);
  }
  card.append(ul);
  return card;
}

const join = (...parts) => parts.filter((p) => p && String(p).trim()).join(' · ');

function render(data) {
  const p = data.person;
  $('person-name').textContent = p.fullName;
  $('person-meta').textContent = join(p.birthDate && `Nació el ${fmtDate(p.birthDate)} (${ageFrom(p.birthDate)})`, SEX[p.sexAtBirth],
    p.identifier && p.identifier.number && `${p.identifier.type} ${p.identifier.number}`);
  $('expires').textContent = `Este enlace vence el ${new Date(data.expiresAt).toLocaleString('es-CO', { dateStyle: 'long', timeStyle: 'short' })}`;

  const r = data.records || {};
  const sections = [
    recordSection('Alergias', r.allergies, (a) => [a.substance, join(a.reaction, SEVERITY[a.severity], a.notes)]),
    recordSection('Medicamentos', r.medications, (m) => [m.name,
      join(m.dose, m.frequency, m.active ? 'en curso' : '', m.startDate && `desde ${fmtDate(m.startDate)}`, m.endDate && `hasta ${fmtDate(m.endDate)}`)]),
    recordSection('Diagnósticos', r.conditions, (c) => [c.name, join(c.icd10, STATUS[c.status], fmtDate(c.onsetDate), c.notes)]),
    recordSection('Vacunas', r.immunizations, (v) => [v.vaccine, join(v.doseNumber, fmtDate(v.date), v.lot && `lote ${v.lot}`)]),
    recordSection('Síntomas', r.symptoms, (s) => [s.description || 'Síntoma (con nota de voz en la app)',
      join(SYMPTOM_SEVERITY[s.severity], s.onset && `desde ${fmtDate(s.onset)}`, s.endDate ? `hasta ${fmtDate(s.endDate)}` : 'en curso')]),
  ].filter(Boolean);
  $('records').replaceChildren(...sections);

  const ul = $('documents');
  ul.replaceChildren();
  for (const d of data.documents) {
    const li = el('li');
    li.append(el('div', d.title));
    li.append(el('div', join(CATEGORY[d.category] || d.category, d.subtype, fmtDate(d.examDate), d.institution), 'meta'));
    const files = el('div', null, 'files');
    d.files.forEach((f, i) => {
      const a = el('a', f.mimeType === 'application/pdf' ? 'Abrir PDF' : 'Ver imagen');
      if (d.files.length > 1) a.textContent += ` ${i + 1}`;
      a.href = f.url; // URL firmada, vence en 15 minutos
      a.target = '_blank';
      a.rel = 'noopener noreferrer';
      files.append(a);
    });
    li.append(files);
    ul.append(li);
  }
  $('no-docs').hidden = data.documents.length > 0;
  $('fhir-download').onclick = () => downloadFhir(data);
  show('content');
}

/** Descarga lo compartido como Bundle FHIR R4 (.json) para importarlo en el software del médico. */
function downloadFhir(data) {
  const bundle = buildFhirBundle(data, CATEGORY);
  const blob = new Blob([JSON.stringify(bundle, null, 2)], { type: 'application/fhir+json' });
  const a = document.createElement('a');
  a.href = URL.createObjectURL(blob);
  a.download = `MedFile_FHIR_${new Date().toISOString().slice(0, 10)}.json`;
  a.click();
  setTimeout(() => URL.revokeObjectURL(a.href), 1000);
}

async function start() {
  const token = location.hash.replace(/^#/, '');
  if (!token) {
    $('error-text').textContent = 'Este enlace está incompleto. Pídele a la familia que te lo envíe de nuevo.';
    show('error');
    return;
  }
  try {
    const data = await open(token);
    if (data.needsPin) {
      show('pin');
      $('pin-form').addEventListener('submit', async (e) => {
        e.preventDefault();
        $('pin-error').hidden = true;
        try {
          render(await open(token, $('pin-input').value.trim()));
        } catch (err) {
          $('pin-error').textContent = err.message;
          $('pin-error').hidden = false;
        }
      });
      return;
    }
    render(data);
  } catch (err) {
    $('error-text').textContent = err.message;
    show('error');
  }
}

// Si cambia el enlace en la misma pestaña, se vuelve a cargar desde cero.
window.addEventListener('hashchange', () => location.reload());

start();
