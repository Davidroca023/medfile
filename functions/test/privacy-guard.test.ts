// Revisión automática "sin datos médicos" (Fase 8.1, D40). No usa el emulador: lee el código.
// Invariante 4: ningún dato médico, nombre ni texto de documento en logs ni en avisos al teléfono.
// Si este test falla, no se "arregla" ampliando las listas: se quita el dato del log.
import { readdirSync, readFileSync, statSync } from 'node:fs';
import { join, relative } from 'node:path';
import { describe, expect, test } from 'vitest';

import { messageFor } from '../src/notify.js';

const SRC = new URL('../src/', import.meta.url).pathname;

function files(dir: string): string[] {
  return readdirSync(dir).flatMap((name) => {
    const path = join(dir, name);
    return statSync(path).isDirectory() ? files(path) : path.endsWith('.ts') ? [path] : [];
  });
}

/** Cada llamada logger.x( … ) con su texto completo (paréntesis balanceados). */
function loggerCalls(): { where: string; level: string; args: string }[] {
  const out: { where: string; level: string; args: string }[] = [];
  for (const file of files(SRC)) {
    const code = readFileSync(file, 'utf8');
    for (const m of code.matchAll(/\blogger\.(\w+)\(/g)) {
      let depth = 1;
      let i = m.index! + m[0].length;
      const start = i;
      while (i < code.length && depth > 0) {
        if (code[i] === '(') depth++;
        else if (code[i] === ')') depth--;
        i++;
      }
      const line = code.slice(0, m.index).split('\n').length;
      out.push({ where: `${relative(SRC, file)}:${line}`, level: m[1], args: code.slice(start, i - 1) });
    }
  }
  return out;
}

/** Separa por comas que no estén dentro de paréntesis, corchetes ni llaves. */
function topLevelParts(body: string): string[] {
  const parts: string[] = [];
  let depth = 0;
  let current = '';
  for (const ch of body) {
    if ('([{'.includes(ch)) depth++;
    if (')]}'.includes(ch)) depth--;
    if (ch === ',' && depth === 0) {
      parts.push(current.trim());
      current = '';
    } else {
      current += ch;
    }
  }
  parts.push(current.trim());
  return parts.filter(Boolean);
}

// Claves que un log puede llevar: identificadores, estados, conteos y metadatos técnicos.
const ALLOWED_KEYS = new Set([
  'invitationId', 'result', 'purged', 'removed', 'documentId', 'proposals', 'provider', 'model',
  'type', 'error', 'status',
]);

// Logs que pasan el resultado de una función entera. Solo se aceptan si esa función devuelve
// solo conteos o estados (revisado a mano; los tipos están en el comentario).
const WHOLE_RESULT_EVENTS: Record<string, string> = {
  comingOfAge: 'runComingOfAge → { notices, transitions, custody }',
  careReviews: 'runCareReviews → { notices, overdue }',
  reviewIdentityCheck: 'reviewIdentityCheck → { status, consentsUpdated }',
  deleteAccount: 'deleteAccount → { deleted, kept, households }',
};

// Palabras que delatan un dato personal o clínico dentro de un log.
const FORBIDDEN = /\b(fullName|displayName|name|email|birthDate|idNumber|identifier|title|text|searchText|values|extraction|description|substance|diagnosis|condition|medication|notes|req\.data(?!\?\.\w+Id\b))\b/;

describe('sin datos médicos en logs (Fase 8.1)', () => {
  const calls = loggerCalls();

  test('hay logs que revisar (si no, el test no está leyendo el código)', () => {
    expect(calls.length).toBeGreaterThan(5);
  });

  test('ningún log menciona nombres, textos ni datos clínicos', () => {
    // El nombre del tipo de error (TypeError, FirebaseError…) no es un dato de la persona.
    const bad = calls.filter((c) => FORBIDDEN.test(c.args.replace(/\(e as Error\)\.name/g, ''))).map((c) => `${c.where}: logger.${c.level}(${c.args})`);
    expect(bad, bad.join('\n')).toEqual([]);
  });

  test('cada log lleva solo claves permitidas o un resultado revisado de solo conteos', () => {
    const bad: string[] = [];
    for (const c of calls) {
      const event = /^\s*'([^']+)'/.exec(c.args)?.[1] ?? '';
      const rest = c.args.replace(/^\s*'[^']*'\s*,?/, '').trim();
      if (!rest) continue;
      if (rest.startsWith('{')) {
        // Claves de un objeto literal ({ a: x, b }) y propagaciones (...r).
        const body = rest.slice(1, rest.lastIndexOf('}'));
        for (const part of topLevelParts(body)) {
          if (part.startsWith('...')) {
            if (!(event in WHOLE_RESULT_EVENTS) && !(event === 'onNoticeCreated' && part === '...r')) {
              bad.push(`${c.where}: propaga "${part}" sin revisar`);
            }
            continue;
          }
          const key = /^(\w+)/.exec(part)?.[1] ?? part;
          if (!ALLOWED_KEYS.has(key)) bad.push(`${c.where}: clave "${key}" no permitida`);
        }
      } else if (!(event in WHOLE_RESULT_EVENTS)) {
        bad.push(`${c.where}: "${event}" registra "${rest}" entero sin revisar`);
      }
    }
    expect(bad, bad.join('\n')).toEqual([]);
  });

  test('no se usa console.* (todo pasa por logger y por esta revisión)', () => {
    const bad = files(SRC).flatMap((f) =>
      readFileSync(f, 'utf8').split('\n').flatMap((l, i) => (/\bconsole\.\w+\(/.test(l) ? [`${relative(SRC, f)}:${i + 1}`] : [])));
    expect(bad, bad.join('\n')).toEqual([]);
  });
});

describe('sin datos en los avisos al teléfono (Fase 8.1)', () => {
  test('los textos son fijos: no interpolan nombres, fechas ni datos', () => {
    const code = readFileSync(join(SRC, 'notify.ts'), 'utf8');
    const fn = code.slice(code.indexOf('export function messageFor'), code.indexOf('/** Rol del consentimiento'));
    expect(fn).not.toMatch(/`/); // sin plantillas con ${…}
    expect(fn).not.toMatch(/\+\s*notice\./);
  });

  test('el mensaje no cambia aunque el aviso traiga datos de la persona', () => {
    const plain = messageFor({ type: 'coming_of_age', milestone: 0 });
    const withData = messageFor({ type: 'coming_of_age', milestone: 0, ...{ personName: 'Persona Ficticia', birthDate: '2008-12-11' } } as never);
    expect(withData).toEqual(plain);
    expect(JSON.stringify(withData)).not.toMatch(/Ficticia|2008/);
  });
});
