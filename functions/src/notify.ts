// Avisos al teléfono (D20). Cuando el servidor crea un aviso del núcleo
// (households/{hid}/notices/{nid}), se envía una notificación a quienes deben actuar.
// El texto es genérico a propósito: sin nombres, fechas ni datos médicos (invariantes 4 y 6),
// porque la notificación se ve en la pantalla bloqueada. El detalle está dentro de la app.
import { FieldValue, type Firestore } from 'firebase-admin/firestore';

export interface PushMessage {
  title: string;
  body: string;
}

/** Texto de la notificación según el tipo de aviso; null si el tipo no notifica. */
export function messageFor(notice: { type?: string; milestone?: number }): PushMessage | null {
  switch (notice.type) {
    case 'coming_of_age':
      return notice.milestone === 0
        ? { title: 'MedFile', body: 'Hoy un miembro de tu núcleo cumple 18 años. Abre MedFile para ver qué sigue.' }
        : { title: 'MedFile', body: 'Un miembro de tu núcleo cumplirá 18 años pronto. Abre MedFile para invitarlo a su historia.' };
    case 'care_review':
      return { title: 'MedFile', body: 'Es momento de la revisión anual de un cuidado. Abre MedFile para renovarla.' };
    default:
      return null;
  }
}

/** Rol del consentimiento de quienes deben recibir cada tipo de aviso. */
const RECIPIENT_ROLE: Record<string, string> = { coming_of_age: 'guardian', care_review: 'caregiver' };

/** Usuarios con consentimiento activo del rol que corresponde sobre la persona del aviso. */
export async function recipientsFor(db: Firestore, notice: { type?: string; personId?: string }): Promise<string[]> {
  const role = notice.type ? RECIPIENT_ROLE[notice.type] : undefined;
  if (!role || !notice.personId) return [];
  const snap = await db.collection(`persons/${notice.personId}/consents`).get();
  const uids = new Set<string>();
  for (const d of snap.docs) {
    const c = d.data();
    if (c.status === 'active' && c.role === role && c.grantee?.type === 'user' && typeof c.grantee.id === 'string') {
      uids.add(c.grantee.id);
    }
  }
  return [...uids];
}

/** Envía a todos los teléfonos y devuelve los tokens que ya no sirven. */
export type SendPush = (tokens: string[], message: PushMessage, data: Record<string, string>) => Promise<string[]>;

export async function notifyNotice(
  db: Firestore,
  send: SendPush,
  notice: { type?: string; personId?: string; milestone?: number },
): Promise<{ recipients: number; sent: number; removed: number }> {
  const message = messageFor(notice);
  if (!message) return { recipients: 0, sent: 0, removed: 0 };
  const uids = await recipientsFor(db, notice);
  const byToken = new Map<string, string>();
  for (const uid of uids) {
    const tokens = (await db.doc(`users/${uid}`).get()).data()?.fcmTokens;
    if (Array.isArray(tokens)) for (const t of tokens) if (typeof t === 'string') byToken.set(t, uid);
  }
  const tokens = [...byToken.keys()];
  if (tokens.length === 0) return { recipients: uids.length, sent: 0, removed: 0 };
  // Solo identificadores para abrir la pantalla correcta; nada médico.
  const invalid = await send(tokens, message, { type: notice.type ?? '', personId: notice.personId ?? '' });
  for (const t of invalid) {
    await db.doc(`users/${byToken.get(t)}`).update({ fcmTokens: FieldValue.arrayRemove(t) });
  }
  return { recipients: uids.length, sent: tokens.length - invalid.length, removed: invalid.length };
}
