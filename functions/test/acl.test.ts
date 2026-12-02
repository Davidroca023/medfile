import { describe, expect, test } from 'vitest';

import { computeAcl, eighteenthBirthday, type ConsentData } from '../src/acl.js';

const now = new Date('2026-12-02T12:00:00Z');
const consent = (over: Partial<ConsentData>): ConsentData => ({
  grantee: { type: 'user', id: 'u1' },
  role: 'guardian',
  permissions: ['read', 'write'],
  scope: { categories: ['all'], excludeSensitive: false },
  status: 'active',
  validFrom: null,
  validUntil: null,
  ...over,
});

describe('computeAcl', () => {
  test('solo cuentan los consentimientos activos y vigentes', () => {
    const acl = computeAcl([
      consent({ grantee: { type: 'user', id: 'activo' } }),
      consent({ grantee: { type: 'user', id: 'pendiente' }, status: 'pending' }),
      consent({ grantee: { type: 'user', id: 'revocado' }, status: 'revoked' }),
      consent({ grantee: { type: 'user', id: 'vencido' }, validUntil: new Date('2026-01-01T00:00:00Z') }),
      consent({ grantee: { type: 'user', id: 'futuro' }, validFrom: new Date('2027-01-01T00:00:00Z') }),
    ], now);
    expect(Object.keys(acl)).toEqual(['activo']);
  });

  test('ignora beneficiarios que no son usuarios (enlaces, entidades)', () => {
    const acl = computeAcl([consent({ grantee: { type: 'link', id: 'x' } })], now);
    expect(acl).toEqual({});
  });

  test('copia rol, permisos, alcance y vencimiento', () => {
    const until = new Date('2030-05-01T00:00:00Z');
    const acl = computeAcl([consent({ validUntil: until })], now);
    expect(acl.u1).toEqual({
      role: 'guardian',
      perms: ['read', 'write'],
      scope: { categories: ['all'], excludeSensitive: false },
      exp: until,
    });
  });

  test('varios consentimientos del mismo usuario se combinan hacia el más amplio', () => {
    const acl = computeAcl([
      consent({ role: 'viewer', permissions: ['read'], scope: { categories: ['laboratorio'], excludeSensitive: true },
        validUntil: new Date('2027-01-01T00:00:00Z') }),
      consent({ role: 'guardian', permissions: ['write'], scope: { categories: ['all'], excludeSensitive: false } }),
    ], now);
    expect(acl.u1.role).toBe('guardian');
    expect(acl.u1.perms).toEqual(['read', 'write']);
    expect(acl.u1.scope).toEqual({ categories: ['all'], excludeSensitive: false });
    expect(acl.u1.exp).toBeNull();
  });
});

describe('eighteenthBirthday', () => {
  test('suma 18 años', () => {
    expect(eighteenthBirthday(new Date('2015-03-10T00:00:00Z')).toISOString())
      .toBe('2033-03-10T00:00:00.000Z');
  });
});
