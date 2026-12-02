// Capa de proveedores de IA (intercambiable). La extracción (extract.ts) solo conoce
// `CallModel`; qué proveedor y qué modelo se usan se decide aquí, con la configuración
// de `config/ai` en Firestore (sin volver a publicar) o los valores por defecto.
//
// Proveedores:
// - "anthropic": Claude con el SDK oficial y salidas estructuradas. Aprobado (2026-12-02).
// - "openai_compatible": cualquier servidor con API compatible (vLLM/Ollama autoalojado,
//   DeepInfra, Together…). Preparado para pruebas; NO se usa con datos reales hasta que el PO
//   apruebe ese proveedor (nuevo encargado: ver docs/cumplimiento-ia-y-datos.md).
// Un modelo en el teléfono (p. ej. Gemma) se integraría en la app, no aquí.
import Anthropic from '@anthropic-ai/sdk';
import { betaZodOutputFormat } from '@anthropic-ai/sdk/helpers/beta/zod';
import { z } from 'zod';

import { ExtractionError, ExtractionSchema, SYSTEM_PROMPT, type CallModel } from '../extract.js';

export type ProviderId = 'anthropic' | 'openai_compatible';

export interface AiConfig {
  provider: ProviderId;
  model: string;
  /** Solo Anthropic: low | medium | high. */
  effort?: 'low' | 'medium' | 'high';
  /** Solo openai_compatible: URL base, p. ej. https://api.deepinfra.com/v1/openai */
  baseUrl?: string;
}

export const DEFAULT_AI_CONFIG: AiConfig = { provider: 'anthropic', model: 'claude-haiku-5-5', effort: 'medium' };

/** Proveedores autorizados para datos reales. Agregar uno requiere aprobación del PO. */
export const APPROVED_PROVIDERS: ProviderId[] = ['anthropic'];

/** Valida y completa la configuración leída de Firestore (o la de pruebas). */
export function resolveConfig(raw: unknown): AiConfig {
  const r = (raw ?? {}) as Partial<AiConfig>;
  const provider: ProviderId = r.provider === 'openai_compatible' ? 'openai_compatible' : 'anthropic';
  const model = typeof r.model === 'string' && r.model.length > 0 ? r.model
    : provider === 'anthropic' ? DEFAULT_AI_CONFIG.model : '';
  if (!model) throw new ExtractionError('Falta el modelo de IA en la configuración.');
  const effort = r.effort === 'low' || r.effort === 'high' ? r.effort : 'medium';
  return { provider, model, effort, baseUrl: typeof r.baseUrl === 'string' ? r.baseUrl : undefined };
}

// Modelos de Claude que admiten el reintento de servidor (fallback) si declinan por seguridad.
const FALLBACK_MODELS = new Set(['claude-opus-5-5', 'claude-opus-5', 'claude-sonnet-5-5', 'claude-fable-5-2', 'claude-fable-5-1']);

export function anthropicProvider(config: AiConfig, apiKey: string): CallModel {
  const client = new Anthropic({ apiKey });
  return async (input) => {
    const withFallback = FALLBACK_MODELS.has(config.model);
    const response = await client.beta.messages.parse({
      model: config.model,
      max_tokens: 16000,
      ...(withFallback ? { betas: ['server-side-fallback-2026-07-01'], fallbacks: 'default' as const } : {}),
      output_config: { effort: config.effort ?? 'medium', format: betaZodOutputFormat(ExtractionSchema) },
      system: SYSTEM_PROMPT,
      messages: [{ role: 'user', content: `Texto del documento:\n\n${input}` }],
    });
    if (response.stop_reason === 'refusal' || !response.parsed_output) {
      throw new ExtractionError('La IA no pudo leer este documento. Revísalo manualmente.');
    }
    return {
      extraction: response.parsed_output,
      model: response.model,
      inputTokens: response.usage.input_tokens,
      outputTokens: response.usage.output_tokens,
    };
  };
}

/** API "chat completions" compatible (vLLM, Ollama, DeepInfra, Together…), con salida JSON validada con zod. */
export function openAiCompatibleProvider(config: AiConfig, apiKey: string, fetchImpl: typeof fetch = fetch): CallModel {
  if (!config.baseUrl) throw new ExtractionError('Falta la URL del proveedor de IA.');
  return async (input) => {
    const res = await fetchImpl(`${config.baseUrl!.replace(/\/$/, '')}/chat/completions`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${apiKey}` },
      body: JSON.stringify({
        model: config.model,
        temperature: 0,
        response_format: { type: 'json_schema', json_schema: { name: 'extraccion', schema: z.toJSONSchema(ExtractionSchema) } },
        messages: [
          { role: 'system', content: `${SYSTEM_PROMPT}\nResponde SOLO con un objeto JSON que cumpla el esquema.` },
          { role: 'user', content: `Texto del documento:\n\n${input}` },
        ],
      }),
    });
    if (!res.ok) throw new ExtractionError(`El proveedor de IA respondió con error ${res.status}.`);
    const body = (await res.json()) as {
      model?: string;
      choices?: { message?: { content?: string } }[];
      usage?: { prompt_tokens?: number; completion_tokens?: number };
    };
    const raw = body.choices?.[0]?.message?.content ?? '';
    const parsed = ExtractionSchema.safeParse(safeJson(raw));
    if (!parsed.success) throw new ExtractionError('La IA devolvió datos con un formato no válido.');
    return {
      extraction: parsed.data,
      model: body.model ?? config.model,
      inputTokens: body.usage?.prompt_tokens ?? 0,
      outputTokens: body.usage?.completion_tokens ?? 0,
    };
  };
}

function safeJson(s: string): unknown {
  try {
    // Algunos modelos envuelven el JSON en ```json … ```
    return JSON.parse(s.replace(/^```(?:json)?\s*|\s*```$/g, ''));
  } catch {
    return null;
  }
}

/** Crea el proveedor según la configuración. `requireApproved` protege los datos reales. */
export function createProvider(
  config: AiConfig, keys: Partial<Record<ProviderId, string>>, opts: { requireApproved: boolean },
): CallModel {
  if (opts.requireApproved && !APPROVED_PROVIDERS.includes(config.provider)) {
    throw new ExtractionError('Ese proveedor de IA no está aprobado para datos reales.');
  }
  const key = keys[config.provider];
  if (!key) throw new ExtractionError('Falta la clave del proveedor de IA.');
  return config.provider === 'anthropic' ? anthropicProvider(config, key) : openAiCompatibleProvider(config, key);
}

// ---------- Costo estimado (US$ por millón de tokens; precios de lista 2026-12) ----------

export const PRICES: Record<string, { input: number; output: number }> = {
  'claude-haiku-5-5': { input: 0.10, output: 0.50 },
  'claude-sonnet-5-5': { input: 2, output: 10 },
  'claude-opus-5-5': { input: 4, output: 20 },
};

export function estimateCostUsd(model: string, inputTokens: number, outputTokens: number,
                                prices: Record<string, { input: number; output: number }> = PRICES): number | null {
  const p = prices[model];
  if (!p) return null;
  return (inputTokens * p.input + outputTokens * p.output) / 1_000_000;
}
