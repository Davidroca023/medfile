import { describe, expect, test } from 'vitest';

import { createProvider, DEFAULT_AI_CONFIG, estimateCostUsd, openAiCompatibleProvider, resolveConfig } from '../src/ai/providers.js';

describe('configuración de IA', () => {
  test('por defecto: Claude Haiku 5.5 en Anthropic', () => {
    expect(DEFAULT_AI_CONFIG).toMatchObject({ provider: 'anthropic', model: 'claude-haiku-5-5' });
    expect(resolveConfig(undefined)).toMatchObject({ provider: 'anthropic', model: 'claude-haiku-5-5', effort: 'medium' });
  });

  test('se puede cambiar el modelo y el proveedor desde la configuración', () => {
    expect(resolveConfig({ model: 'claude-opus-5-5', effort: 'high' })).toMatchObject({ model: 'claude-opus-5-5', effort: 'high' });
    expect(resolveConfig({ provider: 'openai_compatible', model: 'Qwen/Qwen3-32B', baseUrl: 'https://x.example/v1' }))
      .toMatchObject({ provider: 'openai_compatible', model: 'Qwen/Qwen3-32B' });
    expect(() => resolveConfig({ provider: 'openai_compatible' })).toThrow();
  });

  test('un proveedor no aprobado no recibe datos reales', () => {
    const cfg = resolveConfig({ provider: 'openai_compatible', model: 'm', baseUrl: 'https://x.example/v1' });
    expect(() => createProvider(cfg, { openai_compatible: 'k' }, { requireApproved: true })).toThrow(/no está aprobado/);
    expect(() => createProvider(cfg, { openai_compatible: 'k' }, { requireApproved: false })).not.toThrow();
  });

  test('sin clave no se crea el proveedor', () => {
    expect(() => createProvider(DEFAULT_AI_CONFIG, {}, { requireApproved: true })).toThrow(/clave/);
  });
});

describe('proveedor compatible (servidor propio o de terceros)', () => {
  const cfg = resolveConfig({ provider: 'openai_compatible', model: 'modelo-x', baseUrl: 'https://x.example/v1/' });
  const reply = (content: string) => (async () => new Response(JSON.stringify({
    model: 'modelo-x',
    choices: [{ message: { content } }],
    usage: { prompt_tokens: 120, completion_tokens: 30 },
  }))) as unknown as typeof fetch;

  test('acepta JSON válido (también dentro de ```json) y reporta tokens', async () => {
    const json = JSON.stringify({ documentDate: null, labResults: [], conditions: [], medications: [], allergies: [], immunizations: [
      { vaccine: 'Triple viral', date: '2017-08-15', doseNumber: '1', lot: null }] });
    const call = openAiCompatibleProvider(cfg, 'k', reply('```json\n' + json + '\n```'));
    const r = await call('texto');
    expect(r.extraction.immunizations[0].vaccine).toBe('Triple viral');
    expect(r).toMatchObject({ model: 'modelo-x', inputTokens: 120, outputTokens: 30 });
  });

  test('rechaza respuestas que no cumplen el esquema', async () => {
    const call = openAiCompatibleProvider(cfg, 'k', reply('{"hola": 1}'));
    await expect(call('texto')).rejects.toThrow(/formato no válido/);
  });
});

test('costo estimado con precios de lista', () => {
  expect(estimateCostUsd('claude-haiku-5-5', 3000, 1000)).toBeCloseTo(0.0008, 6);
  expect(estimateCostUsd('modelo-desconocido', 1, 1)).toBeNull();
});
