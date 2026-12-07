import { describe, expect, test } from 'vitest';

import { MailError, RESEND_URL, resendProvider } from '../src/mail/mailer.js';
import { formatDateEs, invitationEmail } from '../src/mail/template.js';

const base = {
  inviterName: 'Papá Prueba',
  downloadUrl: 'https://example.com/descargar?app=medfile',
  expiresAt: new Date('2026-12-21T17:00:00Z'),
};
// Campos clínicos de los modelos de datos: ninguno debe aparecer en un correo.
const CLINICAL = ['diagnóstico', 'diagnostico', 'alergia', 'medicamento', 'examen', 'laboratorio',
  'síntoma', 'sintoma', 'vacuna', 'condición', 'sangre', 'bloodType', 'birthDate', 'nacimiento'];

describe('plantilla del correo de invitación', () => {
  for (const relation of ['spouse', 'self'] as const) {
    test(`${relation}: lleva el enlace de descarga, el vencimiento y las instrucciones`, () => {
      const m = invitationEmail({ ...base, relation });
      for (const body of [m.text, m.html]) {
        expect(body).toContain('21 de diciembre de 2026');
        expect(body).toContain('este mismo correo de Google');
        expect(body).toContain('Si no esperabas este correo, ignóralo');
      }
      expect(m.text).toContain(base.downloadUrl);
      expect(m.html).toContain('href="https://example.com/descargar?app=medfile"');
      expect(m.subject).toContain('Papá Prueba');
    });

    test(`${relation}: no contiene campos clínicos`, () => {
      const m = invitationEmail({ ...base, relation });
      const all = `${m.subject}\n${m.text}\n${m.html}`.toLowerCase();
      for (const word of CLINICAL) expect(all).not.toContain(word.toLowerCase());
    });
  }

  test('distingue al otro acudiente de la persona que cumple 18', () => {
    expect(invitationEmail({ ...base, relation: 'spouse' }).text).toContain('acudiente');
    expect(invitationEmail({ ...base, relation: 'self' }).text).toContain('tu propia historia');
    expect(invitationEmail({ ...base, relation: 'self' }).text).not.toContain('acudiente');
  });

  test('escapa el nombre en el HTML y usa un genérico si falta', () => {
    const m = invitationEmail({ ...base, relation: 'spouse', inviterName: '<b>X</b>' });
    expect(m.html).not.toContain('<b>X</b>');
    expect(m.html).toContain('&lt;b&gt;X&lt;/b&gt;');
    expect(invitationEmail({ ...base, relation: 'spouse', inviterName: '' }).subject).toContain('Un familiar');
  });

  test('fecha en hora de Colombia', () => {
    expect(formatDateEs(new Date('2027-01-01T03:00:00Z'))).toBe('31 de diciembre de 2026');
  });
});

describe('adaptador de Resend', () => {
  test('hace POST con la clave en Authorization y el remitente configurado', async () => {
    const calls: { url: string; init: RequestInit }[] = [];
    const fake = (async (url: string, init: RequestInit) => {
      calls.push({ url, init });
      return new Response('{"id":"x"}', { status: 200 });
    }) as unknown as typeof fetch;
    await resendProvider('clave-falsa', 'MedFile <a@example.com>', fake)(
      { to: 'b@example.com', subject: 's', text: 't', html: 'h' });
    expect(calls[0].url).toBe(RESEND_URL);
    expect(calls[0].init.method).toBe('POST');
    expect((calls[0].init.headers as Record<string, string>).Authorization).toBe('Bearer clave-falsa');
    expect(JSON.parse(calls[0].init.body as string)).toMatchObject({ from: 'MedFile <a@example.com>', to: ['b@example.com'] });
  });

  test('un error del proveedor se convierte en MailError con el código, sin el destinatario', async () => {
    const fake = (async () => new Response('no', { status: 422 })) as unknown as typeof fetch;
    const err = await resendProvider('k', 'f', fake)({ to: 'b@example.com', subject: 's', text: 't', html: 'h' })
      .catch((e: unknown) => e);
    expect(err).toBeInstanceOf(MailError);
    expect((err as MailError).status).toBe(422);
    expect((err as MailError).message).not.toContain('b@example.com');
  });

  test('sin clave no se crea', () => {
    expect(() => resendProvider('', 'f')).toThrow(MailError);
  });
});
