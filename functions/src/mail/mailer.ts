// Correo transaccional (Fase 2.1, D28). El resto del código solo conoce `SendMail`;
// el proveedor (hoy Resend) se elige aquí y en las pruebas se reemplaza por uno simulado,
// igual que la capa de IA (ai/providers.ts).
// Nunca se loguea el destinatario ni el contenido del correo (invariante 4).

export interface MailMessage {
  to: string;
  subject: string;
  text: string;
  html: string;
}

/** Envía un correo. Lanza MailError si el proveedor lo rechaza. */
export type SendMail = (message: MailMessage) => Promise<void>;

/** Error del proveedor de correo. Solo lleva el código HTTP: nunca el destinatario. */
export class MailError extends Error {
  constructor(readonly status: number | null, message = 'No se pudo enviar el correo.') {
    super(message);
    this.name = 'MailError';
  }
}

export const RESEND_URL = 'https://api.resend.com/emails';

/** Adaptador de Resend: POST /emails con la clave en `Authorization: Bearer`. */
export function resendProvider(apiKey: string, from: string, fetchImpl: typeof fetch = fetch): SendMail {
  if (!apiKey) throw new MailError(null, 'Falta la clave del proveedor de correo.');
  if (!from) throw new MailError(null, 'Falta el remitente del correo (MAIL_FROM).');
  return async ({ to, subject, text, html }) => {
    let res: Response;
    try {
      res = await fetchImpl(RESEND_URL, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${apiKey}` },
        body: JSON.stringify({ from, to: [to], subject, text, html }),
        signal: AbortSignal.timeout(15_000),
      });
    } catch {
      throw new MailError(null, 'No hubo respuesta del proveedor de correo.');
    }
    if (!res.ok) throw new MailError(res.status, `El proveedor de correo respondió con error ${res.status}.`);
  };
}
