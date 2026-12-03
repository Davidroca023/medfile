// "Software del médico" de prueba (D23): hace lo que haría un sistema de historia clínica
// para importar desde MedFile. Pide el código, muestra el QR/código, espera a que la familia
// apruebe en la app y descarga la historia en FHIR. Solo para medfile-dev con datos ficticios.
//
// Uso:
//   set MEDFILE_CLIENT_ID=mf_...  &  set MEDFILE_CLIENT_SECRET=...
//   node functions/scripts/software-de-prueba.mjs https://medfile-dev.web.app [NIT de la entidad, p. ej. 800197268-4]
const base = (process.argv[2] ?? 'https://medfile-dev.web.app').replace(/\/$/, '');
const id = process.env.MEDFILE_CLIENT_ID;
const secret = process.env.MEDFILE_CLIENT_SECRET;
if (!id || !secret) {
  console.error('Define MEDFILE_CLIENT_ID y MEDFILE_CLIENT_SECRET (los da new-api-client.mjs).');
  process.exit(1);
}
const basic = `Basic ${Buffer.from(`${encodeURIComponent(id)}:${encodeURIComponent(secret)}`).toString('base64')}`;
const form = (o) => new URLSearchParams(o).toString();
const post = async (path, body = {}) => {
  const r = await fetch(`${base}${path}`, {
    method: 'POST', headers: { Authorization: basic, 'Content-Type': 'application/x-www-form-urlencoded' }, body: form(body),
  });
  return { status: r.status, body: await r.json() };
};

const nit = process.argv[3];
const start = await post('/oauth/device_authorization', nit ? { organization_nit: nit } : {});
if (start.status !== 200) {
  console.error('No se pudo iniciar:', start.body);
  process.exit(1);
}
const { device_code, user_code, verification_uri_complete, interval, expires_in } = start.body;
console.log(`\nEn la app MedFile: ficha de la persona → "Conectar software" → escanea o escribe el código:\n`);
console.log(`   ${user_code}\n   (QR con: ${verification_uri_complete})\n`);
console.log(`Esperando la aprobación (vence en ${Math.round(expires_in / 60)} minutos)…`);

let wait = interval;
let token;
for (;;) {
  await new Promise((r) => setTimeout(r, wait * 1000));
  let r;
  try {
    r = await post('/oauth/token', { grant_type: 'urn:ietf:params:oauth:grant-type:device_code', device_code });
  } catch {
    console.log('(sin conexión por un momento; reintentando…)'); // cortes de red: seguir consultando
    continue;
  }
  if (r.status === 200) { token = r.body; break; }
  if (r.body.error === 'authorization_pending') continue;
  if (r.body.error === 'slow_down') { wait += 5; continue; }
  console.error('Terminó sin acceso:', r.body.error_description ?? r.body.error);
  process.exit(1);
}

console.log('Aprobado. Descargando la historia…');
const res = await fetch(`${base}/fhir/Patient/${token.patient}/$everything`, {
  headers: { Authorization: `Bearer ${token.access_token}`, Accept: 'application/fhir+json' },
});
const bundle = await res.json();
const counts = {};
for (const e of bundle.entry ?? []) counts[e.resource.resourceType] = (counts[e.resource.resourceType] ?? 0) + 1;
console.log('Recursos recibidos:', counts);
const { writeFileSync } = await import('node:fs');
writeFileSync('historia-fhir-prueba.json', JSON.stringify(bundle, null, 2));
console.log('Guardado en historia-fhir-prueba.json (datos ficticios; bórralo al terminar).');
