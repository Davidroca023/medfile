// Proyección de consentimientos activos → persons/{pid}.acl (arquitectura §2 y §6).
// Lógica pura: sin Firebase, para poder probarla de forma aislada.

export type Role = 'owner' | 'guardian' | 'caregiver' | 'viewer';
export type Permission = 'read' | 'write' | 'share' | 'manage';

export interface Scope {
  categories: string[];
  excludeSensitive: boolean;
}

export interface ConsentData {
  grantee: { type: 'user' | 'professional' | 'organization' | 'link'; id: string };
  role: Role;
  permissions: Permission[];
  scope: Scope;
  status: 'pending' | 'active' | 'revoked' | 'expired';
  validFrom?: Date | null;
  validUntil?: Date | null;
}

export interface AclEntry {
  role: Role;
  perms: Permission[];
  scope: Scope;
  exp: Date | null;
}

const ROLE_RANK: Record<Role, number> = { owner: 4, guardian: 3, caregiver: 2, viewer: 1 };

export function isConsentEffective(c: ConsentData, now: Date): boolean {
  if (c.status !== 'active') return false;
  if (c.validFrom && c.validFrom > now) return false;
  if (c.validUntil && c.validUntil <= now) return false;
  return true;
}

/** Combina dos permisos del mismo usuario: gana el más amplio. */
function merge(a: AclEntry, b: AclEntry): AclEntry {
  const allCats = a.scope.categories.includes('all') || b.scope.categories.includes('all');
  return {
    role: ROLE_RANK[a.role] >= ROLE_RANK[b.role] ? a.role : b.role,
    perms: [...new Set([...a.perms, ...b.perms])].sort(),
    scope: {
      categories: allCats ? ['all'] : [...new Set([...a.scope.categories, ...b.scope.categories])].sort(),
      excludeSensitive: a.scope.excludeSensitive && b.scope.excludeSensitive,
    },
    exp: a.exp === null || b.exp === null ? null : (a.exp > b.exp ? a.exp : b.exp),
  };
}

/**
 * Calcula la acl a partir de los consentimientos. Solo cuentan los activos y
 * vigentes cuyo beneficiario es un usuario con cuenta (los enlaces y entidades
 * llegan en fases posteriores).
 */
export function computeAcl(consents: ConsentData[], now: Date): Record<string, AclEntry> {
  const acl: Record<string, AclEntry> = {};
  for (const c of consents) {
    if (c.grantee.type !== 'user' || !isConsentEffective(c, now)) continue;
    const entry: AclEntry = {
      role: c.role,
      perms: [...new Set(c.permissions)].sort(),
      scope: {
        categories: [...c.scope.categories].sort(),
        excludeSensitive: c.scope.excludeSensitive,
      },
      exp: c.validUntil ?? null,
    };
    const prev = acl[c.grantee.id];
    acl[c.grantee.id] = prev ? merge(prev, entry) : entry;
  }
  return acl;
}

/** Fecha en que una persona nacida en `birthDate` cumple 18 años. */
export function eighteenthBirthday(birthDate: Date): Date {
  const d = new Date(birthDate);
  d.setUTCFullYear(d.getUTCFullYear() + 18);
  return d;
}
