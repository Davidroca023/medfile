// Borrado definitivo de documentos que llevan más de 30 días en la papelera (arquitectura §5.1).
import { Firestore, Timestamp } from 'firebase-admin/firestore';

export const TRASH_DAYS = 30;

/**
 * Elimina los documentos (y sus archivos) enviados a la papelera hace más de 30 días.
 * `deleteFile` se inyecta para poder probarlo sin Storage. Devuelve cuántos borró.
 */
export async function purgeTrashedDocuments(
  db: Firestore,
  deleteFile: (storagePath: string) => Promise<void>,
  now = new Date(),
): Promise<number> {
  const cutoff = Timestamp.fromMillis(now.getTime() - TRASH_DAYS * 24 * 3600 * 1000);
  const snap = await db.collectionGroup('documents').where('deletedAt', '<', cutoff).limit(200).get();
  let purged = 0;
  for (const doc of snap.docs) {
    const files = (doc.data().files as { storagePath?: string }[] | undefined) ?? [];
    for (const f of files) {
      if (f.storagePath) await deleteFile(f.storagePath);
    }
    await doc.ref.delete();
    purged++;
  }
  return purged;
}
