// Servidor FHIR R4 de solo lectura + endpoints OAuth (D23). Independiente de HTTP: recibe una
// solicitud simple y devuelve { status, headers, body }, para probarlo sin red.
// Cada lectura queda en accessLog (quién, qué persona, qué tipos), nunca con datos médicos.
import { randomUUID } from 'node:crypto';

import { Timestamp, type Firestore } from 'firebase-admin/firestore';

import { buildResources, searchsetBundle, type FhirScope, type Json } from '../fhir/mapping.js';
import { loadHistory } from '../fhir/load.js';
import { allow, LIMITS } from '../ratelimit.js';
import {
  authenticateBearer, authenticateClient, exchangeToken, OAuthError, revokeToken, startDeviceAuthorization,
  SUPPORTED_SCOPES,
} from './auth.js';

export interface ApiRequest {
  method: string;
  path: string; // p. ej. /fhir/Patient/abc
  query: Record<string, string | undefined>;
  headers: Record<string, string | undefined>; // en minúsculas
  body: Record<string, unknown>; // formulario ya decodificado
  baseUrl: string; // https://medfile-dev.web.app
  ip?: string; // para el límite de solicitudes
}

export interface ApiResponse {
  status: number;
  headers: Record<string, string>;
  body: unknown;
}

/** Firma una URL temporal para un archivo de Storage. */
export type FileSigner = (storagePath: string) => Promise<string>;

const FHIR_JSON = { 'Content-Type': 'application/fhir+json; charset=utf-8', 'Cache-Control': 'no-store' };
const JSON_H = { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store', Pragma: 'no-cache' };

const SEARCHABLE = ['AllergyIntolerance', 'MedicationStatement', 'Condition', 'Immunization',
  'FamilyMemberHistory', 'Observation', 'DocumentReference'] as const;

function outcome(status: number, code: string, text: string): ApiResponse {
  return {
    status, headers: FHIR_JSON,
    body: { resourceType: 'OperationOutcome', issue: [{ severity: 'error', code, diagnostics: text }] },
  };
}

export function smartConfiguration(baseUrl: string): Json {
  return {
    issuer: baseUrl,
    token_endpoint: `${baseUrl}/oauth/token`,
    device_authorization_endpoint: `${baseUrl}/oauth/device_authorization`,
    revocation_endpoint: `${baseUrl}/oauth/revoke`,
    grant_types_supported: ['urn:ietf:params:oauth:grant-type:device_code', 'refresh_token'],
    token_endpoint_auth_methods_supported: ['client_secret_basic', 'client_secret_post'],
    scopes_supported: SUPPORTED_SCOPES.split(' '),
    capabilities: ['context-standalone-patient', 'permission-patient', 'permission-offline', 'client-confidential-symmetric'],
  };
}

export function capabilityStatement(baseUrl: string, now: Date): Json {
  return {
    resourceType: 'CapabilityStatement', status: 'active', date: now.toISOString(), kind: 'instance',
    software: { name: 'MedFile' }, implementation: { description: 'MedFile: historia clínica familiar', url: `${baseUrl}/fhir` },
    fhirVersion: '4.0.1', format: ['application/fhir+json'],
    rest: [{
      mode: 'server',
      security: {
        service: [{ coding: [{ system: 'http://terminology.hl7.org/CodeSystem/restful-security-service', code: 'SMART-on-FHIR' }] }],
        extension: [{
          url: 'http://fhir-registry.smarthealthit.org/StructureDefinition/oauth-uris',
          extension: [{ url: 'token', valueUri: `${baseUrl}/oauth/token` }],
        }],
      },
      resource: [
        { type: 'Patient', interaction: [{ code: 'read' }], operation: [{ name: 'everything', definition: 'http://hl7.org/fhir/OperationDefinition/Patient-everything' }] },
        ...SEARCHABLE.map((type) => ({
          type, interaction: [{ code: 'read' }, { code: 'search-type' }],
          searchParam: [{ name: 'patient', type: 'reference' },
            ...(type === 'Observation' ? [{ name: 'category', type: 'token' }] : [])],
        })),
        { type: 'Binary', interaction: [{ code: 'read' }] },
      ],
    }],
  };
}

async function logRead(db: Firestore, clientId: string, personId: string, types: string[], now: Date) {
  await db.collection('accessLog').add({
    actor: { type: 'client', id: clientId }, action: 'fhir_read', personId,
    resourceTypes: [...new Set(types)].sort(), at: Timestamp.fromDate(now),
  });
}

export async function handleApi(db: Firestore, sign: FileSigner, req: ApiRequest, now = new Date()): Promise<ApiResponse> {
  const path = req.path.replace(/\/+$/, '') || '/';
  const ip = req.ip ?? 'desconocida';
  const tooMany = (): ApiResponse => ({
    status: 429, headers: { ...JSON_H, 'Retry-After': '60' },
    body: path.startsWith('/oauth/') ? { error: 'slow_down', error_description: 'Demasiadas solicitudes. Espera un minuto.' }
      : { resourceType: 'OperationOutcome', issue: [{ severity: 'error', code: 'throttled', diagnostics: 'Demasiadas solicitudes. Espera un minuto.' }] },
  });
  if (path.startsWith('/oauth/')) {
    if (!(await allow(db, `oauth:${ip}`, LIMITS.oauthPerIp, now))) return tooMany();
  } else if (!req.headers.authorization?.startsWith('Bearer ')) {
    if (!(await allow(db, `anon:${ip}`, LIMITS.fhirAnonPerIp, now))) return tooMany();
  }
  const fhirBase = `${req.baseUrl}/fhir`;

  // ---- Descubrimiento (público) ----
  if (req.method === 'GET' && (path === '/.well-known/smart-configuration' || path === '/fhir/.well-known/smart-configuration')) {
    return { status: 200, headers: JSON_H, body: smartConfiguration(req.baseUrl) };
  }
  if (req.method === 'GET' && path === '/fhir/metadata') {
    return { status: 200, headers: FHIR_JSON, body: capabilityStatement(req.baseUrl, now) };
  }

  // ---- OAuth ----
  if (path.startsWith('/oauth/')) {
    if (req.method !== 'POST') return { status: 405, headers: JSON_H, body: { error: 'invalid_request' } };
    try {
      const client = await authenticateClient(db, req.headers, req.body);
      if (path === '/oauth/device_authorization') {
        return { status: 200, headers: JSON_H, body: await startDeviceAuthorization(db, client, req.baseUrl, now, req.body) };
      }
      if (path === '/oauth/token') return { status: 200, headers: JSON_H, body: await exchangeToken(db, client, req.body, now) };
      if (path === '/oauth/revoke') {
        await revokeToken(db, client, req.body);
        return { status: 200, headers: JSON_H, body: {} };
      }
      return { status: 404, headers: JSON_H, body: { error: 'invalid_request' } };
    } catch (e) {
      if (e instanceof OAuthError) {
        return { status: e.status, headers: JSON_H, body: { error: e.error, error_description: e.description } };
      }
      throw e;
    }
  }

  if (!path.startsWith('/fhir/')) return outcome(404, 'not-found', 'Ruta desconocida.');
  if (req.method !== 'GET') return outcome(405, 'not-supported', 'Esta API es de solo lectura.');

  // ---- FHIR (requiere token) ----
  const auth = await authenticateBearer(db, req.headers.authorization, now);
  if (!auth) {
    const r = outcome(401, 'login', 'Token inválido, vencido o acceso revocado por la familia.');
    r.headers = { ...r.headers, 'WWW-Authenticate': 'Bearer' };
    return r;
  }
  if (!(await allow(db, `fhir:${auth.clientId}`, LIMITS.fhirPerClient, now))) return tooMany();
  const scope = auth.scope as FhirScope;
  const parts = path.slice('/fhir/'.length).split('/').map(decodeURIComponent);
  const [type, id, op] = parts;

  // Nota de voz de un síntoma (D26): requiere sección clínica y archivos autorizados.
  if (type === 'Binary' && id && !op && id.startsWith('sym-')) {
    const sid = id.slice(4);
    if (!/^[A-Za-z0-9]+$/.test(sid) || !scope.files || !scope.sections.includes('clinical')) {
      return outcome(404, 'not-found', 'No encontrado.');
    }
    const path = (await db.doc(`persons/${auth.personId}/symptoms/${sid}`).get()).data()?.audioPath;
    // Solo dentro de la carpeta del propio síntoma.
    if (typeof path !== 'string' || !path.startsWith(`persons/${auth.personId}/symptoms/${sid}/`)) {
      return outcome(404, 'not-found', 'No encontrado.');
    }
    await logRead(db, auth.clientId, auth.personId, ['Binary'], now);
    return { status: 302, headers: { Location: await sign(path), 'Cache-Control': 'no-store' }, body: null };
  }

  // Archivo de un documento: redirige a una URL firmada de 15 minutos.
  if (type === 'Binary' && id && !op) {
    const m = /^([A-Za-z0-9]+)\.(\d{1,2})$/.exec(id);
    if (!m || !scope.files || !scope.sections.includes('documents')) return outcome(404, 'not-found', 'No encontrado.');
    const doc = (await db.doc(`persons/${auth.personId}/documents/${m[1]}`).get()).data();
    const file = (doc?.files as { storagePath: string }[] | undefined)?.[Number(m[2])];
    if (!doc || !file || doc.deletedAt || (scope.excludeSensitive && doc.sensitivity === 'high')) {
      return outcome(404, 'not-found', 'No encontrado.');
    }
    await logRead(db, auth.clientId, auth.personId, ['Binary'], now);
    return { status: 302, headers: { Location: await sign(file.storagePath), 'Cache-Control': 'no-store' }, body: null };
  }

  const data = await loadHistory(db, auth.personId, scope);
  if (!data) return outcome(404, 'not-found', 'No encontrado.');
  const resources = buildResources(data, scope, {
    fileUrl: (docId, i) => `${fhirBase}/Binary/${docId}.${i}`,
    audioUrl: (sid) => `${fhirBase}/Binary/sym-${sid}`,
  });
  const patientRef = (v: string | undefined) => v === auth.personId || v === `Patient/${auth.personId}`;

  // Patient/{id} y Patient/{id}/$everything
  if (type === 'Patient' && id) {
    if (id !== auth.personId) return outcome(404, 'not-found', 'No encontrado.'); // nunca otra persona
    if (!op) {
      await logRead(db, auth.clientId, auth.personId, ['Patient'], now);
      return { status: 200, headers: FHIR_JSON, body: resources[0] };
    }
    if (op === '$everything') {
      await logRead(db, auth.clientId, auth.personId, resources.map((r) => String(r.resourceType)), now);
      return { status: 200, headers: FHIR_JSON, body: searchsetBundle(fhirBase, resources, randomUUID(), now) };
    }
    return outcome(404, 'not-supported', 'Operación no soportada.');
  }

  if (!(SEARCHABLE as readonly string[]).includes(type)) return outcome(404, 'not-supported', 'Tipo de recurso no soportado.');
  const ofType = resources.filter((r) => r.resourceType === type);

  // Lectura de un recurso: {Tipo}/{id}
  if (id) {
    const r = ofType.find((x) => x.id === id);
    if (!r) return outcome(404, 'not-found', 'No encontrado.');
    await logRead(db, auth.clientId, auth.personId, [type], now);
    return { status: 200, headers: FHIR_JSON, body: r };
  }

  // Búsqueda: {Tipo}?patient={id}[&category=…]
  const patient = req.query.patient ?? req.query.subject;
  if (!patientRef(patient)) {
    return outcome(400, 'required', 'Incluye el parámetro patient con la persona autorizada.');
  }
  const cat = req.query.category;
  const matches = type === 'Observation' && cat
    ? ofType.filter((o) => JSON.stringify(o.category ?? []).includes(`"code":"${cat.split('|').pop()}"`))
    : ofType;
  await logRead(db, auth.clientId, auth.personId, [type], now);
  return { status: 200, headers: FHIR_JSON, body: searchsetBundle(fhirBase, matches, randomUUID(), now) };
}
