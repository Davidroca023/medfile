# MedFile: contexto del proyecto

> Documento autocontenido para usar como contexto en un proyecto de Claude.
> Actualizado: 2026-12-03 (fases 0 a 2, 5 y la mayor parte de la 6 terminadas; IA en pausa).
> Fuente de verdad detallada en el repositorio: `docs/arquitectura.md` (registro de decisiones D1–D27),
> `docs/fase-6.md` (pendientes) y `CLAUDE.md` (reglas de trabajo).

---

## 1. Qué es MedFile

MedFile es una app Android (Flutter + Firebase) para que un **núcleo familiar** centralice su
**historia clínica**: documentos (exámenes, imágenes, epicrisis), alergias, medicamentos, diagnósticos,
vacunas, crecimiento, laboratorios y síntomas con nota de voz. La familia decide quién ve cada historia
(otro acudiente, un cuidador, el médico por un enlace temporal o el software del consultorio).

- **País y marco:** Colombia (Ley 1581 de 2012 de datos personales, Ley 1996 de 2019 de apoyos,
  Res. 1888 de 2025 del RDA). Idioma de la app y de la documentación: **español**.
- **Usuarios:** padres y madres (acudientes), parejas, hijos que cumplen 18, adultos mayores a cargo y
  sus cuidadores. Los médicos **no tienen cuenta**: entran por enlace/QR temporal o por su propio software.
- **No objetivo permanente:** MedFile **no reemplaza a un médico** ni diagnostica. La IA futura es un
  consejero informativo que cita fuentes y remite al profesional.
- **Visión futura:** preguntas en lenguaje natural sobre el historial, asistente que oriente en
  nutrición, síntomas comunes y riesgos hereditarios (fuentes OMS, CIE-10, MedlinePlus, ICBF).
- **Estado de uso:** hoy solo la familia del Product Owner, en el proyecto `medfile-dev` con **datos ficticios**.
  `medfile-prod` existe pero está vacío hasta el lanzamiento.

### Personas del proyecto
- **Product Owner (PO):** Gabriel. Conocimiento técnico, está aprendiendo vibe coding. Aprueba planes,
  corre `firebase deploy` y prueba cada hito en su teléfono Android físico.
- **Claude:** planifica, programa, prueba, documenta y hace commit/push.

---

## 2. Principios e invariantes (nunca romper)

1. **Los datos pertenecen a la Persona** (`persons/{pid}`), no al núcleo ni a la cuenta. El núcleo solo da contexto.
2. **Todo acceso es un Consentimiento** (FHIR `Consent`) con base legal, alcance, vigencia y verificación.
3. **El servidor decide el acceso.** `persons/{pid}.acl` es una proyección que **solo escribe Cloud Functions**
   a partir de los `consents` activos. El cliente nunca escribe `acl`, `consents.status`, `verification` ni `accessLog`.
4. Toda modificación de reglas de Firestore/Storage va con **tests en el emulador**.
5. **Nunca** claves de API secretas en la app ni en el repo (van en Secret Manager). No pegar secretos en el chat.
6. **Sin datos médicos** en logs, analítica, Crashlytics, notificaciones push ni mensajes de commit.
7. Las fotos se guardan en el almacenamiento privado de la app, **nunca en la galería**.
8. `medfile-dev` usa **solo datos ficticios**.
9. Los documentos de **sensibilidad alta** (patología/genética, salud mental, respaldo de cuidado) se excluyen
   por defecto al compartir con terceros.
10. **Humano en el bucle:** lo que propone la IA o un archivo importado queda "Por revisar" hasta que alguien lo confirma.
11. **Costos fijos ≈ US$0:** servicios serverless con capa gratuita; parar si algún costo deja de ser ≈ 0.
12. **Portabilidad:** modelo inspirado en HL7 FHIR; el dominio de la app no depende de Firebase.

---

## 3. Stack y entornos

| Capa | Tecnología |
|---|---|
| App | **Flutter 3.50** (Dart 3.14), Android primero; flavors `dev` (`co.medfile.app.dev`) y `prod` (`co.medfile.app`) |
| Estado y navegación | Riverpod 3 · go_router |
| Autenticación | Firebase Auth con Google Sign-In + bloqueo biométrico (`local_auth`) |
| Datos | Cloud Firestore (us-east1) |
| Archivos | Cloud Storage for Firebase (us-east1) |
| Servidor | Cloud Functions 2.ª gen en **TypeScript** (Node), región `us-east1` |
| Web pública | Firebase Hosting: página del médico, API FHIR, autorizar software, eliminar cuenta |
| Protección | App Check (Play Integrity en prod, token de depuración en dev), límites de solicitudes |
| Observabilidad | Crashlytics (solo tipo de error y pila), Cloud Logging sin datos médicos |
| Avisos | Firebase Cloud Messaging (texto genérico) |
| IA (en pausa) | Claude API (Anthropic) desde Cloud Functions, SDK oficial + zod; modelo por defecto Claude Haiku 5.5 |

**Paquetes Flutter principales:** firebase_core/auth/firestore/storage/functions/messaging/app_check/crashlytics,
google_sign_in, local_auth, flutter_riverpod, go_router, image_picker (solo cámara), file_picker, pdfx (visor),
pdf (generar PDF), fl_chart (curvas), record + audioplayers (notas de voz), qr_flutter (mostrar QR),
mobile_scanner (leer QR), share_plus, path_provider, google_mlkit_text_recognition (OCR en el teléfono),
crypto, archive (zip). La interfaz usa el paquete `material_ui`.

**Paquetes del servidor:** firebase-admin, firebase-functions, @anthropic-ai/sdk, zod, unpdf.

**Proyectos Firebase:** `medfile-dev` (plan Blaze, alerta de presupuesto US$5, datos ficticios) y
`medfile-prod` (plan Spark, sin bases de datos todavía). Copias de Firestore en dev: semanal (lunes), retención 8 días.

---

## 4. Estructura del repositorio

```
lib/
  core/                 router (go_router), tema, flavors
  features/<feature>/{data,domain,presentation}
    auth/               login Google, bloqueo biométrico (D14)
    household/          núcleo, personas, invitaciones, accesos, parentesco, documento de identidad
    documents/          subir, listar, filtrar, visor, papelera, catálogo de tipos
    clinical/           alergias, medicamentos, diagnósticos, vacunas, antecedentes familiares
    growth/             peso/talla con curvas OMS (tablas en assets/who/)
    labs/               resultados y tendencias de laboratorio
    symptoms/           síntomas con nota de voz
    timeline/           línea de tiempo
    share/              enlace/QR temporal para el médico
    export/             PDF y FHIR R4
    integrations/       software del consultorio (código/QR), importar FHIR
    identity/           verificación de identidad, panel de administración
    notifications/      avisos push
    ai/                 extracción con IA y "Por revisar"
    account/            descargar mis datos, eliminar cuenta
functions/src/          Cloud Functions (household, invitations, acl, lifecycle, care, share, notify,
                        identity, account, purge, ratelimit, text, extract, ai/, api/ (OAuth + FHIR), fhir/ (mapeo))
functions/test/         tests de funciones contra el emulador (vitest)
functions/scripts/      new-api-client.mjs (alta de proveedor), software-de-prueba.mjs (cliente FHIR de prueba)
firebase/               firestore.rules, storage.rules, índices y tests de reglas (emulador)
hosting/public/         página del médico (app.js, fhir.js), autorizar.html, eliminar-cuenta.html
docs/                   arquitectura, fase-6, diseño y guía de la API FHIR, cumplimiento de IA, evaluación de modelos
.github/workflows/ci.yml  análisis + tests Flutter + APK dev + tests de reglas
```

Convenciones: identificadores de código en **inglés**; textos de interfaz y documentación en **español**;
`domain` no importa Firebase; commits en español con prefijo `feat:`, `fix:`, `docs:`, `test:`, `chore:`.

---

## 5. Modelo de dominio y acceso

| Concepto | Qué es | FHIR |
|---|---|---|
| Cuenta | Login con Google (`users/{uid}`) | — |
| Persona | Sujeto clínico con historia; puede tener o no cuenta (`linkedUid`) | Patient |
| Núcleo familiar | Grupo que se gestiona junto; da contexto, no propiedad | Group |
| Consentimiento | Quién puede hacer qué sobre la historia de quién, por qué base y hasta cuándo | Consent |
| Parentesco | Relación entre personas; `biological` cuenta para riesgo hereditario | RelatedPerson |
| Organización / software | IPS, EPS, laboratorio o proveedor de software verificado | Organization / Device |

**Roles:** `owner` (la persona adulta), `guardian` (acudiente: total sobre menores; entre cónyuges ver y editar),
`caregiver` (cuidador de un adulto a cargo), `viewer` (lectura limitada: enlace, software, transición a 18).
**Permisos:** `read`, `write`, `share`, `manage`. Solo el dueño de una historia adulta da o quita accesos (D13).

**Casos de acceso implementados**
- Yo sobre mí (`self`), indefinido.
- Padres sobre menores (`parental_authority`), **vence a los 18**.
- Cónyuges entre sí (`explicit_consent`), ver y editar, activo por defecto y revocable.
- Cuidador de adulto a cargo (`explicit_consent` con consentimiento firmado o `legal_support`, Ley 1996), revisión anual.
- Médico por enlace/QR temporal (sin cuenta, con PIN opcional).
- Software del consultorio por OAuth (consentimiento `grantee.type = client`), 1, 30 o 365 días.

**Niveles de verificación:** 0 confianza familiar · 1 Google · 2 cédula + selfie revisadas por el administrador ·
3 entidad (NIT/RUES) o proveedor de software verificado a mano.

### Firestore (resumen)
```
users/{uid}                 personId, householdIds[], fcmTokens[], settings
households/{hid}            name · memberships/{personId} (role, uid?, status) · invitations/{id} · notices/{id}
persons/{pid}               fullName, birthDate, sexAtBirth, identifier{type,number}, householdId, linkedUid?,
                            lifecycle, kinship[], acl{uid:{role,perms,scope,exp}} (solo servidor), care{}
  consents/{cid}            grantee{type:user|client|link,id,organization?}, role, permissions, scope,
                            basis, evidence, verification, validFrom/Until, status
  documents/{id}            title, category, subtype, examDate, files[], sensitivity, deletedAt? (papelera 30 días)
  allergies · medications · conditions · immunizations · familyHistory · observations (crecimiento y laboratorio)
  symptoms/{id}             description, severity, onset, endDate?, audioPath?
  shareLinks/{tokenHash}    enlaces del médico · aiProposals/{id} (Por revisar)
organizations/{nitBase} · apiClients/{id} · deviceGrants · apiTokens   (solo servidor/administrador)
admins/{uid} · identityChecks/{uid} · accessLog/{id} · rateLimits · deletionLog/{id}   (solo servidor)
```
Storage: `persons/{pid}/documents/...`, `persons/{pid}/symptoms/{id}/audio.m4a`,
`identityChecks/{uid}/{requestId}/{front|back|selfie}.jpg` (se borran al decidir).

---

## 6. Funcionalidades implementadas (probadas en el teléfono)

### Fase 1: bóveda familiar (MVP)
- Login con Google; huella/PIN al abrir y tras 20 min de inactividad (D14).
- Crear núcleo y la propia ficha; agregar menores; invitar al cónyuge por correo sin enviar correos:
  la invitación se acepta sola al iniciar sesión con esa cuenta (D12).
- Dar, quitar y renunciar a accesos; solo el dueño administra una historia adulta (D13).
- Subir documentos con cámara, galería o PDF; catálogo de unas 20 categorías, cada una con su sensibilidad (D11).
- Lista con filtros y búsqueda, visor, renombrar, papelera con borrado definitivo a los 30 días.

### Fase 2: historia estructurada
- Alergias, medicamentos (con código ATC opcional, D26), diagnósticos (CIE-10 opcional), vacunas.
- Crecimiento con curvas de la OMS calculadas en el teléfono.
- Línea de tiempo; síntomas con nota de voz (sin transcripción); parentesco y antecedentes familiares.
- **Enlace/QR temporal para el médico** (D15): elige secciones, sensibles no por defecto, vigencia 1 h–7 días,
  PIN opcional, máximo 30 aperturas; página web sin cuenta con URLs firmadas de 15 min; el médico puede
  descargar el FHIR para su software (D22); todo queda en el registro de accesos.

### Fase 3: extracción inteligente (código listo, **en pausa** hasta la cuenta de Anthropic)
- Texto de fotos con ML Kit en el teléfono y de PDF con `unpdf` en el servidor.
- Extracción con IA (texto seudonimizado, sin sensibles por defecto, IA opcional por núcleo) → propuestas
  en "Por revisar"; formularios pre-llenados; tendencias de laboratorio.

### Fase 5: ciclo de vida y apertura
- Exportar la historia en **PDF** (D17) y en **FHIR R4** (D21) desde el teléfono; se comparte y se borra.
- **Mayoría de edad** (D18): avisos a 90/60/30/15/5 días y el día; invitación a su propia historia; al cumplir
  18 decide si sus padres conservan acceso; si no entra, los padres tienen solo lectura 90 días.
- **Cuidadores de adultos** (D19): adulto a cargo sin cuenta, respaldo firmado o acuerdo de apoyo, revisión anual.
- **Avisos push** (D20) con texto genérico, sin nombres ni datos médicos.
- **API FHIR R4 de solo lectura para software médico** (D23): OAuth 2.0 Device Grant (RFC 8628) con alcances
  estilo SMART on FHIR; la familia aprueba en la app qué secciones, archivos, sensibles y por cuánto tiempo;
  revocar o suspender corta al instante; cada lectura en `accessLog`. Rutas: `/oauth/**`, `/fhir/**`,
  `/.well-known/smart-configuration` en Hosting.

### Fase 6 (hecho hasta hoy)
- **Seguridad y operación (D24):** App Check, Crashlytics sin datos médicos, límites de solicitudes,
  copias semanales de Firestore.
- **Identidad (D25):** documento de identidad en cada ficha (RC, TI, CC, CE, PA, PPT) que viaja como
  `Patient.identifier`; verificación nivel 2 con cédula y selfie revisadas a mano en un panel de administración
  (las fotos se borran al decidir); entidades por NIT con dígito de verificación y proveedores de software.
- **Integración con software médico (D26):** escanear el QR del consultorio; la clínica verificada aparece como
  beneficiaria ("Clínica X (verificada), con el software Y"); síntomas y notas de voz en FHIR; código ATC;
  **importar un archivo FHIR** de una clínica (cada dato pasa por "Por revisar").
- **Derechos del titular (D27):** "Mis datos y cuenta" → **Descargar mis datos** (.zip con PDF, FHIR, documentos
  originales, notas de voz y accesos) y **Eliminar mi cuenta** (inmediato, confirma con ELIMINAR + huella; borra
  la propia historia y la de menores sin otro acudiente; conserva las que tienen otra cuenta o responsable;
  deja un registro mínimo sin datos personales). Página pública `/eliminar-cuenta` para Google Play.

---

## 7. Pensado pero sin implementar

**IA (6.1, necesita la cuenta y la clave de Anthropic del PO)**
- Guardar la clave en Secret Manager, publicar la extracción y correr el banco de pruebas con Claude Haiku 5.5.
- Transcripción de notas de voz.
- **Asistente (Fase 4):** preguntas sobre el historial, nutrición (OMS, RIEN y GABA del ICBF), riesgos
  hereditarios con el parentesco biológico, curvas de crecimiento; herramientas filtradas por la `acl`;
  no diagnostica, cita fuentes, detecta señales de alarma y deriva. Falta decidir si el agente corre en
  Functions/Cloud Run (Messages API) o en Claude Managed Agents, y medir costos.
- Cualquier proveedor de IA distinto de Anthropic necesita aprobación explícita antes de datos reales.

**Integración (6.2)**
- Declarar los perfiles del RDA del Ministerio (`minsalud.fhir.co.rda` 1.0.3) cuando se consiga el paquete oficial.
- SNOMED CT para diagnósticos.
- Escritura desde el software del médico (notas, órdenes) y conexión con el RDA nacional.

**Seguridad (6.4)**
- Migrar los avisos push al registro por FID de firebase_messaging; prueba de penetración externa (costo).
- Revocar y recrear el token de depuración de App Check al cerrar la fase.

**Lanzamiento (6.5, con costos y temas legales)**
- Preparar `medfile-prod` (Blaze, alerta de presupuesto, reglas, funciones, Hosting).
- Legal Ley 1581: política de tratamiento, términos, autorización previa y expresa (sensibles y menores),
  aviso de IA, acuerdos con proveedores de software; revisión por abogado.
- Google Play (US$25): ficha, seguridad de datos, firma, pruebas cerradas, correo de soporte.
- Registro de la marca y licencia comercial de las tablas OMS.
- Primer uso guiado (onboarding) y ayuda en la app.
- Probar desde un segundo teléfono físico (pendiente desde la Fase 1).

**iOS (6.6):** flavor iOS, Firebase iOS, Face ID, APNs, App Store (Mac y US$99/año).

**Producto (6.7):** freemium (la IA es costo variable) y analítica agregada y anónima en BigQuery.

---

## 8. Detalles técnicos clave

- **Callables:** `onCall({ invoker: 'public', enforceAppCheck: APP_CHECK_ENFORCE === 'on' })`; errores de dominio
  con `DomainError` traducidos a `HttpsError` con mensajes en español sin datos médicos.
- **Disparadores y tareas:** `onConsentWritten` recalcula la `acl`; `purgeTrash` (03:00) borra papelera,
  límites vencidos y fotos de identidad huérfanas; `comingOfAge` (07:00 Bogotá) genera avisos de 18 años y de
  revisión de cuidado; `onNoticeCreated` envía el push; `onSymptomDeleted` borra el audio.
- **FHIR R4:** tres salidas con el mismo mapeo (app, página del médico y API). Fechas en hora de Colombia;
  CIE-10 `http://hl7.org/fhir/sid/icd-10`; ATC `http://www.whocc.no/atc`; documento con HL7 v2-0203
  (RC→BCT, TI/CC→NI, CE/PPT→PRC, PA→PPN); crecimiento con LOINC y UCUM; síntomas como Observation `survey`;
  ids FHIR sin guion bajo.
- **NIT:** dígito de verificación DIAN con pesos [3,7,13,17,19,23,29,37,41,43,47,53,59,67,71].
- **Seguridad de la API:** tokens y códigos guardados hasheados; cada llamada revalida el consentimiento y el
  estado del proveedor; límites: OAuth 30/IP, FHIR 300/software, enlace del médico 20/IP.
- **Exportaciones:** se generan en la caché privada del teléfono, se comparten con el menú de Android y se borran.

---

## 9. Cómo trabajamos (reglas para Claude)

- Responder en **español**, paso a paso, explicando brevemente el porqué; diagnosticar con comandos.
- **Planificar antes de codificar** cuando el cambio no es trivial y **esperar aprobación** del PO.
  Presentar recomendaciones como opciones A/B/C/D; el PO suele responder "Aprobado con las recomendaciones".
- **No ampliar el alcance**; lo útil que quede fuera se menciona y no se implementa.
- Pedir permiso antes de instalar software, agregar paquetes nuevos o crear/cambiar recursos en la nube.
- Confirmar el costo estimado antes de publicar y parar si un costo deja de ser ≈ US$0.
- Si cambia la arquitectura, actualizar `docs/arquitectura.md` (§14, registro de decisiones) en el mismo cambio.
- El PO corre `firebase deploy`; Claude puede hacer `git push`.
- Cada hito se prueba en el teléfono real antes de seguir.

## 10. Comandos y entorno de desarrollo

- Windows 11, Flutter en `C:\dev\flutter`, Android Studio, teléfono Pixel por USB (flavor `dev`).
- Repo privado en GitHub; CI corre análisis, tests de Flutter, APK dev y tests de reglas.

```powershell
flutter run --flavor dev                                   # ejecutar en el teléfono
flutter build apk --flavor dev --debug                     # APK dev
flutter analyze                                            # análisis
cd firebase; npm test                                      # tests de reglas (emulador, proyecto demo-medfile)
cd functions; npm test                                     # tests de Cloud Functions (emulador)
firebase deploy --only functions,hosting --project medfile-dev   # publicar (lo corre el PO)
```

**Particularidades conocidas**
- Smart App Control de Windows bloquea `flutter test` en el PC: los tests de la app corren en CI.
- El DNS del PC falla a ratos ("cloudbilling", "firebasehosting"): repetir el deploy en un bucle.
- Una función nueva puede quedar sin invocación pública (la app muestra UNAUTHENTICATED): se habilita en
  Cloud Run → Seguridad → permitir acceso público.
- Proveedores de software y administradores se crean a mano en la consola de Firestore (`apiClients`, `admins`).
