// Uso y costo de la IA por familia y día (Fase 6.4, D36).
// Un documento por núcleo y día: aiUsageDaily/{householdId}_{AAAA-MM-DD}. Solo conteos, tokens y
// costo estimado: nunca texto, nombres, personas ni documentos (invariante 4). Lo escribe solo el
// servidor y lo lee solo el administrador (reglas).
import { FieldValue, Timestamp, type Firestore } from 'firebase-admin/firestore';

import { DomainError } from '../household.js';

/** Llamadas al modelo por núcleo y día si config/ai no dice otra cosa. */
export const DEFAULT_DAILY_LIMIT = 30;

export type AiKind = 'extractDocument';

/** Lee `dailyLimitPerHousehold` de config/ai (entero positivo); si no, el valor por defecto. */
export function resolveDailyLimit(raw: unknown): number {
  const v = (raw as { dailyLimitPerHousehold?: unknown } | null | undefined)?.dailyLimitPerHousehold;
  return typeof v === 'number' && Number.isInteger(v) && v > 0 ? v : DEFAULT_DAILY_LIMIT;
}

/** Día en Colombia (UTC−5, sin horario de verano), para que el límite se reinicie a medianoche local. */
export function dayKey(now: Date): string {
  return new Date(now.getTime() - 5 * 60 * 60 * 1000).toISOString().slice(0, 10);
}

const ref = (db: Firestore, householdId: string, now: Date) => db.doc(`aiUsageDaily/${householdId}_${dayKey(now)}`);

/**
 * Aparta una llamada antes de enviar nada al modelo. Si la familia ya llegó al límite del día,
 * rechaza sin llamar. La llamada cuenta aunque luego falle, porque el proveedor puede cobrarla.
 */
export async function reserveAiCall(
  db: Firestore, householdId: string, kind: AiKind, limit: number, now = new Date(),
): Promise<void> {
  const doc = ref(db, householdId, now);
  await db.runTransaction(async (tx) => {
    const calls = ((await tx.get(doc)).data()?.calls as number | undefined) ?? 0;
    if (calls >= limit) {
      throw new DomainError('resource-exhausted',
        'Tu familia llegó al límite de lecturas con IA de hoy. Podrás seguir mañana.');
    }
    tx.set(doc, {
      householdId,
      date: dayKey(now),
      calls: FieldValue.increment(1),
      kinds: { [kind]: FieldValue.increment(1) },
      updatedAt: Timestamp.fromDate(now),
    }, { merge: true });
  });
}

/** Suma tokens y costo de una llamada que respondió, o un error si no. */
export async function recordAiUsage(
  db: Firestore, householdId: string,
  result: { model: string; inputTokens: number; outputTokens: number; costUsd: number | null } | 'error',
  now = new Date(),
): Promise<void> {
  const data = result === 'error'
    ? { errors: FieldValue.increment(1) }
    : {
        inputTokens: FieldValue.increment(result.inputTokens),
        outputTokens: FieldValue.increment(result.outputTokens),
        costUsd: FieldValue.increment(result.costUsd ?? 0),
        // Si el modelo no tiene precio conocido, se cuenta aparte para no mostrar un costo falso.
        ...(result.costUsd == null ? { unpricedCalls: FieldValue.increment(1) } : {}),
      };
  try {
    await ref(db, householdId, now).set({ ...data, updatedAt: Timestamp.fromDate(now) }, { merge: true });
  } catch {
    // El registro no debe tumbar una lectura que ya se hizo.
  }
}
