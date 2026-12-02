// Punto de entrada de Cloud Functions (2.ª gen) de MedFile.
// Sin datos médicos en logs (invariante 4): solo ids y códigos de error.
import { initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { getStorage } from 'firebase-admin/storage';
import { logger } from 'firebase-functions';
import { onSchedule } from 'firebase-functions/v2/scheduler';
import { setGlobalOptions } from 'firebase-functions/v2';
import { onDocumentWritten } from 'firebase-functions/v2/firestore';
import { HttpsError, onCall, type CallableRequest } from 'firebase-functions/v2/https';

import * as household from './household.js';
import * as invitations from './invitations.js';
import { purgeTrashedDocuments } from './purge.js';

initializeApp();
setGlobalOptions({ region: 'us-east1', maxInstances: 5 });

const db = () => getFirestore();

function requireUid(req: CallableRequest): string {
  if (!req.auth) throw new HttpsError('unauthenticated', 'Debes iniciar sesión.');
  return req.auth.uid;
}

async function run<T>(fn: () => Promise<T>): Promise<T> {
  try {
    return await fn();
  } catch (e) {
    if (e instanceof household.DomainError) throw new HttpsError(e.code, e.message);
    throw e;
  }
}

/** La acl es una proyección de los consentimientos: se recalcula con cada cambio. */
export const onConsentWritten = onDocumentWritten('persons/{pid}/consents/{cid}', async (event) => {
  await household.recomputeAcl(db(), event.params.pid);
});

export const createHousehold = onCall((req) =>
  run(() => household.createHousehold(db(), requireUid(req), req.data ?? {})));

export const createPerson = onCall((req) =>
  run(() => household.createDependent(db(), requireUid(req), req.data ?? {})));

export const inviteSpouse = onCall((req) =>
  run(() => invitations.inviteSpouse(db(), requireUid(req), req.auth?.token.email, req.data ?? {})));

export const acceptInvitations = onCall((req) =>
  run(() => invitations.acceptInvitations(db(), requireUid(req), req.auth?.token.email,
    req.auth?.token.email_verified === true)));

export const grantAccess = onCall((req) =>
  run(() => invitations.grantAccess(db(), requireUid(req), req.data ?? {})));

export const revokeConsent = onCall((req) =>
  run(() => invitations.revokeConsent(db(), requireUid(req), req.data ?? {})));
/** Cada día, elimina definitivamente lo que lleva más de 30 días en la papelera. */
export const purgeTrash = onSchedule({ schedule: 'every day 03:00', timeZone: 'America/Bogota' }, async () => {
  const bucket = getStorage().bucket();
  const purged = await purgeTrashedDocuments(db(), async (path) => {
    await bucket.file(path).delete({ ignoreNotFound: true });
  });
  logger.info('purgeTrash', { purged }); // solo un conteo, sin datos médicos
});