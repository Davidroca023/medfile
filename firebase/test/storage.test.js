import { afterAll, beforeAll, beforeEach, describe, test } from 'vitest';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { getMetadata, ref, uploadBytes } from 'firebase/storage';
import { DOCTOR, GUARDIAN, PID, STRANGER, as, createEnv, seed } from './helpers.js';

let env;
const storage = (uid) => as(env, uid).storage();
const pdf = { contentType: 'application/pdf' };
const bytes = (n) => new Uint8Array(n);

beforeAll(async () => {
  env = await createEnv();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const s = ctx.storage();
    for (const docId of ['lab-1', 'psico-1']) {
      await uploadBytes(ref(s, `persons/${PID}/documents/${docId}/f1.pdf`), bytes(10), pdf);
    }
  });
});
afterAll(async () => { await env.cleanup(); });
beforeEach(async () => { await env.clearFirestore(); await seed(env); });

describe('archivos de documentos', () => {
  test('el acudiente puede ver y subir archivos', async () => {
    await assertSucceeds(getMetadata(ref(storage(GUARDIAN), `persons/${PID}/documents/psico-1/f1.pdf`)));
    await assertSucceeds(uploadBytes(ref(storage(GUARDIAN), `persons/${PID}/documents/lab-1/f2.pdf`), bytes(10), pdf));
  });

  test('el médico ve el laboratorio pero no salud mental', async () => {
    await assertSucceeds(getMetadata(ref(storage(DOCTOR), `persons/${PID}/documents/lab-1/f1.pdf`)));
    await assertFails(getMetadata(ref(storage(DOCTOR), `persons/${PID}/documents/psico-1/f1.pdf`)));
  });

  test('un extraño no ve ni sube archivos', async () => {
    await assertFails(getMetadata(ref(storage(STRANGER), `persons/${PID}/documents/lab-1/f1.pdf`)));
    await assertFails(uploadBytes(ref(storage(STRANGER), `persons/${PID}/documents/lab-1/x.pdf`), bytes(10), pdf));
  });

  test('el médico (solo lectura) no puede subir', async () => {
    await assertFails(uploadBytes(ref(storage(DOCTOR), `persons/${PID}/documents/lab-1/x.pdf`), bytes(10), pdf));
  });

  test('se rechazan tipos de archivo no permitidos', async () => {
    await assertFails(uploadBytes(ref(storage(GUARDIAN), `persons/${PID}/documents/lab-1/x.exe`), bytes(10),
      { contentType: 'application/x-msdownload' }));
  });

  test('notas de voz de síntomas: el acudiente las sube y escucha; el médico con alcance parcial no', async () => {
    const audio = { contentType: 'audio/mp4' };
    const path = `persons/${PID}/symptoms/s1/audio.m4a`;
    await assertSucceeds(uploadBytes(ref(storage(GUARDIAN), path), bytes(10), audio));
    await assertSucceeds(getMetadata(ref(storage(GUARDIAN), path)));
    await assertFails(getMetadata(ref(storage(DOCTOR), path)));
    await assertFails(uploadBytes(ref(storage(STRANGER), `persons/${PID}/symptoms/s2/audio.m4a`), bytes(10), audio));
  });

  test('se rechazan archivos de más de 20 MB', async () => {
    await assertFails(uploadBytes(ref(storage(GUARDIAN), `persons/${PID}/documents/lab-1/grande.pdf`),
      bytes(20 * 1024 * 1024 + 1), pdf));
  });
});
