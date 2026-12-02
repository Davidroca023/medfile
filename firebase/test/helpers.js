import { readFileSync } from 'node:fs';
import { initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { Timestamp, doc, setDoc } from 'firebase/firestore';

// Solo datos ficticios (invariante 6).
export const PID = 'persona-ana';
export const OWNER = 'uid-ana';
export const GUARDIAN = 'uid-papa';
export const DOCTOR = 'uid-medico';
export const EXPIRED = 'uid-medico-vencido';
export const STRANGER = 'uid-extrano';

const DAY = 24 * 60 * 60 * 1000;

export function grant(role, perms, scope, exp) {
  const g = { role, perms, scope };
  if (exp) g.exp = exp;
  return g;
}

export const ACL = {
  [OWNER]: grant('owner', ['read', 'write', 'share', 'manage'], { categories: ['all'], excludeSensitive: false }),
  [GUARDIAN]: grant('guardian', ['read', 'write', 'share', 'manage'], { categories: ['all'], excludeSensitive: false }),
  [DOCTOR]: grant('viewer', ['read'], { categories: ['laboratorio', 'salud_mental'], excludeSensitive: true },
    Timestamp.fromMillis(Date.now() + 30 * DAY)),
  [EXPIRED]: grant('viewer', ['read'], { categories: ['all'], excludeSensitive: true },
    Timestamp.fromMillis(Date.now() - DAY)),
};

export async function createEnv() {
  return initializeTestEnvironment({
    projectId: 'demo-medfile',
    firestore: { rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8') },
    storage: { rules: readFileSync(new URL('../storage.rules', import.meta.url), 'utf8') },
  });
}

// Datos de partida escritos sin reglas (como lo haría el servidor).
export async function seed(env) {
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, `persons/${PID}`), {
      fullName: 'Ana Prueba', householdId: 'hogar-1', lifecycle: 'dependent', acl: ACL,
    });
    await setDoc(doc(db, `persons/${PID}/documents/lab-1`), {
      title: 'Hemograma', category: 'laboratorio', sensitivity: 'normal', createdBy: GUARDIAN,
      processing: { status: 'none' },
    });
    await setDoc(doc(db, `persons/${PID}/documents/psico-1`), {
      title: 'Nota de psicología', category: 'salud_mental', sensitivity: 'high', createdBy: GUARDIAN,
      processing: { status: 'none' },
    });
    await setDoc(doc(db, `persons/${PID}/documents/rx-1`), {
      title: 'Radiografía', category: 'imagenes', sensitivity: 'normal', createdBy: GUARDIAN,
      processing: { status: 'none' },
    });
    await setDoc(doc(db, `persons/${PID}/allergies/a-1`), { name: 'Polen ficticio' });
    await setDoc(doc(db, `persons/${PID}/consents/c-medico`), {
      grantee: { type: 'professional', id: DOCTOR }, role: 'viewer', status: 'active',
    });
    await setDoc(doc(db, 'accessLog/log-1'), { actor: DOCTOR, action: 'read', personId: PID });
    await setDoc(doc(db, 'households/hogar-1'), { name: 'Familia Prueba', createdBy: GUARDIAN });
    await setDoc(doc(db, `households/hogar-1/memberships/${PID}`), { role: 'dependent', status: 'active' });
    await setDoc(doc(db, `users/${GUARDIAN}`), { email: 'papa@example.com', householdIds: ['hogar-1'] });
  });
}

export const as = (env, uid) => (uid ? env.authenticatedContext(uid) : env.unauthenticatedContext());
