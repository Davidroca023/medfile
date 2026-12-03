// Derechos del titular (Fase 6.5, D27): eliminar la cuenta y la historia (Ley 1581, supresión).
// Aprobado por el PO: (A) borrado inmediato, sin período de espera; (B) los menores y adultos a cargo
// sin otro responsable se borran con la cuenta (la app los nombra antes); (D) queda un registro mínimo
// sin nombre ni datos médicos (hash de la cuenta, fecha y conteos).
// Sin datos médicos en logs: solo conteos.
import { createHash } from 'node:crypto';

import { FieldPath, Timestamp, type Firestore } from 'firebase-admin/firestore';

import { DomainError, recomputeAcl } from './household.js';

/** Storage y Auth, inyectados para probar sin la nube. */
export interface AccountServices {
  deletePrefix(prefix: string): Promise<void>;
  deleteAuthUser(uid: string): Promise<void>;
}

export const CONFIRM_WORD = 'ELIMINAR';

type Reason = 'self' | 'dependent' | 'cared';
export interface PersonPlan { personId: string; fullName: string; reason?: Reason }
export interface DeletionPlan {
  /** Historias que se borran (la propia y las que nadie más administra). */
  deleted: PersonPlan[];
  /** Historias que siguen (tienen su propia cuenta u otro responsable): solo se pierde el acceso. */
  kept: PersonPlan[];
}

const isActive = (c: FirebaseFirestore.DocumentData, now: Date) =>
  c.status === 'active' && (!c.validUntil || (c.validUntil as Timestamp).toDate() > now);

/** Personas donde la cuenta tiene o tuvo acceso: las de sus núcleos y las de su acl. */
async function candidatePersons(db: Firestore, uid: string): Promise<string[]> {
  const ids = new Set<string>();
  const user = (await db.doc(`users/${uid}`).get()).data();
  if (typeof user?.personId === 'string') ids.add(user.personId);
  for (const hid of (user?.householdIds as string[] | undefined) ?? []) {
    for (const m of (await db.collection(`households/${hid}/memberships`).get()).docs) ids.add(m.id);
  }
  const shared = await db.collection('persons').where(new FieldPath('acl', uid), '!=', null).get();
  for (const p of shared.docs) ids.add(p.id);
  return [...ids];
}

/** Decide qué se borra y qué se conserva. No escribe nada (lo usa la pantalla de confirmación). */
export async function planAccountDeletion(db: Firestore, uid: string, now = new Date()): Promise<DeletionPlan> {
  const plan: DeletionPlan = { deleted: [], kept: [] };
  for (const pid of await candidatePersons(db, uid)) {
    const snap = await db.doc(`persons/${pid}`).get();
    const p = snap.data();
    if (!p) continue;
    const consents = (await db.collection(`persons/${pid}/consents`).get()).docs.map((d) => d.data());
    const mine = consents.some((c) => c.grantee?.type === 'user' && c.grantee?.id === uid);
    const entry = { personId: pid, fullName: String(p.fullName ?? '') };
    if (p.linkedUid === uid) {
      plan.deleted.push({ ...entry, reason: 'self' });
    } else if (!mine) {
      continue; // del núcleo, pero sin acceso de esta cuenta: no se toca
    } else if (typeof p.linkedUid === 'string' && p.linkedUid) {
      plan.kept.push(entry); // tiene su propia cuenta
    } else {
      // Sin cuenta propia (menor o adulto a cargo): sigue si otra cuenta la administra.
      const otherManager = consents.some((c) => c.grantee?.type === 'user' && c.grantee?.id !== uid
        && isActive(c, now) && Array.isArray(c.permissions) && c.permissions.includes('manage'));
      if (otherManager) plan.kept.push(entry);
      else plan.deleted.push({ ...entry, reason: p.lifecycle === 'dependent' ? 'dependent' : 'cared' });
    }
  }
  return plan;
}

async function deleteQuery(db: Firestore, q: FirebaseFirestore.Query): Promise<number> {
  const snap = await q.get();
  for (let i = 0; i < snap.docs.length; i += 400) {
    const batch = db.batch();
    for (const d of snap.docs.slice(i, i + 400)) batch.delete(d.ref);
    await batch.commit();
  }
  return snap.size;
}

/** Borra una historia completa: datos, archivos, enlaces, accesos de software y su registro. */
async function deletePerson(db: Firestore, services: AccountServices, pid: string): Promise<void> {
  const ref = db.doc(`persons/${pid}`);
  const hid = (await ref.get()).data()?.householdId as string | undefined;
  await services.deletePrefix(`persons/${pid}/`);
  await db.recursiveDelete(ref); // subcolecciones: registros, documentos, consentimientos, enlaces…
  await deleteQuery(db, db.collection('apiTokens').where('personId', '==', pid));
  await deleteQuery(db, db.collection('deviceGrants').where('personId', '==', pid));
  await deleteQuery(db, db.collection('accessLog').where('personId', '==', pid));
  if (hid) {
    await db.doc(`households/${hid}/memberships/${pid}`).delete();
    // Parentescos que apuntaban a esta persona.
    for (const other of (await db.collection('persons').where('householdId', '==', hid).get()).docs) {
      const kin = (other.data().kinship as { personId?: string }[] | undefined) ?? [];
      if (kin.some((k) => k.personId === pid)) {
        await other.ref.update({ kinship: kin.filter((k) => k.personId !== pid) });
      }
    }
  }
}

export async function deleteAccount(
  db: Firestore, services: AccountServices, uid: string, raw: { confirm?: unknown }, now = new Date(),
): Promise<{ deleted: number; kept: number; households: number }> {
  if (raw?.confirm !== CONFIRM_WORD) {
    throw new DomainError('invalid-argument', `Para confirmar escribe ${CONFIRM_WORD}.`);
  }
  const user = (await db.doc(`users/${uid}`).get()).data();
  const householdIds = (user?.householdIds as string[] | undefined) ?? [];
  const plan = await planAccountDeletion(db, uid, now);

  for (const p of plan.deleted) await deletePerson(db, services, p.personId);

  // Historias que siguen: se quitan los consentimientos de esta cuenta y se recalcula la acl.
  for (const p of plan.kept) {
    await deleteQuery(db, db.collection(`persons/${p.personId}/consents`).where('grantee.id', '==', uid));
    await recomputeAcl(db, p.personId, now);
  }

  // Núcleos sin ningún otro adulto activo con cuenta: se borran.
  let households = 0;
  for (const hid of householdIds) {
    const ref = db.doc(`households/${hid}`);
    const ms = await ref.collection('memberships').get();
    const otherAdult = ms.docs.some((m) => {
      const d = m.data();
      return typeof d.uid === 'string' && d.uid !== uid && d.status === 'active';
    });
    if (otherAdult) {
      await deleteQuery(db, ref.collection('invitations').where('invitedBy', '==', uid));
    } else {
      await db.recursiveDelete(ref);
      households++;
    }
  }

  await services.deletePrefix(`identityChecks/${uid}/`);
  await db.doc(`identityChecks/${uid}`).delete();
  await db.doc(`admins/${uid}`).delete();
  await db.recursiveDelete(db.doc(`users/${uid}`));

  // Registro mínimo de que se cumplió la solicitud (D27-D): sin nombre, correo ni datos médicos.
  await db.collection('deletionLog').add({
    accountHash: createHash('sha256').update(uid).digest('hex'),
    at: Timestamp.fromDate(now), personsDeleted: plan.deleted.length, personsKept: plan.kept.length,
    householdsDeleted: households,
  });
  await services.deleteAuthUser(uid); // al final: si algo falla antes, la persona puede reintentar
  return { deleted: plan.deleted.length, kept: plan.kept.length, households };
}
