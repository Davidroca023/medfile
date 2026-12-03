# Guía de integración para proveedores de software médico

MedFile es una app donde las familias guardan su historia clínica. Con autorización de la familia,
su sistema de historia clínica puede **leerla en HL7 FHIR R4**. Esta guía es para el equipo técnico
del proveedor. Ambiente de pruebas: `https://medfile-dev.web.app` (solo datos ficticios).

## 1. Registro

MedFile registra al proveedor (empresa con NIT verificado en RUES) y le entrega un `client_id` y un
`client_secret`. El secreto se guarda en el servidor del proveedor, nunca en un navegador ni en una
app instalada en el equipo del médico.

## 2. Descubrimiento

- `GET /.well-known/smart-configuration`: endpoints y alcances (SMART on FHIR).
- `GET /fhir/metadata`: `CapabilityStatement` (FHIR 4.0.1).

## 3. Autorización (OAuth 2.0 Device Authorization Grant, RFC 8628)

1. `POST /oauth/device_authorization` (autenticación `client_secret_basic` o `client_secret_post`).
   Respuesta: `device_code`, `user_code` (p. ej. `BCDF-GHJK`), `verification_uri_complete`,
   `expires_in` (600 s) e `interval` (5 s).
   Opcional: envíe `organization_nit` (NIT con dígito de verificación, p. ej. `800197268-4`) con la
   entidad que usa el software. Si MedFile la verificó, la familia verá su nombre; si no, solo el NIT
   "sin verificar". Un NIT inválido responde `invalid_request`; una entidad suspendida, `unauthorized_client`.
2. Muestre al médico/paciente el `user_code` y un QR con `verification_uri_complete`. La familia lo
   aprueba desde la app MedFile y elige qué compartir y por cuánto tiempo (1 día, 30 días o 1 año).
3. Consulte `POST /oauth/token` con
   `grant_type=urn:ietf:params:oauth:grant-type:device_code&device_code=…` cada `interval` segundos.
   Mientras tanto recibirá `authorization_pending` (o `slow_down` si consulta muy seguido).
   Errores finales: `access_denied`, `expired_token`.
4. Respuesta exitosa: `access_token` (1 hora), `refresh_token` (válido mientras la familia no revoque
   ni venza el permiso), `patient` (id de la persona) y `scope`.
5. Renovar: `POST /oauth/token` con `grant_type=refresh_token&refresh_token=…`.
6. Devolver el acceso: `POST /oauth/revoke` con `token=…`.

## 4. Lectura (solo lectura)

Encabezado: `Authorization: Bearer <access_token>`.

| Solicitud | Respuesta |
|---|---|
| `GET /fhir/Patient/{patient}` | `Patient` |
| `GET /fhir/Patient/{patient}/$everything` | `Bundle` (`searchset`) con todo lo autorizado |
| `GET /fhir/{Tipo}?patient={patient}` | `Bundle`. Tipos: `AllergyIntolerance`, `MedicationStatement`, `Condition`, `Immunization`, `FamilyMemberHistory`, `Observation` (`&category=vital-signs` o `laboratory`), `DocumentReference` |
| `GET /fhir/{Tipo}/{id}` | El recurso |
| `GET /fhir/Binary/{id}` | Redirección (302) a una URL temporal del archivo, si la familia autorizó archivos |

- Los ids son estables: importar dos veces no duplica.
- Diagnósticos con CIE-10 cuando la familia lo registró; crecimiento con LOINC y UCUM.
- Los documentos sensibles (patología, genética, salud mental…) no se entregan salvo que la familia
  lo elija explícitamente.
- Un `401` significa token vencido o **acceso revocado por la familia**: no reintente con el mismo
  token; si el refresco también falla, la familia debe autorizar de nuevo.

## 5. Obligaciones del proveedor

- Usar los datos solo para la atención del paciente que autorizó.
- Proteger el `client_secret` y los tokens; no registrarlos en logs.
- Lo importado a su sistema queda bajo su responsabilidad como historia clínica (normativa colombiana).
- Acuerdo de tratamiento de datos con MedFile antes de producción.

## 6. Prueba rápida

`functions/scripts/software-de-prueba.mjs` implementa este flujo completo en ~80 líneas de Node.js.
