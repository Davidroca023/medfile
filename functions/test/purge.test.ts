// Pruebas contra el emulador de Firestore (proyecto demo-medfile). Solo datos ficticios.
import { afterAll, beforeEach, expect, test } from 'vitest';
import { deleteApp, initializeApp } from 'firebase-admin/app';
import { getFirestore, Timestamp } from 'firebase-admin/firestore';

import { purgeTrashedDocuments } from '../src/purge.js';

const app = initializeApp({ projectId: 'demo-medfile' }, 'tests-purge');
const db = getFirestore(app);
const now = new Date('2026-12-02T12:00:00Z');
const daysAgo = (n: number) => Timestamp.fromMillis(now.getTime() - n * 24 * 3600 * 1000);

beforeEach(async () => {
  await fetch(`http://${process.env.FIRESTORE_EMULATOR_HOST}/emulator/v1/projects/demo-medfile/databases/(default)/documents`,
    { method: 'DELETE' });
});
afterAll(async () => { await deleteApp(app); });

test('borra solo lo que lleva más de 30 días en la papelera, con sus archivos', async () => {
  const docs = db.collection('persons/p1/documents');
  await docs.doc('viejo').set({ title: 'A', deletedAt: daysAgo(31), files: [{ storagePath: 'persons/p1/documents/viejo/f.pdf' }] });
  await docs.doc('reciente').set({ title: 'B', deletedAt: daysAgo(5), files: [{ storagePath: 'persons/p1/documents/reciente/f.pdf' }] });
  await docs.doc('activo').set({ title: 'C', files: [] });

  const deleted: string[] = [];
  const purged = await purgeTrashedDocuments(db, async (p) => { deleted.push(p); }, now);

  expect(purged).toBe(1);
  expect(deleted).toEqual(['persons/p1/documents/viejo/f.pdf']);
  expect((await docs.doc('viejo').get()).exists).toBe(false);
  expect((await docs.doc('reciente').get()).exists).toBe(true);
  expect((await docs.doc('activo').get()).exists).toBe(true);
});
