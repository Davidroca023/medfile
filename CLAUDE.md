# MedFile — Guía para Claude

MedFile es una app Android (Flutter + Firebase) para que un núcleo familiar centralice su
historia clínica (documentos, exámenes, diagnósticos, síntomas) y, en fases futuras, consulte
un asistente de IA. **No reemplaza a un médico.**

**Fuente de verdad de la arquitectura:** `docs/arquitectura.md`. Léelo antes de cualquier cambio
de modelo de datos, reglas de seguridad, permisos o stack.

## Estado actual

- **Fase:** 5 casi completa (5.1–5.6 hechas; la API FHIR para software médico falta publicarla). Siguiente: **Fase 6, todo lo pendiente** (`docs/fase-6.md`). La IA (fases 3–4) sigue en pausa hasta tener la cuenta de Anthropic.
- **Entorno del desarrollador:** Windows + Android Studio + teléfono Android físico.

## Sobre el usuario y cómo trabajamos

- El usuario es Product Owner con conocimiento técnico y está **aprendiendo vibe coding**.
  Habla en español. Explica brevemente el *porqué* de cada decisión relevante, sin sermones.
- **Pasos pequeños y verificables.** Cada hito se prueba en el teléfono real antes de seguir.
- **Planifica antes de codificar** cuando el cambio sea no trivial (varios archivos, modelo de datos,
  seguridad): propone el plan y espera aprobación.
- **No amplíes el alcance.** Si algo útil queda fuera de la fase actual, menciónalo y no lo implementes.
- Si una decisión de arquitectura cambia, actualiza `docs/arquitectura.md` (incluida la §14,
  Registro de decisiones) en el mismo cambio.
- Pide permiso antes de instalar software en el PC del usuario o de crear recursos en la nube.

## Invariantes de seguridad (nunca romper)

1. El acceso a datos de una persona se decide **solo** por `persons/{pid}.acl`, que **solo escribe
   el servidor** (Cloud Functions) a partir de `consents` activos. El cliente nunca escribe `acl`,
   `consents.status`, `verification` ni `accessLog`.
2. Toda modificación de reglas de Firestore/Storage va acompañada de **tests en el emulador**.
3. **Nunca** poner claves de API (Anthropic u otras) en la app ni en el repositorio. Van en Secret Manager.
4. **Sin datos médicos** en logs, analítica, Crashlytics ni mensajes de commit.
5. Las fotos capturadas se guardan en el almacenamiento privado de la app, **nunca en la galería**.
6. El proyecto `medfile-dev` usa **solo datos ficticios**.
7. Los documentos de sensibilidad alta se excluyen por defecto al compartir con terceros.

## Convenciones

- Identificadores de código en **inglés**; textos de la interfaz y documentación en **español**.
- Estructura feature-first en `lib/features/<feature>/{data,domain,presentation}`;
  `domain` no depende de Firebase.
- Estado con Riverpod; navegación con go_router.
- Commits en español con prefijo: `feat:`, `fix:`, `docs:`, `test:`, `chore:`.
- Flavors `dev` y `prod`, cada uno con su proyecto Firebase.

## Comandos

```bash
flutter doctor                         # verificar entorno
flutter devices                        # ver el teléfono conectado
flutter run --flavor dev               # ejecutar en el teléfono (prod: --flavor prod)
flutter test                           # tests de la app
cd firebase && npm install && npm test # tests de reglas en el emulador (proyecto demo-medfile)
cd functions && npm install && npm test # tests de Cloud Functions en el emulador
firebase deploy --only functions,firestore,storage --project medfile-dev   # publicar (lo corre el usuario)
```

Cloud Functions (TypeScript, 2.ª gen, `us-east1`) en `functions/src/`: núcleo y personas
(`household.ts`), invitaciones y revocación (`invitations.ts`), proyección `consents → acl` (`acl.ts`)
y la purga diaria de la papelera (`purge.ts`).

Las reglas viven en `firebase/firestore.rules` y `firebase/storage.rules`; sus tests en `firebase/test/`.

**CI:** `.github/workflows/ci.yml` corre en cada push a `main` y en cada pull request:
análisis + tests de Flutter + APK dev (artefacto `medfile-dev-debug-apk`), y los tests de reglas.
