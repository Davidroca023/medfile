// Enlace/QR temporal para el médico (arquitectura §7.3, Fase 2.6).
// - El token solo existe en el enlace: en Firestore se guarda su hash (SHA-256).
// - El médico no necesita cuenta: la página llama a openShareLink con el token (y PIN).
// - Cada apertura queda en accessLog; los archivos se entregan con URLs firmadas de 15 min.
import { createHash, randomBytes, scryptSync, timingSafeEqual } from 'node:crypto';

import { FieldValue, Firestore, Timestamp } from 'firebase-admin/firestore';

import { DomainError } from './household.js';

export const MAX_HOURS = 24 * 7;
export const MAX_USES = 30;
export const MAX_PIN_ATTEMPTS = 5;
// Síntomas desde D26 (sin la nota de voz: audioPath no sale del servidor).
const RECORD_COLLECTIONS = ['allergies', 'medications', 'conditions', 'immunizations', 'symptoms'] as const;

export const hashToken = (token: string) => createHash('sha256').update(token).digest('hex');

function hashPin(pin: string, salt: string) {
  return scryptSync(pin, salt, 32).toString('hex');
}

export interface ShareScope {
  categories: string[]; // ['all'] o ids del catálogo
  includeRecords: boolean;
  includeSensitive: boolean;
}

function canShare(acl: Record<string, any> | undefined, uid: string, now: Date) {
  const g = acl?.[uid];
  return Array.isArray(g?.perms) && g.perms.includes('share')
    && (!g.exp || (g.exp as Timestamp).toDate() > now);
}

/** Crea un enlace. Solo quien tiene permiso 'share' sobre la persona (dueño o acudiente). */
export async function createShareLink(
  db: Firestore, uid: string,
  raw: { personId?: unknown; categories?: unknown; includeRecords?: unknown; includeSensitive?: unknown;
         hours?: unknown; pin?: unknown },
  now = new Date(),
): Promise<{ token: string; linkId: string; expiresAt: string }> {
  const personId = typeof raw?.personId === 'string' ? raw.personId : '';
  if (!personId) throw new DomainError('invalid-argument', 'Falta la persona.');
  const hours = typeof raw?.hours === 'number' ? Math.floor(raw.hours) : 0;
  if (hours < 1 || hours > MAX_HOURS) {
    throw new DomainError('invalid-argument', 'La vigencia debe estar entre 1 hora y 7 días.');
  }
  const categories = Array.isArray(raw?.categories)
    ? raw.categories.filter((c): c is string => typeof c === 'string' && c.length < 60).slice(0, 30)
    : [];
  const includeRecords = raw?.includeRecords === true;
  if (categories.length === 0 && !includeRecords) {
    throw new DomainError('invalid-argument', 'Elige al menos una categoría de documentos o los registros clínicos.');
  }
  const pin = typeof raw?.pin === 'string' && raw.pin !== '' ? raw.pin : null;
  if (pin !== null && !/^\d{4,8}$/.test(pin)) {
    throw new DomainError('invalid-argument', 'El PIN debe tener entre 4 y 8 números.');
  }

  const person = await db.doc(`persons/${personId}`).get();
  if (!person.exists) throw new DomainError('not-found', 'La persona no existe.');
  if (!canShare(person.data()!.acl, uid, now)) {
    throw new DomainError('permission-denied', 'No tienes permiso para compartir esta historia.');
  }

  const token = randomBytes(32).toString('base64url');
  const linkId = hashToken(token);
  const salt = randomBytes(16).toString('hex');
  const expiresAt = Timestamp.fromMillis(now.getTime() + hours * 3600 * 1000);
  await db.doc(`persons/${personId}/shareLinks/${linkId}`).set({
    tokenHash: linkId,
    personId,
    scope: { categories, includeRecords, includeSensitive: raw?.includeSensitive === true },
    expiresAt,
    maxUses: MAX_USES,
    uses: 0,
    failedPins: 0,
    pinSalt: pin ? salt : null,
    pinHash: pin ? hashPin(pin, salt) : null,
    revoked: false,
    createdBy: uid,
    createdAt: Timestamp.fromDate(now),
    lastOpenedAt: null,
  });
  return { token, linkId, expiresAt: expiresAt.toDate().toISOString() };
}

/** Revoca un enlace (quien tenga 'share' sobre la persona). */
export async function revokeShareLink(
  db: Firestore, uid: string, raw: { personId?: unknown; linkId?: unknown }, now = new Date(),
): Promise<void> {
  const personId = typeof raw?.personId === 'string' ? raw.personId : '';
  const linkId = typeof raw?.linkId === 'string' ? raw.linkId : '';
  const person = await db.doc(`persons/${personId}`).get();
  if (!person.exists) throw new DomainError('not-found', 'La persona no existe.');
  if (!canShare(person.data()!.acl, uid, now)) {
    throw new DomainError('permission-denied', 'No tienes permiso para gestionar estos enlaces.');
  }
  const ref = db.doc(`persons/${personId}/shareLinks/${linkId}`);
  if (!(await ref.get()).exists) throw new DomainError('not-found', 'El enlace no existe.');
  await ref.update({ revoked: true, revokedBy: uid, revokedAt: Timestamp.fromDate(now) });
}

const iso = (v: unknown) => (v instanceof Timestamp ? v.toDate().toISOString() : null);

export type Signer = (storagePath: string) => Promise<string>;

/**
 * Abre un enlace desde la página del médico (sin cuenta). Valida token, revocación,
 * vigencia, usos y PIN; registra el acceso y devuelve solo lo compartido.
 */
export async function openShareLink(
  db: Firestore, sign: Signer, raw: { token?: unknown; pin?: unknown }, now = new Date(),
): Promise<Record<string, unknown>> {
  const token = typeof raw?.token === 'string' ? raw.token : '';
  // Mismo mensaje para todos los casos inválidos: no revela si el enlace existió.
  const invalid = () => new DomainError('not-found', 'Este enlace no es válido o ya venció.');
  if (!/^[A-Za-z0-9_-]{40,60}$/.test(token)) throw invalid();

  const found = await db.collectionGroup('shareLinks').where('tokenHash', '==', hashToken(token)).limit(1).get();
  if (found.empty) throw invalid();
  const ref = found.docs[0].ref;

  // Validación y conteo en una transacción (usos y PIN fallidos no se pierden por concurrencia).
  const link = await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    const l = snap.data()!;
    if (l.revoked || (l.expiresAt as Timestamp).toDate() <= now || l.uses >= l.maxUses) throw invalid();
    if (l.pinHash) {
      if (l.failedPins >= MAX_PIN_ATTEMPTS) {
        throw new DomainError('permission-denied', 'Demasiados intentos con PIN incorrecto. Pide un enlace nuevo.');
      }
      const pin = typeof raw?.pin === 'string' ? raw.pin : '';
      if (!pin) return { needsPin: true } as const;
      const ok = timingSafeEqual(Buffer.from(hashPin(pin, l.pinSalt), 'hex'), Buffer.from(l.pinHash, 'hex'));
      if (!ok) {
        tx.update(ref, { failedPins: FieldValue.increment(1) });
        return { wrongPin: true } as const;
      }
    }
    tx.update(ref, { uses: FieldValue.increment(1), lastOpenedAt: Timestamp.fromDate(now) });
    tx.set(db.collection('accessLog').doc(), {
      actor: { type: 'link', id: ref.id },
      action: 'open_share_link',
      personId: l.personId,
      at: Timestamp.fromDate(now),
    });
    return { link: l } as const;
  });
  if ('needsPin' in link) return { needsPin: true };
  if ('wrongPin' in link) throw new DomainError('permission-denied', 'PIN incorrecto.');

  const l = link.link;
  const scope = l.scope as ShareScope;
  const pid = l.personId as string;
  const person = (await db.doc(`persons/${pid}`).get()).data() ?? {};

  const docsSnap = await db.collection(`persons/${pid}/documents`).get();
  const documents = [];
  for (const d of docsSnap.docs) {
    const x = d.data();
    if (x.deletedAt || x.status !== 'ready') continue;
    if (!scope.categories.includes('all') && !scope.categories.includes(x.category)) continue;
    if (!scope.includeSensitive && x.sensitivity === 'high') continue;
    const files = [];
    for (const f of (x.files as { storagePath: string; mimeType: string }[] | undefined) ?? []) {
      files.push({ mimeType: f.mimeType, url: await sign(f.storagePath) });
    }
    documents.push({
      title: x.title, category: x.category, subtype: x.subtype ?? null,
      examDate: iso(x.examDate), institution: x.institution ?? null, files,
    });
  }
  documents.sort((a, b) => String(b.examDate).localeCompare(String(a.examDate)));

  const records: Record<string, unknown[]> = {};
  if (scope.includeRecords) {
    for (const c of RECORD_COLLECTIONS) {
      const snap = await db.collection(`persons/${pid}/${c}`).get();
      records[c] = snap.docs.map((d) => {
        const x = d.data();
        const out: Record<string, unknown> = {};
        for (const [k, v] of Object.entries(x)) {
          if (['createdBy', 'createdAt', 'updatedAt', 'verified', 'sourceDocId', 'audioPath', 'audioSeconds'].includes(k)) continue;
          out[k] = v instanceof Timestamp ? v.toDate().toISOString() : v;
        }
        return out;
      });
    }
  }

  return {
    person: { fullName: person.fullName ?? '', birthDate: person.birthDate ?? null, sexAtBirth: person.sexAtBirth ?? null,
      identifier: person.identifier ?? null },
    expiresAt: iso(l.expiresAt),
    documents,
    records,
  };
}
