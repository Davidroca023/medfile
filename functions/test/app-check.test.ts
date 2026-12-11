// App Check obligatorio por defecto en las callable (D42). Prueba pura, sin emulador.
import { describe, expect, test } from 'vitest';

import { appCheckEnforced } from '../src/app-check.js';

describe('appCheckEnforced', () => {
  test('sin bandera (proyecto sin .env, como prod) se exige', () => {
    expect(appCheckEnforced(undefined)).toBe(true);
    expect(appCheckEnforced('')).toBe(true);
  });
  test('on o cualquier otro valor se exige', () => {
    for (const v of ['on', 'ON', 'si', 'observe']) expect(appCheckEnforced(v)).toBe(true);
  });
  test('solo off lo apaga', () => {
    expect(appCheckEnforced('off')).toBe(false);
    expect(appCheckEnforced(' Off ')).toBe(false);
  });
});
