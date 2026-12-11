import { afterAll, beforeAll, beforeEach, describe, test } from 'vitest';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { Timestamp, collection, deleteDoc, doc, getDoc, getDocs, query, setDoc, updateDoc, where } from 'firebase/firestore';
import { ACL, DOCTOR, EXPIRED, GUARDIAN, OWNER, PID, STRANGER, as, createEnv, seed } from './helpers.js';

let env;
const db = (uid) => as(env, uid).firestore();

beforeAll(async () => { env = await createEnv(); });
afterAll(async () => { await env.cleanup(); });
beforeEach(async () => { await env.clearFirestore(); await seed(env); });

describe('persons/{pid}', () => {
  test('sin sesión no se ve nada', async () => {
    await assertFails(getDoc(doc(db(null), `persons/${PID}`)));
  });

  test('un extraño no ve la persona', async () => {
    await assertFails(getDoc(doc(db(STRANGER), `persons/${PID}`)));
  });

  test('el dueño y el acudiente sí la ven', async () => {
    await assertSucceeds(getDoc(doc(db(OWNER), `persons/${PID}`)));
    await assertSucceeds(getDoc(doc(db(GUARDIAN), `persons/${PID}`)));
  });

  test('un acceso vencido se niega', async () => {
    await assertFails(getDoc(doc(db(EXPIRED), `persons/${PID}`)));
  });

  test('el acudiente puede editar datos básicos', async () => {
    await assertSucceeds(updateDoc(doc(db(GUARDIAN), `persons/${PID}`), { bloodType: 'O+' }));
  });

  test('el acudiente puede registrar el parentesco; el médico (solo lectura) no', async () => {
    const kinship = [{ personId: 'persona-papa', relation: 'father', biological: true }];
    await assertSucceeds(updateDoc(doc(db(GUARDIAN), `persons/${PID}`), { kinship }));
    await assertFails(updateDoc(doc(db(DOCTOR), `persons/${PID}`), { kinship: [] }));
  });

  test('propuestas de la IA: el acudiente las ve y las marca; el médico con alcance parcial no', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), `persons/${PID}/aiProposals/p1`), { type: 'allergy', status: 'pending' });
    });
    await assertSucceeds(getDoc(doc(db(GUARDIAN), `persons/${PID}/aiProposals/p1`)));
    await assertSucceeds(updateDoc(doc(db(GUARDIAN), `persons/${PID}/aiProposals/p1`), { status: 'accepted' }));
    await assertFails(getDoc(doc(db(DOCTOR), `persons/${PID}/aiProposals/p1`)));
    await assertFails(getDoc(doc(db(STRANGER), `persons/${PID}/aiProposals/p1`)));
  });

  test('antecedentes familiares: el acudiente los registra', async () => {
    await assertSucceeds(setDoc(doc(db(GUARDIAN), `persons/${PID}/familyHistory/f1`),
      { relative: 'paternal_grandfather', condition: 'Condición ficticia' }));
    await assertFails(setDoc(doc(db(STRANGER), `persons/${PID}/familyHistory/f2`), { condition: 'X' }));
  });

  test('enlaces para el médico: los lista quien comparte; nadie los escribe desde la app', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), `persons/${PID}/shareLinks/l1`), { tokenHash: 'l1', revoked: false });
    });
    await assertSucceeds(getDocs(collection(db(GUARDIAN), `persons/${PID}/shareLinks`)));
    await assertFails(getDocs(collection(db(DOCTOR), `persons/${PID}/shareLinks`)));
    await assertFails(setDoc(doc(db(GUARDIAN), `persons/${PID}/shareLinks/l2`), { tokenHash: 'l2' }));
    await assertFails(updateDoc(doc(db(GUARDIAN), `persons/${PID}/shareLinks/l1`), { revoked: true }));
  });

  test('nadie puede darse permisos desde la app (acl)', async () => {
    await assertFails(updateDoc(doc(db(GUARDIAN), `persons/${PID}`), {
      [`acl.${STRANGER}`]: ACL[GUARDIAN],
    }));
    await assertFails(updateDoc(doc(db(DOCTOR), `persons/${PID}`), {
      [`acl.${DOCTOR}.perms`]: ['read', 'write'],
    }));
  });

  test('el ciclo de vida (mayoría de edad) solo lo cambia el servidor', async () => {
    await assertFails(updateDoc(doc(db(GUARDIAN), `persons/${PID}`), { lifecycle: 'independent' }));
    await assertFails(updateDoc(doc(db(GUARDIAN), `persons/${PID}`), { 'comingOfAge.parentsDecision': 'keep' }));
    // Cuidado de adultos (D19): estado y revisión anual solo los cambia el servidor.
    await assertFails(updateDoc(doc(db(GUARDIAN), `persons/${PID}`), { 'care.status': 'active' }));
  });

  test('crear o borrar personas desde la app está bloqueado', async () => {
    await assertFails(setDoc(doc(db(OWNER), 'persons/nueva'), {
      fullName: 'X', acl: { [OWNER]: ACL[OWNER] },
    }));
    await assertFails(deleteDoc(doc(db(OWNER), `persons/${PID}`)));
  });
});

describe('persons/{pid}/documents', () => {
  test('el acudiente ve todos los documentos, incluso los sensibles', async () => {
    await assertSucceeds(getDoc(doc(db(GUARDIAN), `persons/${PID}/documents/psico-1`)));
  });

  test('el médico ve las categorías que le compartieron', async () => {
    await assertSucceeds(getDoc(doc(db(DOCTOR), `persons/${PID}/documents/lab-1`)));
  });

  test('el médico no ve categorías fuera de su alcance', async () => {
    await assertFails(getDoc(doc(db(DOCTOR), `persons/${PID}/documents/rx-1`)));
  });

  test('el médico no ve salud mental (sensibilidad alta excluida)', async () => {
    await assertFails(getDoc(doc(db(DOCTOR), `persons/${PID}/documents/psico-1`)));
  });

  test('un extraño no ve documentos', async () => {
    await assertFails(getDoc(doc(db(STRANGER), `persons/${PID}/documents/lab-1`)));
  });

  test('el acudiente crea un documento a su nombre', async () => {
    await assertSucceeds(setDoc(doc(db(GUARDIAN), `persons/${PID}/documents/nuevo`), {
      title: 'Examen', category: 'laboratorio', sensitivity: 'normal', createdBy: GUARDIAN,
      processing: { status: 'none' },
    }));
  });

  test('no se puede crear un documento a nombre de otro', async () => {
    await assertFails(setDoc(doc(db(GUARDIAN), `persons/${PID}/documents/nuevo`), {
      title: 'Examen', category: 'laboratorio', sensitivity: 'normal', createdBy: OWNER,
    }));
  });

  test('el médico (solo lectura) no puede crear documentos', async () => {
    await assertFails(setDoc(doc(db(DOCTOR), `persons/${PID}/documents/nuevo`), {
      title: 'Examen', category: 'laboratorio', sensitivity: 'normal', createdBy: DOCTOR,
    }));
  });

  test('la app no puede tocar el estado de extracción (processing)', async () => {
    await assertFails(updateDoc(doc(db(GUARDIAN), `persons/${PID}/documents/lab-1`), {
      'processing.status': 'done',
    }));
    await assertSucceeds(updateDoc(doc(db(GUARDIAN), `persons/${PID}/documents/lab-1`), {
      title: 'Hemograma completo',
    }));
  });

  test('flujo de subida de la app: crear "subiendo" y luego marcar "listo" con el archivo', async () => {
    const ref = doc(db(GUARDIAN), `persons/${PID}/documents/subida`);
    await assertSucceeds(setDoc(ref, {
      title: 'Foto ficticia', category: 'laboratorio', sensitivity: 'normal', createdBy: GUARDIAN,
      status: 'uploading', files: [], processing: { status: 'none' },
    }));
    await assertSucceeds(updateDoc(ref, {
      status: 'ready',
      files: [{ storagePath: `persons/${PID}/documents/subida/f.jpg`, mimeType: 'image/jpeg', sizeBytes: 10 }],
    }));
  });

  test('renombrar, enviar a la papelera y restaurar están permitidos al acudiente', async () => {
    const ref = doc(db(GUARDIAN), `persons/${PID}/documents/lab-1`);
    await assertSucceeds(updateDoc(ref, { title: 'Nuevo título' }));
    await assertSucceeds(updateDoc(ref, { deletedAt: new Date() }));
    await assertSucceeds(updateDoc(ref, { deletedAt: null }));
    await assertFails(updateDoc(doc(db(DOCTOR), `persons/${PID}/documents/lab-1`), { deletedAt: new Date() }));
  });

  test('borrar definitivamente está bloqueado (se usa borrado suave)', async () => {
    await assertFails(deleteDoc(doc(db(GUARDIAN), `persons/${PID}/documents/lab-1`)));
  });
});

describe('registros clínicos, consentimientos y auditoría', () => {
  test('laboratorio escrito a mano (Fase 2.2): lo agrega quien puede editar; el médico solo lectura no', async () => {
    const manual = {
      category: 'lab', name: 'Glucosa', code: 'glucosa', value: 92, unit: 'mg/dL', refLow: 70, refHigh: 100,
      date: Timestamp.now(), sourceDocId: null, source: 'manual', verified: true, createdBy: GUARDIAN,
    };
    await assertSucceeds(setDoc(doc(db(GUARDIAN), `persons/${PID}/observations/lab-manual-1`), manual));
    await assertSucceeds(getDoc(doc(db(GUARDIAN), `persons/${PID}/observations/lab-manual-1`)));
    await assertFails(setDoc(doc(db(DOCTOR), `persons/${PID}/observations/lab-manual-2`), manual));
    await assertFails(setDoc(doc(db(STRANGER), `persons/${PID}/observations/lab-manual-3`), manual));
  });

  test('el acudiente registra, edita y elimina medicamentos y vacunas; el médico no', async () => {
    const med = doc(db(GUARDIAN), `persons/${PID}/medications/m1`);
    await assertSucceeds(setDoc(med, { name: 'Medicamento ficticio', active: true, createdBy: GUARDIAN }));
    await assertSucceeds(updateDoc(med, { active: false }));
    await assertSucceeds(deleteDoc(med));
    await assertFails(setDoc(doc(db(DOCTOR), `persons/${PID}/immunizations/v1`), { vaccine: 'X' }));
    await assertFails(setDoc(doc(db(STRANGER), `persons/${PID}/conditions/c1`), { name: 'X' }));
  });

  test('medidas de crecimiento: el acudiente las registra y consulta por categoría; un extraño no', async () => {
    await assertSucceeds(setDoc(doc(db(GUARDIAN), `persons/${PID}/observations/o1`),
      { category: 'growth', code: 'weight', value: 20, unit: 'kg', date: new Date() }));
    await assertSucceeds(getDocs(query(collection(db(GUARDIAN), `persons/${PID}/observations`),
      where('category', '==', 'growth'))));
    await assertFails(getDocs(query(collection(db(STRANGER), `persons/${PID}/observations`),
      where('category', '==', 'growth'))));
  });

  test('las alergias las ve el acudiente pero no el médico con alcance parcial', async () => {
    await assertSucceeds(getDoc(doc(db(GUARDIAN), `persons/${PID}/allergies/a-1`)));
    await assertFails(getDoc(doc(db(DOCTOR), `persons/${PID}/allergies/a-1`)));
  });

  test('los consentimientos los ve quien administra y el propio beneficiario', async () => {
    await assertSucceeds(getDoc(doc(db(GUARDIAN), `persons/${PID}/consents/c-medico`)));
    await assertSucceeds(getDoc(doc(db(DOCTOR), `persons/${PID}/consents/c-medico`)));
    await assertFails(getDoc(doc(db(STRANGER), `persons/${PID}/consents/c-medico`)));
  });

  test('quien administra puede listar todos los consentimientos (pantalla "Quién tiene acceso")', async () => {
    await assertSucceeds(getDocs(collection(db(GUARDIAN), `persons/${PID}/consents`)));
    await assertFails(getDocs(collection(db(STRANGER), `persons/${PID}/consents`)));
  });

  test('quien no administra solo puede listar su propio consentimiento', async () => {
    await assertSucceeds(getDocs(query(collection(db(DOCTOR), `persons/${PID}/consents`),
      where('grantee.id', '==', DOCTOR))));
    await assertFails(getDocs(collection(db(DOCTOR), `persons/${PID}/consents`)));
  });

  test('nadie escribe consentimientos desde la app', async () => {
    await assertFails(updateDoc(doc(db(GUARDIAN), `persons/${PID}/consents/c-medico`), { status: 'revoked' }));
    await assertFails(setDoc(doc(db(STRANGER), `persons/${PID}/consents/propio`), {
      grantee: { type: 'user', id: STRANGER }, role: 'guardian', status: 'active',
    }));
  });

  test('la auditoría la ve quien administra y nadie la escribe', async () => {
    await assertSucceeds(getDoc(doc(db(GUARDIAN), 'accessLog/log-1')));
    await assertFails(getDoc(doc(db(DOCTOR), 'accessLog/log-1')));
    await assertFails(setDoc(doc(db(GUARDIAN), 'accessLog/falso'), { actor: GUARDIAN, personId: PID }));
  });
});

describe('API para software médico (D23)', () => {
  test('nadie lee ni escribe proveedores, códigos ni tokens desde la app', async () => {
    for (const path of ['apiClients/mf_1', 'deviceGrants/g1', 'apiTokens/t1', 'rateLimits/r1']) {
      await assertFails(getDoc(doc(db(OWNER), path)));
      await assertFails(setDoc(doc(db(OWNER), path), { status: 'verified' }));
    }
  });
});

describe('identidad y verificación (D25)', () => {
  const ADMIN = 'uid-admin';
  const seedAdmin = () => env.withSecurityRulesDisabled(async (ctx) => {
    const d = ctx.firestore();
    await setDoc(doc(d, `admins/${ADMIN}`), { note: 'administrador ficticio' });
    await setDoc(doc(d, `identityChecks/${GUARDIAN}`), { status: 'pending', level: 1 });
    await setDoc(doc(d, 'organizations/900123456'), { name: 'IPS Ficticia', status: 'pending' });
    await setDoc(doc(d, 'apiClients/mf_1'), { name: 'Software ficticio', status: 'pending' });
  });

  test('el documento de identidad se valida: tipo colombiano y número de 3 a 20 caracteres', async () => {
    const ref = doc(db(GUARDIAN), `persons/${PID}`);
    await assertSucceeds(updateDoc(ref, { identifier: { type: 'TI', number: '1023456789' } }));
    await assertSucceeds(updateDoc(ref, { identifier: null }));
    await assertFails(updateDoc(ref, { identifier: { type: 'XX', number: '1023456789' } }));
    await assertFails(updateDoc(ref, { identifier: { type: 'CC', number: '12' } }));
    await assertFails(updateDoc(ref, { identifier: { type: 'CC', number: '123 456' } }));
    await assertFails(updateDoc(ref, { identifier: { type: 'CC', number: '12345', verified: true } }));
    await assertFails(updateDoc(doc(db(DOCTOR), `persons/${PID}`), { identifier: { type: 'CC', number: '12345' } }));
  });

  test('cada cuenta ve solo su solicitud y nadie la escribe desde la app', async () => {
    await seedAdmin();
    await assertSucceeds(getDoc(doc(db(GUARDIAN), `identityChecks/${GUARDIAN}`)));
    await assertFails(getDoc(doc(db(OWNER), `identityChecks/${GUARDIAN}`)));
    await assertFails(setDoc(doc(db(GUARDIAN), `identityChecks/${GUARDIAN}`), { status: 'approved', level: 2 }));
    await assertFails(setDoc(doc(db(ADMIN), `identityChecks/${GUARDIAN}`), { status: 'approved', level: 2 }));
  });

  test('el administrador lee solicitudes, entidades y proveedores, pero no los escribe directo', async () => {
    await seedAdmin();
    await assertSucceeds(getDocs(query(collection(db(ADMIN), 'identityChecks'), where('status', '==', 'pending'))));
    await assertSucceeds(getDocs(collection(db(ADMIN), 'organizations')));
    await assertSucceeds(getDocs(collection(db(ADMIN), 'apiClients')));
    await assertFails(setDoc(doc(db(ADMIN), 'organizations/900123456'), { status: 'verified' }));
    await assertFails(setDoc(doc(db(ADMIN), 'apiClients/mf_1'), { status: 'verified' }));
    await assertFails(getDocs(collection(db(GUARDIAN), 'organizations')));
  });

  test('el registro de acciones lo lee solo el administrador y nadie lo escribe desde un cliente', async () => {
    await seedAdmin();
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'adminActions/a1'), {
        actorUid: ADMIN, action: 'organization.status', targetType: 'organization', targetId: '900123456',
        result: 'verified',
      });
    });
    await assertSucceeds(getDocs(collection(db(ADMIN), 'adminActions')));
    await assertFails(getDocs(collection(db(GUARDIAN), 'adminActions')));
    await assertFails(getDoc(doc(db(OWNER), 'adminActions/a1')));
    await assertFails(setDoc(doc(db(ADMIN), 'adminActions/a2'), { action: 'inventada' }));
    await assertFails(updateDoc(doc(db(ADMIN), 'adminActions/a1'), { result: 'rejected' }));
  });

  test('el uso de IA lo lee solo el administrador y nadie lo escribe desde un cliente', async () => {
    await seedAdmin();
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'aiUsageDaily/h1_2026-12-08'), {
        householdId: 'h1', date: '2026-12-08', calls: 3, inputTokens: 100, outputTokens: 20, costUsd: 0.001,
      });
    });
    await assertSucceeds(getDocs(collection(db(ADMIN), 'aiUsageDaily')));
    await assertFails(getDocs(collection(db(GUARDIAN), 'aiUsageDaily')));
    await assertFails(getDoc(doc(db(GUARDIAN), 'aiUsageDaily/h1_2026-12-08')));
    // Ni siquiera la propia familia puede bajar su contador para saltarse el límite.
    await assertFails(setDoc(doc(db(GUARDIAN), 'aiUsageDaily/h1_2026-12-08'), { calls: 0 }));
    await assertFails(updateDoc(doc(db(ADMIN), 'aiUsageDaily/h1_2026-12-08'), { calls: 0 }));
  });

  test('nadie se hace administrador desde la app; cada uno solo ve si lo es', async () => {
    await seedAdmin();
    await assertSucceeds(getDoc(doc(db(ADMIN), `admins/${ADMIN}`)));
    await assertSucceeds(getDoc(doc(db(GUARDIAN), `admins/${GUARDIAN}`))); // no existe: lo puede preguntar
    await assertFails(getDoc(doc(db(GUARDIAN), `admins/${ADMIN}`)));
    await assertFails(setDoc(doc(db(GUARDIAN), `admins/${GUARDIAN}`), { note: 'yo' }));
  });
});

describe('users/{uid}', () => {
  test('cada quien solo accede a su propia cuenta', async () => {
    await assertSucceeds(setDoc(doc(db(OWNER), `users/${OWNER}`), { email: 'ana@example.com' }));
    await assertFails(getDoc(doc(db(STRANGER), `users/${OWNER}`)));
  });

  test('la app no puede vincularse a personas ni núcleos ajenos', async () => {
    await assertFails(setDoc(doc(db(STRANGER), `users/${STRANGER}`), {
      email: 'x@example.com', householdIds: ['hogar-1'],
    }));
    await assertFails(updateDoc(doc(db(GUARDIAN), `users/${GUARDIAN}`), { personId: 'otra-persona' }));
    await assertSucceeds(updateDoc(doc(db(GUARDIAN), `users/${GUARDIAN}`), { displayName: 'Papá' }));
  });

  test('cada quien registra sus propios teléfonos para avisos, no los de otros (D20)', async () => {
    await assertSucceeds(updateDoc(doc(db(GUARDIAN), `users/${GUARDIAN}`), { fcmTokens: ['token-ficticio'] }));
    await assertFails(updateDoc(doc(db(STRANGER), `users/${GUARDIAN}`), { fcmTokens: ['token-intruso'] }));
    // Registro nuevo por FID (D41): mismas reglas.
    await assertSucceeds(updateDoc(doc(db(GUARDIAN), `users/${GUARDIAN}`), { fcmFids: ['fid-ficticio'] }));
    await assertFails(updateDoc(doc(db(STRANGER), `users/${GUARDIAN}`), { fcmFids: ['fid-intruso'] }));
  });
});

describe('households/{hid}', () => {
  test('lo ven solo sus miembros', async () => {
    await assertSucceeds(getDoc(doc(db(GUARDIAN), 'households/hogar-1')));
    await assertSucceeds(getDoc(doc(db(GUARDIAN), `households/hogar-1/memberships/${PID}`)));
    await assertFails(getDoc(doc(db(STRANGER), 'households/hogar-1')));
    await assertFails(getDoc(doc(db(STRANGER), `households/hogar-1/memberships/${PID}`)));
  });

  test('los avisos del núcleo (mayoría de edad, D18) los ven sus miembros y los escribe solo el servidor', async () => {
    await assertSucceeds(getDoc(doc(db(GUARDIAN), 'households/hogar-1/notices/coa_x_90')));
    await assertFails(getDoc(doc(db(STRANGER), 'households/hogar-1/notices/coa_x_90')));
    await assertFails(setDoc(doc(db(GUARDIAN), 'households/hogar-1/notices/falso'), { type: 'coming_of_age' }));
  });

  test('invitaciones (Fase 2.1): sus miembros las ven; nadie escribe ningún campo desde la app', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'households/hogar-1/invitations/inv-1'), {
        email: 'invitada@example.com', personId: 'persona-x', relation: 'spouse', status: 'pending',
        invitedBy: GUARDIAN, emailStatus: 'failed', emailSendCount: 1,
      });
    });
    const inv = doc(db(GUARDIAN), 'households/hogar-1/invitations/inv-1');
    await assertSucceeds(getDoc(inv));
    await assertFails(getDoc(doc(db(STRANGER), 'households/hogar-1/invitations/inv-1')));
    // Ni el estado del correo ni ningún otro campo: solo el servidor (Cloud Functions).
    await assertFails(updateDoc(inv, { emailStatus: 'sent' }));
    await assertFails(updateDoc(inv, { emailSendCount: 0 }));
    await assertFails(updateDoc(inv, { emailSentAt: Timestamp.now() }));
    await assertFails(updateDoc(inv, { status: 'accepted' }));
    await assertFails(updateDoc(inv, { email: 'otro@example.com' }));
    await assertFails(setDoc(doc(db(GUARDIAN), 'households/hogar-1/invitations/inv-2'), {
      email: 'x@example.com', status: 'pending', emailStatus: 'sent',
    }));
    await assertFails(deleteDoc(inv));
    await assertFails(updateDoc(doc(db(STRANGER), 'households/hogar-1/invitations/inv-1'), { emailStatus: 'sent' }));
  });

  test('nadie lo crea ni modifica desde la app', async () => {
    await assertFails(setDoc(doc(db(GUARDIAN), 'households/nuevo'), { name: 'X' }));
    await assertFails(updateDoc(doc(db(GUARDIAN), 'households/hogar-1'), { name: 'Otro' }));
    await assertFails(setDoc(doc(db(GUARDIAN), `households/hogar-1/memberships/${STRANGER}`), { role: 'guardian' }));
  });
});

describe('colecciones no previstas', () => {

  test('las colecciones no previstas están cerradas', async () => {
    await assertFails(setDoc(doc(db(OWNER), 'otra/x'), { a: 1 }));
  });
});
