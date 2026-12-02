// Arranca los emuladores de Firestore y Storage, corre los tests de reglas y los apaga.
// Usa un proyecto "demo-" para que nunca se conecte a la nube.
import { spawnSync } from 'node:child_process';
import { existsSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const env = { ...process.env };

// En Windows, si no hay Java configurado, usa el que trae Android Studio.
const studioJbr = 'C:\\Program Files\\Android\\Android Studio\\jbr';
if (process.platform === 'win32' && !env.JAVA_HOME && existsSync(studioJbr)) {
  env.JAVA_HOME = studioJbr;
  env.Path = `${path.join(studioJbr, 'bin')};${env.Path ?? env.PATH ?? ''}`;
}

const repoRoot = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..');
const firebase = process.platform === 'win32' ? 'firebase.cmd' : 'firebase';
const command = `${firebase} emulators:exec --project demo-medfile --only firestore,storage "npm --prefix firebase run test:only"`;

const result = spawnSync(command, { cwd: repoRoot, env, stdio: 'inherit', shell: true });

process.exit(result.status ?? 1);
