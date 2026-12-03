# Diseño: API FHIR para software médico (5.6b)

> Estado: **propuesta, pendiente de aprobación del PO.** Decisión relacionada: D22.
> Solo datos ficticios en `medfile-dev`. Antes de datos reales, revisión legal (Ley 1581,
> normas de historia clínica) de los textos de autorización y del acuerdo con cada proveedor.

## 1. Objetivo

Que el software de historia clínica que ya usa un médico o una IPS pueda **leer** la historia de
una persona en MedFile, con autorización de la familia, por tiempo limitado, revocable y con
registro de cada acceso. MedFile no reemplaza ese software: le entrega los datos en el estándar
que ya hablan (HL7 FHIR R4).

## 2. Principios

1. **Se verifica el software, no a cada médico.** Cada proveedor (empresa con NIT) se registra
   una vez; sus clientes (médicos, IPS) usan la integración sin registrarse en MedFile.
2. **La familia autoriza desde su teléfono**, nunca escribiendo su contraseña en el computador
   del consultorio.
3. **El acceso es un consentimiento más** (`persons/{pid}/consents`, grantee `client`,
   rol `viewer`, permiso `read`). La proyección `consents → acl` y la revocación ya existentes
   aplican igual (invariante 1).
4. **Solo lectura** en esta versión. Sensibles excluidos por defecto (invariante 7).
5. **Cada lectura queda en `accessLog`** (quién, qué persona, qué tipo de dato, cuándo), sin datos
   médicos en los logs (invariante 4).

## 3. Flujo propuesto (autorización con código QR)

Estándar: **OAuth 2.0 Device Authorization Grant (RFC 8628)** con alcances estilo
**SMART on FHIR** (`patient/*.rs`). Es el flujo de "inicia sesión en tu TV con el celular":
encaja con que quien autoriza (la familia) no es quien usa el computador (el médico).

```
Software del médico                MedFile (servidor)                 App MedFile (familia)
───────────────────                ──────────────────                 ─────────────────────
1. "Importar de MedFile" ───────▶  POST /oauth/device_authorization
                         ◀───────  user_code + QR (vence en 10 min)
2. Muestra el QR en pantalla
                                                                     3. Escanea el QR, elige la
                                                                        persona, qué compartir y
                                                                        por cuánto tiempo → Aprobar
                                   4. Crea el consentimiento ◀─────────
5. Consulta POST /oauth/token ───▶ (cada 5 s) → access_token (1 h)
                                   + refresh_token (hasta que venza
                                   el consentimiento)
6. GET /fhir/Patient/{id}/$everything ─▶ Bundle FHIR R4 + registro en accessLog
```

- La revocación desde la app corta el acceso de inmediato: cada llamada verifica el
  consentimiento vigente, no solo el token.
- Alternativa evaluada: *SMART standalone launch* con inicio de sesión de la familia en el
  navegador del consultorio. Descartada: obliga a la familia a escribir credenciales en un
  equipo ajeno.

## 4. Superficie de la API

Base: `https://<proyecto>.web.app/fhir` (rewrite de Hosting a Cloud Functions, `us-east1`).

| Método | Ruta | Qué hace |
|---|---|---|
| GET | `/.well-known/smart-configuration` | Descubrimiento (endpoints, alcances, flujos) |
| GET | `/fhir/metadata` | `CapabilityStatement` |
| POST | `/oauth/device_authorization` | Inicia la autorización (cliente autenticado) |
| POST | `/oauth/token` | `device_code` y `refresh_token` |
| POST | `/oauth/revoke` | El software devuelve el acceso |
| GET | `/fhir/Patient/{id}` | La persona |
| GET | `/fhir/Patient/{id}/$everything` | Todo lo autorizado en un `Bundle` (lo más simple para integrar) |
| GET | `/fhir/{Tipo}?patient={id}` | Búsqueda por tipo: `AllergyIntolerance`, `MedicationStatement`, `Condition`, `Immunization`, `FamilyMemberHistory`, `Observation` (`category=vital-signs|laboratory`), `DocumentReference` |
| GET | `/fhir/Binary/{id}` | Archivo de un documento → URL firmada de 15 min (solo si se autorizaron archivos) |

El mapeo a FHIR es el de D21 (crecimiento con LOINC/UCUM, laboratorio con rango e interpretación,
CIE-10 cuando existe). Se porta a TypeScript en `functions/src/fhir/` como fuente única del servidor.

## 5. Modelo de datos (nuevo)

| Colección | Contenido | Quién escribe |
|---|---|---|
| `apiClients/{clientId}` | proveedor (nombre, NIT), estado (`pending`/`verified`/`suspended`), hash del secreto, contacto técnico | solo servidor / administrador |
| `deviceGrants/{hash}` | `user_code`, cliente, estado, persona y alcance aprobados, vence en 10 min | solo servidor |
| `apiTokens/{hash}` | cliente, persona, consentimiento, tipo (acceso/refresco), vencimiento | solo servidor |
| `persons/{pid}/consents` | grantee `{type: 'client', id}`, rol `viewer`, `read`, scope (`excludeSensitive`, `sections`, `files`), `validUntil` | servidor (como hoy) |
| `accessLog` | actor `{type: 'client', id}`, acción, persona, tipos leídos | servidor |

Las reglas de Firestore niegan todo acceso del cliente a las tres colecciones nuevas
(con tests en el emulador, invariante 2). Tokens y códigos se guardan **hasheados**.

## 6. En la app

- **Escanear código de software** (desde la ficha de la persona o el inicio): muestra el nombre
  del proveedor verificado, qué pide y opciones: secciones, incluir archivos (no por defecto),
  vigencia (1 día, 30 días ⭐, 1 año) → Aprobar.
- **Accesos de software** en la ficha: lista con vigencia y botón Revocar.
- **Quién vio mi historia**: lectura del `accessLog` de esa persona (vía función).

## 7. Proveedores

- Registro inicial manual: el PO verifica el NIT en RUES y crea el cliente con un script
  (`functions/scripts/`); se entrega `client_id` y secreto por un canal seguro.
- Página para desarrolladores con la guía de integración y un **sandbox** en `medfile-dev`
  con personas ficticias.
- Acuerdo de tratamiento de datos con cada proveedor antes de producción (pendiente legal).

## 8. Pruebas

- Tests de Functions en el emulador: flujo completo de dispositivo, vencimiento, revocación,
  alcance (sin sensibles), token de otra persona rechazado, registro en `accessLog`.
- Tests de reglas para las colecciones nuevas.
- Un **cliente de prueba** (script Node que simula el software del médico) contra el emulador
  y luego contra `medfile-dev`.
- Validación de los recursos con el validador oficial de HL7 (requiere descargar el validador:
  se pedirá permiso).

## 9. Fases

1. **6.1** Mapeo FHIR en TypeScript + endpoints de lectura con tokens (emulador).
2. **6.2** Flujo de autorización por QR + pantalla de aprobación en la app.
3. **6.3** Accesos de software, revocar y "Quién vio mi historia" en la app.
4. **6.4** Registro de proveedores, guía para desarrolladores y sandbox.

## 10. Costos

Cloud Functions y Firestore por uso: ≈US$0 con volumen de prueba. Sin servicios nuevos de pago
(se descarta Google Cloud Healthcare API: cobra por almacenamiento y duplicaría los datos).

## 11. Fuera de alcance

Escritura desde el software del médico; conexión con el RDA nacional (Res. 1888 de 2025, hoy solo
prestadores habilitados); perfiles HL7 Colombia Core completos (exigen el número de documento de la
persona, que MedFile aún no guarda); códigos SNOMED/ATC.

## 12. Decisiones para el PO

1. Autorización por **QR escaneado desde la app** (flujo de dispositivo). ⭐ Recomendado.
2. **Verificación manual de proveedores** por el PO (NIT/RUES). ⭐ Recomendado.
3. Vigencia por defecto **30 días**, elegible por la familia. ⭐ Recomendado.
4. **Archivos** (PDF/imágenes) solo si la familia lo marca; sensibles siempre fuera salvo
   elección explícita. ⭐ Recomendado.
