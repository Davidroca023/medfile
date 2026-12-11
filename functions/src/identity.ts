// Identidad y verificación (Fase 6.3, D25). Validación manual por el administrador:
//  - Nivel 2: la persona sube cédula (frente y reverso) y una selfie a identityChecks/{uid}/{requestId}/;
//    el administrador compara y aprueba o rechaza. Al decidir, las fotos se borran y solo queda el nivel.
//  - Nivel 3: entidades (IPS, EPS, laboratorios) revisadas a mano con NIT/RUES; proveedores de software (D23).
// Administradores: documentos admins/{uid}, creados a mano en la consola (nunca desde la app).
// Sin datos médicos aquí; en los registros solo ids y conteos.
import { FieldValue, Timestamp, type Firestore } from 'firebase-admin/firestore';

import { DomainError } from './household.js';

export const ID_TYPES = ['RC', 'TI', 'CC', 'CE', 'PA', 'PPT'] as const;
/** Documentos válidos para verificar a un adulto (los de menores no llevan foto útil). */
const ADULT_ID_TYPES = ['CC', 'CE', 'PA', 'PPT'];
export const ID_FILES = ['front.jpg', 'back.jpg', 'selfie.jpg'] as const;
/** Una solicitud sin revisar vence a los 30 días (sus fotos se borran). */
export const PENDING_DAYS = 30;
const DAY = 24 * 3600 * 1000;

export const REJECT_REASONS: Record<string, string> = {
  unreadable: 'Las fotos no se leen bien. Tómalas con buena luz y sin reflejos.',
  mismatch: 'Los datos o la foto del documento no coinciden con tu ficha o con la selfie.',
  invalid_document: 'El documento no es válido para verificar a un adulto.',
  other: 'No pudimos verificar tu identidad. Inténtalo de nuevo.',
};

/** Acceso a Storage, inyectado para probar sin la nube. */
export interface IdentityFiles {
  exists(path: string): Promise<boolean>;
  deletePrefix(prefix: string): Promise<void>;
  /** Archivos bajo un prefijo con su fecha de creación. */
  list(prefix: string): Promise<{ path: string; created: Date }[]>;
}

export async function isAdmin(db: Firestore, uid: string): Promise<boolean> {
  return (await db.doc(`admins/${uid}`).get()).exists;
}

async function requireAdmin(db: Firestore, uid: string) {
  if (!(await isAdmin(db, uid))) throw new DomainError('permission-denied', 'Solo el administrador puede hacer esto.');
}

const str = (v: unknown) => (typeof v === 'string' ? v.trim() : '');

/** La persona envía su solicitud después de subir las tres fotos. */
export async function submitIdentityCheck(
  db: Firestore, files: IdentityFiles, uid: string, raw: { requestId?: unknown }, now = new Date(),
): Promise<{ status: 'pending' }> {
  const requestId = str(raw?.requestId);
  if (!/^[A-Za-z0-9_-]{8,40}$/.test(requestId)) throw new DomainError('invalid-argument', 'Solicitud no válida.');

  const ref = db.doc(`identityChecks/${uid}`);
  const current = (await ref.get()).data();
  if (current?.status === 'approved') throw new DomainError('failed-precondition', 'Tu identidad ya está verificada.');

  const personId = str((await db.doc(`users/${uid}`).get()).data()?.personId);
  const person = personId ? (await db.doc(`persons/${personId}`).get()).data() : undefined;
  if (!person) throw new DomainError('failed-precondition', 'Primero crea tu ficha en MedFile.');
  const idDoc = person.identifier as { type?: string; number?: string } | undefined;
  if (!idDoc?.number || !ADULT_ID_TYPES.includes(idDoc.type ?? '')) {
    throw new DomainError('failed-precondition',
      'Primero anota en tu ficha tu documento (cédula, cédula de extranjería, pasaporte o PPT).');
  }

  const base = `identityChecks/${uid}/${requestId}/`;
  for (const f of ID_FILES) {
    if (!(await files.exists(base + f))) throw new DomainError('failed-precondition', 'Faltan fotos. Sube las tres.');
  }
  // Fotos de solicitudes anteriores: se borran (solo vale la última).
  for (const f of await files.list(`identityChecks/${uid}/`)) {
    if (!f.path.startsWith(base)) await files.deletePrefix(f.path);
  }

  await ref.set({
    status: 'pending', level: current?.level ?? 1, requestId, personId,
    // Copia para que el administrador compare; se borra al decidir.
    fullName: person.fullName ?? '', identifier: { type: idDoc.type, number: idDoc.number },
    submittedAt: Timestamp.fromDate(now), reviewedAt: null, reviewedBy: null, rejectReason: null,
  });
  return { status: 'pending' };
}

/** Personas a las que el usuario puede tener acceso: las de sus núcleos. */
async function personsOfUser(db: Firestore, uid: string): Promise<string[]> {
  const hids = ((await db.doc(`users/${uid}`).get()).data()?.householdIds as string[] | undefined) ?? [];
  const ids: string[] = [];
  for (const hid of hids) {
    const ms = await db.collection(`households/${hid}/memberships`).get();
    ids.push(...ms.docs.map((d) => d.id));
  }
  return [...new Set(ids)];
}

/** El administrador aprueba o rechaza. Las fotos se borran siempre. */
export async function reviewIdentityCheck(
  db: Firestore, files: IdentityFiles, adminUid: string,
  raw: { uid?: unknown; approve?: unknown; reason?: unknown }, now = new Date(),
): Promise<{ status: 'approved' | 'rejected'; consentsUpdated: number }> {
  await requireAdmin(db, adminUid);
  const uid = str(raw?.uid);
  if (!uid) throw new DomainError('invalid-argument', 'Falta la persona.');
  const approve = raw?.approve === true;
  const reason = str(raw?.reason);
  if (!approve && !REJECT_REASONS[reason]) throw new DomainError('invalid-argument', 'Elige el motivo del rechazo.');

  const ref = db.doc(`identityChecks/${uid}`);
  const check = (await ref.get()).data();
  if (check?.status !== 'pending') throw new DomainError('failed-precondition', 'Esta solicitud ya no está pendiente.');

  await files.deletePrefix(`identityChecks/${uid}/`);
  const ts = Timestamp.fromDate(now);
  await ref.update({
    status: approve ? 'approved' : 'rejected', level: approve ? 2 : (check.level ?? 1),
    reviewedAt: ts, reviewedBy: adminUid, rejectReason: approve ? null : reason,
    fullName: FieldValue.delete(), identifier: FieldValue.delete(), requestId: FieldValue.delete(),
  });

  let consentsUpdated = 0;
  if (approve) {
    // Sube a nivel 2 los consentimientos activos de esta cuenta (cuidador, dueño, acudiente).
    for (const pid of await personsOfUser(db, uid)) {
      const snap = await db.collection(`persons/${pid}/consents`).where('grantee.id', '==', uid).get();
      for (const c of snap.docs) {
        const d = c.data();
        if (d.grantee?.type !== 'user' || d.status !== 'active' || (d.verification?.level ?? 0) >= 2) continue;
        await c.ref.update({ verification: { level: 2, method: 'id_selfie', verifiedAt: ts } });
        consentsUpdated++;
      }
    }
  }
  await logAdminAction(db, adminUid, approve ? 'identity.approve' : 'identity.reject',
    { type: 'identityCheck', id: uid, result: approve ? 'approved' : reason }, now);
  return { status: approve ? 'approved' : 'rejected', consentsUpdated };
}

/** Limpieza diaria: solicitudes sin revisar por 30 días y fotos huérfanas (subidas sin enviar). */
export async function purgeIdentityUploads(db: Firestore, files: IdentityFiles, now = new Date()): Promise<number> {
  let removed = 0;
  const cutoff = Timestamp.fromMillis(now.getTime() - PENDING_DAYS * DAY);
  const stale = await db.collection('identityChecks').where('status', '==', 'pending')
    .where('submittedAt', '<', cutoff).limit(100).get();
  for (const d of stale.docs) {
    await files.deletePrefix(`identityChecks/${d.id}/`);
    await d.ref.update({
      status: 'expired', fullName: FieldValue.delete(), identifier: FieldValue.delete(), requestId: FieldValue.delete(),
    });
    removed++;
  }
  // Fotos de más de 2 días que no pertenecen a una solicitud pendiente.
  const orphanCutoff = now.getTime() - 2 * DAY;
  const pending = new Map<string, string>();
  for (const f of await files.list('identityChecks/')) {
    if (f.created.getTime() > orphanCutoff) continue;
    const [, uid, requestId] = f.path.split('/');
    if (!pending.has(uid)) {
      const c = (await db.doc(`identityChecks/${uid}`).get()).data();
      pending.set(uid, c?.status === 'pending' ? String(c.requestId) : '');
    }
    if (pending.get(uid) !== requestId) {
      await files.deletePrefix(f.path);
      removed++;
    }
  }
  return removed;
}

// ---------- Registro de acciones del administrador (Fase 5.3) ----------

export type AdminAction =
  | 'identity.approve' | 'identity.reject'
  | 'organization.upsert' | 'organization.status'
  | 'apiClient.status';

/**
 * Deja constancia de quién hizo qué y cuándo. Solo identificadores y el resultado (estado o código de
 * motivo): nunca nombres, números de documento ni datos clínicos. Lo escribe solo el servidor.
 */
export async function logAdminAction(
  db: Firestore, adminUid: string, action: AdminAction,
  target: { type: 'identityCheck' | 'organization' | 'apiClient'; id: string; result?: string | null },
  now = new Date(),
): Promise<void> {
  await db.collection('adminActions').add({
    actorUid: adminUid, action, targetType: target.type, targetId: target.id,
    result: target.result ?? null, at: Timestamp.fromDate(now),
  });
}

// ---------- Nivel 3: entidades y proveedores de software ----------

export const ORG_TYPES = ['IPS', 'EPS', 'lab'] as const;

/** Dígito de verificación del NIT (algoritmo de la DIAN). */
export function nitCheckDigit(base: string): number {
  const weights = [3, 7, 13, 17, 19, 23, 29, 37, 41, 43, 47, 53, 59, 67, 71];
  const digits = base.split('').reverse().map(Number);
  const sum = digits.reduce((acc, d, i) => acc + d * weights[i], 0);
  const r = sum % 11;
  return r > 1 ? 11 - r : r;
}

/** Normaliza "900.123.456-7" → { base: '900123456', dv: 7 } si el dígito es correcto. */
export function parseNit(raw: unknown): { base: string; dv: number } | null {
  const m = /^(\d{6,15})-?(\d)$/.exec(str(raw).replace(/[.\s]/g, ''));
  if (!m) return null;
  const dv = Number(m[2]);
  return nitCheckDigit(m[1]) === dv ? { base: m[1], dv } : null;
}

export async function upsertOrganization(
  db: Firestore, adminUid: string, raw: { name?: unknown; nit?: unknown; type?: unknown }, now = new Date(),
): Promise<{ id: string }> {
  await requireAdmin(db, adminUid);
  const name = str(raw?.name);
  if (name.length < 2 || name.length > 120) throw new DomainError('invalid-argument', 'Escribe el nombre de la entidad.');
  const nit = parseNit(raw?.nit);
  if (!nit) throw new DomainError('invalid-argument', 'El NIT no es válido (revisa el dígito de verificación).');
  const type = str(raw?.type);
  if (!(ORG_TYPES as readonly string[]).includes(type)) throw new DomainError('invalid-argument', 'Tipo de entidad no válido.');
  const ref = db.doc(`organizations/${nit.base}`);
  const exists = (await ref.get()).exists;
  await ref.set({
    name, nit: `${nit.base}-${nit.dv}`, type, updatedAt: Timestamp.fromDate(now), updatedBy: adminUid,
    ...(exists ? {} : { status: 'pending', verification: null, createdAt: Timestamp.fromDate(now) }),
  }, { merge: true });
  await logAdminAction(db, adminUid, 'organization.upsert',
    { type: 'organization', id: nit.base, result: exists ? 'updated' : 'created' }, now);
  return { id: nit.base };
}

export async function setOrganizationStatus(
  db: Firestore, adminUid: string, raw: { id?: unknown; status?: unknown }, now = new Date(),
): Promise<void> {
  await requireAdmin(db, adminUid);
  const status = str(raw?.status);
  if (!['verified', 'rejected', 'pending'].includes(status)) throw new DomainError('invalid-argument', 'Estado no válido.');
  const ref = db.doc(`organizations/${str(raw?.id)}`);
  if (!str(raw?.id) || !(await ref.get()).exists) throw new DomainError('not-found', 'La entidad no existe.');
  await ref.update({
    status,
    verification: status === 'verified'
      ? { level: 3, method: 'rues', verifiedAt: Timestamp.fromDate(now), verifiedBy: adminUid } : null,
    updatedAt: Timestamp.fromDate(now), updatedBy: adminUid,
  });
  await logAdminAction(db, adminUid, 'organization.status', { type: 'organization', id: ref.id, result: status }, now);
}

/** Verificar o suspender un proveedor de software (D23). Suspender corta sus accesos de inmediato. */
export async function setApiClientStatus(
  db: Firestore, adminUid: string, raw: { clientId?: unknown; status?: unknown }, now = new Date(),
): Promise<void> {
  await requireAdmin(db, adminUid);
  const status = str(raw?.status);
  if (!['verified', 'suspended', 'pending'].includes(status)) throw new DomainError('invalid-argument', 'Estado no válido.');
  const ref = db.doc(`apiClients/${str(raw?.clientId)}`);
  if (!str(raw?.clientId) || !(await ref.get()).exists) throw new DomainError('not-found', 'El software no existe.');
  await ref.update({ status, statusChangedAt: Timestamp.fromDate(now), statusChangedBy: adminUid });
  await logAdminAction(db, adminUid, 'apiClient.status', { type: 'apiClient', id: ref.id, result: status }, now);
}
