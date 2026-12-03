// Invitar al cónyuge, aceptar invitaciones y revocar consentimientos (arquitectura §2.3 y §7.2).
import { FieldValue, Firestore, Timestamp } from 'firebase-admin/firestore';

import { eighteenthBirthday } from './acl.js';
import { DomainError, parsePersonInput, recomputeAcl } from './household.js';

const ALL_PERMS = ['manage', 'read', 'share', 'write'];
/** Entre adultos: ver y aportar documentos, pero no administrar quién accede (solo el dueño). */
export const PEER_PERMS = ['read', 'write'];
const FULL_SCOPE = { categories: ['all'], excludeSensitive: false };
const INVITATION_DAYS = 14;

export function normalizeEmail(raw: unknown): string {
  const email = typeof raw === 'string' ? raw.trim().toLowerCase() : '';
  if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email) || email.length > 254) {
    throw new DomainError('invalid-argument', 'El correo no es válido.');
  }
  return email;
}

async function guardianMemberships(db: Firestore, householdId: string) {
  const snap = await db.collection(`households/${householdId}/memberships`).get();
  return snap.docs.map((d) => ({ personId: d.id, ...d.data() }) as {
    personId: string; role: string; status: string; uid?: string; displayName?: string;
  });
}

/**
 * Crea la Persona del cónyuge y una invitación pendiente. Los consentimientos se
 * crean al aceptar, cuando ya se conoce su cuenta.
 */
export async function inviteSpouse(
  db: Firestore, uid: string, uidEmail: string | undefined,
  raw: { householdId?: unknown; email?: unknown; spouse?: unknown }, now = new Date(),
): Promise<{ invitationId: string; personId: string }> {
  const householdId = typeof raw?.householdId === 'string' ? raw.householdId : '';
  if (!householdId) throw new DomainError('invalid-argument', 'Falta el núcleo familiar.');
  const email = normalizeEmail(raw?.email);
  if (uidEmail && email === uidEmail.toLowerCase()) {
    throw new DomainError('invalid-argument', 'No puedes invitarte a ti mismo.');
  }
  const spouse = parsePersonInput(raw?.spouse);
  if (eighteenthBirthday(new Date(`${spouse.birthDate}T00:00:00Z`)) > now) {
    throw new DomainError('failed-precondition', 'La persona invitada debe ser mayor de edad.');
  }

  const members = await guardianMemberships(db, householdId);
  if (members.length === 0) throw new DomainError('not-found', 'El núcleo familiar no existe.');
  if (!members.some((m) => m.role === 'guardian' && m.status === 'active' && m.uid === uid)) {
    throw new DomainError('permission-denied', 'Solo un acudiente del núcleo puede invitar.');
  }
  const invitations = await db.collection(`households/${householdId}/invitations`)
    .where('email', '==', email).get();
  if (invitations.docs.some((d) => d.data().status === 'pending')) {
    throw new DomainError('failed-precondition', 'Ya hay una invitación pendiente para ese correo.');
  }

  const ts = Timestamp.fromDate(now);
  const personRef = db.collection('persons').doc();
  const invitationRef = db.collection(`households/${householdId}/invitations`).doc();
  const batch = db.batch();
  batch.set(personRef, {
    ...spouse, householdId, lifecycle: 'independent', kinship: [], acl: {}, createdAt: ts, createdBy: uid,
  });
  batch.set(db.doc(`households/${householdId}/memberships/${personRef.id}`), {
    role: 'guardian', status: 'invited', displayName: spouse.fullName,
  });
  batch.set(invitationRef, {
    email, personId: personRef.id, role: 'guardian', relation: 'spouse', status: 'pending',
    invitedBy: uid, createdAt: ts,
    expiresAt: Timestamp.fromMillis(now.getTime() + INVITATION_DAYS * 24 * 3600 * 1000),
  });
  await batch.commit();
  return { invitationId: invitationRef.id, personId: personRef.id };
}

/** Acepta las invitaciones pendientes del correo verificado de la cuenta. */
export async function acceptInvitations(
  db: Firestore, uid: string, email: string | undefined, emailVerified: boolean, now = new Date(),
): Promise<{ accepted: number }> {
  if (!email || !emailVerified) return { accepted: 0 };
  const normalized = email.toLowerCase();

  const found = await db.collectionGroup('invitations').where('email', '==', normalized).get();
  const pending = found.docs.filter((d) => {
    const inv = d.data();
    return inv.status === 'pending' && (inv.expiresAt as Timestamp).toDate() > now;
  });
  if (pending.length === 0) return { accepted: 0 };

  const user = await db.doc(`users/${uid}`).get();
  if (((user.data()?.householdIds as string[] | undefined) ?? []).length > 0) {
    throw new DomainError('failed-precondition', 'Tu cuenta ya pertenece a un núcleo familiar.');
  }

  // MVP: un solo núcleo por cuenta; se acepta la invitación más reciente.
  const invDoc = pending.sort((a, b) =>
    (b.data().createdAt as Timestamp).toMillis() - (a.data().createdAt as Timestamp).toMillis())[0];
  const inv = invDoc.data();
  const householdId = invDoc.ref.parent.parent!.id;
  const ts = Timestamp.fromDate(now);
  const members = await guardianMemberships(db, householdId);
  const inviter = members.find((m) => m.uid === inv.invitedBy && m.status === 'active');

  const touched = new Set<string>([inv.personId]);
  const batch = db.batch();
  const consent = (personId: string, granteeUid: string, role: string, basis: string,
                   validUntil: Timestamp | null, grantedBy: string, permissions = ALL_PERMS) => {
    touched.add(personId);
    batch.set(db.collection(`persons/${personId}/consents`).doc(), {
      grantee: { type: 'user', id: granteeUid }, role, permissions, scope: FULL_SCOPE, basis,
      evidence: { acceptedAt: ts, method: 'invitation', invitationId: invDoc.id },
      verification: { level: 1, method: 'google', verifiedAt: ts },
      validFrom: ts, validUntil, status: 'active', grantedBy,
    });
  };

  // La persona invitada es dueña de su historia.
  consent(inv.personId, uid, 'owner', 'self', null, uid);
  if (inv.relation === 'self') {
    // Mayoría de edad (D18): toma el control de su historia existente. No se vuelve acudiente
    // de nadie; luego decide si sus acudientes conservan acceso (setParentsAccess).
    batch.update(db.doc(`persons/${inv.personId}`), {
      linkedUid: uid, lifecycle: 'independent', 'comingOfAge.parentsDecision': 'pending',
    });
    batch.update(db.doc(`households/${householdId}/memberships/${inv.personId}`), { status: 'active', uid, role: 'adult' });
    batch.update(invDoc.ref, { status: 'accepted', acceptedAt: ts, acceptedBy: uid });
    batch.set(db.doc(`users/${uid}`), {
      personId: inv.personId, householdIds: FieldValue.arrayUnion(householdId),
    }, { merge: true });
    await batch.commit();
    await recomputeAcl(db, inv.personId, now);
    return { accepted: 1 };
  }
  if (inviter) {
    // Adultos acudientes entre sí: activo por defecto y revocable (D8). Sin 'manage':
    // solo el dueño de cada historia decide quién más accede (D13).
    consent(inv.personId, inviter.uid!, 'guardian', 'explicit_consent', null, uid, PEER_PERMS);
    consent(inviter.personId, uid, 'guardian', 'explicit_consent', null, inviter.uid!, PEER_PERMS);
  }
  // Acudiente de los menores del núcleo hasta que cumplan 18.
  for (const m of members.filter((x) => x.role === 'dependent' && x.status === 'active')) {
    const person = await db.doc(`persons/${m.personId}`).get();
    const birth = person.data()?.birthDate as string | undefined;
    if (!birth) continue;
    const adultAt = eighteenthBirthday(new Date(`${birth}T00:00:00Z`));
    if (adultAt <= now) continue;
    consent(m.personId, uid, 'guardian', 'parental_authority', Timestamp.fromDate(adultAt), inv.invitedBy);
  }

  batch.update(db.doc(`persons/${inv.personId}`), { linkedUid: uid });
  batch.update(db.doc(`households/${householdId}/memberships/${inv.personId}`), { status: 'active', uid });
  batch.update(invDoc.ref, { status: 'accepted', acceptedAt: ts, acceptedBy: uid });
  batch.set(db.doc(`users/${uid}`), {
    personId: inv.personId, householdIds: FieldValue.arrayUnion(householdId),
  }, { merge: true });
  await batch.commit();

  for (const pid of touched) await recomputeAcl(db, pid, now);
  return { accepted: 1 };
}

/**
 * Revoca un consentimiento. Puede hacerlo quien administra la historia (manage)
 * o el propio beneficiario. El consentimiento de la persona sobre sí misma no se revoca.
 */
export async function revokeConsent(
  db: Firestore, uid: string, raw: { personId?: unknown; consentId?: unknown }, now = new Date(),
): Promise<void> {
  const personId = typeof raw?.personId === 'string' ? raw.personId : '';
  const consentId = typeof raw?.consentId === 'string' ? raw.consentId : '';
  if (!personId || !consentId) throw new DomainError('invalid-argument', 'Faltan datos del consentimiento.');

  const [person, consent] = await Promise.all([
    db.doc(`persons/${personId}`).get(),
    db.doc(`persons/${personId}/consents/${consentId}`).get(),
  ]);
  if (!person.exists || !consent.exists) throw new DomainError('not-found', 'El consentimiento no existe.');

  const c = consent.data()!;
  if (c.basis === 'self') {
    throw new DomainError('failed-precondition', 'No se puede revocar el acceso de la persona a su propia historia.');
  }
  const myGrant = person.data()?.acl?.[uid];
  const canManage = Array.isArray(myGrant?.perms) && myGrant.perms.includes('manage')
    && (!myGrant.exp || (myGrant.exp as Timestamp).toDate() > now);
  const isGrantee = c.grantee?.id === uid;
  if (!canManage && !isGrantee) {
    throw new DomainError('permission-denied', 'No puedes revocar este acceso.');
  }
  if (c.status === 'revoked') return;

  await consent.ref.update({ status: 'revoked', revokedBy: uid, revokedAt: Timestamp.fromDate(now) });
  await recomputeAcl(db, personId, now);
}

/**
 * Vuelve a dar (o da por primera vez) acceso a otro adulto del mismo núcleo.
 * Solo quien administra la historia (permiso 'manage': el dueño de una historia
 * adulta, o los acudientes de un menor) puede hacerlo.
 */
export async function grantAccess(
  db: Firestore, uid: string, raw: { personId?: unknown; granteeUid?: unknown; role?: unknown }, now = new Date(),
): Promise<void> {
  // D19: el dueño adulto puede nombrar a un cuidador (ver, agregar y compartir con el médico).
  const asCaregiver = raw?.role === 'caregiver';
  const personId = typeof raw?.personId === 'string' ? raw.personId : '';
  const granteeUid = typeof raw?.granteeUid === 'string' ? raw.granteeUid : '';
  if (!personId || !granteeUid) throw new DomainError('invalid-argument', 'Faltan datos para dar el acceso.');

  const person = await db.doc(`persons/${personId}`).get();
  if (!person.exists) throw new DomainError('not-found', 'La persona no existe.');
  const p = person.data()!;
  const myGrant = p.acl?.[uid];
  const canManage = Array.isArray(myGrant?.perms) && myGrant.perms.includes('manage')
    && (!myGrant.exp || (myGrant.exp as Timestamp).toDate() > now);
  if (!canManage) {
    throw new DomainError('permission-denied', 'Solo el dueño de esta historia puede dar accesos.');
  }

  const members = await guardianMemberships(db, p.householdId as string);
  const grantee = members.find((m) => m.uid === granteeUid && m.status === 'active'
    && (m.role === 'guardian' || m.role === 'adult'));
  if (!grantee) {
    throw new DomainError('failed-precondition', 'Solo se puede dar acceso a un adulto activo del núcleo.');
  }

  const consents = await db.collection(`persons/${personId}/consents`).get();
  if (consents.docs.some((d) => d.data().status === 'active' && d.data().grantee?.id === granteeUid)) {
    throw new DomainError('failed-precondition', 'Esa persona ya tiene acceso.');
  }

  const ts = Timestamp.fromDate(now);
  const isMinor = p.lifecycle === 'dependent' || p.lifecycle === 'transition_pending';
  let validUntil: Timestamp | null = null;
  if (isMinor && typeof p.birthDate === 'string') {
    validUntil = Timestamp.fromDate(eighteenthBirthday(new Date(`${p.birthDate}T00:00:00Z`)));
  }
  if (asCaregiver && isMinor) {
    throw new DomainError('failed-precondition', 'Los menores tienen acudientes, no cuidadores.');
  }
  await db.collection(`persons/${personId}/consents`).add({
    grantee: { type: 'user', id: granteeUid },
    role: asCaregiver ? 'caregiver' : 'guardian',
    permissions: isMinor ? ALL_PERMS : asCaregiver ? ['read', 'share', 'write'] : PEER_PERMS,
    scope: FULL_SCOPE,
    basis: isMinor ? 'parental_authority' : 'explicit_consent',
    evidence: { acceptedAt: ts, method: 'granted_in_app' },
    verification: { level: 1, method: 'google', verifiedAt: ts },
    validFrom: ts, validUntil, status: 'active', grantedBy: uid,
  });
  await recomputeAcl(db, personId, now);
}