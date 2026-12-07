// Correo de invitación (Fase 2.1, D28): se envía al crearse la invitación y se puede reenviar.
// En la invitación quedan emailStatus ('sent' | 'failed'), emailSentAt (último envío correcto)
// y emailSendCount (intentos). Un fallo del proveedor no rompe la invitación: sigue pendiente
// y se acepta igual al iniciar sesión con ese correo.
import { FieldValue, Timestamp, type DocumentData, type DocumentReference, type Firestore } from 'firebase-admin/firestore';

import { DomainError } from '../household.js';
import { LIMITS, enforce } from '../ratelimit.js';
import type { SendMail } from './mailer.js';
import { invitationEmail, type InvitationRelation } from './template.js';

export interface MailConfig {
  downloadUrl: string;
}

export type EmailStatus = 'sent' | 'failed';

const DAY_MS = 24 * 3600 * 1000;

/** Nombre visible de quien invita (su membresía en el núcleo). */
async function inviterName(db: Firestore, householdId: string, uid: unknown): Promise<string | undefined> {
  if (typeof uid !== 'string' || !uid) return undefined;
  const snap = await db.collection(`households/${householdId}/memberships`).where('uid', '==', uid).limit(1).get();
  const name = snap.docs[0]?.data().displayName;
  return typeof name === 'string' ? name : undefined;
}

async function deliver(
  db: Firestore, send: SendMail, config: MailConfig, ref: DocumentReference, householdId: string,
  inv: DocumentData, now: Date,
): Promise<EmailStatus> {
  const relation: InvitationRelation = inv.relation === 'self' ? 'self' : 'spouse';
  const message = invitationEmail({
    relation,
    inviterName: await inviterName(db, householdId, inv.invitedBy),
    downloadUrl: config.downloadUrl,
    expiresAt: (inv.expiresAt as Timestamp).toDate(),
  });
  let status: EmailStatus = 'sent';
  try {
    await send({ to: inv.email as string, ...message });
  } catch {
    status = 'failed'; // el detalle (código HTTP) no se guarda: basta saber que falló
  }
  const ts = Timestamp.fromDate(now);
  await ref.update({
    emailStatus: status,
    emailSendCount: FieldValue.increment(1),
    emailAttemptAt: ts,
    ...(status === 'sent' ? { emailSentAt: ts } : {}),
  });
  return status;
}

/**
 * Lo llama el trigger onInvitationCreated. Solo envía si la invitación está pendiente,
 * no venció y aún no tiene estado de correo (los triggers pueden repetirse).
 */
export async function sendInvitationEmail(
  db: Firestore, send: SendMail, config: MailConfig, householdId: string, invitationId: string, now = new Date(),
): Promise<EmailStatus | 'skipped'> {
  const ref = db.doc(`households/${householdId}/invitations/${invitationId}`);
  const snap = await ref.get();
  const inv = snap.data();
  if (!inv || inv.status !== 'pending' || inv.emailStatus) return 'skipped';
  if (!(inv.expiresAt instanceof Timestamp) || inv.expiresAt.toDate() <= now) return 'skipped';
  if (typeof inv.email !== 'string' || !inv.email) return 'skipped';
  return deliver(db, send, config, ref, householdId, inv, now);
}

/** Reenvía el correo. Solo un acudiente activo del núcleo, invitaciones pendientes y vigentes, con límite diario. */
export async function resendInvitation(
  db: Firestore, send: SendMail, config: MailConfig, uid: string,
  raw: { householdId?: unknown; invitationId?: unknown }, now = new Date(),
): Promise<{ emailStatus: EmailStatus }> {
  const householdId = typeof raw?.householdId === 'string' ? raw.householdId : '';
  const invitationId = typeof raw?.invitationId === 'string' ? raw.invitationId : '';
  if (!householdId || !invitationId) throw new DomainError('invalid-argument', 'Falta la invitación.');

  const me = await db.collection(`households/${householdId}/memberships`).where('uid', '==', uid).get();
  if (!me.docs.some((d) => d.data().role === 'guardian' && d.data().status === 'active')) {
    throw new DomainError('permission-denied', 'Solo un acudiente del núcleo puede reenviar la invitación.');
  }
  const ref = db.doc(`households/${householdId}/invitations/${invitationId}`);
  const inv = (await ref.get()).data();
  if (!inv) throw new DomainError('not-found', 'La invitación no existe.');
  if (inv.status !== 'pending') throw new DomainError('failed-precondition', 'Esta invitación ya no está pendiente.');
  if (!(inv.expiresAt instanceof Timestamp) || inv.expiresAt.toDate() <= now) {
    throw new DomainError('failed-precondition', 'La invitación venció. Crea una nueva.');
  }
  await enforce(db, `resend:${householdId}/${invitationId}`, LIMITS.resendInvitationPerDay, now, DAY_MS,
    'Ya reenviaste esta invitación varias veces hoy. Inténtalo de nuevo mañana.');
  return { emailStatus: await deliver(db, send, config, ref, householdId, inv, now) };
}
