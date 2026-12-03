// Autorización de software médico (D23, docs/diseno-api-fhir.md).
// OAuth 2.0 Device Authorization Grant (RFC 8628) con alcances estilo SMART on FHIR:
// el software muestra un QR, la familia lo aprueba desde la app y nace un consentimiento
// (grantee de tipo 'client', solo lectura, con vigencia). Tokens y códigos se guardan hasheados.
import { createHash, randomBytes, randomInt, timingSafeEqual } from 'node:crypto';

import { Timestamp, type Firestore } from 'firebase-admin/firestore';

import { DomainError } from '../household.js';
import { SECTIONS, type FhirScope, type Section } from '../fhir/mapping.js';
import { parseNit } from '../identity.js';

export const DEVICE_CODE_MINUTES = 10;
export const POLL_INTERVAL_SECONDS = 5;
export const ACCESS_TOKEN_SECONDS = 3600;
export const ALLOWED_DAYS = [1, 30, 365] as const;
export const SUPPORTED_SCOPES = 'patient/*.rs offline_access';
// Sin vocales ni letras parecidas a números: menos errores al escribirlo a mano.
const USER_CODE_ALPHABET = 'BCDFGHJKLMNPQRSTVWXZ';

export const sha256 = (s: string) => createHash('sha256').update(s).digest('hex');
const randomToken = () => randomBytes(32).toString('base64url');

/** Error de OAuth: se responde como { error, error_description } con su código HTTP. */
export class OAuthError extends Error {
  constructor(readonly error: string, readonly description: string, readonly status = 400) {
    super(description);
  }
}

export function normalizeUserCode(raw: unknown): string | null {
  if (typeof raw !== 'string') return null;
  // Acepta el código solo o la URL completa del QR (…/autorizar?code=XXXX-XXXX).
  const fromUrl = /[?&]code=([A-Za-z-]+)/.exec(raw)?.[1];
  const code = (fromUrl ?? raw).toUpperCase().replace(/[^A-Z]/g, '');
  return code.length === 8 && [...code].every((c) => USER_CODE_ALPHABET.includes(c)) ? code : null;
}

export const formatUserCode = (code: string) => `${code.slice(0, 4)}-${code.slice(4)}`;

// ---------- Clientes (proveedores de software) ----------

export interface ApiClient { id: string; name: string; nit: string | null; status: string }

/** Crea un proveedor (lo usa el script del administrador). Devuelve el secreto una sola vez. */
export async function createApiClient(
  db: Firestore, input: { name: string; nit?: string; contact?: string; verified?: boolean }, now = new Date(),
): Promise<{ clientId: string; clientSecret: string }> {
  if (!input.name?.trim()) throw new Error('Falta el nombre del proveedor.');
  const clientId = `mf_${randomBytes(9).toString('base64url')}`;
  const clientSecret = randomToken();
  await db.doc(`apiClients/${clientId}`).set({
    name: input.name.trim(), nit: input.nit ?? null, contact: input.contact ?? null,
    status: input.verified ? 'verified' : 'pending',
    secretHash: sha256(clientSecret), createdAt: Timestamp.fromDate(now),
  });
  return { clientId, clientSecret };
}

/** Autentica al software con client_id + client_secret (Basic o en el cuerpo). Solo verificados. */
export async function authenticateClient(
  db: Firestore, headers: Record<string, string | undefined>, body: Record<string, unknown>,
): Promise<ApiClient> {
  let id = typeof body.client_id === 'string' ? body.client_id : '';
  let secret = typeof body.client_secret === 'string' ? body.client_secret : '';
  const auth = headers.authorization ?? '';
  if (auth.startsWith('Basic ')) {
    const [u, ...rest] = Buffer.from(auth.slice(6), 'base64').toString('utf8').split(':');
    id = decodeURIComponent(u ?? '');
    secret = decodeURIComponent(rest.join(':'));
  }
  const invalid = new OAuthError('invalid_client', 'Credenciales del software inválidas.', 401);
  if (!/^mf_[A-Za-z0-9_-]{6,40}$/.test(id) || !secret) throw invalid;
  const snap = await db.doc(`apiClients/${id}`).get();
  const c = snap.data();
  if (!c) throw invalid;
  const ok = timingSafeEqual(Buffer.from(sha256(secret), 'hex'), Buffer.from(String(c.secretHash), 'hex'));
  if (!ok) throw invalid;
  if (c.status !== 'verified') {
    throw new OAuthError('unauthorized_client', 'Este software aún no está verificado por MedFile.', 401);
  }
  return { id, name: c.name, nit: c.nit ?? null, status: c.status };
}

// ---------- Flujo de dispositivo ----------

/** Entidad (IPS, consultorio) a nombre de la cual pide el software (D26). La envía el software como NIT. */
export interface GrantOrganization { nit: string; name: string | null; verified: boolean }

async function requestedOrganization(db: Firestore, raw: unknown): Promise<GrantOrganization | null> {
  if (raw === undefined || raw === null || raw === '') return null;
  const nit = parseNit(raw);
  if (!nit) throw new OAuthError('invalid_request', 'organization_nit no es un NIT válido (con dígito de verificación).');
  const org = (await db.doc(`organizations/${nit.base}`).get()).data();
  if (org?.status === 'suspended') {
    throw new OAuthError('unauthorized_client', 'Esta entidad está suspendida en MedFile.', 401);
  }
  const verified = org?.status === 'verified';
  // El nombre solo se muestra si MedFile verificó la entidad; si no, solo el NIT que declaró el software.
  return { nit: `${nit.base}-${nit.dv}`, name: verified ? String(org!.name) : null, verified };
}

export async function startDeviceAuthorization(
  db: Firestore, client: ApiClient, baseUrl: string, now = new Date(), body: Record<string, unknown> = {},
): Promise<Record<string, unknown>> {
  const organization = await requestedOrganization(db, body.organization_nit);
  const deviceCode = randomToken();
  let userCode = '';
  for (let attempt = 0; attempt < 5; attempt++) {
    userCode = Array.from({ length: 8 }, () => USER_CODE_ALPHABET[randomInt(USER_CODE_ALPHABET.length)]).join('');
    const clash = await db.collection('deviceGrants').where('userCode', '==', userCode)
      .where('status', '==', 'pending').limit(1).get();
    if (clash.empty) break;
  }
  await db.doc(`deviceGrants/${sha256(deviceCode)}`).set({
    clientId: client.id, clientName: client.name, organization, userCode, status: 'pending',
    createdAt: Timestamp.fromDate(now),
    expiresAt: Timestamp.fromMillis(now.getTime() + DEVICE_CODE_MINUTES * 60_000),
    lastPollAt: null,
  });
  const verification = `${baseUrl}/autorizar`;
  return {
    device_code: deviceCode,
    user_code: formatUserCode(userCode),
    verification_uri: verification,
    verification_uri_complete: `${verification}?code=${formatUserCode(userCode)}`,
    expires_in: DEVICE_CODE_MINUTES * 60,
    interval: POLL_INTERVAL_SECONDS,
  };
}

async function issueAccessToken(db: Firestore, g: { clientId: string; personId: string; consentId: string }, now: Date) {
  const token = randomToken();
  await db.doc(`apiTokens/${sha256(token)}`).set({
    kind: 'access', ...g,
    expiresAt: Timestamp.fromMillis(now.getTime() + ACCESS_TOKEN_SECONDS * 1000),
    createdAt: Timestamp.fromDate(now),
  });
  return token;
}

/** Consentimiento vigente de un software sobre una persona (null si fue revocado o venció). */
export async function activeClientConsent(db: Firestore, personId: string, consentId: string, clientId: string, now: Date) {
  const snap = await db.doc(`persons/${personId}/consents/${consentId}`).get();
  const c = snap.data();
  if (!c || c.status !== 'active' || c.grantee?.type !== 'client' || c.grantee?.id !== clientId) return null;
  const until = (c.validUntil as Timestamp | null)?.toDate();
  if (until && until <= now) return null;
  return { scope: c.scope as FhirScope & { categories?: string[] }, validUntil: until ?? null };
}

/** Endpoint de token: device_code (consulta periódica) y refresh_token. */
export async function exchangeToken(
  db: Firestore, client: ApiClient, body: Record<string, unknown>, now = new Date(),
): Promise<Record<string, unknown>> {
  const grantType = body.grant_type;
  if (grantType === 'urn:ietf:params:oauth:grant-type:device_code') {
    const code = typeof body.device_code === 'string' ? body.device_code : '';
    const ref = db.doc(`deviceGrants/${sha256(code)}`);
    const result = await db.runTransaction(async (tx) => {
      const g = (await tx.get(ref)).data();
      if (!code || !g || g.clientId !== client.id) throw new OAuthError('invalid_grant', 'Código desconocido.');
      if ((g.expiresAt as Timestamp).toDate() <= now && g.status === 'pending') {
        throw new OAuthError('expired_token', 'El código venció. Genera uno nuevo.');
      }
      if (g.status === 'denied') throw new OAuthError('access_denied', 'La familia no autorizó el acceso.');
      if (g.status === 'used') throw new OAuthError('invalid_grant', 'Este código ya se usó.');
      if (g.status === 'pending') {
        const last = (g.lastPollAt as Timestamp | null)?.toDate();
        tx.update(ref, { lastPollAt: Timestamp.fromDate(now) });
        if (last && now.getTime() - last.getTime() < (POLL_INTERVAL_SECONDS - 1) * 1000) return { slowDown: true };
        return { pending: true };
      }
      tx.update(ref, { status: 'used', usedAt: Timestamp.fromDate(now) });
      return { approved: g };
    });
    if ('slowDown' in result) throw new OAuthError('slow_down', 'Consulta con menos frecuencia.');
    if ('pending' in result) throw new OAuthError('authorization_pending', 'Esperando la aprobación de la familia.');
    const g = result.approved!;
    const ids = { clientId: client.id, personId: g.personId as string, consentId: g.consentId as string };
    const consent = await activeClientConsent(db, ids.personId, ids.consentId, client.id, now);
    if (!consent) throw new OAuthError('access_denied', 'El acceso ya no está vigente.');
    const refresh = randomToken();
    await db.doc(`apiTokens/${sha256(refresh)}`).set({
      kind: 'refresh', ...ids, expiresAt: consent.validUntil ? Timestamp.fromDate(consent.validUntil) : null,
      createdAt: Timestamp.fromDate(now),
    });
    return tokenResponse(await issueAccessToken(db, ids, now), refresh, ids.personId);
  }
  if (grantType === 'refresh_token') {
    const refresh = typeof body.refresh_token === 'string' ? body.refresh_token : '';
    const t = refresh ? (await db.doc(`apiTokens/${sha256(refresh)}`).get()).data() : undefined;
    if (!t || t.kind !== 'refresh' || t.clientId !== client.id
        || (t.expiresAt && (t.expiresAt as Timestamp).toDate() <= now)) {
      throw new OAuthError('invalid_grant', 'Token de refresco inválido o vencido.');
    }
    const ids = { clientId: client.id, personId: t.personId as string, consentId: t.consentId as string };
    if (!(await activeClientConsent(db, ids.personId, ids.consentId, client.id, now))) {
      throw new OAuthError('invalid_grant', 'La familia revocó el acceso o ya venció.');
    }
    return tokenResponse(await issueAccessToken(db, ids, now), refresh, ids.personId);
  }
  throw new OAuthError('unsupported_grant_type', 'Tipo de autorización no soportado.');
}

const tokenResponse = (access: string, refresh: string, patient: string) => ({
  access_token: access, token_type: 'Bearer', expires_in: ACCESS_TOKEN_SECONDS,
  scope: SUPPORTED_SCOPES, refresh_token: refresh, patient,
});

/** RFC 7009: el software devuelve un token (y con el de refresco, todo su acceso por esa vía). */
export async function revokeToken(db: Firestore, client: ApiClient, body: Record<string, unknown>): Promise<void> {
  const token = typeof body.token === 'string' ? body.token : '';
  if (!token) return;
  const ref = db.doc(`apiTokens/${sha256(token)}`);
  const t = (await ref.get()).data();
  if (t && t.clientId === client.id) await ref.delete();
}

/** Valida un access token del encabezado Authorization: Bearer … */
export async function authenticateBearer(db: Firestore, authorization: string | undefined, now = new Date()) {
  const token = authorization?.startsWith('Bearer ') ? authorization.slice(7).trim() : '';
  if (!token) return null;
  const t = (await db.doc(`apiTokens/${sha256(token)}`).get()).data();
  if (!t || t.kind !== 'access' || (t.expiresAt as Timestamp).toDate() <= now) return null;
  const client = (await db.doc(`apiClients/${t.clientId}`).get()).data();
  if (!client || client.status !== 'verified') return null; // proveedor suspendido: corte inmediato
  const consent = await activeClientConsent(db, t.personId, t.consentId, t.clientId, now);
  if (!consent) return null; // revocado o vencido: corte inmediato
  return { clientId: t.clientId as string, personId: t.personId as string, consentId: t.consentId as string, scope: consent.scope };
}

// ---------- Lo que hace la familia desde la app (callables) ----------

function canShare(acl: Record<string, any> | undefined, uid: string, now: Date) {
  const g = acl?.[uid];
  return Array.isArray(g?.perms) && g.perms.includes('share') && (!g.exp || (g.exp as Timestamp).toDate() > now);
}

async function pendingGrant(db: Firestore, rawCode: unknown, now: Date) {
  const code = normalizeUserCode(rawCode);
  if (!code) throw new DomainError('invalid-argument', 'El código no es válido. Revisa que esté completo.');
  const snap = await db.collection('deviceGrants').where('userCode', '==', code).where('status', '==', 'pending').limit(1).get();
  const doc = snap.docs[0];
  if (!doc || (doc.data().expiresAt as Timestamp).toDate() <= now) {
    throw new DomainError('not-found', 'Este código no existe o ya venció. Pide al consultorio que genere uno nuevo.');
  }
  return doc;
}

/** La app muestra qué software pide acceso antes de aprobar. */
export async function lookupDeviceGrant(db: Firestore, raw: { userCode?: unknown }, now = new Date()) {
  const g = (await pendingGrant(db, raw?.userCode, now)).data();
  const client = (await db.doc(`apiClients/${g.clientId}`).get()).data();
  return {
    clientName: g.clientName as string, nit: (client?.nit as string | null) ?? null, verified: client?.status === 'verified',
    organization: (g.organization as GrantOrganization | null) ?? null,
  };
}

export async function approveDeviceGrant(
  db: Firestore, uid: string,
  raw: { userCode?: unknown; personId?: unknown; sections?: unknown; files?: unknown; includeSensitive?: unknown; days?: unknown },
  now = new Date(),
): Promise<{ consentId: string; validUntil: string }> {
  const personId = typeof raw?.personId === 'string' ? raw.personId : '';
  const days = typeof raw?.days === 'number' ? raw.days : 30;
  if (!(ALLOWED_DAYS as readonly number[]).includes(days)) throw new DomainError('invalid-argument', 'Vigencia no permitida.');
  const sections = Array.isArray(raw?.sections)
    ? [...new Set(raw.sections.filter((s): s is Section => (SECTIONS as readonly unknown[]).includes(s)))]
    : [];
  if (sections.length === 0) throw new DomainError('invalid-argument', 'Elige al menos qué compartir.');
  const person = await db.doc(`persons/${personId}`).get();
  if (!person.exists) throw new DomainError('not-found', 'La persona no existe.');
  if (!canShare(person.data()!.acl, uid, now)) {
    throw new DomainError('permission-denied', 'No tienes permiso para compartir esta historia.');
  }
  const grant = await pendingGrant(db, raw?.userCode, now);
  const g = grant.data();
  const client = (await db.doc(`apiClients/${g.clientId}`).get()).data();
  if (client?.status !== 'verified') throw new DomainError('failed-precondition', 'Este software no está verificado.');

  const validUntil = Timestamp.fromMillis(now.getTime() + days * 86_400_000);
  const consentRef = db.collection(`persons/${personId}/consents`).doc();
  const batch = db.batch();
  batch.set(consentRef, {
    // Beneficiario: el software y, si lo declaró, la entidad que lo usa (D26).
    grantee: { type: 'client', id: g.clientId, name: g.clientName, organization: g.organization ?? null },
    role: 'viewer', permissions: ['read'],
    scope: {
      categories: ['all'], excludeSensitive: raw?.includeSensitive !== true,
      sections, files: raw?.files === true,
    },
    basis: 'explicit_consent',
    evidence: { method: 'device_grant', at: Timestamp.fromDate(now) },
    validFrom: Timestamp.fromDate(now), validUntil, status: 'active', grantedBy: uid,
    createdAt: Timestamp.fromDate(now),
  });
  batch.update(grant.ref, { status: 'approved', personId, consentId: consentRef.id, approvedBy: uid, approvedAt: Timestamp.fromDate(now) });
  await batch.commit();
  return { consentId: consentRef.id, validUntil: validUntil.toDate().toISOString() };
}

export async function denyDeviceGrant(db: Firestore, raw: { userCode?: unknown }, now = new Date()): Promise<void> {
  const grant = await pendingGrant(db, raw?.userCode, now);
  await grant.ref.update({ status: 'denied', deniedAt: Timestamp.fromDate(now) });
}

/** Accesos de software vigentes sobre una persona, con su último uso. */
export async function listClientAccess(db: Firestore, uid: string, raw: { personId?: unknown }, now = new Date()) {
  const personId = typeof raw?.personId === 'string' ? raw.personId : '';
  const person = await db.doc(`persons/${personId}`).get();
  if (!person.exists || !canShare(person.data()!.acl, uid, now)) {
    throw new DomainError('permission-denied', 'No tienes permiso para ver estos accesos.');
  }
  const consents = await db.collection(`persons/${personId}/consents`).where('grantee.type', '==', 'client').get();
  const out = [];
  for (const d of consents.docs) {
    const c = d.data();
    const until = (c.validUntil as Timestamp | null)?.toDate() ?? null;
    if (c.status !== 'active' || (until && until <= now)) continue;
    out.push({
      consentId: d.id, clientName: c.grantee.name ?? 'Software', organization: c.grantee.organization ?? null,
      sections: c.scope?.sections ?? [],
      files: c.scope?.files === true, validUntil: until?.toISOString() ?? null,
    });
  }
  return { accesses: out };
}

export async function revokeClientAccess(
  db: Firestore, uid: string, raw: { personId?: unknown; consentId?: unknown }, now = new Date(),
): Promise<void> {
  const personId = typeof raw?.personId === 'string' ? raw.personId : '';
  const consentId = typeof raw?.consentId === 'string' ? raw.consentId : '';
  const person = await db.doc(`persons/${personId}`).get();
  if (!person.exists || !canShare(person.data()!.acl, uid, now)) {
    throw new DomainError('permission-denied', 'No tienes permiso para revocar este acceso.');
  }
  const ref = db.doc(`persons/${personId}/consents/${consentId}`);
  const c = (await ref.get()).data();
  if (!c || c.grantee?.type !== 'client') throw new DomainError('not-found', 'El acceso no existe.');
  if (c.status === 'revoked') return;
  await ref.update({ status: 'revoked', revokedBy: uid, revokedAt: Timestamp.fromDate(now) });
  // Los tokens quedan inútiles al instante (cada llamada valida el consentimiento); además se borran.
  const tokens = await db.collection('apiTokens').where('consentId', '==', consentId).get();
  const batch = db.batch();
  for (const t of tokens.docs) batch.delete(t.ref);
  await batch.commit();
}

/** Quién vio la historia: aperturas de enlaces y lecturas de software (sin datos médicos). */
export async function listAccessLog(db: Firestore, uid: string, raw: { personId?: unknown }, now = new Date()) {
  const personId = typeof raw?.personId === 'string' ? raw.personId : '';
  const person = await db.doc(`persons/${personId}`).get();
  if (!person.exists || !canShare(person.data()!.acl, uid, now)) {
    throw new DomainError('permission-denied', 'No tienes permiso para ver este registro.');
  }
  const snap = await db.collection('accessLog').where('personId', '==', personId).orderBy('at', 'desc').limit(100).get();
  const clientNames = new Map<string, string>();
  const entries = [];
  for (const d of snap.docs) {
    const e = d.data();
    let who = 'Enlace temporal para el médico';
    if (e.actor?.type === 'client') {
      if (!clientNames.has(e.actor.id)) {
        clientNames.set(e.actor.id, (await db.doc(`apiClients/${e.actor.id}`).get()).data()?.name ?? 'Software');
      }
      who = clientNames.get(e.actor.id)!;
    }
    entries.push({
      who, kind: e.actor?.type ?? 'link', at: (e.at as Timestamp).toDate().toISOString(),
      what: Array.isArray(e.resourceTypes) ? e.resourceTypes : [],
    });
  }
  return { entries };
}
