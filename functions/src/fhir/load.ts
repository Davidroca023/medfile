// Lee de Firestore la historia de una persona para mapearla a FHIR.
import type { Firestore } from 'firebase-admin/firestore';

import type { FhirScope, HistoryData, RecordDoc } from './mapping.js';

async function all(db: Firestore, path: string): Promise<RecordDoc[]> {
  const snap = await db.collection(path).get();
  return snap.docs.map((d) => ({ ...d.data(), id: d.id }));
}

/** Solo lee las colecciones que el alcance permite. */
export async function loadHistory(db: Firestore, personId: string, scope: FhirScope): Promise<HistoryData | null> {
  const person = await db.doc(`persons/${personId}`).get();
  if (!person.exists) return null;
  const has = (s: string) => scope.sections.includes(s as never);
  const p = `persons/${personId}`;
  const clinical = has('clinical');
  const [allergies, medications, conditions, immunizations, familyHistory, observations, documents, symptoms] = await Promise.all([
    clinical ? all(db, `${p}/allergies`) : [],
    clinical ? all(db, `${p}/medications`) : [],
    clinical ? all(db, `${p}/conditions`) : [],
    clinical ? all(db, `${p}/immunizations`) : [],
    clinical ? all(db, `${p}/familyHistory`) : [],
    has('growth') || has('labs') ? all(db, `${p}/observations`) : [],
    has('documents') ? all(db, `${p}/documents`) : [],
    clinical ? all(db, `${p}/symptoms`) : [],
  ]);
  const data = person.data()!;
  return {
    personId,
    person: { fullName: data.fullName, birthDate: data.birthDate, sexAtBirth: data.sexAtBirth, identifier: data.identifier },
    allergies, medications, conditions, immunizations, familyHistory, observations, documents, symptoms,
  };
}
