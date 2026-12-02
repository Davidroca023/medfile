// Corre los tests de las funciones contra el emulador de Firestore (proyecto demo, sin nube).
import { spawnSync } from 'node:child_process';
import { existsSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const env = { ...process.env };
const studioJbr = 'C:\\Program Files\\Android\\Android Studio\\jbr';
if (process.platform === 'win32' && !env.JAVA_HOME && existsSync(studioJbr)) {
  env.JAVA_HOME = studioJbr;
  env.Path = `${path.join(studioJbr, 'bin')};${env.Path ?? env.PATH ?? ''}`;
}

const repoRoot = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..');
const firebase = process.platform === 'win32' ? 'firebase.cmd' : 'firebase';
const command = `${firebase} emulators:exec --project demo-medfile --only firestore "npm --prefix functions run test:only"`;

const result = spawnSync(command, { cwd: repoRoot, env, stdio: 'inherit', shell: true });
process.exit(result.status ?? 1);
