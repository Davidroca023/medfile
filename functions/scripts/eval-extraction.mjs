// Banco de pruebas de extracción (Fase 3.5) — SOLO documentos ficticios (eval/casos.json).
//
// Uso (desde C:\MedFile\Dev\functions, después de `npm run build`):
//   $env:ANTHROPIC_API_KEY = "<tu clave>"     # en tu PowerShell; nunca en el repo ni en el chat
//   node scripts/eval-extraction.mjs --model claude-haiku-5-5 --confirmar
//   node scripts/eval-extraction.mjs --model claude-opus-5-5 --effort medium --confirmar
//   # Otro proveedor compatible (requiere aprobación del PO antes de usarlo con datos reales):
//   $env:OPENAI_COMPAT_API_KEY = "<clave>"
//   node scripts/eval-extraction.mjs --provider openai_compatible --base-url https://.../v1 --model <modelo> --confirmar
//
// Sin --confirmar solo muestra cuántos casos hay y el costo estimado: no llama a ninguna API.
// Resultados en eval/resultados/<fecha>_<modelo>.md y .json
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import providers from '../lib/ai/providers.js';
import evaluate from '../lib/ai/evaluate.js';

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, '..');

const args = process.argv.slice(2);
const arg = (name, def) => {
  const i = args.indexOf(`--${name}`);
  return i >= 0 ? args[i + 1] : def;
};
const config = providers.resolveConfig({
  provider: arg('provider', 'anthropic'),
  model: arg('model', providers.DEFAULT_AI_CONFIG.model),
  effort: arg('effort', 'medium'),
  baseUrl: arg('base-url'),
});
const casos = JSON.parse(readFileSync(path.join(root, 'eval', 'casos.json'), 'utf8'));

// Estimación previa: ~3,5 caracteres por token, + instrucciones, + ~1.500 de salida por caso.
const estIn = casos.reduce((n, c) => n + Math.ceil(c.texto.length / 3.5) + 600, 0);
const estOut = casos.length * 1500;
const est = providers.estimateCostUsd(config.model, estIn, estOut);
console.log(`Proveedor: ${config.provider} · modelo: ${config.model} · esfuerzo: ${config.effort}`);
console.log(`Casos ficticios: ${casos.length} · costo estimado: ${est == null ? 'desconocido (modelo sin precio en la tabla)' : `US$${est.toFixed(4)}`}`);
if (!args.includes('--confirmar')) {
  console.log('No se llamó a ninguna API. Agrega --confirmar para correr las pruebas.');
  process.exit(0);
}

const keys = { anthropic: process.env.ANTHROPIC_API_KEY, openai_compatible: process.env.OPENAI_COMPAT_API_KEY };
// Datos ficticios: se permite probar proveedores aún no aprobados para datos reales.
const call = providers.createProvider(config, keys, { requireApproved: false });

const rows = [];
let tokensIn = 0, tokensOut = 0;
for (const c of casos) {
  const t0 = Date.now();
  try {
    const r = await call(c.texto);
    const ms = Date.now() - t0;
    tokensIn += r.inputTokens;
    tokensOut += r.outputTokens;
    const score = evaluate.scoreExtraction(c.esperado, r.extraction);
    rows.push({ id: c.id, ms, model: r.model, inputTokens: r.inputTokens, outputTokens: r.outputTokens, score, extraction: r.extraction });
    console.log(`✓ ${c.id}: ${score.found}/${score.expected} encontrados · ${score.seriousErrors.length} errores graves · ${score.extra.length} de más · ${ms} ms`);
  } catch (e) {
    rows.push({ id: c.id, error: String(e?.message ?? e) });
    console.log(`✗ ${c.id}: ${e?.message ?? e}`);
  }
}

const ok = rows.filter((r) => r.score);
const sum = (f) => ok.reduce((n, r) => n + f(r.score), 0);
const expected = sum((s) => s.expected), found = sum((s) => s.found);
const fieldsChecked = sum((s) => s.fieldsChecked), fieldsCorrect = sum((s) => s.fieldsCorrect);
const serious = ok.flatMap((r) => r.score.seriousErrors.map((e) => `${r.id} → ${e}`));
const extra = ok.flatMap((r) => r.score.extra.map((e) => `${r.id} → ${e}`));
const cost = providers.estimateCostUsd(config.model, tokensIn, tokensOut);
const avgMs = ok.length ? Math.round(ok.reduce((n, r) => n + r.ms, 0) / ok.length) : 0;

const pct = (a, b) => (b ? `${((100 * a) / b).toFixed(1)} %` : '—');
const md = [
  `# Resultado del banco de pruebas — ${config.provider} / ${config.model}`,
  '',
  `Fecha: ${new Date().toISOString()} · esfuerzo: ${config.effort} · casos: ${casos.length} (ficticios)`,
  '',
  '| Métrica | Valor |',
  '|---|---|',
  `| Elementos encontrados | ${found}/${expected} (${pct(found, expected)}) |`,
  `| Campos correctos | ${fieldsCorrect}/${fieldsChecked} (${pct(fieldsCorrect, fieldsChecked)}) |`,
  `| Errores graves (valor, unidad, dosis, fecha de vacuna o CIE-10 equivocados) | ${serious.length} |`,
  `| Elementos de más (posible invención) | ${extra.length} |`,
  `| Casos con error | ${rows.length - ok.length} |`,
  `| Tokens entrada / salida | ${tokensIn} / ${tokensOut} |`,
  `| Costo de la corrida | ${cost == null ? 'sin precio en la tabla' : `US$${cost.toFixed(4)}`} |`,
  `| Costo por documento | ${cost == null || !ok.length ? '—' : `US$${(cost / ok.length).toFixed(5)}`} |`,
  `| Tiempo medio por documento | ${avgMs} ms |`,
  '',
  '## Errores graves', '', ...(serious.length ? serious.map((s) => `- ${s}`) : ['- Ninguno']), '',
  '## Elementos de más', '', ...(extra.length ? extra.map((s) => `- ${s}`) : ['- Ninguno']), '',
  '## Faltantes', '', ...ok.flatMap((r) => r.score.missing.map((m) => `- ${r.id} → ${m}`)), '',
  '## Casos con error', '', ...rows.filter((r) => r.error).map((r) => `- ${r.id}: ${r.error}`), '',
].join('\n');

const outDir = path.join(root, 'eval', 'resultados');
mkdirSync(outDir, { recursive: true });
const base = `${new Date().toISOString().slice(0, 10)}_${config.model.replace(/[^\w.-]+/g, '_')}`;
writeFileSync(path.join(outDir, `${base}.md`), md);
writeFileSync(path.join(outDir, `${base}.json`), JSON.stringify({ config, rows }, null, 2));
console.log(`\n${md.split('\n').slice(4, 15).join('\n')}\n\nInforme: eval/resultados/${base}.md`);
