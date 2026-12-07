// Plantilla del correo de invitación (Fase 2.1). Solo datos de la invitación:
// nombre visible de quien invita, enlace de descarga y vencimiento.
// Nunca datos clínicos ni nombres de menores.

export type InvitationRelation = 'spouse' | 'self';

export interface InvitationEmailInput {
  /** 'spouse': otro adulto acudiente (inviteSpouse). 'self': su propia historia al cumplir 18 (inviteToOwnHistory). */
  relation: InvitationRelation;
  /** Nombre visible de quien invita (puede faltar). */
  inviterName?: string;
  downloadUrl: string;
  expiresAt: Date;
}

const APP_NAME = 'MedFile';
const MONTHS = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto',
  'septiembre', 'octubre', 'noviembre', 'diciembre'];

/** "21 de diciembre de 2026" (hora de Colombia, UTC-5, sin horario de verano). */
export function formatDateEs(d: Date): string {
  const co = new Date(d.getTime() - 5 * 3600 * 1000);
  return `${co.getUTCDate()} de ${MONTHS[co.getUTCMonth()]} de ${co.getUTCFullYear()}`;
}

export function escapeHtml(s: string): string {
  return s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;').replace(/'/g, '&#39;');
}

export function invitationEmail(input: InvitationEmailInput): { subject: string; text: string; html: string } {
  const who = input.inviterName?.trim().slice(0, 80) || 'Un familiar';
  const expires = formatDateEs(input.expiresAt);
  const self = input.relation === 'self';

  const subject = self
    ? `${who} te invita a manejar tu propia historia en ${APP_NAME}`
    : `${who} te invita a su núcleo familiar en ${APP_NAME}`;
  const intro = self
    ? `${who} te invita a tomar el control de tu propia historia de salud en ${APP_NAME}. `
      + 'Desde ahora decidirás tú quién más puede verla.'
    : `${who} te invita a unirte como acudiente a su núcleo familiar en ${APP_NAME}, `
      + 'para acompañar juntos la salud de la familia.';
  const steps = [
    `1. Descarga la app: ${input.downloadUrl}`,
    '2. Entra con este mismo correo de Google (el que recibió este mensaje).',
    '3. La invitación se activa sola al iniciar sesión.',
  ];
  const expiry = `La invitación vence el ${expires}.`;
  const ignore = 'Si no esperabas este correo, ignóralo: no se creará nada a tu nombre.';

  const text = ['Hola:', '', intro, '', ...steps, '', expiry, '', ignore, '', `— ${APP_NAME}`].join('\n');

  const e = escapeHtml;
  const url = e(input.downloadUrl);
  const html = `<!DOCTYPE html>
<html lang="es"><body style="font-family:Arial,sans-serif;color:#1f2937;max-width:560px;margin:0 auto;padding:24px">
<p>Hola:</p>
<p>${e(intro)}</p>
<p style="margin:28px 0"><a href="${url}" style="background:#0f766e;color:#ffffff;padding:12px 20px;border-radius:8px;text-decoration:none;font-weight:bold">Descargar ${APP_NAME}</a></p>
<p>Entra con <strong>este mismo correo de Google</strong> (el que recibió este mensaje). La invitación se activa sola al iniciar sesión.</p>
<p>${e(expiry)}</p>
<p style="color:#6b7280;font-size:13px">${e(ignore)}</p>
<p style="color:#6b7280;font-size:13px">Si el botón no funciona, copia este enlace: ${url}</p>
</body></html>`;

  return { subject, text, html };
}
