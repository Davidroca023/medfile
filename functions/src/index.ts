// Punto de entrada de Cloud Functions (2.ª gen) de MedFile.
// Sin datos médicos en logs (invariante 4): solo ids y códigos de error.
import { initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { getStorage } from 'firebase-admin/storage';
import { getMessaging } from 'firebase-admin/messaging';
import { getAuth } from 'firebase-admin/auth';
import { logger } from 'firebase-functions';
import { onSchedule } from 'firebase-functions/v2/scheduler';
import { setGlobalOptions } from 'firebase-functions/v2';
import { onDocumentCreated, onDocumentDeleted, onDocumentWritten } from 'firebase-functions/v2/firestore';
import { HttpsError, onCall, onRequest, type CallableRequest } from 'firebase-functions/v2/https';

import * as household from './household.js';
import * as invitations from './invitations.js';
import * as lifecycle from './lifecycle.js';
import * as care from './care.js';
import * as notify from './notify.js';
import * as identity from './identity.js';
import * as account from './account.js';
import * as apiAuth from './api/auth.js';
import { handleApi } from './api/server.js';
import { enforce, LIMITS, purgeRateLimits } from './ratelimit.js';
import { purgeTrashedDocuments } from './purge.js';
import * as share from './share.js';
import * as text from './text.js';
import * as extract from './extract.js';
import * as ai from './ai/providers.js';
import { resolveDailyLimit } from './ai/usage.js';
import { defineSecret, defineString } from 'firebase-functions/params';
import * as mail from './mail/mailer.js';
import * as invitationMail from './mail/invitation-mail.js';
import { appCheckEnforced } from './app-check.js';

initializeApp();
setGlobalOptions({ region: 'us-east1', maxInstances: 5 });

const db = () => getFirestore();

/** IP del cliente detrás de Hosting (primer valor de x-forwarded-for). Solo se usa hasheada. */
const clientIp = (raw: { headers: Record<string, unknown> }) =>
  String(raw.headers['x-forwarded-for'] ?? '').split(',')[0].trim() || 'desconocida';

// Las callable deben poder invocarse desde la app; la seguridad la aplica cada función
// (sesión obligatoria y permisos sobre la historia). Declararlo hace que cada publicación
// vuelva a fijar el permiso de invocación en Cloud Run.
// App Check (Fase 6.4, D42): solo la app legítima puede llamar a las callable. Es obligatorio salvo
// APP_CHECK_ENFORCE=off en functions/.env.<proyecto>, para que un proyecto sin .env (prod) no quede abierto.
// La página del médico (openShareLink) queda fuera: la protegen el token y el PIN.
const CALLABLE = { invoker: 'public' as const, enforceAppCheck: appCheckEnforced(process.env.APP_CHECK_ENFORCE) };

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

// ---------- Correo de invitación (Fase 2, entrega 2.1, D28) ----------

// La clave de Resend vive solo en Secret Manager (invariante 3):
//   firebase functions:secrets:set MAIL_API_KEY --project medfile-dev
// Igual que con la IA, la CLI exige que exista todo secreto declarado aunque se publiquen otras
// funciones; por eso el correo solo se declara con MAIL_ENABLED=on en functions/.env.<proyecto>.
// MAIL_FROM (remitente, p. ej. "MedFile <invitaciones@dominio>") y APP_DOWNLOAD_URL (enlace de
// descarga) son parámetros: se leen de ese mismo .env o la CLI los pide al publicar.
const MAIL_ENABLED = process.env.MAIL_ENABLED === 'on';
const mailKey = MAIL_ENABLED ? defineSecret('MAIL_API_KEY') : null;
const mailFrom = MAIL_ENABLED ? defineString('MAIL_FROM') : null;
const appDownloadUrl = MAIL_ENABLED ? defineString('APP_DOWNLOAD_URL') : null;

// El proveedor se crea al enviar: si falta la clave o el remitente, el envío queda 'failed' sin romper nada.
const mailer = (): { send: mail.SendMail; config: invitationMail.MailConfig } => ({
  send: (m) => mail.resendProvider(mailKey!.value(), mailFrom!.value())(m),
  config: { downloadUrl: appDownloadUrl!.value() },
});

/** Al crearse una invitación pendiente, se envía el correo. Solo se loguea el id y el resultado. */
export const onInvitationCreated = !mailKey ? undefined : onDocumentCreated(
  { document: 'households/{hid}/invitations/{id}', secrets: [mailKey] },
  async (event) => {
    const { send, config } = mailer();
    const result = await invitationMail.sendInvitationEmail(db(), send, config, event.params.hid, event.params.id);
    logger.info('onInvitationCreated', { invitationId: event.params.id, result });
  },
);

export const resendInvitation = onCall({ ...CALLABLE, ...(mailKey ? { secrets: [mailKey] } : {}) }, (req) =>
  run(async () => {
    const uid = requireUid(req);
    if (!mailKey) throw new HttpsError('failed-precondition', 'El envío de correos no está activado todavía.');
    const { send, config } = mailer();
    const r = await invitationMail.resendInvitation(db(), send, config, uid, req.data ?? {});
    logger.info('resendInvitation', { invitationId: req.data?.invitationId, result: r.emailStatus });
    return r;
  }));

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
  logger.info('purgeRateLimits', { removed: await purgeRateLimits(db()) });
  logger.info('purgeIdentityUploads', { removed: await identity.purgeIdentityUploads(db(), identityFiles()) });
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
export const openShareLink = onCall({ ...CALLABLE, enforceAppCheck: false, maxInstances: 3 }, async (req) => {
  await run(() => enforce(db(), `share:${clientIp(req.rawRequest)}`, LIMITS.shareLinkPerIp));
  return run(() => share.openShareLink(db(), async (path) => {
    const [url] = await getStorage().bucket().file(path).getSignedUrl({
      version: 'v4', action: 'read', expires: Date.now() + 15 * 60 * 1000,
    });
    return url;
  }, req.data ?? {}));
});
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
// ---------- Estructuración con IA (Fase 3.2) ----------

// La clave vive solo en Secret Manager (invariante 3). Se carga con:
//   firebase functions:secrets:set ANTHROPIC_API_KEY --project medfile-dev
// La CLI de Firebase exige que exista todo secreto declarado, aunque se publiquen otras funciones.
// Por eso la extracción con IA solo se declara y publica con AI_EXTRACTION=on en
// functions/.env.medfile-dev (después de crear la clave). Sin eso, extractDocument no existe.
const AI_EXTRACTION = process.env.AI_EXTRACTION === 'on';
const anthropicKey = AI_EXTRACTION ? defineSecret('ANTHROPIC_API_KEY') : null;

// Proveedor y modelo intercambiables sin publicar de nuevo: documento config/ai en Firestore
// ({ provider, model, effort, baseUrl }); si no existe, se usa ai.DEFAULT_AI_CONFIG (Claude Haiku 5.5).
// Solo proveedores aprobados (ai.APPROVED_PROVIDERS) pueden recibir datos reales.
// El límite diario por familia sale del mismo documento (dailyLimitPerHousehold, Fase 6.4).
async function aiProvider(): Promise<{ call: extract.CallModel; config: ai.AiConfig; dailyLimit: number }> {
  const raw = (await db().doc('config/ai').get()).data();
  const config = ai.resolveConfig(raw ?? ai.DEFAULT_AI_CONFIG);
  const call = ai.createProvider(config, { anthropic: anthropicKey?.value() }, { requireApproved: true });
  return { call, config, dailyLimit: resolveDailyLimit(raw) };
}
export const setAiEnabled = onCall(CALLABLE, (req) =>
  run(() => extract.setAiEnabled(db(), requireUid(req), req.data ?? {})));

export const extractDocument = !anthropicKey ? undefined : onCall(
  { ...CALLABLE, secrets: [anthropicKey], timeoutSeconds: 300, memory: '512MiB', maxInstances: 3 },
  (req) => run(async () => {
    const uid = requireUid(req);
    const { call, config, dailyLimit } = await aiProvider();
    const res = await extract.extractDocument(db(), call, async (path) => {
      const [bytes] = await getStorage().bucket().file(path).download();
      return (JSON.parse(bytes.toString('utf8')) as { text?: string }).text ?? '';
    }, uid, req.data ?? {}, new Date(), { dailyLimit, estimateCost: ai.estimateCostUsd });
    // Solo metadatos: nunca el texto ni lo extraído (invariante 4).
    logger.info('extractDocument', {
      documentId: req.data?.documentId, proposals: res.proposals, provider: config.provider, model: config.model,
    });
    return res;
  }));
/** Mayoría de edad (D18): avisos a los 90, 60, 30, 15 y 5 días y el día; solo lectura 90 días después. */
export const comingOfAge = onSchedule({ schedule: 'every day 07:00', timeZone: 'America/Bogota' }, async () => {
  const r = await lifecycle.runComingOfAge(db());
  logger.info('comingOfAge', r); // solo conteos
  // Revisión anual de cuidadores (D19): misma tarea diaria, para no sumar otro job programado.
  const c = await care.runCareReviews(db());
  logger.info('careReviews', c);
});

export const inviteToOwnHistory = onCall(CALLABLE, (req) =>
  run(() => lifecycle.inviteToOwnHistory(db(), requireUid(req), req.auth?.token.email, req.data ?? {})));

export const setParentsAccess = onCall(CALLABLE, (req) =>
  run(() => lifecycle.setParentsAccess(db(), requireUid(req), req.data ?? {})));
/** Cuidadores de adultos (D19). */
export const createCaredAdult = onCall(CALLABLE, (req) =>
  run(() => care.createCaredAdult(db(), requireUid(req), req.data ?? {})));

export const confirmCareEvidence = onCall(CALLABLE, (req) =>
  run(() => care.confirmCareEvidence(db(), requireUid(req), req.data ?? {})));

export const confirmCareReview = onCall(CALLABLE, (req) =>
  run(() => care.confirmCareReview(db(), requireUid(req), req.data ?? {})));
/** Avisos al teléfono (D20): texto genérico, sin nombres ni datos médicos. */
// D41: el registro nuevo (FID) va por `fids`; el clásico (token), mientras existan teléfonos con la
// versión anterior de la app, por `tokens`. Se devuelven los que FCM dice que ya no existen.
const PUSH_GONE = [
  'messaging/installation-id-not-registered',
  'messaging/registration-token-not-registered',
  'messaging/invalid-registration-token',
];
const sendPush: notify.SendPush = async ({ fids, tokens }, message, data) => {
  const base = { notification: message, data, android: { priority: 'normal' as const } };
  const gone = (ids: string[], res: { responses: { success: boolean; error?: { code: string } }[] }) =>
    res.responses.flatMap((r, i) => (!r.success && PUSH_GONE.includes(r.error?.code ?? '') ? [ids[i]] : []));
  const invalid: notify.PushTargets = { fids: [], tokens: [] };
  // sendEachForMulticast admite hasta 500 destinos por llamada.
  for (let i = 0; i < fids.length; i += 500) {
    const part = fids.slice(i, i + 500);
    invalid.fids.push(...gone(part, await getMessaging().sendEachForMulticast({ ...base, fids: part })));
  }
  for (let i = 0; i < tokens.length; i += 500) {
    const part = tokens.slice(i, i + 500);
    invalid.tokens.push(...gone(part, await getMessaging().sendEachForMulticast({ ...base, tokens: part })));
  }
  return invalid;
};

export const onNoticeCreated = onDocumentCreated('households/{hid}/notices/{nid}', async (event) => {
  const notice = event.data?.data();
  if (!notice) return;
  const r = await notify.notifyNotice(db(), sendPush, notice);
  logger.info('onNoticeCreated', { type: notice.type, ...r }); // solo tipo y conteos
});
// ---------- API FHIR para software médico (D23, docs/diseno-api-fhir.md) ----------

const signFile = async (path: string) => {
  const [url] = await getStorage().bucket().file(path).getSignedUrl({
    version: 'v4', action: 'read', expires: Date.now() + 15 * 60 * 1000,
  });
  return url;
};

/** /fhir/**, /oauth/** y /.well-known/smart-configuration (vía Hosting). La seguridad es OAuth. */
export const fhirApi = onRequest({ invoker: 'public', maxInstances: 3, cors: false }, async (req, res) => {
  const host = req.get('x-forwarded-host') ?? req.get('host') ?? '';
  const headers: Record<string, string | undefined> = {};
  for (const [k, v] of Object.entries(req.headers)) headers[k.toLowerCase()] = Array.isArray(v) ? v[0] : v;
  const query: Record<string, string | undefined> = {};
  for (const [k, v] of Object.entries(req.query)) query[k] = typeof v === 'string' ? v : undefined;
  try {
    const r = await handleApi(db(), signFile, {
      method: req.method, path: req.path, query, headers,
      body: req.body && typeof req.body === 'object' ? req.body : {},
      baseUrl: `https://${host}`, ip: clientIp(req),
    });
    res.status(r.status).set(r.headers);
    if (r.body === null) res.end(); else res.send(JSON.stringify(r.body));
  } catch (e) {
    logger.error('fhirApi', { error: (e as Error).name }); // sin datos médicos
    res.status(500).set({ 'Content-Type': 'application/fhir+json' }).send(JSON.stringify({
      resourceType: 'OperationOutcome', issue: [{ severity: 'error', code: 'exception', diagnostics: 'Error interno.' }],
    }));
  }
});

export const lookupDeviceGrant = onCall(CALLABLE, (req) =>
  run(async () => {
    await enforce(db(), `code:${requireUid(req)}`, LIMITS.codePerUser);
    return apiAuth.lookupDeviceGrant(db(), req.data ?? {});
  }));

export const approveDeviceGrant = onCall(CALLABLE, (req) =>
  run(async () => {
    await enforce(db(), `code:${requireUid(req)}`, LIMITS.codePerUser);
    return apiAuth.approveDeviceGrant(db(), requireUid(req), req.data ?? {});
  }));

export const denyDeviceGrant = onCall(CALLABLE, (req) =>
  run(() => { requireUid(req); return apiAuth.denyDeviceGrant(db(), req.data ?? {}); }));

export const listClientAccess = onCall(CALLABLE, (req) =>
  run(() => apiAuth.listClientAccess(db(), requireUid(req), req.data ?? {})));

export const revokeClientAccess = onCall(CALLABLE, (req) =>
  run(() => apiAuth.revokeClientAccess(db(), requireUid(req), req.data ?? {})));

export const listAccessLog = onCall(CALLABLE, (req) =>
  run(() => apiAuth.listAccessLog(db(), requireUid(req), req.data ?? {})));
// ---------- Identidad y verificación (Fase 6.3, D25) ----------

const identityFiles = (): identity.IdentityFiles => {
  const bucket = getStorage().bucket();
  return {
    exists: async (path) => (await bucket.file(path).exists())[0],
    deletePrefix: async (prefix) => { await bucket.deleteFiles({ prefix, force: true }); },
    list: async (prefix) => (await bucket.getFiles({ prefix }))[0]
      .map((f) => ({ path: f.name, created: new Date(String(f.metadata.timeCreated)) })),
  };
};

export const submitIdentityCheck = onCall(CALLABLE, (req) =>
  run(async () => {
    const uid = requireUid(req);
    await enforce(db(), `identity:${uid}`, LIMITS.codePerUser);
    const r = await identity.submitIdentityCheck(db(), identityFiles(), uid, req.data ?? {});
    logger.info('submitIdentityCheck', { status: r.status }); // sin nombres ni números de documento
    return r;
  }));

export const reviewIdentityCheck = onCall(CALLABLE, (req) =>
  run(async () => {
    const r = await identity.reviewIdentityCheck(db(), identityFiles(), requireUid(req), req.data ?? {});
    logger.info('reviewIdentityCheck', r);
    return r;
  }));

export const upsertOrganization = onCall(CALLABLE, (req) =>
  run(() => identity.upsertOrganization(db(), requireUid(req), req.data ?? {})));

export const setOrganizationStatus = onCall(CALLABLE, (req) =>
  run(() => identity.setOrganizationStatus(db(), requireUid(req), req.data ?? {})));

export const setApiClientStatus = onCall(CALLABLE, (req) =>
  run(() => identity.setApiClientStatus(db(), requireUid(req), req.data ?? {})));

// ---------- Derechos del titular (Fase 6.5, D27) ----------

/** Lo que se borraría y lo que se conservaría (pantalla de confirmación). */
export const planAccountDeletion = onCall(CALLABLE, (req) =>
  run(() => account.planAccountDeletion(db(), requireUid(req))));

export const deleteAccount = onCall({ ...CALLABLE, timeoutSeconds: 300 }, (req) =>
  run(async () => {
    const bucket = getStorage().bucket();
    const r = await account.deleteAccount(db(), {
      deletePrefix: async (prefix) => { await bucket.deleteFiles({ prefix, force: true }); },
      deleteAuthUser: async (uid) => { await getAuth().deleteUser(uid); },
    }, requireUid(req), req.data ?? {});
    logger.info('deleteAccount', r); // solo conteos
    return r;
  }));
