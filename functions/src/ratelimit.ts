// Límite de solicitudes (Fase 6.4): ventana fija por minuto con un contador en Firestore.
// La clave se guarda hasheada (puede ser una IP). Los contadores viejos se borran en la purga diaria.
import { createHash } from 'node:crypto';

import { Timestamp, type Firestore } from 'firebase-admin/firestore';

import { DomainError } from './household.js';

export const LIMITS = {
  oauthPerIp: 30, // /oauth/* por IP y minuto
  fhirPerClient: 300, // lecturas FHIR por software y minuto
  fhirAnonPerIp: 60, // llamadas sin token por IP y minuto (descubrimiento, errores)
  shareLinkPerIp: 20, // aperturas del enlace del médico por IP y minuto
  codePerUser: 10, // búsqueda/aprobación de códigos de software por usuario y minuto
} as const;

/**
 * Suma una solicitud a la ventana del minuto actual. Devuelve false si ya se superó el límite.
 * Si Firestore falla, deja pasar (mejor disponibilidad que bloquear a la familia por un contador).
 */
export async function allow(db: Firestore, key: string, limit: number, now = new Date()): Promise<boolean> {
  const window = Math.floor(now.getTime() / 60_000);
  const id = `${createHash('sha256').update(key).digest('hex').slice(0, 32)}_${window}`;
  const ref = db.doc(`rateLimits/${id}`);
  try {
    return await db.runTransaction(async (tx) => {
      const count = ((await tx.get(ref)).data()?.count as number | undefined) ?? 0;
      if (count >= limit) return false;
      tx.set(ref, { count: count + 1, expireAt: Timestamp.fromMillis((window + 2) * 60_000) });
      return true;
    });
  } catch {
    return true;
  }
}

/** Para las callable: lanza un error amable si se superó el límite. */
export async function enforce(db: Firestore, key: string, limit: number, now = new Date()): Promise<void> {
  if (!(await allow(db, key, limit, now))) {
    throw new DomainError('resource-exhausted', 'Demasiados intentos seguidos. Espera un minuto e inténtalo de nuevo.');
  }
}

/** Borra los contadores vencidos (lo llama la purga diaria). */
export async function purgeRateLimits(db: Firestore, now = new Date()): Promise<number> {
  const old = await db.collection('rateLimits').where('expireAt', '<', Timestamp.fromDate(now)).limit(450).get();
  const batch = db.batch();
  for (const d of old.docs) batch.delete(d.ref);
  await batch.commit();
  return old.size;
}
