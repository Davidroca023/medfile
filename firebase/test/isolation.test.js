// Aislamiento entre familias (Fase 7.2, D38). Dos núcleos completos con datos ficticios: la
// acudiente de la familia B, con sesión y sus propios permisos, intenta leer y escribir todo lo de
// la familia A, colección por colección, en Firestore y en Storage. Nada debe pasar.
import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import {
  collection, collectionGroup, deleteDoc, doc, getDoc, getDocs, query, setDoc, updateDoc, where,
} from 'firebase/firestore';
import { getBytes, getMetadata, ref, uploadBytes } from 'firebase/storage';
import { createEnv, grant } from './helpers.js';

// Solo datos ficticios (invariante 6).
const FULL = (role) => grant(role, ['read', 'write', 'share', 'manage'], { categories: ['all'], excludeSensitive: false });
const A = { hid: 'hogar-a', guardian: 'uid-acudiente-a', pid: 'persona-a', child: 'persona-a-hija' };
const B = { hid: 'hogar-b', guardian: 'uid-acudiente-b', pid: 'persona-b' };

// Todas las subcolecciones de una persona que existen hoy.
const CLINICAL = ['encounters', 'observations', 'conditions', 'procedures', 'medications', 'allergies',
  'immunizations', 'symptoms', 'familyHistory', 'aiProposals'];
const PERSON_SUBS = ['documents', 'consents', 'shareLinks', ...CLINICAL];
const HOUSEHOLD_SUBS = ['memberships', 'invitations', 'notices'];

let env;
const db = (uid) => env.authenticatedContext(uid).firestore();
const storage = (uid) => env.authenticatedContext(uid).storage();
const pdf = { contentType: 'application/pdf' };

async function seedFamily(f, persons) {
  await env.withSecurityRulesDisabled(async (ctx) => {
    const fs = ctx.firestore();
    await setDoc(doc(fs, `households/${f.hid}`), { name: 'Familia ficticia', createdBy: f.guardian, aiEnabled: true });
    await setDoc(doc(fs, `users/${f.guardian}`), { email: `${f.guardian}@example.com`, householdIds: [f.hid], personId: f.pid });
    for (const sub of HOUSEHOLD_SUBS) await setDoc(doc(fs, `households/${f.hid}/${sub}/x1`), { status: 'active' });
    for (const pid of persons) {
      await setDoc(doc(fs, `persons/${pid}`), {
        fullName: 'Persona Ficticia', householdId: f.hid, lifecycle: 'dependent', acl: { [f.guardian]: FULL('guardian') },
      });
      await setDoc(doc(fs, `persons/${pid}/documents/d1`), {
        title: 'Examen ficticio', category: 'laboratorio', sensitivity: 'normal', createdBy: f.guardian,
        processing: { status: 'none' },
      });
      for (const sub of PERSON_SUBS.filter((s) => s !== 'documents')) {
        await setDoc(doc(fs, `persons/${pid}/${sub}/r1`), { note: 'ficticio', status: 'active' });
      }
    }
    await setDoc(doc(fs, `identityChecks/${f.guardian}`), { level: 1, status: 'none' });
    await setDoc(doc(fs, `accessLog/log-${f.hid}`), { actor: f.guardian, action: 'read', personId: f.pid });
  });
}

beforeAll(async () => {
  env = await createEnv();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const s = ctx.storage();
    await uploadBytes(ref(s, `persons/${A.pid}/documents/d1/f1.pdf`), new Uint8Array(10), pdf);
    await uploadBytes(ref(s, `persons/${A.pid}/voiceNotes/n1.m4a`), new Uint8Array(10), { contentType: 'audio/mp4' });
    await uploadBytes(ref(s, `identityChecks/${A.guardian}/r1/front.jpg`), new Uint8Array(10), { contentType: 'image/jpeg' });
  });
});
afterAll(async () => { await env.cleanup(); });
beforeEach(async () => {
  await env.clearFirestore();
  await seedFamily(A, [A.pid, A.child]);
  await seedFamily(B, [B.pid]);
});

describe('aislamiento entre familias: Firestore', () => {
  test('control: cada acudiente sí ve lo suyo', async () => {
    await assertSucceeds(getDoc(doc(db(A.guardian), `persons/${A.pid}`)));
    await assertSucceeds(getDoc(doc(db(B.guardian), `persons/${B.pid}`)));
    await assertSucceeds(getDoc(doc(db(B.guardian), `households/${B.hid}`)));
  });

  test('no lee ni modifica las personas de otra familia', async () => {
    for (const pid of [A.pid, A.child]) {
      await assertFails(getDoc(doc(db(B.guardian), `persons/${pid}`)));
      await assertFails(updateDoc(doc(db(B.guardian), `persons/${pid}`), { bloodType: 'O+' }));
      await assertFails(updateDoc(doc(db(B.guardian), `persons/${pid}`), { [`acl.${B.guardian}`]: FULL('guardian') }));
      await assertFails(setDoc(doc(db(B.guardian), `persons/${pid}`), { fullName: 'X', householdId: B.hid }));
      await assertFails(deleteDoc(doc(db(B.guardian), `persons/${pid}`)));
    }
  });

  test('no lee, crea, cambia ni borra nada en ninguna subcolección de esas personas', async () => {
    const existing = (sub) => (sub === 'documents' ? 'd1' : 'r1');
    for (const pid of [A.pid, A.child]) {
      for (const sub of PERSON_SUBS) {
        const path = `persons/${pid}/${sub}`;
        await assertFails(getDoc(doc(db(B.guardian), `${path}/${existing(sub)}`)));
        await assertFails(getDocs(collection(db(B.guardian), path)));
        await assertFails(setDoc(doc(db(B.guardian), `${path}/nuevo`), {
          title: 'X', category: 'laboratorio', sensitivity: 'normal', createdBy: B.guardian, processing: { status: 'none' },
        }));
        await assertFails(updateDoc(doc(db(B.guardian), `${path}/${existing(sub)}`), { note: 'cambiado' }));
        await assertFails(deleteDoc(doc(db(B.guardian), `${path}/${existing(sub)}`)));
      }
    }
  });

  test('no ve el núcleo, sus miembros, invitaciones ni avisos', async () => {
    await assertFails(getDoc(doc(db(B.guardian), `households/${A.hid}`)));
    await assertFails(updateDoc(doc(db(B.guardian), `households/${A.hid}`), { aiEnabled: false }));
    for (const sub of HOUSEHOLD_SUBS) {
      await assertFails(getDocs(collection(db(B.guardian), `households/${A.hid}/${sub}`)));
      await assertFails(setDoc(doc(db(B.guardian), `households/${A.hid}/${sub}/y`), { status: 'active' }));
    }
  });

  test('no puede sumarse al núcleo ajeno desde su cuenta ni ver la cuenta del otro', async () => {
    await assertFails(updateDoc(doc(db(B.guardian), `users/${B.guardian}`), { householdIds: [B.hid, A.hid] }));
    await assertFails(getDoc(doc(db(B.guardian), `users/${A.guardian}`)));
    await assertFails(updateDoc(doc(db(B.guardian), `users/${A.guardian}`), { displayName: 'X' }));
  });

  test('las consultas amplias no filtran datos de otra familia', async () => {
    await assertFails(getDocs(query(collection(db(B.guardian), 'persons'), where('householdId', '==', A.hid))));
    await assertFails(getDocs(collection(db(B.guardian), 'persons')));
    await assertFails(getDocs(collectionGroup(db(B.guardian), 'documents')));
    await assertFails(getDocs(collection(db(B.guardian), 'households')));
    await assertFails(getDocs(collection(db(B.guardian), 'accessLog')));
  });

  test('tampoco ve la auditoría ni la verificación de identidad de la otra familia', async () => {
    await assertFails(getDoc(doc(db(B.guardian), `accessLog/log-${A.hid}`)));
    await assertFails(getDoc(doc(db(B.guardian), `identityChecks/${A.guardian}`)));
    for (const c of ['adminActions', 'aiUsageDaily', 'organizations', 'apiClients']) {
      await assertFails(getDocs(collection(db(B.guardian), c)));
    }
  });
});

describe('aislamiento entre familias: Storage', () => {
  test('control: el acudiente de A sí ve su archivo', async () => {
    await assertSucceeds(getMetadata(ref(storage(A.guardian), `persons/${A.pid}/documents/d1/f1.pdf`)));
  });

  test('no lee, sube ni reemplaza archivos de otra familia', async () => {
    const s = storage(B.guardian);
    await assertFails(getMetadata(ref(s, `persons/${A.pid}/documents/d1/f1.pdf`)));
    await assertFails(getBytes(ref(s, `persons/${A.pid}/documents/d1/f1.pdf`)));
    await assertFails(uploadBytes(ref(s, `persons/${A.pid}/documents/d1/f1.pdf`), new Uint8Array(5), pdf));
    await assertFails(uploadBytes(ref(s, `persons/${A.pid}/documents/d2/f1.pdf`), new Uint8Array(5), pdf));
    await assertFails(getMetadata(ref(s, `persons/${A.pid}/voiceNotes/n1.m4a`)));
    await assertFails(uploadBytes(ref(s, `persons/${A.child}/voiceNotes/n2.m4a`), new Uint8Array(5), { contentType: 'audio/mp4' }));
    await assertFails(getMetadata(ref(s, `identityChecks/${A.guardian}/r1/front.jpg`)));
    await assertFails(uploadBytes(ref(s, `identityChecks/${A.guardian}/r2/front.jpg`), new Uint8Array(5), { contentType: 'image/jpeg' }));
  });
});

test('las listas de subcolecciones cubren las que nombran las reglas', async () => {
  // Si alguien agrega una colección clínica a las reglas, este test recuerda sumarla aquí.
  const { readFileSync } = await import('node:fs');
  const rules = readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8');
  const listed = [...rules.matchAll(/collection in \[([^\]]+)\]/g)][0][1].match(/'([^']+)'/g).map((s) => s.slice(1, -1));
  expect(new Set(listed)).toEqual(new Set(CLINICAL));
});
