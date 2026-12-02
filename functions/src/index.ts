// Punto de entrada de Cloud Functions (2.ª gen) de MedFile.
// Sin datos médicos en logs (invariante 4): solo ids y códigos de error.
import { initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { getStorage } from 'firebase-admin/storage';
import { logger } from 'firebase-functions';
import { onSchedule } from 'firebase-functions/v2/scheduler';
import { setGlobalOptions } from 'firebase-functions/v2';
import { onDocumentDeleted, onDocumentWritten } from 'firebase-functions/v2/firestore';
import { HttpsError, onCall, type CallableRequest } from 'firebase-functions/v2/https';

import * as household from './household.js';
import * as invitations from './invitations.js';
import { purgeTrashedDocuments } from './purge.js';
import * as share from './share.js';
import * as text from './text.js';

initializeApp();
setGlobalOptions({ region: 'us-east1', maxInstances: 5 });

const db = () => getFirestore();

// Las callable deben poder invocarse desde la app; la seguridad la aplica cada función
// (sesión obligatoria y permisos sobre la historia). Declararlo hace que cada publicación
// vuelva a fijar el permiso de invocación en Cloud Run.
const CALLABLE = { invoker: 'public' as const };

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

export const createHousehold = onCall(CALLABLE, (req) =>
  run(() => household.createHousehold(db(), requireUid(req), req.data ?? {})));

export const createPerson = onCall(CALLABLE, (req) =>
  run(() => household.createDependent(db(), requireUid(req), req.data ?? {})));

export const inviteSpouse = onCall(CALLABLE, (req) =>
  run(() => invitations.inviteSpouse(db(), requireUid(req), req.auth?.token.email, req.data ?? {})));

export const acceptInvitations = onCall(CALLABLE, (req) =>
  run(() => invitations.acceptInvitations(db(), requireUid(req), req.auth?.token.email,
    req.auth?.token.email_verified === true)));

export const grantAccess = onCall(CALLABLE, (req) =>
  run(() => invitations.grantAccess(db(), requireUid(req), req.data ?? {})));

export const revokeConsent = onCall(CALLABLE, (req) =>
  run(() => invitations.revokeConsent(db(), requireUid(req), req.data ?? {})));
/** Cada día, elimina definitivamente lo que lleva más de 30 días en la papelera. */
export const purgeTrash = onSchedule({ schedule: 'every day 03:00', timeZone: 'America/Bogota' }, async () => {
  const bucket = getStorage().bucket();
  const purged = await purgeTrashedDocuments(db(), async (path) => {
    await bucket.file(path).delete({ ignoreNotFound: true });
  });
  logger.info('purgeTrash', { purged }); // solo un conteo, sin datos médicos
});
/** Al eliminar un síntoma, se borra su nota de voz (la app no puede borrar en Storage). */
export const onSymptomDeleted = onDocumentDeleted('persons/{pid}/symptoms/{sid}', async (event) => {
  const path = event.data?.data()?.audioPath;
  const expected = `persons/${event.params.pid}/symptoms/${event.params.sid}/`;
  // Solo se borra dentro de la carpeta del propio síntoma.
  if (typeof path === 'string' && path.startsWith(expected)) {
    await getStorage().bucket().file(path).delete({ ignoreNotFound: true });
  }
});
// ---------- Enlace temporal para el médico (Fase 2.6) ----------

export const createShareLink = onCall(CALLABLE, (req) =>
  run(() => share.createShareLink(db(), requireUid(req), req.data ?? {})));

export const revokeShareLink = onCall(CALLABLE, (req) =>
  run(() => share.revokeShareLink(db(), requireUid(req), req.data ?? {})));

/** Lo llama la página web del médico (sin cuenta). La seguridad es el token + PIN. */
export const openShareLink = onCall({ ...CALLABLE, maxInstances: 3 }, (req) =>
  run(() => share.openShareLink(db(), async (path) => {
    const [url] = await getStorage().bucket().file(path).getSignedUrl({
      version: 'v4', action: 'read', expires: Date.now() + 15 * 60 * 1000,
    });
    return url;
  }, req.data ?? {})));
// ---------- Texto de documentos (Fase 3.1) ----------

const textStorage: text.TextStorage = {
  saveText: (path, json) => getStorage().bucket().file(path).save(json, { contentType: 'application/json' }),
  readFile: async (path) => {
    const [bytes] = await getStorage().bucket().file(path).download();
    return new Uint8Array(bytes);
  },
};

export const saveDocumentText = onCall(CALLABLE, (req) =>
  run(() => text.saveDocumentText(db(), textStorage, requireUid(req), req.data ?? {})));

export const extractPdfText = onCall({ ...CALLABLE, memory: '512MiB', timeoutSeconds: 120 }, (req) =>
  run(() => text.extractPdfText(db(), textStorage, requireUid(req), req.data ?? {})));