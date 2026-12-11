# MedFile — Arquitectura

> **Versión:** 3 · **Estado:** ✅ Aprobada por el Product Owner · **Fecha:** 2026-12-01
> Este documento es la **fuente de verdad** de la arquitectura. Cualquier cambio en el
> modelo de datos, el modelo de acceso o el stack se discute y se registra aquí
> (sección 14) **antes** de implementarlo.

---

## 0. Visión

MedFile es una app (Android primero) para que un núcleo familiar centralice su historia
clínica: exámenes, diagnósticos, imágenes, procedimientos, vacunas y síntomas, capturados con
foto, PDF o voz.

**Visión futura:**
- Hacer preguntas en lenguaje natural sobre la salud y el historial de cada miembro.
- Un asistente agéntico que oriente (nutrición, síntomas comunes, riesgos hereditarios) con base
  en estándares médicos y de la OMS.

**No objetivos (siempre):**
- MedFile **no reemplaza a un médico** ni emite diagnósticos. Es un primer consejero informativo
  que cita fuentes y remite al profesional ante señales de alarma.

---

## 1. Principios de arquitectura (invariantes)

1. **Los datos pertenecen a la Persona**, no al núcleo familiar ni a la cuenta. El núcleo solo
   otorga acceso.
2. **Todo acceso es un Consentimiento** explícito, con base, alcance, vigencia y verificación.
3. **El servidor decide el acceso.** La app solicita, el servidor valida y otorga. El cliente nunca
   se da permisos a sí mismo. La IA nunca decide qué datos puede ver.
4. **Privacidad por defecto:** lo sensible se excluye al compartir, todo acceso de terceros queda
   auditado y revocar es inmediato.
5. **Open source primero, IA de pago solo donde aporta** (entender, no leer).
6. **Costos fijos ≈ $0:** servicios serverless que escalan a cero y pago por uso.
7. **Portabilidad:** modelo de datos inspirado en **HL7 FHIR**; la app accede a datos vía
   repositorios intercambiables, sin acoplar el dominio a Firebase.
8. **Humano en el bucle:** los datos extraídos por IA quedan "sin verificar" hasta que un
   acudiente los confirma.

---

## 2. Dominio

### 2.1 Conceptos

| Concepto | Qué es | Equivalente FHIR |
|---|---|---|
| **Cuenta (User)** | Identidad de login (Google). | — |
| **Persona (Person)** | Sujeto clínico. Tiene historia clínica. Puede o no tener cuenta vinculada. | `Patient` |
| **Núcleo familiar (Household)** | Grupo de personas que conviven / se gestionan juntas. Da contexto, no propiedad. | `Group` |
| **Consentimiento (Consent)** | Permiso de *alguien* para hacer *algo* sobre la historia de *una persona*, por una *base*, durante un *tiempo*, con cierta *verificación*. | `Consent` |
| **Parentesco (Kinship)** | Relación familiar entre personas; `biological` indica si cuenta para análisis hereditario. | `RelatedPerson` |
| **Profesional / Organización** | Médico, IPS, EPS o laboratorio que puede recibir acceso. | `Practitioner` / `Organization` |

### 2.2 Roles

| Rol | Descripción |
|---|---|
| `owner` | La persona misma (adulta con cuenta). Control total, decide con quién compartir. |
| `guardian` | Acudiente. Acceso total sobre dependientes (patria potestad) o sobre el cónyuge (consentimiento). |
| `caregiver` | Cuidador de un adulto a cargo (p. ej. abuelo). Requiere consentimiento firmado o apoyo legal. |
| `viewer` | Solo lectura con alcance limitado (médico, entidad, enlace temporal). |

### 2.3 Casos de acceso (aprobados)

| Caso | Grantee | Rol | Base (`basis`) | Verificación (futuro) | Vigencia |
|---|---|---|---|---|---|
| Yo sobre mí | Usuario | `owner` | `self` | Google | Indefinida |
| Padres sobre hijas menores | Usuario | `guardian` | `parental_authority` | Registro civil | **Vence a los 18 años** |
| Cónyuges entre sí | Usuario | `guardian` | `explicit_consent` | Google | Hasta revocar (activo por defecto) |
| Familiar adulto a cargo | Usuario | `caregiver` | `explicit_consent` / `legal_support` (Ley 1996 de 2019) | Cédula + selfie | Hasta revocar |
| Médico con cuenta | Profesional | `viewer` | `explicit_consent` | ReTHUS | Definida (p. ej. 30 días) |
| Médico en consulta sin cuenta | Enlace / QR | `viewer` | `explicit_consent` | PIN | Corta (p. ej. 24 h, N usos) |
| IPS / EPS / laboratorio | Organización | `viewer` | `explicit_consent` | NIT (RUES) | Definida |
| Hija al cumplir 18 | Ella misma | `owner` | `self` | Google + cédula | — |

### 2.4 Niveles de verificación de identidad

| Nivel | Significado | Cuándo |
|---|---|---|
| 0 | Confianza familiar | MVP |
| 1 | Cuenta Google verificada | MVP |
| 2 | Documento de identidad + selfie, revisado a mano por el administrador (D25) | Fase 6.3; opcional hasta el lanzamiento |
| 3 | Entidad (NIT/RUES) o proveedor de software verificado a mano (D23, D25) | Fase 6.3 |

### 2.5 Ciclo de vida: mayoría de edad (18 años)

No es un proceso especial: es un **consentimiento de acudiente que vence**.

1. Una tarea programada diaria (`comingOfAge`, 07:00 Bogotá) avisa a los acudientes a los **90, 60, 30,
   15 y 5 días y el día** del cumpleaños (`households/{hid}/notices`, un documento por hito).
2. La persona pasa a `lifecycle: transition_pending`.
3. Desde 90 días antes, un acudiente la invita (`inviteToOwnHistory`, invitación `relation: 'self'`) →
   ella inicia sesión con su Google → se vincula (`linkedUid`), pasa a `owner` y su membresía a `adult`.
4. Ella decide si mantiene el acceso de sus padres (`setParentsAccess`: nuevo consentimiento
   `explicit_consent` con ver y editar, D13) o lo revoca. La patria potestad sigue hasta los 18.
5. Si cumple 18 sin haber entrado, los acudientes conservan **solo lectura por 90 días**
   (consentimiento `custody_transition`, rol `viewer`); después la historia queda guardada sin acceso
   hasta que ella entre (un acudiente del núcleo puede seguir invitándola). Decisión D18.
5. Su historia **no se copia**: solo cambian los consentimientos. El parentesco biológico se conserva
   para el análisis hereditario; el acceso a la historia de los padres requiere consentimiento de ellos.

---

## 3. Stack tecnológico

| Capa | Elección | Por qué |
|---|---|---|
| App móvil | **Flutter** (Dart) | Android hoy, iOS después con el mismo código; plugins maduros de cámara, PDF y biometría; FlutterFire oficial. |
| Estado / navegación | Riverpod · go_router | Estándar de la comunidad, testeable. |
| Autenticación | **Firebase Auth** (Google Sign-In) | Integración nativa en Android. |
| Base de datos | **Cloud Firestore** | Serverless, offline incluido, reglas por documento, escala automática. |
| Archivos | **Cloud Storage for Firebase** | Reglas integradas con Firestore. |
| Lógica de servidor | **Cloud Functions (2.ª gen, TypeScript)** | Disparadores, invitaciones, consentimientos, tareas programadas. |
| Procesamiento / IA | **Cloud Run (Python)** | Escala a cero; contenedores con OCR open source y SDK de Anthropic. |
| Secretos | Secret Manager | Claves de API nunca en la app. |
| Protección de API | Firebase App Check (Play Integrity) | Solo la app legítima puede llamar al backend. |
| Observabilidad | Crashlytics · Cloud Logging | **Sin datos médicos en logs.** |
| Analítica (etapa 2) | BigQuery (export de Firestore) | Solo datos agregados / anonimizados. |
| IA | Claude API (pago por uso) | Estructurar y razonar sobre lo que el open source no entiende. |

**Plan:** Firebase **Blaze** (pago por uso) con alerta de presupuesto de US$5.
**Región:** `us-east1` para Firestore y Storage (la capa gratuita de Storage aplica en algunas
regiones de EE. UU.; verificar al crear el proyecto).
**Ambientes:** dos proyectos Firebase: `medfile-dev` (solo datos ficticios) y `medfile-prod`.
La app usa *flavors* `dev` y `prod`.

### Alternativas evaluadas y descartadas

| Alternativa | Motivo del descarte |
|---|---|
| Expo (React Native) + Supabase | El plan gratuito de Supabase pausa proyectos inactivos (~1 semana); el login Google en Android requiere más configuración. Postgres + pgvector sigue siendo el plan de salida si se necesita SQL. |
| Kotlin nativo local-first (Room + SQLCipher) | Máxima privacidad, pero no cumple "acceder desde otro teléfono" sin backend, y bloquea la IA de fases 3–4. |

---

## 4. Componentes

```
┌──────────────── App Flutter (Android → iOS después) ────────────────┐
│ Presentación · Dominio · Datos (repositorios intercambiables)        │
│ OCR en el teléfono · dictado de voz · biometría · caché sin conexión │
└──────┬────────────────────┬──────────────────────┬───────────────────┘
       │        TLS + App Check (solo la app legítima)
┌──────▼──────┐   ┌─────────▼─────────┐   ┌────────▼────────┐
│Firebase Auth│   │ Firestore         │   │ Cloud Storage   │
│ (Google)    │   │ datos + acl       │   │ archivos        │
└─────────────┘   └─────────┬─────────┘   └────────┬────────┘
                            │ eventos              │
            ┌───────────────▼──────────────────────▼──────────┐
            │ Cloud Functions: consentimientos → acl,          │
            │ invitaciones, auditoría, enlaces temporales,     │
            │ mayoría de edad (Cloud Scheduler)                │
            └───────────────┬─────────────────────────────────┘
            ┌───────────────▼────────────┐    ┌──────────────┐
            │ Cloud Run · Extracción     │───►│ Claude API   │
            │ pypdf · PaddleOCR · Docling│    │ (pago x uso) │
            ├────────────────────────────┤    └──────────────┘
            │ Cloud Run · Asistente IA   │───► OMS · CIE-10 · MedlinePlus
            │ (agente con herramientas)  │     · ICBF (RIEN / GABA)
            └────────────────────────────┘
  Secret Manager · Cloud Logging · Crashlytics · BigQuery (etapa 2)
```

### Estructura de la app (feature-first)

```
lib/
  core/            # tema, router, errores, utilidades, flavors
  features/
    auth/          # login Google, bloqueo biométrico
    household/     # núcleo, personas, invitaciones
    consents/      # consentimientos y accesos
    documents/     # subir, listar, filtrar, visor
    ...            # (fases siguientes: clinical/, symptoms/, assistant/)
      data/        # repositorios (implementación Firebase)
      domain/      # entidades y contratos (sin dependencias de Firebase)
      presentation/# pantallas, widgets, providers
```

### Componentes compartidos (Fase 2, D30) — hoy parte del Design System (Fase 3, D31)

Desde la Fase 3 viven en `lib/core/design/components/` (y uno en `clinical/presentation/`), con el estilo
del tema MyHealth. Cada uno tiene etiquetas de accesibilidad y pruebas de widget.

| Componente | Qué resuelve | Dónde se usa |
|---|---|---|
| `showAppDatePicker` | Selector de fecha con límites por pantalla (años atrás, sin fechas futuras por defecto) | 5 de 5 selectores |
| `showConfirmDialog` / `ConfirmDialog` | Confirmación sí/no; `destructive` lo anuncia el lector de pantalla | 13 confirmaciones (los 8 diálogos restantes son formularios o informativos) |
| `AsyncView` | Cargando, vacío, error en español con "Reintentar" | 13 de 15 pantallas (las 2 de "Software conectado" son secciones dentro de una lista) |
| `FieldSpecInput` | Un campo de formulario descrito por `FieldSpec` | Registros clínicos y resultado de laboratorio manual |
| `RecordTile` | Fila de lista: icono, título, línea secundaria con estado, candado de sensible, adjunto | Alergias, medicamentos, diagnósticos, vacunas, antecedentes, síntomas y documentos |
| `ProposalCard` | Dato propuesto (IA o importación FHIR) con Confirmar, Corregir y Descartar en la misma tarjeta | "Por revisar" |

### Sistema de diseño MyHealth (Fase 3, D31)

Todo en `lib/core/design/` (un solo import: `design.dart`). Guía de uso: `docs/design-system.md`.

- `tokens.dart`: paleta Lazo (`BrandColors`), esquemas Material 3 claro y oscuro (`AppColorSchemes`), colores
  de estado (`AppStatusColors`: éxito, alerta, error, información), colores de las personas (`PersonColors`),
  espaciado (`AppSpacing`), radios (`AppRadii`), elevaciones y objetivo táctil de 48 dp.
- `theme.dart`: `AppTheme.light` y `AppTheme.dark` con Plus Jakarta Sans (empaquetada en `assets/fonts/`, licencia
  OFL registrada en la pantalla de licencias). El modo sigue al teléfono; la app está en español de Colombia.
- `components/`: botón, campo, tarjeta de persona y avatar, tarjeta de registro, chip de estado, encabezado de
  sección, estados vacío/error/carga, error en línea, hoja inferior, diálogo, barra inferior con "+" e insignia
  "IA sugiere", más los componentes de la Fase 2.
- Iconos: Material Symbols Outlined (`material_symbols_icons`).
- Galería `/dev/galeria`, solo en la compilación dev.
- Pruebas: contraste WCAG AA de cada par texto/fondo (`design_tokens_test.dart`), componentes con texto al 200 %
  en claro y oscuro (`design_components_test.dart`) y una guarda que impide `Colors.x`, `Color(0x…)`, `fontSize`
  e `Icons.x` en las pantallas (`design_guard_test.dart`).

### Navegación y pantallas (Fase 4, D32)

- **Barra inferior** (`features/shell`): Inicio | Salud | + | Documentos | Por revisar, con
  `StatefulShellRoute.indexedStack` (cada pestaña conserva su pila). El "+" abre una hoja que pide primero la
  persona (solo en las que la cuenta puede escribir) y luego uno de 9 tipos; abre los formularios de siempre.
- **Inicio** (`home_panel.dart`): una tarjeta por persona con lo urgente (alergias graves, invitaciones, cuidado,
  pendientes por revisar, medicamentos activos). Sin acceso a la historia, solo el nombre.
- **Salud** (`features/health`, ruta `/persona/:pid`; `/salud` solo redirige a la última persona vista, a la tuya o
  a la primera): cabecera, "de un vistazo" según la edad, curva de la OMS para menores, laboratorio, registros
  recientes, síntomas, antecedentes y última actividad. Selector de persona con las historias legibles.
- **Acceso** (`/persona/:pid/acceso`): quién tiene acceso (dar y quitar, por Cloud Functions), compartir con el
  médico, software, exportar e importar, y datos de la persona.
- **Documentos** y **Por revisar** de toda la familia: juntan las consultas por persona que la cuenta ya puede leer
  (`readablePersonsProvider`); no hay consultas nuevas ni cambios de reglas. La papelera sigue siendo por persona.
- Las pantallas de detalle siguen en sus rutas de siempre (`/persona/:pid/...`), en el nivel superior para abrirse
  encima de cualquier pestaña.
- **Diseño anterior** (solo dev, menú de perfil): cambia el árbol de rutas a la ficha y el Inicio de antes, con las
  mismas direcciones. Se quita cuando el PO lo apruebe.
- Pruebas: flujos de punta a punta con el router real y datos ficticios (`app_flows_test.dart`), la app con la IA
  apagada, y accesibilidad (nombre y 48 dp en lo tocable) en Salud, Acceso, Documentos y Por revisar.

### Portal de administración "Bandeja de tareas" (Fase 5, D33)

Aplicación web aparte (`lib/main_admin.dart`, carpeta `lib/admin/`) que comparte el código de la app
(modelos, repositorios, reglas y funciones). No crea datos nuevos salvo el registro de acciones.

- **Entrada:** inicio de sesión con Google (ventana emergente) y, además, `admins/{uid}`. Una cuenta que
  no es administradora no ve nada; las reglas y las funciones vuelven a exigir `admins/{uid}` en cada lectura y acción.
- **Bandeja:** junta lo que espera decisión: verificaciones de identidad (las más antiguas primero),
  entidades y software en estado `pending`. Filtros por tipo. Cada tarea abre la misma revisión que ya existía en la app.
- **Entidades / Software:** las listas de siempre, ahora en el portal.
- **Registro:** `adminActions/{id}` con `{actorUid, action, targetType, targetId, result, at}`. Solo lo escriben
  las funciones (`reviewIdentityCheck`, `upsertOrganization`, `setOrganizationStatus`, `setApiClientStatus`);
  lo lee solo un administrador. Sin nombres, números de documento ni datos médicos.
- **IA y costos:** llamadas de hoy, costo de 30 días, uso por día y familias con más gasto (por identificador), D36.
- **Pantallas:** riel lateral desde 720 px y barra inferior en pantallas angostas.
- **Publicación:** Firebase Hosting en un segundo sitio (pendiente de crear por el PO), con `noindex`.
  App Check web (reCAPTCHA Enterprise) se activa solo si se compila con `APP_CHECK_WEB_KEY`.
- Compilar: `flutter build web -t lib/main_admin.dart --dart-define=FLAVOR=dev`. Requiere antes registrar la
  app web con `flutterfire configure`; sin eso el portal muestra cómo hacerlo en lugar de fallar.
- El panel de Administración dentro de la app Android **se conserva** hasta que el PO apruebe el portal (5.5).

### Módulos que siguen independientes (D30)

Se evaluó unificarlos con los registros clínicos genéricos (`RecordType`/`FieldSpec`) y se mantienen aparte
porque su lógica no cabe en un formulario de campos:

- **Crecimiento** (`features/growth`): curvas de la OMS (tablas LMS en `assets/who/`), puntaje z y percentil
  por edad y sexo, IMC derivado y gráficas por indicador. Un registro genérico perdería el cálculo y las curvas.
- **Síntomas** (`features/symptoms`): nota de voz grabada en el teléfono y guardada en Storage (sin galería ni
  transcripción a terceros), reproducción desde memoria, "en curso / terminado" y borrado del audio en el servidor
  (`onSymptomDeleted`). Usa `RecordTile` para la lista, pero no el formulario genérico.
- **Documentos** (`features/documents`): archivos (foto/PDF), catálogo de 22 categorías con subtipos y nivel de
  sensibilidad (los de sensibilidad alta se excluyen por defecto al compartir, invariante 7), papelera de 30 días,
  texto extraído y lectura con IA. Usa `RecordTile` (con candado para sensibles), pero su modelo es otro.

---

## 5. Modelo de datos

### 5.1 Firestore

```
users/{uid}
  email, displayName, personId (su propia historia), householdIds[], settings{biometricLock}

households/{hid}
  name, createdBy, createdAt
  ├ memberships/{personId}   role: guardian|adult|dependent, uid?, status: active|invited|left
  └ invitations/{id}         email, personId, role, relation, status, expiresAt, invitedBy,
                             emailStatus, emailSentAt, emailAttemptAt, emailSendCount   (solo servidor, D28)

persons/{pid}                                   ← LA HISTORIA CLÍNICA VIVE AQUÍ
  fullName, birthDate, sexAtBirth, bloodType?, eps?, linkedUid?
  identifier?: { type: RC|TI|CC|CE|PA|PPT, number }   ← documento (D25); lo validan las reglas
  householdId
  lifecycle: dependent | transition_pending | independent
  kinship: [{ personId, relation: mother|father|child|sibling|spouse|..., biological: bool }]
  acl: { <uid>: { role, perms[], scope{}, exp? } }   ← proyección; SOLO la escribe el servidor
  │
  ├ consents/{cid}          ← FUENTE DE VERDAD del acceso (FHIR Consent)
  │   grantee:      { type: user|professional|organization|link, id }
  │   role:         owner | guardian | caregiver | viewer
  │   permissions:  [read, write, share, manage]
  │   scope:        { categories: ["all"] | [...], excludeSensitive: true }
  │   basis:        self | parental_authority | explicit_consent | legal_support
  │   evidence:     { signedDocId?, acceptedAt, method }
  │   verification: { level: 0..3, method, verifiedAt }
  │   validFrom, validUntil?, status: pending|active|revoked|expired
  │   grantedBy, revokedBy?, revokedAt?
  │
  ├ documents/{docId}       (FHIR DocumentReference)
  │   title, category, subtype, examDate, institution?, professional?, encounterId?
  │   files: [{ storagePath, mimeType, sizeBytes, sha256, pages? }]
  │   status: uploading|ready|error
  │   sensitivity: normal|high
  │   processing: { status: none|queued|done|needs_review|error, textPath?, extractedAt?, model? }
  │   createdBy, createdAt, updatedAt, deletedAt? (borrado suave, 30 días)
  │
  ├ encounters/{id}         consulta / urgencia / hospitalización (agrupa documentos)
  ├ observations/{id}       laboratorio, peso, talla, signos vitales:
  │                         code?(LOINC), name, value, unit, refRange, date,
  │                         sourceDocId?, verified: bool,
  │                         source?: 'manual' (laboratorio escrito a mano, D29)
  ├ conditions/{id}         diagnósticos (CIE-10), onset, status, sourceDocId?
  ├ procedures/{id}         (CUPS)
  ├ medications/{id}
  ├ allergies/{id}
  ├ immunizations/{id}
  ├ symptoms/{id}           descripción, severidad, inicio, audioPath?, transcript?
  └ familyHistory/{id}      antecedentes de parientes sin perfil (abuelos, tíos)

professionals/{id}          (no se usa: los médicos entran por su software, D22/D25)
organizations/{nitBase}     name, nit, type: IPS|EPS|lab, status, verification   (solo administrador, D25)
admins/{uid}                administradores de MedFile (se crean a mano en la consola)
adminActions/{id}           registro de acciones del administrador (solo servidor escribe; lee un admin) (D33)
aiUsageDaily/{hid}_{fecha}  uso de IA por núcleo y día: llamadas, tokens, costo (solo servidor escribe; lee un admin) (D36)
identityChecks/{uid}        status: pending|approved|rejected|expired, level, reviewedAt, reviewedBy,
                            rejectReason; mientras está pendiente: requestId, fullName, identifier
                            (solo servidor; lo leen la propia cuenta y el administrador, D25)
shareLinks/{tokenHash}      personId, scope, expiresAt, maxUses, uses, pinHash?, createdBy
accessLog/{id}              actor, action, personId, resource, at   (solo servidor; visible al dueño)
deletionLog/{id}            accountHash, at, personsDeleted, personsKept, householdsDeleted   (solo servidor, D27)
catalogs/documentTypes      catálogo configurable de categorías y subtipos
```

### 5.2 Cloud Storage

```
persons/{pid}/documents/{docId}/{fileId}.{ext}      originales
persons/{pid}/documents/{docId}/derived/text.json   texto extraído (fase 3)
persons/{pid}/symptoms/{id}/audio.m4a               notas de voz (fase 2)
identityChecks/{uid}/{requestId}/{front|back|selfie}.jpg   verificación (D25): la sube la cuenta,
                                                    la ve solo el administrador; se borra al decidir
```

---

## 6. Seguridad y privacidad

- **Reglas Firestore / Storage:** acceso a `persons/{pid}/**` solo si `acl[request.auth.uid]` existe,
  no ha vencido (`request.time < exp`), tiene el permiso requerido y la categoría está en su alcance.
  Storage valida contra Firestore (`firestore.get`).
- **`acl` es una proyección:** la calculan Cloud Functions a partir de `consents` activos. Ningún
  cliente puede escribir `acl`, `consents.status`, `accessLog` ni `verification`.
- **Tests obligatorios de reglas** con el emulador de Firebase para cada cambio de reglas
  (`firebase/test/`, se corren con `npm test` en `firebase/`).
- **Decisiones provisionales de las reglas (Fase 0):** crear/borrar `persons` y escribir `consents`
  solo desde el servidor; los registros clínicos sin categoría (alergias, medicamentos, etc.) exigen
  alcance `all`; `documents` no se borra desde el cliente (borrado suave con `deletedAt`);
  `processing` solo lo escribe el servidor; `accessLog` lo lee quien tiene permiso `manage`.
- **App Check** (Play Integrity) en Firestore, Storage, Functions y Cloud Run.
- **Bloqueo biométrico** al abrir la app / iniciar sesión y tras **20 minutos de inactividad** (el tiempo en segundo plano cuenta). Ver D14.
- **Cifrado:** TLS en tránsito; en reposo, cifrado gestionado por Google (AES-256). **No** es
  cifrado de extremo a extremo: decisión consciente para permitir la IA del servidor (fases 3–4).
- **Fotos:** se guardan en almacenamiento privado de la app, nunca en la galería.
- **Sensibilidad alta** (salud mental, salud sexual, genética): excluida por defecto al compartir.
- **Auditoría:** todo acceso de terceros se registra y es visible para el dueño.
- **Logs:** sin datos médicos en logs, analítica ni reportes de errores.
- **Cuenta Google:** recomendar verificación en dos pasos a los acudientes.
- **Ambiente dev:** solo datos ficticios.

### Marco legal (no es asesoría legal)

Análisis para uso comercial de IA con datos de salud: ver `docs/cumplimiento-ia-y-datos.md`.

- **Uso familiar (etapa 0):** la Ley 1581 de 2012, art. 2, excluye las bases de datos de ámbito
  exclusivamente personal o doméstico.
- **Al abrir a otras familias (etapa 1+):** aplica plenamente: autorización previa y expresa,
  política de tratamiento, datos sensibles y de menores (art. 7), transferencias internacionales.
  Revisar también Ley 1996 de 2019 (apoyos para adultos con discapacidad) para cuidadores.
- **IA (fases 3–4):** términos de la API de Anthropic revisados el 2026-12-02: sin entrenamiento con datos de la API por defecto; borrado automático a los 30 días (29 en Batch); contenido marcado por seguridad hasta 2 años; ZDR solo por acuerdo. Regla de MedFile: enviar **solo texto**, nunca documentos de sensibilidad alta sin pedirlo, y en `medfile-dev` solo datos ficticios. No usar la consola/Workbench con datos reales.

---

## 7. Flujos clave

### 7.1 Subir documento
```
1. Seleccionar persona → Cámara | Galería | PDF
2. App: comprime la imagen, valida tamaño (≤ 20 MB), no guarda en la galería
3. Formulario: título, fecha del examen, categoría/subtipo, institución (opcional)
4. Firestore: crea documents/{docId} con status = "uploading"
5. Storage: sube a persons/{pid}/documents/{docId}/{fileId}.{ext}
6. Firestore: status = "ready" → la lista se actualiza en tiempo real
   └─ (fase 3) dispara la extracción
```

### 7.2 Invitar acudiente (cónyuge)
```
1. Acudiente crea la Persona de su cónyuge e ingresa su email (inviteSpouse)
2. Se crea invitation (pending, vence a los 14 días)
3. Trigger onInvitationCreated → correo con Resend (enlace de descarga, "entra con este mismo
   correo de Google", vencimiento) → invitation.emailStatus = sent | failed (D28)
   · Si falló o no llegó: un acudiente activo pulsa "Reenviar" (resendInvitation, máx. 3 al día)
4. El cónyuge inicia sesión con Google → Function compara email verificado → vincula linkedUid
5. Function crea los consents activos (guardian sobre dependientes; cónyuges entre sí) → recalcula acl
```
La invitación a su propia historia al cumplir 18 (§7.4, `relation: 'self'`) usa el mismo correo,
con un texto distinto y sin el nombre del menor.

### 7.3 Compartir con médico (enlace temporal, fase 2) — implementado (D15)
```
1. Dueño/acudiente (permiso 'share') elige categorías, registros clínicos sí/no, sensibles sí/no
   (no por defecto), vigencia (1 h – 7 días) y PIN opcional (4–8 dígitos)
2. Function createShareLink guarda persons/{pid}/shareLinks/{sha256(token)} (sin el token;
   PIN con scrypt + sal) y devuelve el token UNA sola vez → la app muestra QR/enlace
   https://medfile-<env>.web.app/#<token>  (el token va en el fragmento: no llega a logs)
3. El médico abre la página (Firebase Hosting, sin cuenta) → /api/open (rewrite a openShareLink)
   valida token, revocación, vigencia, máx. 30 aperturas y PIN (5 intentos) en una transacción,
   registra accessLog y entrega solo lo compartido con URLs firmadas de 15 min a los archivos
4. Revocar: revokeShareLink. La app lista enlaces activos, aperturas y último acceso.
```
### 7.4 Mayoría de edad
Ver sección 2.5.

---

## 8. Catálogo de documentos (configurable en `catalogs/documentTypes`)

| Categoría | Subtipos de ejemplo | Sensibilidad |
|---|---|---|
| Laboratorio clínico | Hemograma, química, orina, coprológico, microbiología | normal |
| Imágenes diagnósticas | Radiografía, ecografía, TAC, resonancia, densitometría + informe de lectura | normal |
| Patología y genética | Biopsia, citología, prueba genética | **alta** |
| Pruebas funcionales | ECG, ecocardiograma, espirometría, EEG, audiometría | normal |
| Consulta | Nota de consulta, valoración por especialista, interconsulta, teleconsulta | normal |
| Urgencias | Atención de urgencias | normal |
| Hospitalización | Epicrisis, nota de ingreso/egreso | normal |
| Cirugías y procedimientos | Descripción quirúrgica, procedimiento ambulatorio, anestesia | normal |
| Diagnósticos | Diagnóstico (CIE-10) | normal |
| Medicamentos | Fórmula médica, plan de tratamiento | normal |
| Órdenes y autorizaciones | Orden médica, autorización EPS, remisión | normal |
| Vacunación | Carné de vacunas, certificado | normal |
| Crecimiento y desarrollo | Control CyD, valoración primera infancia | normal |
| Salud oral | Odontología, ortodoncia | normal |
| Visión y audición | Optometría, oftalmología | normal |
| Terapias y rehabilitación | Física, lenguaje, ocupacional | normal |
| Salud mental | Psicología, psiquiatría | **alta** |
| Nutrición | Valoración nutricional, plan alimentario | normal |
| Certificados e incapacidades | Incapacidad, certificado médico, discapacidad | normal |
| Consentimientos informados | Consentimiento informado | normal |
| Otro | — | normal |

---

## 9. Pipeline de extracción (fase 3)

**Principio:** el open source **lee**; la IA solo **entiende**.

```
Archivo listo ─► Function ─► cola (Cloud Tasks) ─► Cloud Run · Extracción
  1. ¿PDF con capa de texto? → pypdf / pdfplumber            ($0, exacto)
  2. ¿Foto o escaneo?        → ML Kit en el teléfono (implementado en 3.1: la app envía solo el texto)
                               PaddleOCR / Docling en servidor (tablas)
  3. Texto → LLM → JSON estructurado (observations, conditions, ...)
     - Se envía texto, no imagen, cuando es posible (más barato)
     - Batch API (50 % menos) porque no es urgente
  4. processing.status = needs_review → el acudiente confirma → verified = true
  5. **Registro desde foto (pedido del PO, 2026-12-02):** al agregar una alergia, diagnóstico,
     medicamento, vacuna o medida, el usuario puede tomar la foto del resultado; el pipeline
     extrae los campos y **pre-llena el formulario** del registro (`verified: false`,
     `sourceDocId` = la foto). El acudiente revisa, corrige y guarda.
```

### Evaluación de OCR

| Opción | Dónde corre | Tablas | Manuscrita | Costo | Licencia |
|---|---|---|---|---|---|
| Capa de texto PDF (pypdf / pdfplumber) | Servidor | ✅ | n/a | $0 | BSD / MIT |
| Google ML Kit Text Recognition | Teléfono | Básico | ❌ | $0 | Gratis (no open source) |
| Tesseract 5 | Servidor | ❌ | ❌ | $0 | Apache 2.0 |
| PaddleOCR (PP-Structure) | Servidor (CPU) | ✅ | ⚠️ | $0 + cómputo | Apache 2.0 |
| Docling (IBM) | Servidor | ✅✅ | ⚠️ | $0 + cómputo | MIT |
| VLM abiertos (Qwen-VL, olmOCR) | GPU | ✅ | ✅ | GPU por hora | Varía |
| Claude (visión + PDF) | API | ✅ | ✅ | Pago por uso | Comercial |

**Pendiente (fase 3):** elegir modelo de extracción midiendo calidad con documentos reales
(Claude Opus 5.5 vs. Claude Haiku 5.5).

---

## 10. Asistente IA (fase 4)

- **Servicio:** Cloud Run (Python) `health-assistant`. Verifica el ID token de Firebase y carga
  **solo** las personas a las que el usuario tiene acceso según `acl`.
- **Herramientas del agente** (filtradas por permisos en el servidor):
  `listar_personas`, `buscar_documentos`, `leer_documento`, `serie_laboratorio`,
  `condiciones`, `antecedentes_familiares` (parentesco biológico), `crecimiento_oms`
  (z-scores calculados localmente), `buscar_guia` (corpus curado).
- **Fuentes:** patrones de crecimiento OMS, CIE-10, LOINC, MedlinePlus (español),
  guías del Ministerio de Salud, ICBF (RIEN, Res. 3803 de 2016; GABA; tabla de composición de alimentos).
- **Guardrails:** no diagnostica; cita fuentes; detecta señales de alarma y remite a urgencias /
  médico; aviso visible en cada respuesta; conversaciones guardadas en la historia privada.
- **Pendiente (fase 4):** alojar el loop del agente nosotros (Messages API + herramientas en Cloud Run:
  más control de qué datos salen) vs. Claude Managed Agents (menos código; cobra tiempo de sesión
  y guarda el historial de sesiones en Anthropic).

---

## 11. Costos

| Componente | Costo uso familiar |
|---|---|
| Firebase / Google Cloud (Blaze) | ≈ $0 (capas gratuitas) · alerta de presupuesto US$5 |
| Flutter, Android Studio, open source | $0 |
| Instalar APK en el teléfono | $0 |
| Play Store / App Store | US$25 único / US$99 al año — solo al publicar |
| IA (≈20 documentos + 30 preguntas/mes) | Opus 5.5: ~US$4–5/mes · Haiku 5.5: < US$0,20/mes |

*Precios de lista a 2026-12; verificar antes de cada fase.*

---

## 12. Escalabilidad

| Etapa | Escala | Cambios |
|---|---|---|
| 0 · Familia | 1 núcleo | Capas gratuitas |
| 1 · Beta | 10–100 familias | Cumplimiento Ley 1581, copias de seguridad programadas, cuotas de IA por familia, Play Store, verificación nivel 2 |
| 2 · Producto | 1k–100k familias | Freemium (IA = costo variable), BigQuery, iOS, pentest, verificación nivel 3; si se requiere interoperar con IPS/EPS → Cloud Healthcare API (FHIR) o PostgreSQL |

**Por qué escala:** servicios serverless con escala automática y a cero; cada persona es una
partición independiente; repositorios intercambiables + modelo FHIR = plan de salida sin
reescribir la app; costo por familia lineal y predecible.

---

## 13. Fases de desarrollo

| Fase | Entregables | IA |
|---|---|---|
| **0 · Fundaciones** | Entorno Windows, repositorio GitHub privado, proyectos `medfile-dev`/`medfile-prod`, docs de contexto, CI (tests + APK), reglas de seguridad con tests | — |
| **1 · Bóveda familiar (MVP)** | 1.1 Login Google + biometría · 1.2 Núcleo, personas, consentimientos (owner/guardian), invitar cónyuge · 1.3 Subir (cámara/galería/PDF) con catálogo · 1.4 Lista, filtros, búsqueda, visor, renombrar, borrado suave | — |
| **2 · Historia estructurada** | Alergias, medicamentos, vacunas, diagnósticos · curvas de crecimiento OMS · síntomas + notas de voz · parentesco y antecedentes · línea de tiempo · 🔗 **enlace/QR temporal para el médico** | — |
| **3 · Extracción inteligente** | Pipeline open source + LLM, revisión humana, tendencias de laboratorio, **crear registros (alergias, diagnósticos, medicamentos, vacunas, medidas) desde la foto del resultado** con formulario pre-llenado (§9 paso 5) | Bajo |
| **4 · Asistente** | Preguntas sobre historial, nutrición (OMS/RIEN/GABA), riesgos hereditarios, guardrails | Alto |
| **5 · Ciclo de vida y apertura** | Mayoría de edad, profesionales y entidades con cuenta, verificación de identidad, cuidadores de adultos, exportar historia (PDF/FHIR), iOS, apertura a otras familias | — |
| **6 · Todo lo pendiente** | Por pedido del PO (2026-12-03), todo lo que falta: publicar lo construido, IA (fases 3–4), integración con software médico, identidad, seguridad/operación, lanzamiento a producción, iOS y etapa 2. Detalle y orden en `docs/fase-6.md` | Alto |

### Estado de la Fase 0 (2026-12-02)

- [x] Entorno Windows (Flutter 3.50.1, Android SDK, teléfono físico)
- [x] Repositorio GitHub privado
- [x] Proyectos `medfile-dev` / `medfile-prod` (plan Spark, sin Analytics) y flavors conectados
- [x] Docs de contexto (`CLAUDE.md`, este documento)
- [x] Reglas de Firestore/Storage con tests en emulador
- [x] CI (tests de Flutter y de reglas + APK dev)
- [x] (inicio Fase 1, 2026-12-02) `medfile-dev` en plan Blaze con alerta de US$5; Firestore y Storage
  en `us-east1`; reglas publicadas con `firebase deploy --only firestore:rules,storage --project medfile-dev`.
  `medfile-prod` sigue en Spark, sin bases de datos, hasta el lanzamiento.

### Estado de la Fase 1 (2026-12-02)

- [x] 1.1 Login Google + biometría (probado en teléfono)
- [x] 1.2a/b Cloud Functions de núcleo, personas y acl; crear núcleo y agregar menores (probado en teléfono)
- [x] 1.2c Invitar a otro adulto acudiente, aceptar, quitar y volver a dar acceso (D12, D13; probado en teléfono)
- [x] 1.3 Subir con cámara, galería o PDF (probado en teléfono)
- [x] 1.4 Lista, filtros, búsqueda, visor, renombrar, papelera y borrado a 30 días (probado en teléfono)

### Estado de la Fase 2 (2026-12-02) ✅

- [x] 2.1 Alergias, medicamentos, diagnósticos y vacunas
- [x] 2.2 Crecimiento con curvas de la OMS (tablas en `assets/who/`, cálculo local)
- [x] 2.3 Línea de tiempo
- [x] 2.4 Síntomas con nota de voz (sin transcripción)
- [x] 2.5 Parentesco y antecedentes familiares
- [x] 2.6 Enlace/QR temporal para el médico (D15)

### Estado de la Fase 3 (2026-12-02) — en pausa

- [x] 3.1 Texto de documentos (ML Kit en el teléfono, `unpdf` en el servidor)
- [x] 3.2/3.3 Extracción con IA, "Por revisar" y formularios pre-llenados (código listo; falta publicar)
- [x] 3.4 Tendencias de laboratorio
- [ ] 3.5 Cuenta y clave de Anthropic, publicar funciones y correr el banco de pruebas (pendiente del PO)

### Estado de la Fase 5 (adelantada, partes sin IA)

- [x] 5.1 Exportar la historia en PDF (D17)
- [x] 5.2 Mayoría de edad (D18; probado en teléfono 2026-12-02)
- [x] 5.3 Cuidadores de adultos (D19; probado en teléfono 2026-12-02)
- [x] 5.4 Avisos al teléfono: mayoría de edad y revisión del cuidado (D20; probado en teléfono 2026-12-02)
- [x] 5.5 Exportar la historia en FHIR R4 (D21; probado en teléfono 2026-12-03)
- [x] 5.6a Enlace del médico entrega FHIR (D22; publicado y probado 2026-12-03)
- [x] 5.6b API FHIR para software médico (D23; diseño `docs/diseno-api-fhir.md`, guía `docs/guia-integracion-software.md`; publicado y probado de punta a punta 2026-12-03)

### Criterios de aceptación del MVP (fase 1)

- [x] Puedo instalar el APK en un Android y abrirlo. *(Fase 0)*
- [x] Puedo iniciar sesión con Google, cerrar sesión, y la app pide biometría al abrir. *(1.1, 2026-12-02, flavor dev)*
- [x] Puedo crear las personas de mi núcleo; los documentos de una no aparecen en otra.
- [x] Puedo invitar a mi esposa; al entrar con su Google ve a las hijas y yo veo su historia (revocable).
- [x] Puedo subir un PDF y tomar una foto, y guardarlos con título, fecha y categoría.
- [x] Al cerrar y reabrir la app (y desde otra cuenta) los documentos siguen ahí y se abren. *(otro teléfono físico: pendiente de probar)*
- [x] Otro usuario de Google no puede ver mis datos (verificado con tests de reglas: irebase/test/).

---

## 14. Registro de decisiones

| # | Fecha | Decisión | Motivo |
|---|---|---|---|
| D1 | 2026-12-01 | Flutter + Firebase | Login Google nativo, sin pausas por inactividad, offline, iOS futuro. |
| D2 | 2026-12-01 | Datos pertenecen a la Persona (`persons/{pid}`) | Transición a los 18 sin copiar datos. |
| D3 | 2026-12-01 | Acceso unificado vía Consentimiento (FHIR `Consent`) + `acl` proyectada por servidor | Cubre familia, médicos, entidades, cuidadores y enlaces con un solo concepto. |
| D4 | 2026-12-01 | Modelo inspirado en HL7 FHIR | Interoperabilidad futura y portabilidad. |
| D5 | 2026-12-01 | Cifrado gestionado por Google, no E2E | Permite IA en servidor (fases 3–4). |
| D6 | 2026-12-01 | OCR open source primero; LLM solo para estructurar | Minimizar costo; revisión humana obligatoria. |
| D7 | 2026-12-01 | Plan Blaze con alerta de presupuesto | Requerido por Storage y Functions; uso familiar ≈ $0. |
| D8 | 2026-12-01 | Acceso entre cónyuges activo por defecto, revocable | Decisión del PO. |
| D9 | 2026-12-01 | Nombre MedFile; applicationId provisional `co.medfile.app` | Inmutable solo tras publicar en Play Store. |
| D10 | 2026-12-01 | La configuración cliente de Firebase (`google-services.json`, `lib/firebase_options_*.dart`) **sí** se versiona en el repo privado. Flavor `dev` → `co.medfile.app.dev` en `medfile-dev`; `prod` → `co.medfile.app` en `medfile-prod`. | Su `apiKey` identifica el proyecto, no es secreta (viaja en el APK); la protección real son las reglas y App Check. El invariante 3 de CLAUDE.md aplica a claves secretas (Anthropic, cuentas de servicio), que siguen en Secret Manager. Permite compilar en cualquier PC y en CI. |
| D11 | 2026-12-02 | El catálogo de tipos de documento (§8) vive dentro de la app (`lib/features/documents/domain/document_catalog.dart`), no en `catalogs/documentTypes`. | Evita escribir configuración en la nube en el MVP; los `id` de categoría son estables y pueden pasar a Firestore más adelante sin migrar datos. |
| D12 | 2026-12-02 | *(La parte "sin correo saliente" la reemplaza D28.)* Invitación al cónyuge sin correo saliente: se guarda en `households/{hid}/invitations` y se acepta sola cuando esa cuenta de Google inicia sesión (`acceptInvitations`). Los consentimientos se crean al aceptar. Una cuenta pertenece a un solo núcleo (MVP). | Sin servicio de correo ni datos de contacto en terceros; el servidor verifica el correo (`email_verified`). |
| D13 | 2026-12-02 | Entre adultos del núcleo (p. ej. pareja) el acceso a la historia del otro es `read` + `write`, **sin `manage` ni `share`**: solo el dueño de una historia adulta da o quita accesos (`grantAccess` / `revokeConsent`). Cada beneficiario puede renunciar a su propio acceso. En los menores, todos los acudientes conservan `manage`. | Pedido del PO: un adulto invitado no debe poder modificar quién ve la historia de otro adulto. |
| D14 | 2026-12-02 | Huella/PIN solo al abrir la app o iniciar sesión y tras 20 min sin actividad (toques o tiempo en segundo plano), en vez de cada vez que la app pasa a segundo plano. | Pedido del PO: el bloqueo era demasiado restrictivo para el uso diario. |
| D15 | 2026-12-02 | Enlaces para el médico en `persons/{pid}/shareLinks` (no top-level), sin consentimiento `viewer` asociado: el propio enlace (hash, alcance, vigencia, usos, PIN) es el registro del permiso; página web estática en Firebase Hosting con CSP estricta, `noindex` y `no-store`. | Las reglas pueden listar los enlaces por persona; la `acl` no cambia porque el médico no tiene cuenta. |
| D16 | 2026-12-02 | La extracción con IA corre en **Cloud Functions (Node, us-east1)** con el SDK oficial de Anthropic y salidas estructuradas (zod), no en Cloud Run (Python). OCR de fotos en el teléfono (ML Kit) y texto de PDF con `unpdf`. IA opcional por núcleo, texto seudonimizado, sin sensibles por defecto, propuestas en `persons/{pid}/aiProposals` hasta revisión humana. Proveedor y modelo intercambiables (`functions/src/ai/providers.ts` + documento `config/ai`); por defecto **Claude Haiku 5.5** (decisión del PO, 2026-12-02); se confirma con el banco de pruebas en 3.5. | Menos infraestructura con la misma seguridad; Cloud Run solo si se necesita OCR pesado en servidor. Ver `docs/cumplimiento-ia-y-datos.md`. |
| D17 | 2026-12-02 | **Exportar la historia en PDF** se genera en el teléfono (paquete `pdf`, fuentes estándar), se guarda solo en la caché privada, se entrega con el menú "Compartir" de Android y se borra al terminar. Lo puede hacer quien tiene el permiso `share` sobre la persona. Excluye documentos de sensibilidad alta y los de la papelera (solo se listan títulos, nunca archivos). La Fase 5 se adelanta en sus partes sin IA mientras la Fase 3 espera la cuenta de Anthropic (decisión del PO). | Sin costo de nube ni datos nuevos en el servidor; mismo criterio de permisos que el enlace para el médico (D15) e invariante 7. |
| D18 | 2026-12-02 | **Mayoría de edad (opción A del PO):** avisos a los 90, 60, 30, 15 y 5 días y el día (tarea diaria + `households/{hid}/notices`, solo lectura para miembros); invitación a su propia historia desde 90 días antes; al aceptar es `owner` de la misma historia y decide si sus acudientes conservan ver y editar; si cumple 18 sin entrar, los acudientes tienen solo lectura 90 días (`custody_transition`). El cliente no puede escribir `lifecycle` ni `comingOfAge`. Los avisos son dentro de la app; notificaciones push quedan para cuando se apruebe `firebase_messaging`. | Respeta que ya es adulta sin que la familia pierda la historia por no invitarla a tiempo; reutiliza invitaciones y consentimientos (D3, D12, D13). |
| D19 | 2026-12-02 | **Cuidadores de adultos:** (a) adulto a cargo sin cuenta (p. ej. abuelo): lo crea un adulto del núcleo (createCaredAdult, membresía cared), que queda como caregiver con base explicit_consent (consentimiento firmado) o legal_support (acuerdo de apoyo, Ley 1996 de 2019); sin respaldo solo ve y agrega; al subir el respaldo (documento de categoría 
espaldo_cuidado, sensibilidad alta, nunca se comparte) también comparte con el médico; nunca administra accesos. Revisión anual: aviso 30 días antes y el día (tarea diaria comingOfAge, sin otro job); vencida sin confirmar → solo lectura. (b) Adulto con cuenta: el dueño da acceso a otro adulto del núcleo como cuidador (grantAccess con 
ole: 'caregiver': ver, agregar y compartir). El cliente no puede escribir care. | Cubre el caso del abuelo con el mismo modelo de consentimientos (D3) y deja evidencia y revisión periódica, como pide la Ley 1996 (apoyos, no sustitución de la voluntad). Varios cuidadores para un mismo adulto sin cuenta quedan para después. |
| D20 | 2026-12-02 | **Avisos al teléfono (FCM):** cada teléfono guarda su token en `users/{uid}.fcmTokens` (lo escribe solo el propio usuario; se quita al cerrar sesión). Al crearse un aviso en `households/{hid}/notices` el disparador `onNoticeCreated` notifica a los consentimientos activos del rol que debe actuar (mayoría de edad → acudientes; revisión anual → cuidadores) y borra los tokens inválidos. **Texto genérico, sin nombres, fechas ni datos médicos**, porque se ve en la pantalla bloqueada; el detalle se ve dentro de la app. FCM no tiene costo. Se usan los tokens clásicos (getToken) y no el registro por FID de firebase_messaging 17, que exigiría otro envío en el servidor. *(Actualizado por D41: el registro pasa a FID; `fcmTokens` queda solo para teléfonos con la versión anterior.)* |
| D21 | 2026-12-03 | **Exportar en FHIR R4** en el teléfono, sin servidor ni paquetes nuevos: Bundle `collection` (.json, `application/fhir+json`) con Patient, AllergyIntolerance, MedicationStatement, Condition, Immunization, FamilyMemberHistory, Observation (crecimiento con LOINC 29463-7/8302-2/9843-4/39156-5 y UCUM; laboratorio con rango e interpretación) y DocumentReference solo con la ficha (sin archivo). Se excluyen sensibles y papelera (invariante 7), el archivo se borra al compartir y lo puede hacer quien tiene `share`. Diagnósticos, medicamentos y vacunas van como texto (+ CIE-10 si existe); SNOMED/ATC, síntomas e importar FHIR quedan para después. Referencias internas con `urn:uuid`. |
| D22 | 2026-12-03 | **Integración con software médico en vez de portal propio** (decisión del PO): los médicos ya usan su sistema de historia clínica, así que MedFile se integra por FHIR. (a) La página del enlace/QR ofrece "Descargar para mi software (FHIR)": el Bundle R4 se arma en el navegador con lo ya compartido (mismo mapeo que D21, sin URLs de archivos), sin llamadas extra al servidor. (b) Se diseña una API FHIR de solo lectura con autorización SMART on FHIR donde se verifica el **software** (proveedor), no a cada médico. El RDA nacional (Res. 1888 de 2025) hoy solo conecta prestadores habilitados. |
| D23 | 2026-12-03 | **API FHIR R4 de solo lectura para software médico** (aprobada por el PO con las 4 recomendaciones del diseño). Autorización OAuth 2.0 Device Grant (RFC 8628) con alcances estilo SMART on FHIR: el software muestra un código/QR, la familia lo aprueba en la app (secciones, archivos no por defecto, sensibles no por defecto, 1/30/365 días) y nace un consentimiento `grantee.type = client` (no entra en la acl de usuarios). Tokens y códigos hasheados (`apiClients`, `deviceGrants`, `apiTokens`, sin acceso desde la app); cada llamada revalida consentimiento y estado del proveedor (revocar o suspender corta de inmediato); cada lectura en `accessLog` sin datos médicos. Función HTTP `fhirApi` detrás de Hosting (`/fhir/**`, `/oauth/**`, `/.well-known/smart-configuration`). Proveedores: alta manual por el PO (script que genera id, secreto y hash para la consola). La app escribe el código a mano: escanear el QR requiere un paquete nuevo (pendiente de aprobación). |
| D24 | 2026-12-03 | **Seguridad y operación (6.4).** (a) **App Check**: Play Integrity en prod y proveedor de depuración en dev (token registrado en la consola, nunca en el repo). Las callable lo exigen con la bandera `APP_CHECK_ENFORCE` (primero en observación, luego `on`; *desde D42 es obligatorio salvo `off`*); `openShareLink` y la API FHIR no, porque las usan navegadores y software externo. Firestore y Storage se exigen desde la consola. (b) **Crashlytics** registra solo el tipo de error y la pila, nunca el mensaje ni el usuario (invariante 4). (c) **Límite de solicitudes**: ventana fija por minuto con contador en Firestore (`rateLimits`, clave hasheada, purga diaria, si falla deja pasar): OAuth 30/IP, FHIR 300/software, sin token 60/IP, enlace del médico 20/IP y códigos de software 10/usuario; responde 429 con `Retry-After`. (d) **Copias de Firestore**: programación semanal (lunes) con retención de 8 días; el PO pidió cada 3 días, pero la programación nativa solo permite diaria o semanal. |
| D25 | 2026-12-03 | **Identidad y verificación (6.3)**, aprobada por el PO con las recomendaciones: (A) **validación manual** por el administrador, sin proveedor pagado (costo ≈US$0 y ningún tercero ve las cédulas); (B) **no bloquea**: insignia "Identidad verificada" y aviso suave al cuidador; se puede volver obligatoria en 6.5; (C) **sin cuentas de médicos** (entran por su software, D22/D23); ReTHUS y RUES no tienen API pública y se consultan a mano. Piezas: documento de la persona (`persons.identifier`, tipos RC/TI/CC/CE/PA/PPT, validado en reglas) que viaja como `Patient.identifier` en las tres salidas FHIR (código HL7 v2-0203; los de Colombia Core en 6.2). Nivel 2: la cuenta sube cédula (frente y reverso) y selfie a `identityChecks/{uid}/{requestId}/` (cámara, nunca a la galería), `submitIdentityCheck` exige documento de adulto en la ficha; el administrador (`admins/{uid}`, creado en la consola) revisa en un panel de la app y `reviewIdentityCheck` **borra las fotos y la copia de nombre/número** y deja solo nivel, fecha y quién revisó; al aprobar, los consentimientos activos de esa cuenta pasan a `verification.level = 2`. Solicitudes sin revisar vencen a los 30 días y la purga diaria borra fotos huérfanas. Nivel 3: entidades en `organizations/{nit}` (NIT con dígito de verificación) y proveedores de software, verificados o suspendidos desde el mismo panel. |
| D26 | 2026-12-03 | **Integración con software médico (6.2)**, aprobada por el PO con las recomendaciones: (A) **escanear el QR** del consultorio con `mobile_scanner` (cámara en vivo, sin guardar imágenes); (B) **ATC opcional** en medicamentos (`http://www.whocc.no/atc`) en la app, la API, el enlace y la importación; SNOMED CT queda para después; (C) **importar un archivo FHIR** (Bundle o recurso suelto, máx. 5 MB y 300 datos) se procesa en el teléfono y cada dato queda en "Por revisar" (`source: fhir_import`): nada entra a la historia sin confirmación; (D) escritura desde el software del médico y conexión con el RDA quedan fuera. Además: síntomas como `Observation` (categoría `survey`) y su nota de voz como `DocumentReference`/`Binary` `sym-{id}` (solo con archivos autorizados); el software puede enviar `organization_nit` al pedir el código: si la entidad está verificada en `organizations`, la familia ve "Clínica X (verificada), con el software Y", si no, solo el NIT "sin verificar"; una entidad suspendida no puede pedir acceso; el consentimiento guarda `grantee.organization`. **Perfiles Colombia:** la guía oficial vigente es la del RDA del Ministerio (`minsalud.fhir.co.rda` 1.0.3, STU1, FHIR R4), pero sus páginas de perfiles y terminologías no se pudieron leer (el sitio devuelve la portada y el paquete no está en los registros públicos); por la regla de aplicar solo lo confirmado **no se declaran perfiles colombianos** (`meta.profile`) ni códigos propios de tipo de documento: se mantiene HL7 v2-0203 (D25) hasta tener el paquete oficial. |
| D27 | 2026-12-03 | **Derechos del titular (6.5, Ley 1581)**, aprobada por el PO con las recomendaciones: **Descargar mis datos** (Mis datos y cuenta): el teléfono arma un .zip en su caché privada (paquete `archive`, ya presente como dependencia indirecta y ahora directa) con una carpeta por historia propia o administrada (`resumen.pdf`, `historia-fhir.json`, `documentos/` originales, `notas-de-voz/`, `accesos.json`), `cuenta.json` y `LEEME.txt`; incluye los sensibles con aviso; se comparte y se borra. **Eliminar mi cuenta** (callables `planAccountDeletion` y `deleteAccount`, confirmación escribiendo ELIMINAR + biometría): (A) borrado **inmediato**; (B) se borran la historia propia y las de menores o adultos a cargo **sin otra cuenta que las administre** (permiso `manage` activo), con sus subcolecciones, archivos de Storage, `apiTokens`, `deviceGrants`, `accessLog`, membresía y parentescos; las historias con cuenta propia u otro responsable siguen y solo se quitan los consentimientos de la cuenta; el núcleo se borra si no queda otro adulto activo; también `users/{uid}`, `identityChecks`, `admins` y el usuario de Firebase Auth (al final, para poder reintentar); (D) `deletionLog/{id}` con `accountHash` (SHA-256 del uid), fecha y conteos, sin nombre, correo ni datos médicos (solo servidor). Página pública `/eliminar-cuenta` para Google Play. | Cumple acceso y supresión sin costo ni terceros; nada queda a medias en el teléfono. |
| D28 | 2026-12-07 | **Correo de invitación (Fase 2, entrega 2.1)**, reemplaza la parte "sin correo saliente" de D12: al crearse una invitación pendiente (`inviteSpouse` o `inviteToOwnHistory`), el trigger `onInvitationCreated` envía un correo transaccional con **Resend** (API HTTP, `fetch` de Node, sin paquetes nuevos) desde Cloud Functions. La clave vive en Secret Manager (`MAIL_API_KEY`, invariante 3); remitente y enlace de descarga son parámetros (`MAIL_FROM`, `APP_DOWNLOAD_URL`); todo se activa con `MAIL_ENABLED=on` en `functions/.env.<proyecto>` para no bloquear la publicación de otros proyectos sin el secreto. El correo lleva solo el nombre visible de quien invita, el botón de descarga, "entra con este mismo correo de Google", el vencimiento y "si no esperabas este correo, ignóralo": **sin datos clínicos ni nombres de menores**; dos textos según `relation` (`spouse` u otro acudiente, `self` su propia historia). El servidor escribe en la invitación `emailStatus` (`sent`/`failed`), `emailSentAt` y `emailSendCount`; un fallo del proveedor no rompe la invitación, que se sigue aceptando al iniciar sesión. Callable `resendInvitation`: solo acudiente activo del núcleo, invitación pendiente y vigente, máx. 3 por invitación y día (`ratelimit.ts`, ventana diaria). Logs: solo id de invitación y resultado. Reglas sin cambios: el cliente no escribe invitaciones. | El invitado no sabía que tenía que instalar la app; el correo lo guía sin exponer datos de salud. Resend es un nuevo encargado que solo recibe el correo y el nombre de quien invita. |
| D29 | 2026-12-07 | **Fase 2, entrega 2.2.** (a) La severidad de los síntomas usa la misma etiqueta visible que las alergias: Leve, Moderada, **Grave** (antes "Fuerte"); los valores guardados (`mild`/`moderate`/`severe`) no cambian, así que los datos existentes se leen igual (también en FHIR y en la página del médico). (b) **Laboratorio escrito a mano**: "Agregar resultado" en Laboratorio y en la gráfica de un examen (examen, valor, unidad, fecha y rango opcional, con el mismo patrón `FieldSpec` de los registros clínicos). Se guarda en `persons/{pid}/observations` con la misma forma que un resultado confirmado desde un documento, sin `sourceDocId` y con `source: 'manual'`. Las reglas no cambian: ya permiten escribir `observations` a quien tiene permiso de escritura y alcance total (prueba en el emulador). | Una familia suele tener resultados en papel o en el portal del laboratorio; no deben depender de la IA para entrar a la historia. |
| D30 | 2026-12-07 | **Fase 2, entregas 2.3–2.5: componentes compartidos** (`showAppDatePicker`, `showConfirmDialog`, `AsyncView`, `FieldSpecInput`, `RecordTile`, `ProposalCard`; ver §4) como base del Design System de la Fase 3, sin cambiar colores ni estilos. "Por revisar" muestra Confirmar, Corregir y Descartar en cada tarjeta: Confirmar hace lo mismo que antes "Guardar" sin cambios (laboratorio: `acceptLabResult` con los valores propuestos; resto: `ClinicalRepository.save` + `markAccepted`), Corregir abre el diálogo o formulario de siempre y Descartar marca `rejected`; el cliente no escribe nada nuevo. Crecimiento, síntomas y documentos siguen como módulos propios (§4). Pendiente Fase 3: `flutter_localizations` para que el calendario y los textos de Material salgan en español. | Menos código repetido y un solo lugar para el estilo y la accesibilidad; los módulos con lógica propia no se fuerzan a un molde genérico. |
| D31 | 2026-12-07 | **Design System MyHealth (Fase 3)**, aprobado por el PO: tokens, tema Material 3 claro y oscuro (sigue al teléfono) y componentes en `lib/core/design/` (ver §4). Identidad Lazo: cobalto #3046D8 primario, menta (oscurecida a #0B7A6B para texto, la de marca no llega a AA), coral #FF7A59 como acento siempre con texto en tinta, tinta #121735 para texto y fondo #F6F7FB. Plus Jakarta Sans empaquetada (sin descargas) e iconos Material Symbols Outlined (paquete `material_symbols_icons`, aprobado). Español de Colombia con las traducciones de Material que trae `material_ui` (sin paquete nuevo). Cada persona del núcleo tiene un color de avatar por posición (cobalto, menta, coral, violeta, pizarra), como el prototipo. La barra inferior sigue el prototipo (el "+" en una columna fija) para que las etiquetas quepan en 360 dp. Accesibilidad desde el componente: contraste AA probado, 48 dp, `Semantics` y texto grande. Las pantallas no cambian de estructura (eso es la Fase 4); el PDF exportado conserva su paleta de impresión y el QR va siempre sobre blanco. | Un solo lugar para el estilo: cambiar un color o tamaño se hace una vez, y la guarda de pruebas evita volver a escribirlos a mano. |
| D32 | 2026-12-08 | **Nueva navegación (Fase 4)**, aprobada por el PO: barra inferior Inicio, Salud, +, Documentos y Por revisar; una vista de Salud por persona y una página de Acceso (ver §4). Documentos y Por revisar de toda la familia combinan las lecturas por persona que la cuenta ya tiene (sin cambios de modelo ni de reglas). Las rutas de detalle `/persona/:pid/...` se conservan, al nivel superior para abrirse encima de la barra; `/salud` solo redirige. Formularios y listas usan los componentes del diseño (campo de fecha común `AppDateField`). El nombre visible sigue siendo MedFile hasta la revisión de marca. "Próximas vacunas" queda fuera porque no hay un dato que lo respalde. | La familia ve lo urgente primero y cada persona en una sola vista, sin perder ninguna función ni dirección de antes. |
| D33 | 2026-12-08 | **Portal web de administración (Fase 5.1–5.3)**, según el plan aprobado por el PO: app web Flutter aparte (`lib/main_admin.dart`) que reutiliza repositorios y funciones; acceso con Google + `admins/{uid}`; bandeja única de pendientes (identidad, entidades, software); registro `adminActions` escrito solo por las funciones, sin datos personales ni médicos. El panel en la app Android se mantiene hasta aprobar el portal. | El administrador trabaja en pantalla grande con todo lo pendiente en un lugar y queda constancia de cada decisión. |
| D34 | 2026-12-08 | **Listas largas por páginas en pantalla (Fase 6.1)**: documentos (de la persona y de la familia), línea de tiempo y la historia de cada examen de laboratorio muestran 50 elementos y un botón "Ver más" (`PagedListView` del sistema de diseño). Las consultas siguen leyendo toda la historia, que Firestore guarda en caché, para que la búsqueda, la papelera y los resúmenes de Salud sigan completos. Paginar la consulta exigiría búsqueda en el servidor; queda como opción si una familia supera los límites de la 7.5. Confirmado por el PO el 2026-12-08. | La pantalla no construye cientos de filas a la vez y nada cambia en datos, reglas ni búsqueda. |
| D35 | 2026-12-08 | **Lógica fuera de las pantallas y errores comunes (Fase 6.2)**: lo urgente de Inicio (`urgentItems`) y el resumen "De un vistazo" de Salud (`HealthSummary`) pasan a `lib/features/health/domain/health_summary.dart`, en Dart puro y con tests unitarios; las pantallas solo los dibujan. Los repositorios traducen los errores de Firebase con `lib/core/errors.dart`: sin conexión, sin permiso y sesión cerrada se dicen igual en toda la app; de las funciones solo se muestra el mensaje del servidor en los códigos de negocio (los de `internal` no sirven a la persona). Cada pantalla conserva su texto propio como respaldo. | Un solo lugar para cada cálculo y cada mensaje, más fácil de probar, sin cambiar lo que ve la persona salvo el aviso de sin conexión. |
| D36 | 2026-12-08 | **Uso y costo de IA con límite diario por familia (Fase 6.4)**: antes de cada llamada al modelo, `extractDocument` aparta un cupo en `aiUsageDaily/{hid}_{AAAA-MM-DD}` (día de Colombia) y rechaza con `resource-exhausted` si la familia llegó al límite, sin llamar al modelo. Después suma tokens, costo estimado (`estimateCostUsd`) y errores. Solo conteos por núcleo: ni texto, ni personas, ni documentos. Límite por defecto 30 lecturas por familia y día, ajustable sin publicar en `config/ai.dailyLimitPerHousehold`. Reglas: lo lee solo un administrador y nadie lo escribe desde un cliente. El portal lo muestra en "IA y costos". | El costo de la IA queda acotado por familia y visible antes de tener datos reales. |
| D37 | 2026-12-08 | **Primer uso en tres pasos (Fase 7.1)**: 1) bienvenida con qué guarda la app, quién la ve, cómo se comparte y que no reemplaza al médico; 2) la pantalla de crear núcleo de siempre; 3) la lectura con IA, opcional, con el mismo consentimiento (`toggleAi`). El paso 3 aparece solo en la sesión en que la cuenta crea su núcleo (`welcomeAiPendingProvider`, en memoria), no a quien entra por invitación. Sin cambios de datos ni de reglas. | Una familia nueva entiende la app y anota su primer dato sola. |
| D38 | 2026-12-08 | **Aislamiento entre familias probado (Fase 7.2)**: `firebase/test/isolation.test.js` crea dos núcleos completos con datos ficticios y comprueba que la acudiente de uno, con sesión y permisos propios, no lee ni escribe nada del otro: personas, todas sus subcolecciones, núcleo, miembros, invitaciones, avisos, cuentas, consultas amplias y de grupo, auditoría, verificación de identidad, colecciones de administración y archivos de Storage. Un test avisa si las reglas suman una colección clínica que la prueba no cubre. Corre en CI con cada cambio. No hizo falta cambiar reglas. | Garantía verificable de que una familia nunca ve los datos de otra antes de abrir a familias nuevas. |
| D39 | 2026-12-11 | **La huella no se pide en el primer uso**, a pedido del PO (ajusta D14): mientras la cuenta no tiene núcleo no hay datos de salud que proteger, así que el inicio de sesión lleva directo al primer uso sin desbloqueo. Al crear el núcleo, la app queda desbloqueada durante esa sesión (la persona acaba de entrar con Google) y termina el primer uso, incluido el paso de la IA. Desde ahí rige D14: huella o PIN al abrir la app y tras 20 minutos sin actividad. Quien entra por invitación sí desbloquea antes de ver el núcleo, porque ya hay datos. | La primera experiencia no pide permisos del teléfono antes de que la persona tenga algo que proteger. |
| D40 | 2026-12-11 | **Revisión automática "sin datos médicos" (Fase 8.1)**: dos tests que leen el código y corren en CI. En funciones (`functions/test/privacy-guard.test.ts`): cada `logger` solo lleva claves permitidas (identificadores, estados, conteos, modelo) o el resultado entero de una función revisada que devuelve solo conteos; ninguno menciona nombres, textos ni campos clínicos; no se usa `console`; los textos de los avisos push son fijos y no cambian con los datos del aviso. En la app (`test/privacy_guard_test.dart`): sin `print` ni `dart:developer`; `debugPrint` solo con `runtimeType`; Crashlytics solo en `app_protection.dart` y siempre con `SanitizedError`, sin identificador de usuario ni claves; ningún paquete de analítica. Si fallan, se quita el dato, no se amplían las listas. | Criterio de la Fase 8: ningún dato médico en logs, Crashlytics, analítica ni notificaciones, con revisión automática además de la manual. |
| D41 | 2026-12-11 | **Avisos al teléfono por FID (Fase 8.3a)**: firebase-admin 14.5 ya envía a identificadores de instalación (`sendEachForMulticast({fids})`) y firebase_messaging 17 los entrega con `register()`/`onRegistered`, así que la app deja los tokens clásicos (obsoletos). Cada teléfono guarda su FID en `users/{uid}.fcmFids` (mismas reglas que `fcmTokens`: solo el propio usuario) y lo quita al cerrar sesión con `unregister()`. **Compatibilidad**: el servidor sigue enviando también a `fcmTokens` (teléfonos sin actualizar) y limpia los inválidos de cada campo (`installation-id-not-registered` para FID); al actualizar, el teléfono quita su token clásico para no recibir el aviso dos veces. No se migran datos ni se borra `fcmTokens`; cuando ya nadie lo use se puede retirar en un cambio aparte. Texto de los avisos sin cambios (D20). | Las funciones de token están marcadas como obsoletas en ambas librerías y Firebase recomienda FID; el campo nuevo evita mezclar los dos tipos de destino y no rompe a quien no actualice. |
| D42 | 2026-12-11 | **App Check obligatorio por defecto (Fase 8.3a)**: las callable exigen App Check salvo que `functions/.env.<proyecto>` diga `APP_CHECK_ENFORCE=off` (`functions/src/app-check.ts`). Antes era al revés (solo con `on`), y como `medfile-prod` no tiene `.env`, sus callable habrían quedado sin App Check. En dev no cambia nada (ya estaba en `on`). En la app la renovación automática del token se activa de forma explícita con `setTokenAutoRefreshEnabled(true)`. Firestore y Storage se siguen exigiendo desde la consola (paso de la lista de producción). Sin cambios para `openShareLink` ni la API FHIR (D24). | Revisión de seguridad de la Fase 8: lo seguro debe ser lo que pasa si nadie configura nada. |

---

## 15. Riesgos y pendientes

| Riesgo / pendiente | Mitigación / cuándo |
|---|---|
| Compromiso de la cuenta Google | Verificación en dos pasos + biometría en la app |
| Reglas de seguridad mal escritas | Tests automáticos en emulador (obligatorios) |
| Errores de extracción de IA | Revisión humana; `verified: false` hasta confirmar |
| Fotos filtradas a galería / Google Fotos | Almacenamiento privado de la app |
| Envío de datos médicos a la API de IA | Revisar términos de retención antes de fase 3 |
| Marca "MedFile" | Verificar registro antes de publicar |
| Modelo de IA para extracción | Decidir en fase 3 con documentos reales |
| Hosting del agente | Decidir en fase 4 |
| Licencia de las tablas de crecimiento de la OMS (`assets/who/`, descargadas de who.int el 2026-12-02) | Uso familiar sin problema; revisar términos antes de un uso comercial (etapa 2) |
| ~~Calendario y textos de Material en inglés~~ | Resuelto en la Fase 3 (D31): `locale: es_CO` con las traducciones de Material |
