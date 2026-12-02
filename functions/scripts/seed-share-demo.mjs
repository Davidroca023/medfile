// Solo para probar la página del médico en los emuladores locales (proyecto demo, datos ficticios).
// Uso: FIRESTORE_EMULATOR_HOST=127.0.0.1:8080 node functions/scripts/seed-share-demo.mjs
import { initializeApp } from 'firebase-admin/app';
import { getFirestore, Timestamp } from 'firebase-admin/firestore';

import { createDependent, createHousehold } from '../lib/household.js';
import { createShareLink } from '../lib/share.js';

initializeApp({ projectId: 'demo-medfile' });
const db = getFirestore();
const { householdId } = await createHousehold(db, 'uid-demo',
  { name: 'Familia Demo', self: { fullName: 'Papá Demo', birthDate: '1985-04-20', sexAtBirth: 'male' } });
const { personId } = await createDependent(db, 'uid-demo',
  { householdId, person: { fullName: 'Hija Demo', birthDate: '2016-08-15', sexAtBirth: 'female' } });
await db.collection(`persons/${personId}/allergies`).add({ substance: 'Maní (ficticio)', reaction: 'Ronchas', severity: 'severe' });
await db.collection(`persons/${personId}/medications`).add({ name: 'Medicamento ficticio', dose: '5 ml', frequency: 'cada 8 horas', active: true });
await db.collection(`persons/${personId}/immunizations`).add({ vaccine: 'Triple viral', date: Timestamp.fromDate(new Date('2017-08-15')), doseNumber: '1.ª' });
await db.collection(`persons/${personId}/documents`).add({ title: 'Documento sin archivo', category: 'laboratorio', status: 'ready', sensitivity: 'normal', examDate: Timestamp.now(), files: [] });
const plain = await createShareLink(db, 'uid-demo', { personId, categories: ['all'], includeRecords: true, hours: 24 });
const withPin = await createShareLink(db, 'uid-demo', { personId, categories: ['all'], includeRecords: true, hours: 24, pin: '2468' });
console.log(`SIN_PIN http://127.0.0.1:5002/#${plain.token}`);
console.log(`CON_PIN http://127.0.0.1:5002/#${withPin.token}`);
