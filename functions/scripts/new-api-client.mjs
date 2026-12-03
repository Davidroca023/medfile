// Registra un proveedor de software médico (D23) sin tocar la nube desde este PC:
// genera el client_id y el secreto, y muestra los campos que el administrador crea a mano en la
// consola de Firestore (colección apiClients). El secreto solo se muestra aquí, una vez:
// entrégalo al proveedor por un canal seguro y no lo guardes en el repositorio.
//
// Uso: node functions/scripts/new-api-client.mjs "Nombre del software" "NIT" [--verificado]
import { createHash, randomBytes } from 'node:crypto';

const [name, nit] = process.argv.slice(2).filter((a) => !a.startsWith('--'));
const verified = process.argv.includes('--verificado');
if (!name) {
  console.error('Uso: node functions/scripts/new-api-client.mjs "Nombre del software" "NIT" [--verificado]');
  process.exit(1);
}

const clientId = `mf_${randomBytes(9).toString('base64url')}`;
const clientSecret = randomBytes(32).toString('base64url');
const secretHash = createHash('sha256').update(clientSecret).digest('hex');

console.log(`
Proveedor: ${name}${nit ? ` (NIT ${nit})` : ''}

1) Para el proveedor (entrégalo por un canal seguro, no lo pegues en chats):
   client_id:     ${clientId}
   client_secret: ${clientSecret}

2) En la consola de Firestore crea el documento  apiClients/${clientId}  con estos campos:
   name       (string)    ${name}
   nit        (string)    ${nit ?? ''}
   status     (string)    ${verified ? 'verified' : 'pending'}
   secretHash (string)    ${secretHash}
   createdAt  (timestamp) ahora

Para suspenderlo, cambia status a "suspended": sus accesos se cortan de inmediato.
`);
