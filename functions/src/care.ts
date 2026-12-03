// Cuidadores de adultos (arquitectura §2.3, decisión D19). Un adulto a cargo (p. ej. un abuelo sin
// smartphone) tiene su historia; su cuidador puede ver, agregar y compartir con el médico, pero no
// dar acceso a terceros. Requiere respaldo (consentimiento firmado o acuerdo de apoyo, Ley 1996 de
// 2019) y una revisión anual: si nadie la confirma, el cuidador queda con solo lectura.
import { Firestore, Timestamp } from 'firebase-admin/firestore';

import { eighteenthBirthday } from './acl.js';
import { DomainError, parsePersonInput, recomputeAcl } from './household.js';

export const CARE_BASES = ['explicit_consent', 'legal_support'] as const;
/** Categoría del catálogo para la foto del respaldo (sensibilidad alta: nunca se comparte). */
export const EVIDENCE_CATEGORY = 'respaldo_cuidado';
export const REVIEW_DAYS = 365;
/** Aviso previo de la revisión anual. */
export const REVIEW_NOTICE_DAYS = 30;
const DAY = 24 * 3600 * 1000;
const FULL_SCOPE = { categories: ['all'], excludeSensitive: false };
/** Sin respaldo todavía: ver y agregar; compartir con el médico solo cuando el respaldo está. */
const PERMS_PENDING = ['read', 'write'];
const PERMS_ACTIVE = ['read', 'share', 'write'];
const PERMS_OVERDUE = ['read'];

async function activeMembership(db: Firestore, householdId: string, uid: string) {
  const snap = await db.collection(`households/${householdId}/memberships`).where('uid', '==', uid).get();
  const m = snap.docs[0]?.data();
  return m && m.status === 'active' ? m : null;
}

/** Crea la historia de un adulto a cargo; quien la crea queda como su cuidador. */
export async function createCaredAdult(
  db: Firestore, uid: string, raw: { householdId?: unknown; person?: unknown; basis?: unknown }, now = new Date(),
): Promise<{ personId: string }> {
  const householdId = typeof raw?.householdId === 'string' ? raw.householdId : '';
  if (!householdId) throw new DomainError('invalid-argument', 'Falta el núcleo familiar.');
  const basis = raw?.basis;
  if (!CARE_BASES.includes(basis as (typeof CARE_BASES)[number])) {
    throw new DomainError('invalid-argument', 'Elige el respaldo: consentimiento firmado o acuerdo de apoyo.');
  }
  const input = parsePersonInput(raw?.person);
  if (eighteenthBirthday(new Date(`${input.birthDate}T00:00:00Z`)) > now) {
    throw new DomainError('failed-precondition', 'Un adulto a cargo debe ser mayor de edad; los menores se agregan como menores.');
  }
  const me = await activeMembership(db, householdId, uid);
  if (!me || (me.role !== 'guardian' && me.role !== 'adult')) {
    throw new DomainError('permission-denied', 'Solo un adulto activo del núcleo puede agregar un adulto a cargo.');
  }

  const ts = Timestamp.fromDate(now);
  const personRef = db.collection('persons').doc();
  const batch = db.batch();
  batch.set(personRef, {
    ...input, householdId, lifecycle: 'independent', kinship: [], acl: {},
    care: { status: 'evidence_pending', reviewDueAt: Timestamp.fromMillis(now.getTime() + REVIEW_DAYS * DAY) },
    createdAt: ts, createdBy: uid,
  });
  batch.set(personRef.collection('consents').doc(), {
    grantee: { type: 'user', id: uid }, role: 'caregiver', permissions: PERMS_PENDING, scope: FULL_SCOPE,
    basis, evidence: { acceptedAt: ts, method: 'declared_by_caregiver' },
    verification: { level: 0, method: 'family_trust', verifiedAt: ts },
    validFrom: ts, validUntil: null, status: 'active', grantedBy: uid,
  });
  batch.set(db.doc(`households/${householdId}/memberships/${personRef.id}`), {
    role: 'cared', status: 'active', displayName: input.fullName,
  });
  await batch.commit();
  await recomputeAcl(db, personRef.id, now);
  return { personId: personRef.id };
}

async function caregiverConsents(db: Firestore, personId: string, uid?: string) {
  const snap = await db.collection(`persons/${personId}/consents`).get();
  return snap.docs.filter((d) => {
    const c = d.data();
    return c.status === 'active' && c.role === 'caregiver' && c.basis !== 'self' && (!uid || c.grantee?.id === uid)
      && CARE_BASES.includes(c.basis);
  });
}

/** El cuidador adjunta el documento de respaldo (ya subido como documento de la persona). */
export async function confirmCareEvidence(
  db: Firestore, uid: string, raw: { personId?: unknown; documentId?: unknown }, now = new Date(),
): Promise<void> {
  const personId = typeof raw?.personId === 'string' ? raw.personId : '';
  const documentId = typeof raw?.documentId === 'string' ? raw.documentId : '';
  if (!personId || !documentId) throw new DomainError('invalid-argument', 'Faltan datos del respaldo.');
  const mine = await caregiverConsents(db, personId, uid);
  if (mine.length === 0) throw new DomainError('permission-denied', 'Solo el cuidador puede adjuntar el respaldo.');
  const doc = await db.doc(`persons/${personId}/documents/${documentId}`).get();
  if (!doc.exists || doc.data()?.category !== EVIDENCE_CATEGORY || doc.data()?.deletedAt) {
    throw new DomainError('failed-precondition', 'El documento de respaldo no existe.');
  }
  const person = await db.doc(`persons/${personId}`).get();
  const overdue = person.data()?.care?.status === 'review_overdue';
  const ts = Timestamp.fromDate(now);
  for (const c of mine) {
    await c.ref.update({
      evidence: { acceptedAt: ts, method: 'document', documentId },
      permissions: overdue ? PERMS_OVERDUE : PERMS_ACTIVE,
    });
  }
  if (!overdue) await person.ref.update({ 'care.status': 'active', 'care.evidenceDocId': documentId });
  else await person.ref.update({ 'care.evidenceDocId': documentId });
  await recomputeAcl(db, personId, now);
}

/** Revisión anual: el cuidador confirma que el apoyo sigue vigente; se renueva por un año. */
export async function confirmCareReview(
  db: Firestore, uid: string, raw: { personId?: unknown }, now = new Date(),
): Promise<{ reviewDueAt: string }> {
  const personId = typeof raw?.personId === 'string' ? raw.personId : '';
  if (!personId) throw new DomainError('invalid-argument', 'Falta la persona.');
  const mine = await caregiverConsents(db, personId, uid);
  if (mine.length === 0) throw new DomainError('permission-denied', 'Solo el cuidador puede confirmar la revisión.');
  const person = await db.doc(`persons/${personId}`).get();
  const hasEvidence = typeof person.data()?.care?.evidenceDocId === 'string';
  const due = new Date(now.getTime() + REVIEW_DAYS * DAY);
  const ts = Timestamp.fromDate(now);
  // Restaura los permisos de todos los cuidadores (la revisión es de la situación, no de una persona).
  for (const c of await caregiverConsents(db, personId)) {
    await c.ref.update({ permissions: hasEvidence ? PERMS_ACTIVE : PERMS_PENDING, reviewedAt: ts, reviewedBy: uid });
  }
  await person.ref.update({
    'care.status': hasEvidence ? 'active' : 'evidence_pending',
    'care.reviewDueAt': Timestamp.fromDate(due), 'care.lastReviewAt': ts, 'care.lastReviewBy': uid,
  });
  await recomputeAcl(db, personId, now);
  return { reviewDueAt: due.toISOString().slice(0, 10) };
}

/**
 * Tarea diaria: aviso 30 días antes de la revisión y el día; vencida sin confirmar → solo lectura.
 */
export async function runCareReviews(db: Firestore, now = new Date()) {
  const result = { notices: 0, overdue: 0 };
  const snap = await db.collection('persons').where('care.status', 'in', ['active', 'evidence_pending']).get();
  for (const doc of snap.docs) {
    const p = doc.data();
    const due = (p.care?.reviewDueAt as Timestamp | undefined)?.toDate();
    if (!due || typeof p.householdId !== 'string') continue;
    const days = Math.ceil((due.getTime() - now.getTime()) / DAY);
    const stamp = due.toISOString().slice(0, 10);
    const milestone = days <= 0 ? 0 : days <= REVIEW_NOTICE_DAYS ? REVIEW_NOTICE_DAYS : null;
    if (milestone !== null) {
      const notice = db.doc(`households/${p.householdId}/notices/care_${doc.id}_${stamp}_${milestone}`);
      if (!(await notice.get()).exists) {
        await notice.set({
          type: 'care_review', personId: doc.id, milestone, reviewDueAt: Timestamp.fromDate(due),
          createdAt: Timestamp.fromDate(now),
        });
        result.notices++;
      }
    }
    if (days <= 0) {
      for (const c of await caregiverConsents(db, doc.id)) await c.ref.update({ permissions: PERMS_OVERDUE });
      await doc.ref.update({ 'care.status': 'review_overdue' });
      await recomputeAcl(db, doc.id, now);
      result.overdue++;
    }
  }
  return result;
}
