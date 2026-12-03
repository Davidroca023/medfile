// Mayoría de edad (arquitectura §2.5, decisión D18). No es un proceso especial: el consentimiento
// del acudiente (parental_authority) vence a los 18; aquí se avisa antes, se invita a la persona a
// su propia historia y, si cumple 18 sin haber entrado, los acudientes conservan solo lectura 90 días.
import { Firestore, Timestamp } from 'firebase-admin/firestore';

import { eighteenthBirthday } from './acl.js';
import { DomainError, recomputeAcl } from './household.js';
import { normalizeEmail, PEER_PERMS } from './invitations.js';

/** Días antes de los 18 en que se avisa a los acudientes (decisión del PO, 2026-12-02). */
export const COMING_OF_AGE_MILESTONES = [90, 60, 30, 15, 5, 0];
/** Desde cuántos días antes se puede invitar a la persona a su propia historia. */
export const INVITE_WINDOW_DAYS = 90;
/** Solo lectura para los acudientes si cumple 18 sin haber entrado (opción A). */
export const CUSTODY_DAYS = 90;
const INVITATION_DAYS = 14;
const DAY = 24 * 3600 * 1000;
const NOT_INDEPENDENT = ['dependent', 'transition_pending'];
const CUSTODY_SCOPE = { categories: ['all'], excludeSensitive: true };
const PEER_SCOPE = { categories: ['all'], excludeSensitive: false };

export function adultAt(birthDate: string): Date {
  return eighteenthBirthday(new Date(`${birthDate}T00:00:00Z`));
}

/** Días calendario (UTC) que faltan para cumplir 18; 0 el día del cumpleaños, negativo después. */
export function daysUntilAdult(birthDate: string, now: Date): number {
  const today = Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate());
  return Math.round((adultAt(birthDate).getTime() - today) / DAY);
}

/** Hito de aviso que corresponde hoy (el menor ≥ días que faltan), o null si aún es pronto. */
export function milestoneFor(daysLeft: number): number | null {
  if (daysLeft > COMING_OF_AGE_MILESTONES[0]) return null;
  return [...COMING_OF_AGE_MILESTONES].reverse().find((m) => m >= daysLeft) ?? 0;
}

/**
 * Tarea diaria: marca la transición, deja un aviso por hito en households/{hid}/notices
 * (idempotente: un documento por persona e hito) y, al cumplir 18 sin cuenta propia, da a los
 * acudientes solo lectura por CUSTODY_DAYS.
 */
export async function runComingOfAge(db: Firestore, now = new Date()) {
  const result = { notices: 0, transitions: 0, custody: 0 };
  const snap = await db.collection('persons').where('lifecycle', 'in', NOT_INDEPENDENT).get();
  for (const doc of snap.docs) {
    const p = doc.data();
    if (typeof p.birthDate !== 'string' || typeof p.householdId !== 'string') continue;
    const days = daysUntilAdult(p.birthDate, now);
    const milestone = milestoneFor(days);
    if (milestone === null) continue;
    const at = Timestamp.fromDate(adultAt(p.birthDate));

    if (p.lifecycle === 'dependent') {
      await doc.ref.update({ lifecycle: 'transition_pending' });
      result.transitions++;
    }

    const linked = typeof p.linkedUid === 'string' && p.linkedUid.length > 0;
    if (!linked && days >= -CUSTODY_DAYS) {
      const notice = db.doc(`households/${p.householdId}/notices/coa_${doc.id}_${milestone}`);
      if (!(await notice.get()).exists) {
        await notice.set({
          type: 'coming_of_age', personId: doc.id, milestone, daysLeft: days, adultAt: at,
          createdAt: Timestamp.fromDate(now),
        });
        result.notices++;
      }
    }

    if (days <= 0 && !linked && p.comingOfAge?.custodyGranted !== true) {
      const consents = await doc.ref.collection('consents').get();
      const parents = new Set(consents.docs.map((c) => c.data())
        .filter((c) => c.basis === 'parental_authority' && c.grantee?.type === 'user')
        .map((c) => c.grantee.id as string));
      for (const parentUid of parents) {
        await doc.ref.collection('consents').add({
          grantee: { type: 'user', id: parentUid }, role: 'viewer', permissions: ['read'], scope: CUSTODY_SCOPE,
          basis: 'custody_transition', evidence: { method: 'coming_of_age', at: Timestamp.fromDate(now) },
          verification: { level: 1, method: 'google', verifiedAt: Timestamp.fromDate(now) },
          validFrom: at, validUntil: Timestamp.fromMillis(at.toMillis() + CUSTODY_DAYS * DAY),
          status: 'active', grantedBy: 'system',
        });
        result.custody++;
      }
      await doc.ref.update({ 'comingOfAge.custodyGranted': true });
      await recomputeAcl(db, doc.id, now);
    }
  }
  return result;
}

/**
 * Un acudiente invita a la persona (desde 90 días antes de los 18) a tomar el control de su
 * propia historia. La invitación se acepta con acceptInvitations (relation 'self').
 */
export async function inviteToOwnHistory(
  db: Firestore, uid: string, uidEmail: string | undefined,
  raw: { personId?: unknown; email?: unknown }, now = new Date(),
): Promise<{ invitationId: string }> {
  const personId = typeof raw?.personId === 'string' ? raw.personId : '';
  if (!personId) throw new DomainError('invalid-argument', 'Falta la persona.');
  const email = normalizeEmail(raw?.email);
  if (uidEmail && email === uidEmail.toLowerCase()) {
    throw new DomainError('invalid-argument', 'Escribe el correo de la persona, no el tuyo.');
  }

  const person = await db.doc(`persons/${personId}`).get();
  if (!person.exists) throw new DomainError('not-found', 'La persona no existe.');
  const p = person.data()!;
  if (!NOT_INDEPENDENT.includes(p.lifecycle) || p.linkedUid) {
    throw new DomainError('failed-precondition', 'Esta persona ya maneja su propia historia.');
  }
  // Basta ser acudiente activo del núcleo: la invitación no da acceso a quien invita, y así se
  // puede invitar aunque ya hayan vencido los 90 días de solo lectura.
  const membership = await db.doc(`households/${p.householdId}/memberships/${personId}`).get();
  const myMembership = (await db.collection(`households/${p.householdId}/memberships`)
    .where('uid', '==', uid).get()).docs[0]?.data();
  if (myMembership?.role !== 'guardian' || myMembership?.status !== 'active' || !membership.exists) {
    throw new DomainError('permission-denied', 'Solo un acudiente del núcleo puede invitarla.');
  }
  if (daysUntilAdult(p.birthDate, now) > INVITE_WINDOW_DAYS) {
    throw new DomainError('failed-precondition',
      `Podrás invitarla desde ${INVITE_WINDOW_DAYS} días antes de que cumpla 18 años.`);
  }

  const invitations = db.collection(`households/${p.householdId}/invitations`);
  const existing = await invitations.where('personId', '==', personId).get();
  for (const d of existing.docs.filter((d) => d.data().status === 'pending')) {
    // Una sola invitación vigente por persona: la nueva reemplaza a la anterior.
    await d.ref.update({ status: 'replaced' });
  }
  const ref = await invitations.add({
    email, personId, role: 'owner', relation: 'self', status: 'pending', invitedBy: uid,
    createdAt: Timestamp.fromDate(now),
    expiresAt: Timestamp.fromMillis(now.getTime() + INVITATION_DAYS * DAY),
  });
  return { invitationId: ref.id };
}

/**
 * La persona, ya dueña de su historia, decide si sus acudientes conservan acceso (ver y editar,
 * como entre adultos, D13) o lo pierden. La patria potestad sigue vigente hasta los 18 aunque elija
 * no mantenerlo; desde ese día se aplica su decisión.
 */
export async function setParentsAccess(
  db: Firestore, uid: string, raw: { personId?: unknown; keep?: unknown }, now = new Date(),
): Promise<{ parents: number; minorUntil: string | null }> {
  const personId = typeof raw?.personId === 'string' ? raw.personId : '';
  if (!personId || typeof raw?.keep !== 'boolean') throw new DomainError('invalid-argument', 'Faltan datos.');
  const keep = raw.keep;
  const person = await db.doc(`persons/${personId}`).get();
  if (!person.exists) throw new DomainError('not-found', 'La persona no existe.');
  const p = person.data()!;
  if (p.linkedUid !== uid || p.acl?.[uid]?.role !== 'owner') {
    throw new DomainError('permission-denied', 'Solo la persona dueña de esta historia decide.');
  }

  const ts = Timestamp.fromDate(now);
  const consents = await db.collection(`persons/${personId}/consents`).get();
  const all = consents.docs.map((d) => ({ ref: d.ref, ...d.data() }) as {
    ref: FirebaseFirestore.DocumentReference; basis: string; status: string; grantee: { type: string; id: string };
    grantedBy?: string;
  });
  const parents = new Set(all
    .filter((c) => (c.basis === 'parental_authority' || c.basis === 'custody_transition') && c.grantee?.type === 'user')
    .map((c) => c.grantee.id));
  parents.delete(uid);

  const revoke = (c: (typeof all)[number]) => c.ref.update({ status: 'revoked', revokedBy: uid, revokedAt: ts });
  for (const c of all.filter((c) => c.status === 'active' && c.basis === 'custody_transition')) await revoke(c);
  for (const parentUid of parents) {
    const peer = all.filter((c) => c.status === 'active' && c.basis === 'explicit_consent' && c.grantee.id === parentUid);
    if (keep && peer.length === 0) {
      await db.collection(`persons/${personId}/consents`).add({
        grantee: { type: 'user', id: parentUid }, role: 'guardian', permissions: PEER_PERMS, scope: PEER_SCOPE,
        basis: 'explicit_consent', evidence: { acceptedAt: ts, method: 'coming_of_age_decision' },
        verification: { level: 1, method: 'google', verifiedAt: ts },
        validFrom: ts, validUntil: null, status: 'active', grantedBy: uid,
      });
    }
    if (!keep) for (const c of peer) await revoke(c);
  }

  const at = typeof p.birthDate === 'string' ? adultAt(p.birthDate) : null;
  await person.ref.update({ 'comingOfAge.parentsDecision': keep ? 'keep' : 'revoke', 'comingOfAge.decidedAt': ts });
  await recomputeAcl(db, personId, now);
  return { parents: parents.size, minorUntil: at && at > now ? at.toISOString().slice(0, 10) : null };
}
