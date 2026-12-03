// Lógica de núcleo familiar y personas. Recibe la base de datos como parámetro
// para poder probarla contra el emulador sin desplegar.
import { Firestore, Timestamp, type DocumentData } from 'firebase-admin/firestore';

import { computeAcl, eighteenthBirthday, type ConsentData, type Permission } from './acl.js';

export class DomainError extends Error {
  constructor(readonly code: 'invalid-argument' | 'failed-precondition' | 'permission-denied' | 'not-found'
    | 'resource-exhausted',
              message: string) {
    super(message);
  }
}

const ALL_PERMS: Permission[] = ['manage', 'read', 'share', 'write'];
const FULL_SCOPE = { categories: ['all'], excludeSensitive: false };

export interface PersonInput {
  fullName: string;
  birthDate: string; // AAAA-MM-DD
  sexAtBirth: 'female' | 'male' | 'other';
}

export function parsePersonInput(raw: unknown): PersonInput {
  const r = (raw ?? {}) as Record<string, unknown>;
  const fullName = typeof r.fullName === 'string' ? r.fullName.trim() : '';
  if (fullName.length < 1 || fullName.length > 100) {
    throw new DomainError('invalid-argument', 'El nombre debe tener entre 1 y 100 caracteres.');
  }
  const birthDate = typeof r.birthDate === 'string' ? r.birthDate : '';
  if (!/^\d{4}-\d{2}-\d{2}$/.test(birthDate) || Number.isNaN(Date.parse(`${birthDate}T00:00:00Z`))) {
    throw new DomainError('invalid-argument', 'La fecha de nacimiento debe tener el formato AAAA-MM-DD.');
  }
  if (new Date(`${birthDate}T00:00:00Z`) > new Date()) {
    throw new DomainError('invalid-argument', 'La fecha de nacimiento no puede estar en el futuro.');
  }
  const sexAtBirth = r.sexAtBirth;
  if (sexAtBirth !== 'female' && sexAtBirth !== 'male' && sexAtBirth !== 'other') {
    throw new DomainError('invalid-argument', 'Sexo al nacer no válido.');
  }
  return { fullName, birthDate, sexAtBirth };
}

function toConsentData(d: DocumentData): ConsentData {
  return {
    grantee: d.grantee,
    role: d.role,
    permissions: d.permissions,
    scope: d.scope,
    status: d.status,
    validFrom: d.validFrom instanceof Timestamp ? d.validFrom.toDate() : null,
    validUntil: d.validUntil instanceof Timestamp ? d.validUntil.toDate() : null,
  };
}

function aclForFirestore(consents: ConsentData[], now: Date) {
  const acl = computeAcl(consents, now);
  return Object.fromEntries(Object.entries(acl).map(([uid, e]) => [uid, {
    role: e.role,
    perms: e.perms,
    scope: e.scope,
    exp: e.exp ? Timestamp.fromDate(e.exp) : null,
  }]));
}

/** Recalcula persons/{pid}.acl a partir de todos sus consentimientos. */
export async function recomputeAcl(db: Firestore, pid: string, now = new Date()): Promise<void> {
  const personRef = db.doc(`persons/${pid}`);
  const person = await personRef.get();
  if (!person.exists) return;
  const snap = await personRef.collection('consents').get();
  const acl = aclForFirestore(snap.docs.map((d) => toConsentData(d.data())), now);
  await personRef.update({ acl });
}

/** Crea el núcleo y la Persona del propio usuario (owner de sí mismo, acudiente del núcleo). */
export async function createHousehold(
  db: Firestore, uid: string, raw: { name?: unknown; self?: unknown }, now = new Date(),
): Promise<{ householdId: string; personId: string }> {
  const name = typeof raw?.name === 'string' ? raw.name.trim() : '';
  if (name.length < 1 || name.length > 80) {
    throw new DomainError('invalid-argument', 'El nombre del núcleo debe tener entre 1 y 80 caracteres.');
  }
  const self = parsePersonInput(raw?.self);

  const userRef = db.doc(`users/${uid}`);
  return db.runTransaction(async (tx) => {
    const user = await tx.get(userRef);
    const existing = (user.data()?.householdIds as string[] | undefined) ?? [];
    if (existing.length > 0) {
      throw new DomainError('failed-precondition', 'Ya perteneces a un núcleo familiar.');
    }

    const householdRef = db.collection('households').doc();
    const personRef = db.collection('persons').doc();
    const consentRef = personRef.collection('consents').doc();
    const ts = Timestamp.fromDate(now);

    const selfConsent = {
      grantee: { type: 'user', id: uid },
      role: 'owner',
      permissions: ALL_PERMS,
      scope: FULL_SCOPE,
      basis: 'self',
      evidence: { acceptedAt: ts, method: 'google_sign_in' },
      verification: { level: 1, method: 'google', verifiedAt: ts },
      validFrom: ts,
      validUntil: null,
      status: 'active',
      grantedBy: uid,
    };

    tx.set(householdRef, { name, createdBy: uid, createdAt: ts });
    tx.set(personRef, {
      ...self,
      householdId: householdRef.id,
      linkedUid: uid,
      lifecycle: 'independent',
      kinship: [],
      acl: aclForFirestore([toConsentData(selfConsent)], now),
      createdAt: ts,
    });
    tx.set(consentRef, selfConsent);
    tx.set(householdRef.collection('memberships').doc(personRef.id), {
      role: 'guardian', uid, status: 'active', displayName: self.fullName,
    });
    tx.set(userRef, { personId: personRef.id, householdIds: [householdRef.id] }, { merge: true });

    return { householdId: householdRef.id, personId: personRef.id };
  });
}

/** Agrega un menor al núcleo; cada acudiente del núcleo recibe un consentimiento que vence a los 18. */
export async function createDependent(
  db: Firestore, uid: string, raw: { householdId?: unknown; person?: unknown }, now = new Date(),
): Promise<{ personId: string }> {
  const householdId = typeof raw?.householdId === 'string' ? raw.householdId : '';
  if (!householdId) throw new DomainError('invalid-argument', 'Falta el núcleo familiar.');
  const input = parsePersonInput(raw?.person);

  const birth = new Date(`${input.birthDate}T00:00:00Z`);
  const adultAt = eighteenthBirthday(birth);
  if (adultAt <= now) {
    throw new DomainError('failed-precondition',
      'Por ahora solo se pueden agregar menores de 18 años; los adultos se invitan.');
  }

  const householdRef = db.doc(`households/${householdId}`);
  const memberships = await householdRef.collection('memberships').get();
  if (memberships.empty) throw new DomainError('not-found', 'El núcleo familiar no existe.');

  const guardians = memberships.docs
    .map((d) => d.data())
    .filter((m) => m.role === 'guardian' && m.status === 'active' && typeof m.uid === 'string');
  if (!guardians.some((g) => g.uid === uid)) {
    throw new DomainError('permission-denied', 'Solo un acudiente del núcleo puede agregar personas.');
  }

  const ts = Timestamp.fromDate(now);
  const personRef = db.collection('persons').doc();
  const consents = guardians.map((g) => ({
    grantee: { type: 'user', id: g.uid as string },
    role: 'guardian',
    permissions: ALL_PERMS,
    scope: FULL_SCOPE,
    basis: 'parental_authority',
    evidence: { acceptedAt: ts, method: 'declared_by_guardian' },
    verification: { level: 0, method: 'family_trust', verifiedAt: ts },
    validFrom: ts,
    validUntil: Timestamp.fromDate(adultAt),
    status: 'active',
    grantedBy: uid,
  }));

  const batch = db.batch();
  batch.set(personRef, {
    ...input,
    householdId,
    lifecycle: 'dependent',
    kinship: [],
    acl: aclForFirestore(consents.map(toConsentData), now),
    createdAt: ts,
    createdBy: uid,
  });
  for (const c of consents) batch.set(personRef.collection('consents').doc(), c);
  batch.set(householdRef.collection('memberships').doc(personRef.id), {
    role: 'dependent', status: 'active', displayName: input.fullName,
  });
  await batch.commit();
  return { personId: personRef.id };
}

