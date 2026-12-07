// Pruebas contra el emulador de Firestore (proyecto demo-medfile). Solo datos ficticios.
import { afterAll, beforeEach, describe, expect, test } from 'vitest';
import { deleteApp, initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';

import { createDependent, createHousehold } from '../src/household.js';
import { inviteSpouse } from '../src/invitations.js';
import { inviteToOwnHistory } from '../src/lifecycle.js';
import { MailError, type MailMessage, type SendMail } from '../src/mail/mailer.js';
import { resendInvitation, sendInvitationEmail } from '../src/mail/invitation-mail.js';

const app = initializeApp({ projectId: 'demo-medfile' }, 'tests-invitation-mail');
const db = getFirestore(app);
const now = new Date('2026-12-07T12:00:00Z');
const config = { downloadUrl: 'https://example.com/descargar' };

const papa = { fullName: 'Papá Prueba', birthDate: '1985-04-20', sexAtBirth: 'male' };
const mama = { fullName: 'Mamá Prueba', birthDate: '1987-02-11', sexAtBirth: 'female' };
const EMAIL = 'mama.prueba@example.com';

function fakeMail(fail = false): SendMail & { sent: MailMessage[] } {
  const sent: MailMessage[] = [];
  const fn = (async (m: MailMessage) => {
    if (fail) throw new MailError(500);
    sent.push(m);
  }) as SendMail & { sent: MailMessage[] };
  fn.sent = sent;
  return fn;
}

async function clear() {
  await fetch(`http://${process.env.FIRESTORE_EMULATOR_HOST}/emulator/v1/projects/demo-medfile/databases/(default)/documents`,
    { method: 'DELETE' });
}

async function invited() {
  const { householdId } = await createHousehold(db, 'uid-papa', { name: 'Familia Prueba', self: papa }, now);
  const { invitationId } = await inviteSpouse(db, 'uid-papa', 'papa@example.com',
    { householdId, email: EMAIL, spouse: mama }, now);
  return { householdId, invitationId, ref: db.doc(`households/${householdId}/invitations/${invitationId}`) };
}

beforeEach(clear);
afterAll(async () => { await deleteApp(app); });

describe('correo al crear la invitación (onInvitationCreated)', () => {
  test('invitación pendiente con proveedor simulado: se envía y queda emailStatus sent', async () => {
    const { householdId, invitationId, ref } = await invited();
    const send = fakeMail();
    expect(await sendInvitationEmail(db, send, config, householdId, invitationId, now)).toBe('sent');

    expect(send.sent).toHaveLength(1);
    expect(send.sent[0].to).toBe(EMAIL);
    expect(send.sent[0].subject).toContain('Papá Prueba');
    expect(send.sent[0].text).toContain(config.downloadUrl);
    const inv = (await ref.get()).data()!;
    expect(inv).toMatchObject({ status: 'pending', emailStatus: 'sent', emailSendCount: 1 });
    expect(inv.emailSentAt.toDate()).toEqual(now);
  });

  test('si el proveedor falla queda emailStatus failed y la invitación sigue pendiente', async () => {
    const { householdId, invitationId, ref } = await invited();
    expect(await sendInvitationEmail(db, fakeMail(true), config, householdId, invitationId, now)).toBe('failed');
    const inv = (await ref.get()).data()!;
    expect(inv).toMatchObject({ status: 'pending', emailStatus: 'failed', emailSendCount: 1 });
    expect(inv.emailSentAt).toBeUndefined();
  });

  test('no envía si la invitación no está pendiente, ni dos veces si el trigger se repite', async () => {
    const { householdId, invitationId, ref } = await invited();
    const send = fakeMail();
    await sendInvitationEmail(db, send, config, householdId, invitationId, now);
    expect(await sendInvitationEmail(db, send, config, householdId, invitationId, now)).toBe('skipped');
    await ref.update({ status: 'accepted', emailStatus: null });
    expect(await sendInvitationEmail(db, send, config, householdId, invitationId, now)).toBe('skipped');
    expect(send.sent).toHaveLength(1);
  });

  test('invitación a su propia historia (18 años): correo de tipo self, sin el nombre del menor', async () => {
    const { householdId } = await createHousehold(db, 'uid-papa', { name: 'Familia Prueba', self: papa }, now);
    const { personId } = await createDependent(db, 'uid-papa',
      { householdId, person: { fullName: 'Hijo Prueba', birthDate: '2009-01-10', sexAtBirth: 'male' } }, now);
    const { invitationId } = await inviteToOwnHistory(db, 'uid-papa', 'papa@example.com',
      { personId, email: 'hijo.prueba@example.com' }, now);
    const send = fakeMail();
    expect(await sendInvitationEmail(db, send, config, householdId, invitationId, now)).toBe('sent');
    expect(send.sent[0].text).toContain('tu propia historia');
    expect(`${send.sent[0].subject}${send.sent[0].text}${send.sent[0].html}`).not.toContain('Hijo Prueba');
  });
});

describe('resendInvitation', () => {
  test('rechaza a quien no es acudiente activo del núcleo', async () => {
    const { householdId, invitationId } = await invited();
    await expect(resendInvitation(db, fakeMail(), config, 'uid-extrano', { householdId, invitationId }, now))
      .rejects.toMatchObject({ code: 'permission-denied' });
  });

  test('reenvía, actualiza los campos y respeta el límite diario de 3', async () => {
    const { householdId, invitationId, ref } = await invited();
    const send = fakeMail();
    for (let i = 0; i < 3; i++) {
      expect(await resendInvitation(db, send, config, 'uid-papa', { householdId, invitationId }, now))
        .toEqual({ emailStatus: 'sent' });
    }
    await expect(resendInvitation(db, send, config, 'uid-papa', { householdId, invitationId }, now))
      .rejects.toMatchObject({ code: 'resource-exhausted' });
    expect(send.sent).toHaveLength(3);
    expect((await ref.get()).data()).toMatchObject({ emailStatus: 'sent', emailSendCount: 3 });
    // Al día siguiente se puede de nuevo.
    const tomorrow = new Date(now.getTime() + 24 * 3600 * 1000);
    expect(await resendInvitation(db, send, config, 'uid-papa', { householdId, invitationId }, tomorrow))
      .toEqual({ emailStatus: 'sent' });
  });

  test('un fallo al reenviar deja failed', async () => {
    const { householdId, invitationId, ref } = await invited();
    expect(await resendInvitation(db, fakeMail(true), config, 'uid-papa', { householdId, invitationId }, now))
      .toEqual({ emailStatus: 'failed' });
    expect((await ref.get()).data()).toMatchObject({ status: 'pending', emailStatus: 'failed' });
  });

  test('no reenvía invitaciones vencidas ni ya aceptadas', async () => {
    const { householdId, invitationId, ref } = await invited();
    const later = new Date(now.getTime() + 15 * 24 * 3600 * 1000);
    await expect(resendInvitation(db, fakeMail(), config, 'uid-papa', { householdId, invitationId }, later))
      .rejects.toMatchObject({ code: 'failed-precondition' });
    await ref.update({ status: 'accepted' });
    await expect(resendInvitation(db, fakeMail(), config, 'uid-papa', { householdId, invitationId }, now))
      .rejects.toMatchObject({ code: 'failed-precondition' });
  });
});
